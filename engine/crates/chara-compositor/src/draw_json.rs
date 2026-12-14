use crate::{DrawCommand, DrawList, Player};
use chara_core::{
    CharacterState, CompatMode,
    NumberField::{PoseId, ShirtId},
};
use std::fmt::Write;

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

impl Player<'_> {
    /// Diagnostics for the stopped, snapshot-only editor preview, in DrawList v1 order.
    pub fn snapshot_warnings(&self, offline: bool) -> impl Iterator<Item = &str> {
        std::iter::once("NO VERIFICADO N2/V2: static v2 snapshots only; no event history, playback identity or pixel parity")
            .chain(offline.then_some("Offline content gate checks literal *** only; no original vocabulary supplied"))
            .chain(self.warnings())
    }
}

fn string(out: &mut String, value: &str) -> Result<()> {
    out.push('"');
    for ch in value.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\0'..='\u{1f}' => write!(out, "\\u{:04x}", u32::from(ch))?,
            _ => out.push(ch),
        }
    }
    out.push('"');
    Ok(())
}

fn array<T>(
    out: &mut String,
    values: impl IntoIterator<Item = T>,
    mut item: impl FnMut(&mut String, T) -> Result<()>,
) -> Result<()> {
    out.push('[');
    for (index, value) in values.into_iter().enumerate() {
        if index != 0 {
            out.push(',');
        }
        item(out, value)?;
    }
    out.push(']');
    Ok(())
}

fn rgba(out: &mut String, values: [f64; 4]) -> Result<()> {
    let [r, g, b, a] = values;
    write!(out, "[{r},{g},{b},{a}]")?;
    Ok(())
}

fn commands(out: &mut String, values: &[DrawCommand]) -> Result<()> {
    array(out, values.iter().enumerate(), |out, (z, cmd)| {
        let m = cmd.world;
        let matrix = [m.a, m.b, m.c, m.d, m.tx, m.ty];
        for (field, numbers) in [
            ("matrix", matrix.as_slice()),
            ("multipliers", cmd.color.multipliers.as_slice()),
            ("offsets", cmd.color.offsets.as_slice()),
        ] {
            if !numbers.iter().all(|n| n.is_finite()) {
                return Err(format!(
                    "non-finite {field} in draw command {z} (symbol_id {})",
                    cmd.symbol_id
                )
                .into());
            }
        }
        write!(
            out,
            r#"{{"z":{z},"symbol_id":{},"is_image":{},"visible":true,"matrix":{{"a":{},"b":{},"c":{},"d":{},"tx":{},"ty":{}}},"color_transform":{{"multipliers":"#,
            cmd.symbol_id, cmd.is_image, m.a, m.b, m.c, m.d, m.tx, m.ty
        )?;
        rgba(out, cmd.color.multipliers)?;
        out.push_str(",\"offsets\":");
        rgba(out, cmd.color.offsets)?;
        out.push_str("},\"masks\":");
        array(out, &cmd.masks, |out, id| Ok(write!(out, "{id}")?))?;
        if let Some(resource) = &cmd.mod_resource {
            out.push_str(",\"mod_resource\":");
            string(out, resource)?;
        }
        out.push('}');
        Ok(())
    })
}

/// Required v1 envelope metadata, not inputs to clip evaluation.
pub struct DrawListV1Parameters {
    pub mode: CompatMode,
    pub code_applied: bool,
    pub pose: i32,
    pub shirt: i32,
}

/// Encode the complete v1 document using the parameters of an actor preview.
pub fn encode_draw_list_v1(
    list: &DrawList,
    swf_sha256: &str,
    state: &CharacterState,
    mode: CompatMode,
    code_applied: bool,
    warnings: &[&str],
) -> Result<String> {
    list.encode_v1(
        swf_sha256,
        DrawListV1Parameters {
            mode,
            code_applied,
            pose: state.character[PoseId],
            shirt: state.character[ShirtId],
        },
        warnings.iter().copied(),
    )
}

