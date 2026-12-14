mod arcade;
mod combat;
mod editor;
mod gacha;
mod lemo_yuni_dance;
mod mascot_whack;
mod memory_match;
mod mod_catalog;
mod units;
mod usagi_vs_neko;

use chara_compositor::{
    compose_clip, encode_draw_list_v1, CharacterPlan, DrawListV1Parameters, LayerTree, Matrix,
    Movie, Player,
};
use chara_core::{pose_bank, CompatMode, EditorInput};
use godot::{
    classes::{file_access::ModeFlags, ClassDb},
    prelude::*,
};
use std::{error::Error, io::Read};

type Result<T> = std::result::Result<T, Box<dyn Error>>;

struct CharaExtension;

#[gdextension]
unsafe impl ExtensionLibrary for CharaExtension {}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct CharaEngine {
    movie: Option<Movie>,
    mods: chara_core::ModCatalog,
}

fn read_file(path: &GString) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    GFile::open(path, ModeFlags::READ)?
        .read_to_end(&mut bytes)
        .map_err(|e| format!("{path}: {e}"))?;
    Ok(bytes)
}

fn reply(result: Result<VarDictionary>) -> VarDictionary {
    match result {
        Ok(mut dict) => {
            dict.set("ok", true);
            dict
        }

        Err(error) => vdict! { "ok" => false, "error" => error.to_string() },
    }
}

fn optional<T: ToGodot>(v: Option<T>) -> Variant {
    v.map_or_else(Variant::nil, |v| v.to_variant())
}

fn draw_reply(json: String) -> Result<VarDictionary> {
    // Decode with Godot for the exact same Variant types and numbers as a CLI document.
    let draw_list = ClassDb::singleton()
        .try_class_call_static("JSON", "parse_string", &[json.to_variant()])?
        .try_to::<VarDictionary>()
        .map_err(|e| format!("invalid DrawList v1: {e}"))?;
    Ok(vdict! { "draw_list" => &draw_list })
}

fn clip_id(n: i64, field: &str) -> Result<u16> {
    u16::try_from(n)
        .ok()
        .filter(|&n| n != 0)
        .ok_or_else(|| format!("{field}: expected an integer in 1..65535").into())
}

impl CharaEngine {
    fn compose(&self, input: EditorInput<'_>, mode: CompatMode) -> Result<VarDictionary> {
        let movie = self.movie.as_ref().ok_or("timelines not loaded")?;
        let offline = matches!(input, EditorInput::Offline(_));
        let code_applied = !matches!(input, EditorInput::Manual { code: None, .. });
        let state = input.state(mode)?;
        let mut player = Player::new(movie)?;
        player.apply_plan(&CharacterPlan::editor_with_mods(&state, &self.mods)?)?;
        draw_reply(encode_draw_list_v1(
            &player.draw_list(),
            movie.tree().swf_sha256(),
            &state,
            mode,
            code_applied,
            &player.snapshot_warnings(offline).collect::<Vec<_>>(),
        )?)
    }

    fn clip(&self, root: i64, frame: i64, overrides: &AnyArray) -> Result<VarDictionary> {
        let tree = self.movie.as_ref().ok_or("timelines not loaded")?.tree();
        let root = clip_id(root, "root_sprite_id")?;
        let mut entries = Vec::with_capacity(overrides.len());
        for (i, value) in overrides.iter_shared().enumerate() {
            let d = value.try_to::<VarDictionary>()?;
            if d.len() != 2 || !d.contains_key("path") || !d.contains_key("frame") {
                return Err(format!("override {i}: expected {{path, frame}}").into());
            }
            let path = d.at("path").try_to::<AnyArray>()?;
            if path.is_empty() {
                return Err(format!("override {i}: empty depth path").into());
            }
            let path = path
                .iter_shared()
                .map(|v| clip_id(v.try_to::<i64>()?, "override depth"))
                .collect::<Result<Vec<_>>>()?;
            entries.push((path, d.at("frame").try_to::<i64>()?));
        }
        let paths: Vec<_> = entries
            .iter()
            .map(|(path, n)| (path.as_slice(), *n))
            .collect();
        let clip = compose_clip(tree, root, frame, &paths)?;
        draw_reply(clip.draw_list.encode_v1(
            tree.swf_sha256(),
            DrawListV1Parameters {
                mode: CompatMode::Strict,
                code_applied: false,
                pose: 0,
                shirt: 0,
            },
            clip.warnings.iter().map(String::as_str),
        )?)
    }

