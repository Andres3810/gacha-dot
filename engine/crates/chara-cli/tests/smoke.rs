use chara_core::{
    export_offline, Actor, BlinkSeed, CompatMode, Context,
    NumberField::{PoseId, ShirtId},
    SlotId,
};
use std::{
    fs::{self, File},
    io::Write,
    path::PathBuf,
    process::{Command, Output},
    sync::atomic::{AtomicUsize, Ordering},
};

struct Input(PathBuf);
impl Input {
    fn new(data: impl AsRef<[u8]>) -> Self {
        static SERIAL: AtomicUsize = AtomicUsize::new(0);
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../target");
        fs::create_dir_all(&dir).unwrap();
        let path = dir.join(format!(
            "chara-cli smoke-{}-{}.json",
            std::process::id(),
            SERIAL.fetch_add(1, Ordering::Relaxed)
        ));
        let mut file = File::create_new(&path).unwrap();
        let input = Self(path);
        file.write_all(data.as_ref()).unwrap();
        input
    }
    fn run(&self, cmd: &str, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_chara-cli"))
            .arg(cmd)
            .arg(&self.0)
            .args(args)
            .output()
            .unwrap()
    }
}
impl Drop for Input {
    fn drop(&mut self) {
        fs::remove_file(&self.0).unwrap();
    }
}
fn placement(depth: u16, symbol: u16, name: &str, image: bool) -> String {
    let name = if name.is_empty() {
        "null".into()
    } else {
        format!("\"{name}\"")
    };
    format!(
        r#"{{"depth":{depth},"symbolId":{symbol},"instanceName":{name},"matrix":{{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}},"colorTransform":{{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]}},"clipDepth":null,"visible":null,"ratio":null,"isImage":{image}}}"#
    )
}
fn timeline(symbol: u16, placements: &[String]) -> String {
    let frames = placements
        .iter()
        .enumerate()
        .map(|(i, p)| format!(r#"{{"number":{},"labels":[],"placements":[{p}]}}"#, i + 1))
        .collect::<Vec<_>>()
        .join(",\n");
    format!(r#"{{"symbolId":{symbol},"className":null,"frames":[{frames}]}}"#)
}
fn doc(timelines: &[String]) -> String {
    format!("{{\n  \"schemaVersion\": 2,\n  \"swfSha256\": \"{}\",\n  \"rootSymbolId\": 1,\n  \"timelines\": [\n{}]\n}}", "0".repeat(64),timelines.join(",\n"))
}
fn rig_timelines() -> Vec<String> {
    let pose = |marker| {
        format!(
            "{},{}",
            placement(1, 4, "body", false),
            placement(2, marker, "", false)
        )
    };
    vec![
        timeline(1, &[placement(1, 2, "char", false)]),
        timeline(2, &[placement(1, 3, "char", false)]),
        timeline(3, &[pose(80), pose(81)]),
        timeline(4, &[placement(1, 5, "shirt", false)]),
        timeline(5, &[placement(1, 60, "", true), placement(1, 61, "", true)]),
    ]
}
fn rig() -> String {
    doc(&rig_timelines())
}
fn success(output: Output) -> (String, String) {
    let err = String::from_utf8(output.stderr).unwrap();
    assert!(output.status.success(), "{err}");
    (String::from_utf8(output.stdout).unwrap(), err)
}
fn failure(output: Output) -> String {
    assert!(!output.status.success());
    assert!(output.stdout.is_empty());
    String::from_utf8(output.stderr).unwrap()
}
fn metric(line: &str, key: &str) {
    let ms: f64 = line
        .split_whitespace()
        .next()
        .unwrap()
        .strip_prefix(key)
        .unwrap()
        .parse()
        .unwrap();
    assert!(ms.is_finite() && ms >= 0.);
}

#[test]
fn validate_counts_every_snapshot_including_disconnected_timelines() {
    let mut timelines = rig_timelines();
    timelines.push(timeline(99, &[String::new()]));
    let input = Input::new(doc(&timelines));
    let (out, err) = success(input.run("validate", &[]));
    metric(&out, "parse_ms=");
    assert!(out.contains("sprites=6 frames=8 placements=9"), "{out}");
    assert!(err.is_empty());
}
#[test]
fn validate_reports_file_line_column_and_reason() {
    for (text, line, reason) in [
        (
            rig().replace("\"schemaVersion\": 2", "\"schemaVersion\": 1"),
            "2:20:",
            "unsupported schemaVersion 1",
        ),
        (
            rig().replacen("\"visible\":null", "\"visible\":\r\n   0", 1),
            "7:4:",
            "expected boolean",
        ),
        (
            rig().replacen("\"depth\":1", "\"depth\":\n  !", 1),
            "7:3:",
            "expected value",
        ),
        (
            rig().replacen(
                "\"symbolId\":2,\"instanceName\"",
                "\"symbolId\":\n  1,\"instanceName\"",
                1,
            ),
            "7:3:",
            "cycle",
        ),
    ] {
        let input = Input::new(text);
        let err = failure(input.run("validate", &[]));
        assert!(
            err.contains(&format!("{}:{line}", input.0.display())) && err.contains(reason),
            "{err}"
        );
    }
    let input = Input::new(b"{\r\n  \"\xc3\xa9\xff");
    assert!(failure(input.run("validate", &[]))
        .contains(&format!("{}:2:5: invalid utf-8", input.0.display())));
}
#[test]
fn compose_default_orders_world_commands_and_reports_missing_paths() {
    let (out, err) = success(Input::new(rig()).run("compose", &[]));
    metric(&out, "evaluation_ms=");
    let lines: Vec<_> = out.lines().collect();
    assert_eq!(lines.len(), 3);
    assert!(lines[0].ends_with("draw_calls=2"));
    let (matrix, color) = lines[1]
        .strip_prefix("z=0 bitmap_id=60 matrix=[")
        .unwrap()
        .split_once("] color_mul=")
        .unwrap();
    let matrix: Vec<f64> = matrix.split(", ").map(|v| v.parse().unwrap()).collect();
    let (s, c) = 1f64.to_radians().sin_cos();
    assert_eq!(matrix.len(), 6);
    for (actual, expected) in matrix
        .iter()
        .zip([1.1 * c, 1.1 * s, -1.1 * s, 1.1 * c, 0., 425.])
    {
        assert!((actual - expected).abs() < 1e-10);
    }
    assert_eq!(
        color,
        "[0.95, 0.95, 0.95, 1.0] color_add=[0.0, 0.0, 0.0, 0.0]"
    );
    assert!(lines[2].starts_with("z=1 symbol_id=80 "));
    assert!(
        err.contains("warning: missing path: char.char.head"),
        "{err}"
    );
}
#[test]
fn compose_imports_before_overrides_and_clamps_at_the_actual_receiver() {
    let seed = BlinkSeed::new(25).unwrap();
    let mut actor = Actor::new(SlotId::new(1).unwrap(), seed);
    actor.character[PoseId] = 2;
    actor.character[ShirtId] = 2;
    let code = export_offline(&actor, &Context::new(seed), CompatMode::Strict).unwrap();
    let input = Input::new(rig());
    let (out, _) = success(input.run("compose", &["--code", &code]));
    assert!(
        out.contains("z=0 bitmap_id=61") && out.contains("z=1 symbol_id=81"),
        "{out}"
    );
    let (out, _) = success(input.run("compose", &["--shirt", "1", "--code", &code, "--pose", "1"]));
    assert!(
        out.contains("z=0 bitmap_id=60") && out.contains("z=1 symbol_id=80"),
        "{out}"
    );

    let mut parts: Vec<_> = code.split('|').collect();
    parts[ShirtId.index()] = "99.5";
    let code = parts.join("|");
    assert!(
        failure(input.run("compose", &["--mode", "strict", "--code", &code]))
            .contains("expected signed 32-bit integer")
    );
    let (out, err) = success(input.run("compose", &["--mode", "legacy", "--code", &code]));
    assert!(out.contains("z=0 bitmap_id=61"));
    assert!(
        err.contains("frame clamped: char.char.body.shirt (ID 5): 99 -> 2"),
        "{err}"
    );
}
#[test]
fn unknown_member_preserves_both_leaves_and_limits_preview_to_ten() {
    let leaves = (1..=12)
        .map(|i| placement(i, 100 + i, if i <= 2 { "char" } else { "" }, false))
        .collect::<Vec<_>>()
        .join(",");
    let input = Input::new(doc(&[timeline(1, &[leaves])]));
    let (out, err) = success(input.run("compose", &[]));
    assert!(err.contains("ambiguous snapshot member: char"), "{err}");
    assert!(out.contains("draw_calls=12"));
    let lines: Vec<_> = out.lines().skip(1).collect();
    assert_eq!(lines.len(), 10);
    for (z, line) in lines.iter().enumerate() {
        assert!(line.starts_with(&format!("z={z} symbol_id={} ", 101 + z)));
    }

    let (json, json_err) = success(input.run("compose", &["--format", "json"]));
    assert_eq!(json_err, err);
    assert!(json.contains(r#""draw_calls":12"#));
    assert!(json.contains(r#""ambiguous snapshot member: char""#));
    let items: Vec<_> = json.split(r#"{"z":"#).skip(1).collect();
    assert_eq!(items.len(), 12);
    for (z, item) in items.into_iter().enumerate() {
        assert!(item.starts_with(&format!(r#"{z},"symbol_id":{},"#, 101 + z)));
    }
}

#[test]
fn json_file_matches_stdout_and_rejects_overwriting_the_input() {
    let input = Input::new(rig());
    let output = Input::new("previous output");
    let flags = ["--format", "json", "--pose", "2", "--shirt", "99"];
    let (json, warnings) = success(input.run("compose", &flags));
    assert!(json.starts_with(r#"{"schemaVersion":1,"#));
    assert!(json.contains(r#""pose":2,"shirt":99"#));
    assert!(json.contains(r#""z":0,"symbol_id":61,"is_image":true"#));
    assert!(json.contains("frame clamped: char.char.body.shirt (ID 5): 99 -> 2"));
    let mut file_flags = flags.to_vec();
    file_flags.extend(["--out", output.0.to_str().unwrap()]);
    let (stdout, stderr) = success(input.run("compose", &file_flags));
    assert!(stdout.is_empty());
    assert_eq!(stderr, warnings);
    assert_eq!(fs::read_to_string(&output.0).unwrap(), json);

    *file_flags.last_mut().unwrap() = input.0.to_str().unwrap();
    assert!(failure(input.run("compose", &file_flags)).contains("must not replace the input"));
    assert_eq!(fs::read_to_string(&input.0).unwrap(), rig());
}

#[test]
fn non_finite_composition_does_not_emit_json_or_truncate_an_existing_export() {
    let placed = |id| placement(1, id, "", false).replace(r#""a":1"#, r#""a":1e300"#);
    let input = Input::new(doc(&[timeline(1, &[placed(2)]), timeline(2, &[placed(3)])]));
    let output = Input::new("previous output");
    let flags = ["--format", "json", "--out", output.0.to_str().unwrap()];
    assert!(failure(input.run("compose", &flags)).contains("non-finite matrix"));
    assert_eq!(fs::read_to_string(&output.0).unwrap(), "previous output");
}

fn offline_tokens() -> Vec<String> {
    let seed = BlinkSeed::new(25).unwrap();
    let actor = Actor::new(SlotId::new(1).unwrap(), seed);
    let code = export_offline(&actor, &Context::new(seed), CompatMode::Strict).unwrap();
    let mut v: Vec<_> = code.split('|').map(str::to_string).collect();
    v[279..].fill("FFFFFF".into());
    for (i, value) in [
        (0, "  Synthetic  "),
        (16, "2"),
        (17, "0"),
        (20, "3"),
        (43, "2"),
        (95, "0"),
        (102, "0"),
        (238, "0"),
        (279, "FFDBEF"),
        (346, "F0B088"),
    ] {
        v[i] = value.into();
    }
    v
}

#[test]
fn offline_file_and_string_export_the_same_complete_v1_drawlist() {
    let mut ts = rig_timelines();
    let pose = |marker| {
        [
            placement(1, 4, "body", false),
            placement(2, 7, "head", false),
            placement(3, marker, "", false),
        ]
        .join(",")
    };
    ts[2] = timeline(3, &[pose(80), pose(81)]);
    ts[4] = timeline(
        5,
        &[placement(1, 50, "", false), placement(1, 6, "c1", false)],
    );
    let mask = placement(1, 91, "", false).replace("\"clipDepth\":null", "\"clipDepth\":2");
    ts.push(timeline(6, &[[mask, placement(2, 61, "", true)].join(",")]));
    ts.push(timeline(7, &[placement(1, 8, "head", false)]));
    ts.push(timeline(
        8,
        &[
            placement(1, 71, "", false),
            placement(1, 72, "", false),
            placement(1, 73, "", false),
        ],
    ));
    let tree = Input::new(doc(&ts));
    let code = offline_tokens().join("|");
    let file_text = format!("\u{feff}{code} \r\n");
    let file = Input::new(&file_text);
    let out = Input::new("old");
    let (stdout, err) = success(tree.run(
        "compose",
        &[
            "--offline-file",
            file.0.to_str().unwrap(),
            "--format",
            "json",
            "--out",
            out.0.to_str().unwrap(),
        ],
    ));
    assert!(stdout.is_empty());
    let json = fs::read_to_string(&out.0).unwrap();
    for text in [&code, &format!("{code} "), &format!("\u{feff}{code}\r\n")] {
        let (literal_json, literal_err) =
            success(tree.run("compose", &["--offline-code", text, "--format", "json"]));
        assert_eq!(literal_json, json);
        assert_eq!(literal_err, err);
    }
    for fragment in [
        r#""schemaVersion":1"#,
        r#""parameters":{"mode":"legacy","code_applied":true,"pose":2,"shirt":2}"#,
        r#""draw_calls":3"#,
        r#""z":0,"symbol_id":61,"is_image":true,"visible":true"#,
        r#""matrix":{"a":1.1,"b":0,"c":0,"d":1.1,"tx":0,"ty":425}"#,
        r#""multipliers":[0,0,0,1],"offsets":[240,176,136,0]},"masks":[0]"#,
        r#""masks":[[{"z":0,"symbol_id":91"#,
        r#""z":1,"symbol_id":71"#,
        r#""z":2,"symbol_id":81"#,
        "NO VERIFICADO",
    ] {
        assert!(json.contains(fragment), "missing {fragment}: {json}");
    }
    assert!(!json.contains("Synthetic"));
    let (strict, _) = success(tree.run(
        "compose",
        &[
            "--offline-file",
            file.0.to_str().unwrap(),
            "--compat",
            "strict",
            "--format",
            "json",
        ],
    ));
    assert!(strict.contains(r#""z":1,"symbol_id":73"#));
    assert!(failure(tree.run(
        "compose",
        &[
            "--offline-file",
            file.0.to_str().unwrap(),
            "--format",
            "json",
            "--out",
            file.0.to_str().unwrap()
        ]
    ))
    .contains("must not replace"));
    assert_eq!(fs::read_to_string(&file.0).unwrap(), file_text);
}

#[test]
fn offline_import_enforces_palette_arity_and_exclusive_inputs_before_export() {
    let tree = Input::new(rig());
    let output = Input::new("not overwritten");
    let valid = offline_tokens();
    for (i, value, reason) in [
        (444, "352E2B", "color not in offline palette"),
        (0, "A***B", "content rejected"),
        (1, "a|b", "wrong token count"),
        (443, "FFFFFF ", "color not in offline palette"),
    ] {
        let mut tokens = valid.clone();
        tokens[i] = value.into();
        for mode in ["legacy", "strict"] {
            assert!(failure(tree.run(
                "compose",
                &[
                    "--offline-code",
                    &tokens.join("|"),
                    "--compat",
                    mode,
                    "--format",
                    "json",
                    "--out",
                    output.0.to_str().unwrap()
                ]
            ))
            .contains(reason));
        }
    }
    assert_eq!(fs::read_to_string(&output.0).unwrap(), "not overwritten");
    for (flag, arg) in [
        ("--pose", "1"),
        ("--shirt", "2"),
        ("--code", "ignored"),
        ("--mode", "strict"),
        ("--offline-file", "not opened"),
        ("--offline-code", "ignored"),
    ] {
        let err = failure(tree.run("compose", &[flag, arg, "--offline-code", "ignored"]));
        assert!(
            err.contains("cannot be combined") || err.contains("only one offline input"),
            "{err}"
        );
    }
    let mut v = valid;
    v[43] = "2.9".into();
    let code = v.join("|");
    assert!(success(tree.run("compose", &["--offline-code", &code]))
        .0
        .contains("bitmap_id=61"));
    assert!(
        failure(tree.run("compose", &["--offline-code", &code, "--compat", "strict"]))
            .contains("expected signed 32-bit integer")
    );
}
