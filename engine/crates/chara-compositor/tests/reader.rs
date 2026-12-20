mod common;
use chara_compositor::*;
use common::*;
const PL: &str = r#"{"depth":1,"symbolId":7,"instanceName":"test\uD83D\uDE42","matrix":{"a":1,"b":0,"c":0,"d":1,"tx":1.25,"ty":-4e-1},"colorTransform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]},"clipDepth":null,"visible":null,"ratio":0,"isImage":true}"#;
fn doc() -> String {
    format!(
        r#"{{"schemaVersion":2,"swfSha256":"{}","rootSymbolId":1,"timelines":[{{"symbolId":1,"className":null,"frames":[{{"number":1,"labels":["mock"],"placements":[{PL}]}}]}}]}}"#,
        "0".repeat(64)
    )
}

#[test]
fn v2_reader_to_bitmap_draw_list() {
    let t = LayerTree::read(&doc()).unwrap();
    let pl = t.timeline(1).unwrap().frames[0].placements[0].clone();
    assert_eq!(pl.name.as_deref(), Some("test\u{1f642}"));
    assert_eq!((pl.visible, pl.ratio, pl.is_image), (None, Some(0), true));
    let m = Movie::new(t, History::from([((1, 1), vec![Event::Place(pl)])])).unwrap();
    let draw = Player::new(&m).unwrap().draw_list();
    assert_eq!(ids(&draw), [7]);
    assert!(draw.commands[0].is_image);
    assert_eq!(draw.commands[0].world.point(0., 0.), (1.25, -0.4));
}
#[test]
fn l41_l48_l49_l51_strict_schema() {
    for (old, new) in [
        ("schemaVersion\":2", "schemaVersion\":1"),
        ("schemaVersion\":2", "schemaVersion\":3"),
        ("\"visible\":null,", ""),
        ("\"ratio\":0,", ""),
        (",\"isImage\":true", ""),
        ("visible\":null", "visible\":2"),
        ("visible\":null", "visible\":0"),
        ("ratio\":0", "ratio\":65536"),
        ("ratio\":0", "ratio\":-1"),
        ("ratio\":0", "ratio\":1.0000000000000000001"),
        ("isImage\":true", "isImage\":1"),
        ("depth\":1", "depth\":0"),
        ("clipDepth\":null", "clipDepth\":1"),
        ("number\":1", "number\":2"),
        ("rootSymbolId\":1", "rootSymbolId\":9"),
        ("className\":null", "className\":\"\""),
        ("[\"mock\"]", "[\"mock\",\"mock\"]"),
        ("[1,1,1,1]", "[1,1,1]"),
        ("\"depth\":1", "\"depth\":1,\"extra\":0"),
        ("00000000", "0ABC0000"),
    ] {
        let input = doc().replace(old, new);
        assert_ne!(input, doc());
        assert!(LayerTree::read(&input).is_err(), "accepted {new}");
    }
    for (literal, want) in [("0", Some(0)), ("655350e-1", Some(65535)), ("null", None)] {
        let t =
            LayerTree::read(&doc().replace("ratio\":0", &format!("ratio\":{literal}"))).unwrap();
        assert_eq!(t.timeline(1).unwrap().frames[0].placements[0].ratio, want);
    }
}
#[test]
fn rejects_malformed_json_and_cycles() {
    for (old, new) in [
        ("\"depth\":1", "\"depth\":1,\"de\\u0070th\":1"),
        ("1.25", "01.25"),
        ("1.25", "1."),
        ("1.25", "1e-"),
        ("1.25", "1e900"),
        ("test\\uD83D\\uDE42", "test\\uD83D"),
        ("test\\uD83D\\uDE42", "test\\uDE42"),
        ("test\\uD83D\\uDE42", "te\nst"),
        ("[0,0,0,0]", "[0,0,0,0,]"),
        ("className\":null", "className\":/*x*/null"),
    ] {
        assert!(
            LayerTree::read(&doc().replace(old, new)).is_err(),
            "accepted {new}"
        );
    }
    assert!(LayerTree::read(&(doc() + " null")).is_err());
    let root = tl(1, vec![frame(vec![p(1, 2, "")])]);
    assert!(LayerTree::new("0".repeat(64), 1, vec![root.clone(), root.clone()]).is_err());
    assert!(LayerTree::new(
        "0".repeat(64),
        1,
        vec![root, tl(2, vec![frame(vec![p(1, 1, "")])])]
    )
    .is_err());
    for depths in [[1, 1], [3, 1]] {
        assert!(LayerTree::new(
            "0".repeat(64),
            1,
            vec![tl(1, vec![frame(depths.map(|d| p(d, 7, "")).into())])]
        )
        .is_err());
    }
}
