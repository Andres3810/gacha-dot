mod common;
use chara_compositor::{
    animation::{evaluate_at, AnimationClip, Part},
    *,
};
use chara_core::{
    Adjustment, EditorSession, Field, FieldValue, ModCatalog, ModCategory, ModEntry, ModImages,
    ModMode, NumberField,
};
use common::{approx, frame, p, tl};

fn document(tracks: &str) -> String {
    format!(
        r#"{{"schema_version":1,"id":"sample-oc","name":"Test","duration_sec":2,"fps_hint":30,"loop":false,"tracks":[{tracks}]}}"#
    )
}
fn clip(tracks: &str) -> AnimationClip {
    AnimationClip::parse(&document(tracks)).unwrap()
}
fn key(t: f64, v: &str, curve: &str) -> String {
    format!(r#"{{"t":{t},"v":{v},"curve":"{curve}"}}"#)
}
fn tr(part: &str, channel: &str, keys: &[String]) -> String {
    format!(r#"{{"part":"{part}","{channel}":[{}]}}"#, keys.join(","))
}
fn one(part: &str, channel: &str, v: &str) -> String {
    tr(part, channel, &[key(0., v, "step")])
}

#[test]
fn outgoing_curves_at_both_quarters_and_exact_keys() {
    for (curve, a, b) in [
        ("step", 0., 0.),
        ("linear", 4., 12.),
        ("ease_in", 1., 9.),
        ("ease_out", 7., 15.),
        ("ease_in_out", 2., 14.),
    ] {
        let c = clip(&tr(
            "torso",
            "dx",
            &[key(0., "0", curve), key(2., "16", "step")],
        ));
        for (t, v) in [(0., 0.), (0.5, a), (1.5, b), (2., 16.)] {
            approx(evaluate_at(&c, t).unwrap().parts[&Part::Torso].dx, v);
        }
    }
}
#[test]
fn seek_clamp_wrap_and_delayed_discrete_keys() {
    let s = document(&tr(
        "head",
        "mouth_frame",
        &[key(0.5, "7", "step"), key(2., "3", "step")],
    ));
    for (looping, end, late, negative) in
        [(false, Some(3), Some(3), None), (true, None, None, Some(7))]
    {
        let c = AnimationClip::parse(&s.replace("false", if looping { "true" } else { "false" }))
            .unwrap();
        for (t, v) in [
            (2., end),
            (-0.5, negative),
            (2.25, late),
            (0., None),
            (0.5, Some(7)),
            (1.9, Some(7)),
        ] {
            assert_eq!(evaluate_at(&c, t).unwrap().mouth_frame, v);
        }
        for t in [f64::INFINITY, f64::NAN, f64::NEG_INFINITY] {
            assert!(evaluate_at(&c, t).is_err());
        }
    }
}
#[test]
fn strict_types_limits_and_semantic_errors() {
    let track = one("root", "dx", "0");
    let s = document(&track);
    let bad = [
        s.replace("sample-oc", "a/1"),
        s.replace("\"Test\"", "null"),
        s.replace("\"t\":0", "\"t\":-1"),
        s.replace("\"t\":0", "\"t\":2.1"),
        s.replace("\"t\":0", "\"t\":1e999"),
        s.replace("\"v\":0", "\"v\":NaN"),
        s.replace("\"v\":0", "\"v\":Infinity"),
        s.replace("root", "wingz"),
        s.replace("step", "spline"),
        s.replace("false", "false,\"loop\":true"),
        s.replace("false", "false,\"extension\":null"),
        s.replace("\"dx\"", "\"speed\""),
        s.replace("30", "30.00000000000000000001"),
        s.replace("\"tracks\"", "\"base_pose\":604,\"tracks\""),
        document(&[track.clone(), track].join(",")),
        document(&one("head", "alpha", "1.01")),
        document(&one("head", "visible", "0")),
        document(&one("head", "eyes_frame", "0")),
        document(&one("head", "hand_left_frame", "2")),
        document(&tr("head", "eyes_frame", &[key(0., "1", "linear")])),
        document(&tr(
            "head",
            "dx",
            &[key(1., "2", "linear"), key(0., "1", "linear")],
        )),
        document(&tr(
            "head",
            "dy",
            &[key(1., "0", "step"), key(1., "5", "step")],
        )),
        document(&tr("head", "dy", &vec![key(0., "1", "step"); 1025])),
        " ".repeat(1_048_577),
    ];
    for doc in bad {
        assert!(AnimationClip::parse(&doc).is_err(), "accepted invalid clip");
    }
    let keys = (0..1024)
        .map(|i| key(i as f64 / 1024., "2", "step"))
        .collect::<Vec<_>>();
    let tracks = Part::ALL[..9]
        .iter()
        .map(|p| tr(p.name(), "dx", &keys))
        .collect::<Vec<_>>();
    assert!(AnimationClip::parse(&document(&tracks[..8].join(","))).is_ok());
    assert!(AnimationClip::parse(&document(&tracks.join(","))).is_err());
}

fn rig() -> EditorTimelines {
    fn at(d: u16, id: u16, n: &str, x: f64, y: f64) -> Placement {
        let mut p = p(d, id, n);
        p.matrix = Matrix::local(x, y, 1., 1., 0.);
        p
    }
    let place = vec![
        at(1, 10, "body", 2., 3.),
        at(2, 11, "head", 4., -30.),
        at(3, 12, "shoulder", -20., 5.),
        at(4, 13, "handx", -30., 12.),
        at(5, 14, "weapon", -35., 15.),
        at(6, 15, "backhand", 30., 12.),
    ];
    let mut alt = place.clone();
    alt[1].matrix.tx += 30.;
    let mut defs = vec![
        tl(24343, vec![frame(vec![p(1, 2, "char")])]),
        tl(2, vec![frame(vec![p(1, 3, "char")])]),
        tl(3, vec![frame(place), frame(alt)]),
        tl(10, vec![frame(vec![p(1, 100, "")])]),
        tl(11, vec![frame(vec![p(1, 16, "head")])]),
        tl(
            16,
            vec![frame(vec![
                p(1, 17, "fronthair"),
                p(2, 18, "eye1"),
                p(3, 19, "eye2"),
                p(4, 20, "mouth"),
                p(5, 21, "hat"),
                p(6, 231, "eyebrow1"),
                p(7, 232, "eyebrow2"),
            ])],
        ),
        tl(12, vec![frame(vec![p(1, 111, "")])]),
        tl(13, vec![frame(vec![p(1, 22, "handx")])]),
        tl(14, vec![frame(vec![p(1, 23, "weapon")])]),
        tl(15, vec![frame(vec![p(1, 24, "handx")])]),
    ];
    for (outer, inner, wrapper, side) in [(18, 30, 31, "eye1"), (19, 32, 33, "eye2")] {
        defs.push(tl(
            outer,
            (0..2)
                .map(|i| frame(vec![p(1, outer * 10 + i, ""), p(2, inner, side)]))
                .collect(),
        ));
        defs.push(tl(inner, vec![frame(vec![p(1, wrapper, "pupil")])]));
        defs.push(tl(wrapper, vec![frame(vec![p(1, 200 + wrapper, "")])]));
    }
    for id in [17, 20, 21, 22, 23, 24] {
        defs.push(tl(
            id,
            (0..2).map(|i| frame(vec![p(1, id * 10 + i, "")])).collect(),
        ));
    }
    let mut trees = EditorTimelines::default();
    trees
        .load(
            TimelineRole::Actor,
            LayerTree::new("f".repeat(64), 24343, defs).unwrap(),
        )
        .unwrap();
    trees
}
fn set(s: &mut EditorSession, f: NumberField, n: i32) {
    s.set_field(0, Field::Number(f), FieldValue::Integer(n))
        .unwrap();
}
fn slot() -> EditorSession {
    use NumberField::*;
    let mut s = EditorSession::default();
    for f in [
        PoseId,
        EditorFacing,
        Eye1Id,
        Eye2Id,
        MouthId,
        NearHandId,
        FarHandId,
        NearPropId,
        HatId,
        ShowFace,
        ShowBody,
        ShowHead,
        ShowNearHand,
        ShowNearShoulder,
        ExpressionPresetId,
    ] {
        set(&mut s, f, 1);
    }
    s
}
fn geo() -> AnimGeometry {
    AnimGeometry {
        leaves: (100..250)
            .map(|i| (i, AnimRect::from_xywh(-3., -2., 6., 4.).unwrap()))
            .collect(),
        ..Default::default()
    }
}
fn anchor(a: &[PartAnchor], p: Part) -> &PartAnchor {
    a.iter().find(|a| a.part == p).unwrap()
}
fn coords(a: [f64; 2], b: [f64; 2]) {
    approx(a[0], b[0]);
    approx(a[1], b[1]);
}

#[test]
fn face_and_cutout_inherit_exactly_once() {
    let trees = rig();
    let s = slot();
    let g = geo();
    let rest = trees.anim_part_anchors(&s, 0, None, 0., &g).unwrap();
    for (part, parent) in [
        (Part::PupilLeft, Part::EyeLeft),
        (Part::PupilRight, Part::EyeRight),
        (Part::EyeLeft, Part::Head),
        (Part::EyebrowLeft, Part::Head),
        (Part::EyebrowRight, Part::Head),
        (Part::Mouth, Part::Head),
    ] {
        let c = clip(&one(part.name(), "dx", "8"));
        let a = trees.anim_part_anchors(&s, 0, Some(&c), 0., &g).unwrap();
        let p = anchor(&rest, part).pivot;
        coords(anchor(&a, part).pivot, [p[0] + 8., p[1]]);
        coords(anchor(&a, parent).pivot, anchor(&rest, parent).pivot);
    }
    let region = r#""custom_regions":[{"region_id":"lock","name":"Lock","parent_part":"front_hair","polygon":[[0,0],[8,0],[0,12]],"pivot":[2,3],"cut_parent":true}],"#;
    let doc = document(
        &[
            one("head", "rot_deg", "60"),
            one("front_hair", "dx", "7"),
            one("lock", "dy", "4"),
        ]
        .join(","),
    )
    .replace("\"tracks\"", &format!("{region}\"tracks\""));
    let c = AnimationClip::parse(&doc).unwrap();
    let a = trees.anim_part_anchors(&s, 0, Some(&c), 0., &g).unwrap();
    let local = anchor(&rest, Part::FrontHair).local_to_plane.point(2., 3.);
    let pose = evaluate_at(&c, 0.).unwrap();
    let layout = trees.anim_layout(&s, 0, &pose).unwrap();
    let joints = layout.registrations.sample(&pose);
    coords(
        a.iter()
            .find(|a| a.region_id.as_deref() == Some("lock"))
            .unwrap()
            .pivot,
        joints[&Part::FrontHair]
            .warp
            .point(local.0, local.1 + 4.)
            .into(),
    );
}

#[test]
fn independent_depths_share_joints_without_double_transform() {
    let s = slot();
    let trees = rig();
    let g = geo();
    let c = clip(
        &[
            one("torso", "dx", "11"),
            one("head", "dy", "-9"),
            one("front_hair", "dx", "7"),
            one("arm_left", "rot_deg", "90"),
            one("hand_left", "dx", "3"),
            one("prop_left", "dy", "2"),
        ]
        .join(","),
    );
    let rest = trees.anim_part_anchors(&s, 0, None, 0., &g).unwrap();
    let posed = trees.anim_part_anchors(&s, 0, Some(&c), 1., &g).unwrap();
    let pivot = |p| anchor(&rest, p).pivot;
    let check = |p, x, y| coords(anchor(&posed, p).pivot, [x, y]);
    for (part, dx, dy) in [
        (Part::Torso, 11., 0.),
        (Part::Head, 11., -9.),
        (Part::FrontHair, 18., -9.),
        (Part::ArmLeft, 11., 0.),
    ] {
        let [x, y] = pivot(part);
        check(part, x + dx, y + dy);
    }
    let [u, v] = pivot(Part::ArmLeft);
    for (part, dy) in [(Part::HandLeft, 0.), (Part::PropLeft, 2.)] {
        let [x, y] = pivot(part);
        check(part, 11. + u - (y + dy - v), v + x + 3. - u);
    }
    let [x, y] = pivot(Part::HandRight);
    check(Part::HandRight, x + 11., y);
}
#[test]
fn discrete_frames_hide_subtree_and_pose_override_is_transient() {
    let s = slot();
    let t = rig();
    let saved = s.export_save_payload().unwrap();
    let docs = [
        r#"{"part":"head","eyes_frame":[{"t":0,"v":2,"curve":"step"}],"mouth_frame":[{"t":0,"v":2,"curve":"step"}]}"#.to_owned(),
        one("hand_left", "hand_left_frame", "2"),
        one("hand_right", "hand_right_frame", "2"),
    ]
    .join(",");
    let c = AnimationClip::parse(&document(&docs).replace("\"loop\"", "\"base_pose\":2,\"loop\""))
        .unwrap();
    let list = t.compose_animated_actor(&s, 0, Some(&c), 2.).unwrap();
    for id in [181, 191, 201, 221, 241] {
        assert!(list.contains(&format!("\"symbol_id\":{id},")));
    }
    assert!(list.contains("\"pose\":2,"));
    let hide = clip(&one("arm_left", "visible", "false"));
    let a = t.anim_part_anchors(&s, 0, Some(&hide), 0., &geo()).unwrap();
    assert!(a
        .iter()
        .all(|a| !matches!(a.part, Part::ArmLeft | Part::HandLeft | Part::PropLeft)));
    let c = AnimationClip::parse(&document("").replace("\"loop\"", "\"base_pose\":2,\"loop\""))
        .unwrap();
    let baseline = t.compose_character(&s, 0).unwrap();
    for cl in [None, Some(&c)] {
        assert_eq!(t.compose_animated_actor(&s, 0, cl, 1.).unwrap(), baseline);
    }
    assert_eq!(saved, s.export_save_payload().unwrap());
}
#[test]
fn mod_bounds_follow_adjust_flips_offset_pivot_and_parent_alpha() {
    use NumberField::*;
    let t = rig();
    let mut s = slot();
    let mut g = geo();
    let resource = "test:hat/image";
    g.mods.insert(
        resource.into(),
        AnimRect::from_xywh(-5., -3., 10., 6.).unwrap(),
    );
    let hat = |deg| {
        format!(
            r#"{{"part":"hat","pivot_offset":[7,-2],"rot_deg":[{}],"alpha":[{}]}}"#,
            key(0., deg, "step"),
            key(0., "0.25", "step")
        )
    };
    let c = clip(&[one("head", "alpha", "0.5"), hat("90")].join(","));
    let c0 = clip(&hat("0"));
    for (id, mode) in [
        (1, ModMode::Override),
        (ModCategory::Hat.vanilla_range().1 + 1, ModMode::Add),
    ] {
        s.set_mod_catalog(
            ModCatalog::new(vec![ModEntry {
                reference: "test:hat".into(),
                category: ModCategory::Hat,
                target_id: id,
                mode,
                images: ModImages::Image,
                offset: [3., 2.],
                scale: 1.,
                fit_size: None,
                flip_x: false,
            }])
            .unwrap(),
        );
        set(&mut s, HatId, id);
        for flip in [0, 1, 2, 3] {
            s.set_adjustments(
                0,
                &[
                    (
                        HatScaleStepX,
                        Adjustment {
                            value: 40,
                            flips: flip & 1,
                        },
                    ),
                    (
                        HatScaleStepY,
                        Adjustment {
                            value: -17,
                            flips: flip & 2,
                        },
                    ),
                ],
            )
            .unwrap();
            let anchors = |c: &AnimationClip| t.anim_part_anchors(&s, 0, Some(c), 0., &g).unwrap();
            let a = anchors(&c0);
            let b = anchors(&c);
            let a = anchor(&a, Part::Hat);
            let b = anchor(&b, Part::Hat);
            coords(a.pivot, b.pivot);
            let sign = if flip == 1 || flip == 2 { -1. } else { 1. };
            let ac = std::array::from_fn::<_, 2, _>(|i| {
                (a.bounds.min[i] + a.bounds.max[i]) / 2. - a.pivot[i]
            });
            let bc = std::array::from_fn(|i| (b.bounds.min[i] + b.bounds.max[i]) / 2. - b.pivot[i]);
            coords(bc, [-sign * ac[1], sign * ac[0]]);
            approx(
                b.bounds.max[1] - b.bounds.min[1],
                a.bounds.max[0] - a.bounds.min[0],
            );
            let list = t.compose_animated_actor(&s, 0, Some(&c), 1.).unwrap();
            let (before, _) = list.split_once(resource).unwrap();
            assert!(before
                .rsplit_once("\"symbol_id\":0")
                .unwrap()
                .1
                .contains("\"multipliers\":[1,1,1,0.125]"));
        }
    }
}

#[test]
fn mask_and_masked_leaf_move_together_and_limit_selection_bounds() {
    let mut mask = p(1, 91, "");
    mask.clip_depth = Some(2);
    let tree = LayerTree::new(
        "a".repeat(64),
        24343,
        vec![
            tl(24343, vec![frame(vec![p(1, 2, "char")])]),
            tl(2, vec![frame(vec![p(1, 3, "char")])]),
            tl(3, vec![frame(vec![p(1, 4, "body"), p(2, 5, "head")])]),
            tl(4, vec![frame(vec![])]),
            tl(5, vec![frame(vec![mask, p(2, 92, "")])]),
        ],
    )
    .unwrap();
    let mut trees = EditorTimelines::default();
    trees.load(TimelineRole::Actor, tree).unwrap();
    let mut g = AnimGeometry::default();
    g.leaves
        .insert(91, AnimRect::from_xywh(2., 3., 4., 5.).unwrap());
    g.leaves
        .insert(92, AnimRect::from_xywh(-20., -20., 100., 100.).unwrap());
    let mut s = slot();
    set(&mut s, NumberField::FigureWidthStep, 1);
    set(&mut s, NumberField::FigureHeightStep, 1);
    set(&mut s, NumberField::FigureRotation, 0);
    let c = clip(&[one("torso", "scale_x", "2"), one("head", "dy", "7")].join(","));
    let rest = trees.anim_part_anchors(&s, 0, None, 0., &g).unwrap();
    let posed = trees.anim_part_anchors(&s, 0, Some(&c), 0., &g).unwrap();
    let a = anchor(&rest, Part::Head);
    let b = anchor(&posed, Part::Head);
    let zoom = (a.bounds.max[0] - a.bounds.min[0]) / 4.;
    approx(a.bounds.max[1] - a.bounds.min[1], 5. * zoom);
    coords(
        a.bounds.min,
        [a.pivot[0] + 2. * zoom, a.pivot[1] + 3. * zoom],
    );
    coords(
        b.bounds.min,
        [b.pivot[0] + 4. * zoom, b.pivot[1] + 3. * zoom],
    );
    coords(
        b.bounds.max,
        [b.pivot[0] + 12. * zoom, b.pivot[1] + 8. * zoom],
    );
    approx(b.pivot[1], a.pivot[1] + 7.);
    let doc = trees.compose_animated_actor(&s, 0, Some(&c), 0.).unwrap();
    assert!(doc.contains("\"masks\":[0]") && doc.contains("\"masks\":[[{\"z\":0,\"symbol_id\":91"));
}
