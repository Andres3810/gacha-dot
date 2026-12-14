mod common;
use chara_compositor::*;
use common::*;

#[test]
fn probe2_l13_l67_l68_l70_l72_two_accesses_and_z() {
    for (name, lo, hi) in [("c3", 12, 19), ("c3", 19, 12), ("c1", 15, 22)] {
        for reverse in [false, true] {
            let a = p(2, lo, name);
            let b = p(7, hi, name);
            let mut events = vec![Event::Place(a.clone()), Event::Place(b.clone())];
            if reverse {
                events.reverse();
            }
            let m = movie(
                vec![tl(1, vec![frame(vec![a, b])])],
                History::from([((1, 1), events)]),
            );
            let mut pl = Player::new(&m).unwrap();
            let bottom = pl.root().by_name(name).unwrap();
            assert_eq!((bottom.symbol(), bottom.depth()), (lo, 2));
            assert_eq!(pl.at(&[name]).unwrap().symbol(), hi);
            pl.at_mut(&[name]).unwrap().color = tint(0x123456);
            let dl = pl.draw_list();
            assert_eq!(ids(&dl), [lo, hi]);
            assert_eq!(dl.commands[0].color, ColorTransform::IDENTITY);
            assert_eq!(dl.commands[1].color, tint(0x123456));
            let mut by_name = Player::new(&m).unwrap();
            by_name
                .at_mut(&[])
                .unwrap()
                .by_name_mut(name)
                .unwrap()
                .color = tint(0x654321);
            let searched = by_name.draw_list();
            assert_eq!(searched.commands[0].color, tint(0x654321));
            assert_eq!(searched.commands[1].color, ColorTransform::IDENTITY);
            assert_eq!(
                pl.root()
                    .children()
                    .map(Instance::depth)
                    .collect::<Vec<_>>(),
                [2, 7]
            );
        }
    }
}
#[test]
fn probe2_l69_lower_later_birth_takes_member_even_if_hidden() {
    let upper = p(7, 2, "c3");
    let mut lower = p(2, 3, "c3");
    lower.visible = Some(false);
    let m = movie(
        vec![
            tl(
                1,
                vec![
                    frame(vec![upper.clone()]),
                    frame(vec![lower.clone(), upper]),
                ],
            ),
            tl(2, vec![Frame::default(); 3]),
            tl(3, vec![Frame::default(); 3]),
        ],
        History::from([((1, 2), vec![Event::Place(lower)])]),
    );
    let mut pl = Player::new(&m).unwrap();
    let upper = pl.at(&["c3"]).unwrap().id();
    pl.goto(&[], 2).unwrap();
    pl.goto(&["c3"], 3).unwrap();
    pl.at_mut(&["c3"]).unwrap().color = tint(0x13579b);
    let both: Vec<_> = pl.root().children().collect();
    assert_eq!(
        (both[0].frame(), both[0].visible, both[0].color),
        (3, false, tint(0x13579b))
    );
    assert_eq!(
        (both[1].id(), both[1].frame(), both[1].color),
        (upper, 1, ColorTransform::IDENTITY)
    );
}
#[test]
fn l14_l71_weapon_resolves_each_segment_without_fallback() {
    let lo = p(1, 2, "weapon");
    let hi = p(9, 3, "weapon");
    let m = movie(
        vec![
            tl(1, vec![frame(vec![lo, hi])]),
            tl(2, vec![frame(vec![p(1, 4, "weapon"), p(2, 50, "onlyLow")])]),
            tl(3, vec![frame(vec![p(1, 5, "weapon")])]),
            tl(4, vec![frame(vec![p(1, 51, "")]); 3]),
            tl(5, vec![frame(vec![p(1, 52, "")]); 3]),
        ],
        History::new(),
    );
    let mut pl = Player::new(&m).unwrap();
    pl.goto(&["weapon", "weapon"], 3).unwrap();
    let low = pl.root().by_name("weapon").unwrap();
    assert_eq!(low.member("weapon").unwrap().unwrap().frame(), 1);
    assert_eq!(pl.at(&["weapon", "weapon"]).unwrap().frame(), 3);
    assert!(pl.at(&["weapon", "onlyLow"]).is_err());
    assert_eq!(ids(&pl.draw_list()), [51, 50, 52]);
    pl.at_mut(&["weapon"]).unwrap().visible = false;
    assert_eq!(ids(&pl.draw_list()), [51, 50]);
    assert!(pl.at(&["weapon", "weapon"]).unwrap().visible);
}
#[test]
fn l73_snapshot_alone_never_binds_or_broadcasts() {
    for name in ["c1", "c3"] {
        let t = tree(vec![tl(
            1,
            vec![frame(vec![p(1, 10, name), p(3, 11, name)])],
        )]);
        let f = &t.timeline(1).unwrap().frames[0];
        assert_eq!(f.placements.len(), 2);
        assert!(f
            .placements
            .iter()
            .all(|p| p.color == ColorTransform::IDENTITY));
        assert!(Movie::new(t, History::new()).is_err());
    }
}
#[test]
fn direct_snapshot_jumps_report_identity_and_animated_phase_limits() {
    let first = frame(vec![p(1, 10, "")]);
    let mut second = frame(vec![p(1, 11, "")]);
    second.labels.push("ani1".into());
    let m = Movie::from_snapshots(tree(vec![tl(1, vec![first, second])]));
    let mut pl = Player::new(&m).unwrap();
    pl.goto(&[], 1).unwrap();
    assert_eq!(pl.warnings().count(), 0);
    pl.goto(&[], 2).unwrap();
    assert!(pl.warnings().any(|w| w.contains("N2")));
    assert!(!pl.warnings().any(|w| w.contains("N4")));

    let mut pl = Player::new(&m).unwrap();
    pl.play_label(&[], "ani1").unwrap();
    assert_eq!(pl.root().frame(), 2);
    assert!(pl.warnings().any(|w| w.contains("N2")));
    assert!(pl.warnings().any(|w| w.contains("N4")));
}