impl DrawList {
    /// Encode the same v1 document without constructing a character. Non-finite values fail.
    pub fn encode_v1<'a>(
        &self,
        swf_sha256: &str,
        parameters: DrawListV1Parameters,
        warnings: impl IntoIterator<Item = &'a str>,
    ) -> Result<String> {
        let mut out = String::from(r#"{"schemaVersion":1,"swfSha256":"#);
        string(&mut out, swf_sha256)?;
        let mode = parameters.mode.as_str();
        write!(
            out,
            r#","parameters":{{"mode":"{mode}","code_applied":{},"pose":{},"shirt":{}}},"draw_calls":{},"warnings":"#,
            parameters.code_applied,
            parameters.pose,
            parameters.shirt,
            self.commands.len()
        )?;
        array(&mut out, warnings, string)?;
        out.push_str(",\"items\":");
        commands(&mut out, &self.commands)?;
        out.push_str(",\"masks\":");
        array(&mut out, &self.masks, |out, group| commands(out, group))?;
        out.push_str("}\n");
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{ColorTransform, Matrix};
    use chara_core::EditorInput;

    #[test]
    fn escapes_json_controls_without_changing_unicode() {
        let mut out = String::new();
        string(&mut out, "\"\\\n\r\t\x00\x08\x0c\x1f/\u{e9}\u{1f441}").unwrap();
        assert_eq!(
            out,
            "\"\\\"\\\\\\n\\r\\t\\u0000\\u0008\\u000c\\u001f/\u{e9}\u{1f441}\""
        );
    }

    #[test]
    fn generic_snapshot_encodes_valid_json_identical_to_the_actor_exporter() {
        use crate::{compose_clip, json, LayerTree};
        let doc = r#"{"schemaVersion":2,"swfSha256":"HASH","rootSymbolId":1,"timelines":[{"symbolId":1,"className":null,"frames":[{"number":1,"labels":[],"placements":[{"depth":1,"symbolId":90,"instanceName":null,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":2.5,"ty":-1},"colorTransform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]},"clipDepth":null,"visible":null,"ratio":null,"isImage":true}]}]}]}"#;
        let tree = LayerTree::read(&doc.replace("HASH", &"a".repeat(64))).unwrap();
        let clip = compose_clip(&tree, 1, 0, &[]).unwrap();
        let mode = CompatMode::Strict;
        let encoded = clip
            .draw_list
            .encode_v1(
                tree.swf_sha256(),
                DrawListV1Parameters {
                    mode,
                    code_applied: false,
                    pose: 1,
                    shirt: 2,
                },
                clip.warnings.iter().map(String::as_str),
            )
            .unwrap();
        let json::Kind::Object(fields) = json::parse(&encoded).unwrap().kind else {
            panic!("expected v1 object")
        };
        assert!(matches!(&fields["schemaVersion"].kind, json::Kind::Number(n) if n == "1"));
        assert!(matches!(&fields["draw_calls"].kind, json::Kind::Number(n) if n == "1"));
        assert!(matches!(&fields["items"].kind, json::Kind::Array(items) if items.len() == 1));
        assert!(
            matches!(&fields["warnings"].kind, json::Kind::Array(w) if w.len() == 1 && matches!(&w[0].kind, json::Kind::Text(s) if s == &clip.warnings[0]))
        );
        assert!(clip.draw_list.commands[0].is_image);
        let state = EditorInput::Manual {
            code: None,
            pose: Some(1),
            shirt: Some(2),
        }
        .state(mode)
        .unwrap();
        let warnings: Vec<_> = clip.warnings.iter().map(String::as_str).collect();
        assert_eq!(
            encoded,
            encode_draw_list_v1(
                &clip.draw_list,
                tree.swf_sha256(),
                &state,
                mode,
                false,
                &warnings
            )
            .unwrap()
        );
    }

    #[test]
    fn exports_complete_document_with_composed_values_and_local_mask_order() {
        let mode = CompatMode::Legacy;
        let state = EditorInput::Manual {
            code: None,
            pose: Some(7),
            shirt: Some(13),
        }
        .state(mode)
        .unwrap();
        let back = DrawCommand {
            mod_resource: None,
            symbol_id: 90,
            is_image: false,
            world: Matrix {
                a: -2.,
                b: 0.5,
                c: 1.,
                d: 3.,
                tx: -4.,
                ty: 6.,
            }
            .compose(Matrix {
                tx: 1.,
                ty: -2.,
                ..Matrix::IDENTITY
            }),
            color: ColorTransform {
                multipliers: [0.5, 2., 1., 1.],
                offsets: [1., 2., 3., 0.],
            }
            .compose(ColorTransform {
                multipliers: [1., 0.5, 0., 0.25],
                offsets: [7., -3., 19., 0.],
            }),
            masks: vec![0],
        };
        let front = DrawCommand {
            mod_resource: None,
            symbol_id: 12,
            is_image: true,
            world: Matrix::IDENTITY,
            color: ColorTransform::IDENTITY,
            masks: vec![],
        };
        let mask = DrawCommand {
            symbol_id: 42,
            ..front.clone()
        };
        let list = DrawList {
            commands: vec![back, front],
            masks: vec![vec![mask]],
        };
        let hash = "a".repeat(64);
        let actual =
            encode_draw_list_v1(&list, &hash, &state, mode, false, &["eye1.c3\n\"eye2.c3\""])
                .unwrap();
        let expected = concat!(
            r#"{"schemaVersion":1,"swfSha256":"HASH","parameters":{"mode":"legacy","code_applied":false,"pose":7,"shirt":13},"draw_calls":2,"warnings":["eye1.c3\n\"eye2.c3\""],"#,
            r#""items":[{"z":0,"symbol_id":90,"is_image":false,"visible":true,"matrix":{"a":-2,"b":0.5,"c":1,"d":3,"tx":-8,"ty":0.5},"color_transform":{"multipliers":[0.5,1,0,0.25],"offsets":[4.5,-4,22,0]},"masks":[0]},"#,
            r#"{"z":1,"symbol_id":12,"is_image":true,"visible":true,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0},"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]},"masks":[]}],"#,
            r#""masks":[[{"z":0,"symbol_id":42,"is_image":true,"visible":true,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0},"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]},"masks":[]}]]}"#,
            "\n"
        );
        assert_eq!(actual, expected.replace("HASH", &hash));
    }
}