    fn offline(&self, text: &str, compat: &GString) -> Result<VarDictionary> {
        let mode = if compat.is_empty() {
            CompatMode::Legacy
        } else {
            compat.to_string().parse()?
        };
        self.compose(EditorInput::Offline(text), mode)
    }

    fn manual(&self, options: Variant) -> Result<VarDictionary> {
        let options = options.try_to::<AnyDictionary>()?;
        let (mut code, mut pose, mut shirt) = (None, None, None);
        let mut mode = CompatMode::Strict;
        for (key, value) in options.iter_shared() {
            let key = key
                .try_to::<GString>()
                .map_err(|_| "expected a string option name")?
                .to_string();
            match key.as_str() {
                "pose" | "shirt" => {
                    let n = value
                        .try_to::<i32>()
                        .map_err(|_| format!("{key} requires a signed 32-bit integer"))?;
                    if key == "pose" {
                        pose = Some(n)
                    } else {
                        shirt = Some(n)
                    }
                }
                "code" => {
                    code = Some(
                        value
                            .try_to::<GString>()
                            .map_err(|_| "code requires a string")?
                            .to_string(),
                    )
                }
                "mode" => {
                    mode = value
                        .try_to::<GString>()
                        .map_err(|_| "mode requires a string")?
                        .to_string()
                        .parse()?
                }
                _ => return Err(format!("unknown manual option: {key}").into()),
            }
        }
        self.compose(
            EditorInput::Manual {
                code: code.as_deref(),
                pose,
                shirt,
            },
            mode,
        )
    }
}

#[godot_api]
impl CharaEngine {
    #[func]
    fn set_mod_catalog(&mut self, entries: Variant) -> VarDictionary {
        reply(mod_catalog::parse(entries).map(|catalog| {
            self.mods = catalog;
            VarDictionary::new()
        }))
    }
    #[func]
    fn get_effective_range(&self, category: Variant) -> VarDictionary {
        reply(mod_catalog::range(&self.mods, category))
    }
    #[func]
    fn compose_mod_item(
        &self,
        category: Variant,
        model: Variant,
        record: Variant,
    ) -> VarDictionary {
        reply(mod_catalog::item(
            &self.mods,
            self.movie.as_ref(),
            category,
            model,
            record,
        ))
    }
    #[func]
    fn load_timelines(&mut self, path: GString) -> VarDictionary {
        reply((|| {
            let tree =
                LayerTree::read_bytes(&read_file(&path)?).map_err(|e| format!("{path}:{e}"))?;
            self.movie = Some(Movie::from_snapshots(tree));
            Ok(VarDictionary::new())
        })())
    }

    #[func]
    fn is_timelines_loaded(&self) -> bool {
        self.movie.is_some()
    }

    #[func]
    fn compose_clip(
        &self,
        root_sprite_id: Variant,
        root_frame: Variant,
        overrides: Variant,
    ) -> VarDictionary {
        // Typed method arguments let Godot coerce floats before this boundary.
        reply((|| {
            self.clip(
                root_sprite_id
                    .try_to::<i64>()
                    .map_err(|_| "root_sprite_id requires an integer")?,
                root_frame
                    .try_to::<i64>()
                    .map_err(|_| "root_frame requires an integer")?,
                &overrides
                    .try_to::<AnyArray>()
                    .map_err(|_| "overrides requires an Array")?,
            )
        })())
    }

    #[func]
    fn compose_offline(
        &self,
        code: GString,
        #[opt(default = "")] compat: GString,
    ) -> VarDictionary {
        reply(self.offline(&code.to_string(), &compat))
    }

    #[func]
    fn compose_offline_file(
        &self,
        path: GString,
        #[opt(default = "")] compat: GString,
    ) -> VarDictionary {
        reply(read_file(&path).and_then(|bytes| {
            let text = std::str::from_utf8(&bytes).map_err(|e| format!("{path}: {e}"))?;
            self.offline(text, &compat)
        }))
    }

    #[func]
    fn compose_manual(&self, options: Variant) -> VarDictionary {
        reply(self.manual(options))
    }

    #[func]
    fn ping(&self) -> GString {
        let (bank, _) = pose_bank(603).expect("pose 603 must have a bank");
        let crop = Matrix::IDENTITY.for_crop((2.0, 3.0));
        GString::from(&format!(
            "chara-gdext/{} | chara-core pose603_bank={bank} | chara-compositor crop_origin=({},{})",
            env!("CARGO_PKG_VERSION"), crop.tx, crop.ty
        ))
    }
}
