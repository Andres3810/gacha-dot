mod common;
use chara_compositor::*;
use common::*;

#[test]
fn independent_multilayer_root_draws_every_leaf_in_depth_order() {
    let tree = tree(vec![
        tl(1, vec![Frame::default()]),
        tl(20, vec![frame(vec![p(2, 91, ""), p(9, 30, "")])]),
    ]);
    let clip = compose_clip(&tree, 20, 1, &[]).unwrap();
    assert_eq!(ids(&clip.draw_list), [91, 30]);
    assert!(clip.warnings.is_empty() && clip.draw_list.masks.is_empty());
}

fn deck() -> LayerTree {
    let selector = p(1, 10, "face");
    let mut frames = vec![frame(vec![selector.clone(), p(4, 20, "overlay")]); 3];
    frames.extend(vec![frame(vec![selector]); 4]);
    tree(vec![
        tl(1, frames),
        tl(
            10,
            (1..=5).map(|f| frame(vec![p(1, 100 + f, "")])).collect(),
        ),
        tl(20, vec![frame(vec![p(1, 90, "")])]),
    ])
}

#[test]
fn parent_snapshot_controls_overlay_independently_of_selector_frame() {
    let tree = deck();
    for (frame, expected) in [(2, vec![105, 90]), (5, vec![105])] {
        let clip = compose_clip(&tree, 1, frame, &[(&[1], 5)]).unwrap();
        assert_eq!(ids(&clip.draw_list), expected);
        assert!(clip.warnings.is_empty());
    }
    assert_eq!(
        ids(&compose_clip(&tree, 1, 5, &[]).unwrap().draw_list),
        [101]
    );
}

#[test]
fn root_and_child_clamp_against_their_own_timelines_and_report_both() {
    let tree = deck();
    for (request, root, child, expected) in [
        (0, 1, 1, vec![101, 90]),
        (i64::MIN, 1, 1, vec![101, 90]),
        (i64::MAX, 7, 5, vec![105]),
    ] {
        let clip = compose_clip(&tree, 1, request, &[(&[1], request)]).unwrap();
        assert_eq!(ids(&clip.draw_list), expected);
        assert_eq!(
            clip.warnings,
            [
                format!("frame clamped: depths [] (ID 1): {request} -> {root}"),
                format!("frame clamped: depths [1] (ID 10): {request} -> {child}"),
            ]
        );
    }
}

#[test]
fn hidden_subtree_is_not_visited_but_unspecified_and_explicitly_visible_are_drawn() {
    let mut hidden = p(1, 2, "");
    hidden.visible = Some(false);
    let mut shown = p(3, 4, "");
    shown.visible = Some(true);
    let mut ink = p(1, 71, "");
    ink.visible = Some(true);
    let tree = tree(vec![
        tl(
            1,
            vec![frame(vec![hidden, p(2, 3, ""), shown, p(4, 5, "")])],
        ),
        tl(2, vec![frame(vec![ink])]),
        tl(3, vec![frame(vec![p(1, 72, "")])]),
        tl(4, vec![frame(vec![p(1, 73, "")])]),
        tl(5, vec![Frame::default()]),
    ]);
    let clip = compose_clip(&tree, 1, 1, &[(&[1], 99)]).unwrap();
    assert_eq!(ids(&clip.draw_list), [72, 73]);
    assert_eq!(
        clip.warnings,
        ["unmatched frame override: depths [1], requested 99"]
    );
}

