use chara_compositor::{encode_draw_list_v1, CharacterPlan, LayerTree, Movie, Player};
use chara_core::{CharacterState, CompatMode, EditorInput};
use std::{
    env,
    error::Error,
    ffi::OsString,
    fs,
    io::{self, Write},
    path::{Path, PathBuf},
    process::ExitCode,
    time::Instant,
};

type Result<T> = std::result::Result<T, Box<dyn Error>>;
const USAGE: &str = "chara-cli validate <timelines-v2.json>\nchara-cli compose <timelines-v2.json> [--offline-code <string> | --offline-file <UTF-8 path>] [--compat legacy|strict] [--format text|json] [--out <drawlist.json> (json only)]\n  Offline input: 445 tokens, original palette; default legacy (new receiver head order 1).\n  Explicit strict validates integers and migrates token 20 to head order.\n  Manual alternative: [--code <trusted-code>] [--mode strict|legacy] [--pose <N>] [--shirt <N>] (default strict).";

enum OfflineInput {
    Text(String),
    File(PathBuf),
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Format {
    Text,
    Json,
}

struct Options {
    mode: CompatMode,
    code: Option<String>,
    offline: Option<OfflineInput>,
    pose: Option<i32>,
    shirt: Option<i32>,
    format: Format,
    out: Option<PathBuf>,
}
impl Options {
    fn parse(mut args: impl Iterator<Item = OsString>) -> Result<Self> {
        let (mut mode, mut code, mut pose, mut shirt) = (None, None, None, None);
        let (mut format, mut out) = (None, None);
        let (mut offline, mut compat) = (None, None);
        while let Some(flag) = args.next() {
            let flag = flag.to_str().ok_or("option must be UTF-8")?;
            let mut value = || -> Result<String> {
                args.next()
                    .ok_or_else(|| format!("missing value for {flag}"))?
                    .into_string()
                    .map_err(|_| format!("invalid text for {flag}").into())
            };
            match flag {
                "--mode" | "--compat" => {
                    let destination = if flag == "--mode" {
                        &mut mode
                    } else {
                        &mut compat
                    };
                    if destination.is_some() {
                        return Err(format!("repeated option: {flag}").into());
                    }
                    *destination = Some(value()?.parse().map_err(|e| format!("{flag} {e}"))?);
                }
                "--offline-code" if offline.is_none() => {
                    offline = Some(OfflineInput::Text(value()?))
                }
                "--offline-file" if offline.is_none() => {
                    offline = Some(OfflineInput::File(PathBuf::from(
                        args.next().ok_or("missing value for --offline-file")?,
                    )))
                }
                "--offline-code" | "--offline-file" => {
                    return Err("provide only one offline input".into())
                }
                "--code" if code.is_none() => code = Some(value()?),
                "--format" if format.is_none() => {
                    format = Some(match value()?.as_str() {
                        "text" => Format::Text,
                        "json" => Format::Json,
                        _ => return Err("--format must be text or json".into()),
                    });
                }
                "--out" if out.is_none() => {
                    out = Some(PathBuf::from(args.next().ok_or("missing value for --out")?));
                }
                "--pose" if pose.is_none() => {
                    pose = Some(
                        value()?
                            .parse()
                            .map_err(|_| "--pose requires a signed 32-bit integer")?,
                    )
                }
                "--shirt" if shirt.is_none() => {
                    shirt = Some(
                        value()?
                            .parse()
                            .map_err(|_| "--shirt requires a signed 32-bit integer")?,
                    )
                }
                _ => return Err(format!("unknown or repeated option: {flag}\n{USAGE}").into()),
            }
        }
        let format = format.unwrap_or(Format::Text);
        let mode = if offline.is_some() {
            if code.is_some() || pose.is_some() || shirt.is_some() || mode.is_some() {
                return Err(
                    "offline input cannot be combined with --code, --pose, --shirt or --mode"
                        .into(),
                );
            }
            compat.unwrap_or(CompatMode::Legacy)
        } else {
            if compat.is_some() {
                return Err("--compat requires --offline-code or --offline-file".into());
            }
            mode.unwrap_or(CompatMode::Strict)
        };
        if out.is_some() && format != Format::Json {
            return Err("--out requires --format json".into());
        }
        Ok(Self {
            mode,
            code,
            offline,
            pose,
            shirt,
            format,
            out,
        })
    }
    fn state(&self) -> Result<CharacterState> {
        let file;
        let input = match &self.offline {
            Some(OfflineInput::Text(s)) => EditorInput::Offline(s),
            Some(OfflineInput::File(path)) => {
                file = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
                EditorInput::Offline(&file)
            }
            None => EditorInput::Manual {
                code: self.code.as_deref(),
                pose: self.pose,
                shirt: self.shirt,
            },
        };
        Ok(input.state(self.mode)?)
    }
}

fn load(path: &Path) -> Result<(LayerTree, f64)> {
    let bytes = fs::read(path).map_err(|e| format!("{}: {e}", path.display()))?;
    let start = Instant::now();
    let result = LayerTree::read_bytes(&bytes);
    let ms = start.elapsed().as_secs_f64() * 1000.;
    let tree = result.map_err(|e| format!("{}:{e} (parse_ms={ms:.3})", path.display()))?;
    Ok((tree, ms))
}

fn write_output(input: &Path, out: &Path, json: &str) -> Result<()> {
    if out.try_exists()? && out.canonicalize()? == input.canonicalize()? {
        return Err("--out must not replace the input timelines".into());
    }
    // Replace the directory entry only after the whole document is written.
    let mut temporary = out.as_os_str().to_owned();
    temporary.push(format!(".{}.tmp", std::process::id()));
    let temporary = PathBuf::from(temporary);
    let mut file = fs::File::create_new(&temporary)?;
    let written = file.write_all(json.as_bytes());
    drop(file);
    if let Err(error) = written.and_then(|()| fs::rename(&temporary, out)) {
        fs::remove_file(&temporary).map_err(|cleanup| {
            format!(
                "{error}; could not remove {}: {cleanup}",
                temporary.display()
            )
        })?;
        return Err(error.into());
    }
    Ok(())
}

fn compose(tree: LayerTree, state: &CharacterState, options: &Options, input: &Path) -> Result<()> {
    let start = Instant::now();
    let movie = Movie::from_snapshots(tree);
    let mut player = Player::new(&movie)?;
    player.apply_plan(&CharacterPlan::editor(state)?)?;
    let list = player.draw_list();
    let ms = start.elapsed().as_secs_f64() * 1000.;
    let warnings: Vec<_> = player
        .snapshot_warnings(options.offline.is_some())
        .collect();
    match options.format {
        Format::Text => {
            println!("evaluation_ms={ms:.3} draw_calls={}", list.commands.len());
            for (z, cmd) in list.commands.iter().take(10).enumerate() {
                let kind = if cmd.is_image { "bitmap" } else { "symbol" };
                let m = cmd.world;
                println!(
                    "z={z} {kind}_id={} matrix={:?} color_mul={:?} color_add={:?}",
                    cmd.symbol_id,
                    [m.a, m.b, m.c, m.d, m.tx, m.ty],
                    cmd.color.multipliers,
                    cmd.color.offsets
                );
            }
        }
        Format::Json => {
            let json = encode_draw_list_v1(
                &list,
                movie.tree().swf_sha256(),
                state,
                options.mode,
                options.code.is_some() || options.offline.is_some(),
                &warnings,
            )?;
            match &options.out {
                Some(path) => {
                    if let Some(OfflineInput::File(code_path)) = &options.offline {
                        if path.try_exists()? && path.canonicalize()? == code_path.canonicalize()? {
                            return Err("--out must not replace the input offline file".into());
                        }
                    }
                    write_output(input, path, &json)
                        .map_err(|e| format!("cannot write {}: {e}", path.display()))?;
                }
                None => io::stdout().lock().write_all(json.as_bytes())?,
            }
        }
    }
    for warning in warnings {
        eprintln!("warning: {warning}");
    }
    Ok(())
}

fn run() -> Result<()> {
    let mut args = env::args_os().skip(1);
    let command = args.next();
    let command = command.as_deref().and_then(|s| s.to_str());
    if matches!(command, Some("--help" | "-h")) {
        println!("{USAGE}");
        return Ok(());
    }
    let path = PathBuf::from(args.next().ok_or(USAGE)?);
    if command == Some("compose") && (path == Path::new("--help") || path == Path::new("-h")) {
        println!("{USAGE}");
        return Ok(());
    }
    match command {
        Some("validate") if args.next().is_none() => {
            let (tree, ms) = load(&path)?;
            let sprites = tree.timelines().len();
            let frames: usize = tree.timelines().map(|t| t.frames.len()).sum();
            let placements: usize = tree
                .timelines()
                .flat_map(|t| &t.frames)
                .map(|f| f.placements.len())
                .sum();
            println!("parse_ms={ms:.3} sprites={sprites} frames={frames} placements={placements}");
            Ok(())
        }
        Some("compose") => {
            let options = Options::parse(args)?;
            let state = options.state()?;
            let (tree, _) = load(&path)?;
            compose(tree, &state, &options, &path)
                .map_err(|e| format!("{}: {e}", path.display()).into())
        }
        _ => Err(USAGE.into()),
    }
}
fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("error: {e}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chara_core::{
        ColorField::Effect2TintRgb,
        TextField::{Biography, DisplayName},
        FIELD_COUNT,
    };

    #[test]
    fn offline_envelope_preserves_whitespace_inside_name_and_profile() {
        let mut tokens = vec!["0"; FIELD_COUNT];
        tokens[0] = "First  Last  ";
        tokens[3] = "  A\r\n  B\u{feff}  ";
        tokens[279..].fill("FFFFFF");
        let code = tokens.join("|");
        for (prefix, suffix) in [
            ("", " "),
            ("\u{feff}", "\r\n"),
            (" \n\u{feff}\t", " \r\n\n"),
        ] {
            let args = [
                "--offline-code".into(),
                format!("{prefix}{code}{suffix}").into(),
            ];
            let state = Options::parse(args.into_iter()).unwrap().state().unwrap();
            assert_eq!(state.character[DisplayName], tokens[0]);
            assert_eq!(state.character[Biography], tokens[3]);
            assert_eq!(state.character[Effect2TintRgb].as_str(), "0xFFFFFF");
        }
    }
}
