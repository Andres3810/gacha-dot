mod common;
use chara_compositor::*;
use common::*;

// A mock opaque 8x8 square at the registration point, with no antialiasing or blending.
fn pixel(list: &DrawList, x: f64, y: f64) -> u32 {
    let mut result = 0;
    for d in &list.commands {
        assert_eq!(d.world, Matrix::IDENTITY);
        if (0.0..8.).contains(&x) && (0.0..8.).contains(&y) {
            let rgba = d.color.apply([64., 96., 128., 255.]);
            let bytes = rgba.map(|v| {
                assert_eq!(v.fract(), 0.);
                assert!((0. ..=255.).contains(&v));
                v as u8
            });
            result = u32::from_be_bytes([bytes[3], bytes[0], bytes[1], bytes[2]]);
        }
    }
    result
}
#[test]
fn probe1_clamps_forward_births_and_rewinds_by_depth_ratio() {
    for mode in 0..4 {
        let mut frames = vec![];
        let mut hist = History::new();
        let mut defs = vec![];
        let mut last = 0;
        for (i, f) in [1, 33, 66].into_iter().enumerate() {
            let d = if mode == 3 { i as u16 + 2 } else { 2 };
            let mut q = p(d, 10 + i as u16, &format!("mark{f}"));
            q.ratio = match mode {
                1 => Some(1),
                2 => Some(i as u16 + 1),
                _ => None,
            };
            let mut ink = p(1, 20 + i as u16, &format!("ink{f}"));
            ink.color = tint([0x406080, 0xc04020, 0x123456][i]);
            defs.push(tl(q.symbol_id, vec![frame(vec![ink])]));
            if f != 1 {
                hist.insert((1, f), vec![Event::Remove(last), Event::Place(q.clone())]);
            }
            last = d;
            frames.resize(
                if f == 1 {
                    32
                } else if f == 33 {
                    65
                } else {
                    66
                },
                frame(vec![q]),
            );
        }
        defs.push(tl(1, frames));
        let m = movie(defs, hist);
        for request in [67, 99, 0, -1, 1, 66] {
            let mut pl = Player::new(&m).unwrap();
            pl.goto(&[], 33).unwrap();
            let id = pl.at(&["mark33"]).unwrap().id();
            pl.goto(&[], request).unwrap();
            let high = request >= 66;
            let keep = !high && mode <= 1;
            let mark = if high {
                "mark66"
            } else if keep {
                "mark33"
            } else {
                "mark1"
            };
            assert_eq!(pl.root().frame(), if high { 66 } else { 1 });
            assert_eq!(pl.root().children().len(), 1);
            let child = pl.at(&[mark]).unwrap();
            assert_eq!(child.id() == id, keep);
            assert!(child
                .member(&mark.replace("mark", "ink"))
                .unwrap()
                .is_some());
            assert_eq!(
                pixel(&pl.draw_list(), 3., 3.),
                if high {
                    0xff123456
                } else if keep {
                    0xffc04020
                } else {
                    0xff406080
                }
            );
        }
    }
}
#[test]
fn probe3_l36_l42_l47_remove_then_birth() {
    let mut a = p(5, 8, "kid");
    a.visible = Some(false);
    let b = p(5, 8, "kid");
    let m = movie(
        vec![
            tl(
                1,
                vec![frame(vec![a]), frame(vec![]), frame(vec![b.clone()])],
            ),
            tl(8, vec![frame(vec![p(1, 9, "ink")])]),
        ],
        History::from([
            ((1, 2), vec![Event::Remove(5)]),
            ((1, 3), vec![Event::Place(b)]),
        ]),
    );
    let mut pl = Player::new(&m).unwrap();
    let id = pl.at(&["kid"]).unwrap().id();
    assert!(pl.draw_list().commands.is_empty());
    assert!(pl.at(&["kid", "ink"]).unwrap().visible);
    pl.goto(&[], 2).unwrap();
    assert_eq!(pl.root().children().len(), 0);
    pl.goto(&[], 3).unwrap();
    assert_ne!(pl.at(&["kid"]).unwrap().id(), id);
    assert_eq!(ids(&pl.draw_list()), [9]);
}
#[test]
fn probe4_l33_l35_l43_l45_identical_snapshots_different_writes() {
    for repeat in [false, true] {
        let mut a = p(3, 7, "kid");
        a.visible = Some(false);
        let mut b = a.clone();
        b.matrix.tx = 2.;
        let mut c = b.clone();
        c.matrix.tx = 4.;
        let mut d = c.clone();
        d.visible = Some(true);
        let delta = |p: &Placement, v| {
            Event::Move(
                3,
                Changes {
                    matrix: Some(p.matrix),
                    visible: v,
                    ..Default::default()
                },
            )
        };
        let m = movie(
            vec![tl(
                1,
                vec![
                    frame(vec![a.clone()]),
                    frame(vec![a]),
                    frame(vec![b.clone()]),
                    frame(vec![c.clone()]),
                    frame(vec![d.clone()]),
                ],
            )],
            History::from([
                ((1, 3), vec![delta(&b, None)]),
                ((1, 4), vec![delta(&c, repeat.then_some(false))]),
                ((1, 5), vec![delta(&d, Some(true))]),
            ]),
        );
        let mut pl = Player::new(&m).unwrap();
        let id = pl.at(&["kid"]).unwrap().id();
        assert!(!pl.at(&["kid"]).unwrap().visible);
        pl.at_mut(&["kid"]).unwrap().visible = true;
        for (f, x, on) in [
            (2, 0., true),
            (3, 2., true),
            (4, 4., !repeat),
            (5, 4., true),
        ] {
            pl.goto(&[], f).unwrap();
            let k = pl.at(&["kid"]).unwrap();
            assert_eq!((k.id(), k.matrix.tx, k.visible), (id, x, on));
        }
    }
}
#[test]
fn l34_l36_l40_l46_replacement_resets_even_for_same_definition() {
    let mut a = p(4, 8, "light");
    a.visible = Some(false);
    a.ratio = Some(2);
    let b = p(4, 8, "light");
    let mut c = p(3, 9, "light");
    c.ratio = Some(3);
    c.visible = Some(false);
    let mut d = c.clone();
    d.visible = Some(true);
    let m = movie(
        vec![
            tl(
                1,
                vec![
                    frame(vec![a]),
                    frame(vec![b.clone()]),
                    frame(vec![c.clone()]),
                    frame(vec![d]),
                ],
            ),
            tl(8, vec![Frame::default(); 4]),
            tl(9, vec![Frame::default(); 4]),
        ],
        History::from([
            ((1, 2), vec![Event::Replace(b)]),
            ((1, 3), vec![Event::Remove(4), Event::Place(c)]),
            (
                (1, 4),
                vec![Event::Move(
                    3,
                    Changes {
                        visible: Some(true),
                        ..Default::default()
                    },
                )],
            ),
        ]),
    );
    let mut pl = Player::new(&m).unwrap();
    let a = pl.at(&["light"]).unwrap().id();
    pl.goto(&[], 2).unwrap();
    let b = pl.at(&["light"]).unwrap();
    assert_ne!(b.id(), a);
    assert_eq!((b.visible, b.ratio(), b.frame()), (true, None, 1));
    pl.goto(&[], 3).unwrap();
    let c = pl.at(&["light"]).unwrap();
    assert_eq!(
        (c.depth(), c.visible, c.ratio(), c.frame()),
        (3, false, Some(3), 1)
    );
    let id = c.id();
    pl.goto(&[], 4).unwrap();
    assert_eq!(
        (
            pl.at(&["light"]).unwrap().id(),
            pl.at(&["light"]).unwrap().visible
        ),
        (id, true)
    );
}
#[test]
fn probe5_ratio_never_selects_or_interpolates_sprite() {
    for r in [None, Some(0), Some(1), Some(322), Some(32768), Some(65535)] {
        let mut child = p(1, 2, "clip");
        child.ratio = r;
        let a = p(1, 4, "one");
        let mut b = p(1, 5, "two");
        b.color = tint(0xc04020);
        let m = movie(
            vec![
                tl(1, vec![frame(vec![child])]),
                tl(2, vec![frame(vec![a]), frame(vec![b.clone()])]),
            ],
            History::from([((2, 2), vec![Event::Replace(b)])]),
        );
        let mut pl = Player::new(&m).unwrap();
        for (f, want) in [(1, 0xff406080), (2, 0xffc04020)] {
            if f == 2 {
                pl.goto(&["clip"], 2).unwrap();
            }
            assert_eq!(pl.at(&["clip"]).unwrap().frame(), f);
            let dl = pl.draw_list();
            for x in 0..12 {
                for y in 0..12 {
                    assert_eq!(
                        pixel(&dl, x.into(), y.into()),
                        if x < 8 && y < 8 { want } else { 0 }
                    );
                }
            }
        }
    }
}
#[test]
fn probe5_concatenated_coefficients_and_argb_pixel() {
    let mut parent = p(1, 2, "container");
    parent.color = ColorTransform {
        multipliers: [1., 0.5, 1., 1.],
        offsets: [7., 10., 19., 0.],
    };
    let mut child = p(1, 3, "");
    child.color = ColorTransform {
        multipliers: [0.5, 1., 0.25, 1.],
        offsets: [16., 8., 12., 0.],
    };
    let m = movie(
        vec![
            tl(1, vec![frame(vec![parent])]),
            tl(2, vec![frame(vec![child])]),
        ],
        History::new(),
    );
    let dl = Player::new(&m).unwrap().draw_list();
    assert_eq!(
        dl.commands[0].color,
        ColorTransform {
            multipliers: [0.5, 0.5, 0.25, 1.],
            offsets: [23., 14., 31., 0.]
        }
    );
    assert_eq!(pixel(&dl, 2., 3.), 0xff373e3f);
    assert_eq!(pixel(&dl, 10., 10.), 0);
}