#[test]
fn nested_world_pixels_and_child_then_parent_rgba_match_known_vectors() {
    let mut parent = p(1, 2, "");
    parent.matrix = Matrix {
        a: -2.,
        b: 0.5,
        c: 1.,
        d: 3.,
        tx: 4.25,
        ty: -6.5,
    };
    parent.color = ColorTransform {
        multipliers: [1., 0.5, 1., 1.],
        offsets: [7., 10., 19., 0.],
    };
    let mut leaf = p(3, 55, "");
    leaf.matrix = Matrix {
        a: 1.,
        b: 0.25,
        c: -0.5,
        d: 2.,
        tx: -1.5,
        ty: 2.25,
    };
    leaf.color = ColorTransform {
        multipliers: [0.5, 1., 0.25, 1.],
        offsets: [16., 8., 12., 0.],
    };
    let tree = tree(vec![
        tl(1, vec![frame(vec![parent])]),
        tl(2, vec![frame(vec![leaf])]),
    ]);
    let clip = compose_clip(&tree, 1, 1, &[]).unwrap();
    let ink = &clip.draw_list.commands[0];
    assert_eq!(
        ink.world,
        Matrix {
            a: -1.75,
            b: 1.25,
            c: 3.,
            d: 5.75,
            tx: 9.5,
            ty: -0.5
        }
    );
    assert_eq!(ink.color.multipliers, [0.5, 0.5, 0.25, 1.]);
    assert_eq!(ink.color.offsets, [23., 14., 31., 0.]);
    assert_eq!(
        ink.color.apply([64., 96., 128., 255.]),
        [55., 62., 63., 255.]
    );
}

#[test]
fn root_errors_distinguish_a_referenced_leaf_from_an_unknown_id() {
    let tree = deck();
    assert_eq!(
        compose_clip(&tree, 105, 1, &[]),
        Err(ClipError::NotSprite(105))
    );
    assert_eq!(
        compose_clip(&tree, 106, 1, &[]),
        Err(ClipError::UnknownSymbol(106))
    );
}

#[test]
fn depth_paths_select_individual_instances_and_diagnose_unused_or_duplicate_paths() {
    let tree = tree(vec![
        tl(1, vec![frame(vec![p(1, 2, "same"), p(3, 2, "same")])]),
        tl(2, vec![frame(vec![p(7, 3, "")])]),
        tl(
            3,
            vec![frame(vec![p(8, 90, "")]), frame(vec![p(8, 80, "")])],
        ),
    ]);
    let clip = compose_clip(&tree, 1, 1, &[(&[4], 5), (&[3, 7], 2), (&[1, 7, 8], 6)]).unwrap();
    assert_eq!(ids(&clip.draw_list), [90, 80]);
    assert_eq!(
        clip.warnings,
        [
            "unmatched frame override: depths [1, 7, 8], requested 6",
            "unmatched frame override: depths [4], requested 5",
        ]
    );
    assert_eq!(
        compose_clip(&tree, 1, 1, &[(&[3, 7], 1), (&[3, 7], 2)]),
        Err(ClipError::DuplicateOverride(vec![3, 7]))
    );
}

#[test]
fn nested_masks_keep_local_order_and_clip_through_the_inclusive_end_depth() {
    let mut outer = p(2, 2, "");
    outer.clip_depth = Some(5);
    let mut inner = p(1, 3, "");
    inner.clip_depth = Some(2);
    let mut bitmap = p(1, 61, "");
    bitmap.is_image = true;
    let mut hidden_mask = p(7, 2, "");
    hidden_mask.clip_depth = Some(8);
    hidden_mask.visible = Some(false);
    let tree = tree(vec![
        tl(
            1,
            vec![frame(vec![
                p(1, 80, ""),
                outer,
                p(5, 81, ""),
                p(6, 82, ""),
                hidden_mask,
                p(8, 83, ""),
            ])],
        ),
        tl(2, vec![frame(vec![inner, p(2, 62, ""), p(3, 63, "")])]),
        tl(3, vec![Frame::default(), frame(vec![bitmap])]),
    ]);
    let clip = compose_clip(&tree, 1, 1, &[(&[2, 1], 2)]).unwrap();
    let list = clip.draw_list;
    assert!(clip.warnings.is_empty());
    assert_eq!(ids(&list), [80, 81, 82, 83]);
    assert_eq!(
        list.masks
            .iter()
            .map(|group| group.iter().map(|d| d.symbol_id).collect::<Vec<_>>())
            .collect::<Vec<_>>(),
        [vec![61], vec![62, 63], vec![]]
    );
    assert!(list.masks[0][0].is_image);
    assert_eq!(list.masks[1][0].masks, [0]);
    assert!(list.masks[1][1].masks.is_empty());
    assert_eq!(list.commands[1].masks, [1]);
    assert_eq!(list.commands[3].masks, [2]);
    assert!(list.commands[0].masks.is_empty() && list.commands[2].masks.is_empty());
}
