use chara_anim::{evaluate_at, AnimationClip, Part};

const CLIP: &str = r#"{"schema_version":1,"id":"test","name":"Test","duration_sec":1,"fps_hint":24,"loop":false,"custom_regions":[{"region_id":"strand","name":"Strand","parent_part":"front_hair","pivot":[2,0],"cut_parent":true,"polygon":[[-3,1],[4,0],[5,6],[1,3],[-1,5]]}],"tracks":[{"part":"strand","dx":[{"t":0,"v":2,"curve":"linear"},{"t":1,"v":12,"curve":"step"}]}]}"#;

#[test]
fn vector_only_and_sampled_in_seconds() {
    for cut in [true, false] {
        let c = AnimationClip::parse(&CLIP.replace("true", if cut { "true" } else { "false" }))
            .unwrap();
        assert_eq!(c.regions[0].cut_parent, cut);
        assert_eq!(c.regions[0].parent, Part::FrontHair);
        let p = evaluate_at(&c, 0.5).unwrap();
        assert_eq!(p.regions["strand"].dx, 7.);
        assert!(p.parts.is_empty());
    }
}

#[test]
fn rejects_invalid_or_unbound_geometry() {
    for bad in [
        CLIP.replace("strand", "head"),
        CLIP.replace("front_hair", "strand"),
        CLIP.replace("\"part\":\"strand", "\"part\":\"absent"),
        CLIP.replace("\"dx\"", "\"mouth_frame\""),
        CLIP.replace("true", "1"),
        CLIP.replace("[2,0]", "[5000,0]"),
        CLIP.replace("[-3,1],[4,0],[5,6],[1,3],[-1,5]", "[0,0],[2,2],[3,0],[0,2]"),
        CLIP.replace("[-3,1],[4,0],[5,6],[1,3],[-1,5]", "[0,0],[1,1],[2,2]"),
        CLIP.replace("[-1,5]", "[-3,1]"),
    ] {
        assert!(AnimationClip::parse(&bad).is_err(), "{bad}");
    }
}