#[test]
fn replace_with_explicit_fields_and_ratio_changing_move() {
    let mut first = p(1, 2, "clip");
    first.ratio = Some(1);
    let mut replacement = p(1, 3, "clip");
    replacement.ratio = Some(0);
    replacement.visible = Some(false);
    let mut moved = replacement.clone();
    moved.ratio = Some(65535);
    let m = movie(
        vec![
            tl(
                1,
                vec![
                    frame(vec![first]),
                    frame(vec![replacement.clone()]),
                    frame(vec![moved]),
                ],
            ),
            tl(2, vec![Frame::default()]),
            tl(3, vec![Frame::default(); 2]),
        ],
        History::from([
            ((1, 2), vec![Event::Replace(replacement)]),
            (
                (1, 3),
                vec![Event::Move(
                    1,
                    Changes {
                        ratio: Some(65535),
                        ..Default::default()
                    },
                )],
            ),
        ]),
    );
    let mut pl = Player::new(&m).unwrap();
    let first = pl.at(&["clip"]).unwrap().id();
    pl.goto(&[], 2).unwrap();
    let c = pl.at(&["clip"]).unwrap();
    let id = c.id();
    assert_ne!(first, id);
    assert_eq!((c.ratio(), c.visible, c.frame()), (Some(0), false, 1));
    pl.goto(&["clip"], 2).unwrap();
    pl.goto(&[], 3).unwrap();
    let c = pl.at(&["clip"]).unwrap();
    assert_ne!(id, c.id());
    assert_eq!((c.ratio(), c.frame()), (Some(65535), 1));
}