#[test]
fn unknown_rewind_binding_is_not_a_depth_fallback() {
    let low = p(2, 10, "c1");
    let high = p(7, 11, "c1");
    let m = movie(
        vec![tl(
            1,
            vec![frame(vec![low, high.clone()]), frame(vec![high])],
        )],
        History::from([((1, 2), vec![Event::Remove(2)])]),
    );
    let mut pl = Player::new(&m).unwrap();
    pl.goto(&[], 2).unwrap();
    pl.goto(&[], 1).unwrap();
    assert_eq!(ids(&pl.draw_list()), [10, 11]);
    assert!(pl.at_mut(&["c1"]).is_err());
    assert_eq!(pl.root().by_name("c1").unwrap().symbol(), 10);
}
#[test]
fn matching_snapshots_do_not_excuse_invalid_histories() {
    for events in [
        vec![Event::Replace(p(1, 2, ""))],
        vec![Event::Remove(1)],
        vec![Event::Move(1, Changes::default())],
        vec![Event::Place(p(1, 2, "")), Event::Place(p(1, 2, ""))],
    ] {
        assert!(Movie::new(
            tree(vec![tl(1, vec![frame(vec![p(1, 2, "")])])]),
            History::from([((1, 1), events)])
        )
        .is_err());
    }
}
#[test]
fn l15_l16_l17_matrix_pixels_skew_mirror_and_exterior_pivot() {
    let mut parent = p(5, 2, "group");
    parent.matrix = Matrix {
        a: -2.,
        b: 0.25,
        c: 0.5,
        d: 3.,
        tx: 9.25,
        ty: -11.5,
    };
    let mut child = p(1, 4, "sprite");
    child.matrix = Matrix {
        a: 1.,
        b: 0.,
        c: 0.25,
        d: 2.,
        tx: -2.75,
        ty: 3.5,
    };
    let local = child.matrix;
    let m = movie(
        vec![
            tl(1, vec![frame(vec![parent])]),
            tl(2, vec![frame(vec![child])]),
        ],
        History::new(),
    );
    let world = Player::new(&m).unwrap().draw_list().commands[0].world;
    let pivot = (2.5, -1.25);
    assert_eq!(local.for_crop(pivot).point(pivot.0, pivot.1), (-2.75, 3.5));
    assert_eq!(world.point(0., 0.), (16.5, -1.6875));
    assert_eq!(world.for_crop(pivot).point(0., 0.), (22.125, 5.265625));
}
#[test]
fn c08_masks_are_scoped_groups_not_art() {
    let mut mask = p(4, 2, "mask");
    mask.clip_depth = Some(7);
    mask.matrix.tx = 9.;
    let second = p(8, 10, "");
    let mut inner = p(1, 20, "");
    inner.matrix.ty = 2.;
    let m = movie(
        vec![
            tl(
                1,
                vec![
                    frame(vec![mask, p(5, 3, "clipped"), p(7, 9, ""), second]),
                    frame(vec![p(5, 3, "clipped"), p(7, 9, ""), p(8, 10, "")]),
                ],
            ),
            tl(2, vec![frame(vec![inner])]),
            tl(3, vec![frame(vec![p(99, 11, "")])]),
            tl(10, vec![frame(vec![p(5, 12, "")])]),
        ],
        History::from([((1, 2), vec![Event::Remove(4)])]),
    );
    let mut pl = Player::new(&m).unwrap();
    let list = pl.draw_list();
    assert_eq!(ids(&list), [11, 9, 12]);
    assert_eq!(list.masks[0][0].symbol_id, 20);
    assert_eq!(list.masks[0][0].world.point(0., 0.), (9., 2.));
    assert_eq!(
        list.commands
            .iter()
            .map(|c| c.masks.clone())
            .collect::<Vec<_>>(),
        [vec![0], vec![0], vec![]]
    );
    pl.goto(&[], 2).unwrap();
    let list = pl.draw_list();
    assert!(list.masks.is_empty() && list.commands.iter().all(|d| d.masks.is_empty()));
}
#[test]
fn l37_l50_image_is_placement_not_name_and_empty_sprite_is_not_art() {
    let mut image = p(7, 15, "");
    image.is_image = true;
    image.matrix.c = 0.375;
    let m = movie(
        vec![
            tl(
                1,
                vec![frame(vec![p(1, 2, "empty"), p(6, 16, "bitmap"), image])],
            ),
            tl(2, vec![Frame::default()]),
        ],
        History::new(),
    );
    let dl = Player::new(&m).unwrap().draw_list();
    assert_eq!(ids(&dl), [16, 15]);
    assert!(!dl.commands[0].is_image && dl.commands[1].is_image);
    assert_eq!(dl.commands[1].world.point(0., 2.), (0.75, 2.));
}
