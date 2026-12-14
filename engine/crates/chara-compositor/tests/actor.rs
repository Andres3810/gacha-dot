mod common;
use chara_compositor::*;
use chara_core::{
    Actor, BlinkSeed, CharacterState, ColorField::*, Context, Flag, FrameAction, FrameRequest,
    MapMode, NumberField::*, Rgb, SlotId, View,
};
use common::*;
fn actor() -> (Actor, Context) {
    let seed = BlinkSeed::new(25).unwrap();
    (
        Actor::new(SlotId::new(1).unwrap(), seed),
        Context::new(seed),
    )
}
fn state() -> CharacterState {
    let (a, c) = actor();
    a.state(&c, View::Editor).unwrap()
}
fn apply_static(player: &mut Player<'_>, state: &CharacterState) {
    player
        .apply_plan(&CharacterPlan::editor(state).unwrap())
        .unwrap();
}

#[test]
fn studio_only_rows_place_chat_from_live_head_without_moving_editor_chat() {
    let m = rig(
        &[
            ("char.char.head", 1),
            ("char.chatx.chatx.chatx.chatx", 1),
            ("char.chatx.namex", 1),
        ],
        &[],
    );
    let (mut a, ctx) = actor();
    a.studio.actor_presence = 2;
    a.studio.chat_text = Some("A\r\nB\r\nC".into());
    a.character[chara_core::TextField::DisplayName] = Some("Actor".into());
    for (f, v) in [(ChatStyleId, 8), (NameFontId, 2), (ChatFontId, 3)] {
        a.character[f] = v;
    }
    let mut pl = Player::new(&m).unwrap();
    pl.at_mut(&dot("char.char.head")).unwrap().matrix = Matrix::local(7., 11., 1., 1., 0.);
    apply_static(&mut pl, &a.state(&ctx, View::Editor).unwrap());
    assert_eq!(get(&pl, "char.chatx").matrix.ty, 0.);
    let mut studio = Player::new(&m).unwrap();
    studio.at_mut(&dot("char.char.head")).unwrap().matrix = Matrix::local(7., 11., 1., 1., 0.);
    studio
        .apply_full_appearance(&a.state(&ctx, View::Studio).unwrap())
        .unwrap();
    assert_eq!(get(&studio, "char.chatx").matrix.point(0., 0.), (7., -149.));
    assert_eq!(get(&studio, "char.chatx.chatx.chatx.chatx").matrix.ty, -42.);
    assert_eq!(get(&studio, "char.chatx.namex").matrix.ty, 36.);
}
fn get<'a>(p: &'a Player<'_>, s: &str) -> &'a Instance {
    p.at(&dot(s)).unwrap()
}
fn color(p: &Player<'_>, s: &str, alpha: f64) -> [f64; 4] {
    let id = get(p, s).children().next().unwrap().symbol();
    let list = p.draw_list();
    list.commands
        .iter()
        .find(|c| c.symbol_id == id)
        .unwrap()
        .color
        .apply([8., 16., 32., alpha])
}

#[test]
fn l01_l02_l07_core_pose_standing_and_eye_selection() {
    let m = rig(
        &[
            ("char", 25),
            ("char.char", 25),
            ("char.char.head", 22),
            ("char.char.backhair", 22),
            ("char.char.handx.handx", 22),
            ("char.char.backhand.handx", 22),
            ("char.char.head.head.eye1", 50),
            ("char.char.head.head.eye2", 50),
            ("char.char.head.head.eye1.eye1", 3),
            ("char.char.head.head.eye2.eye2", 3),
        ],
        &[],
    );
    let mut pl = Player::new(&m).unwrap();
    let (mut a, mut ctx) = actor();
    for (pose, bank, inner) in [(25, 1, 25), (26, 2, 1), (603, 25, 3)] {
        a.character[PoseId] = pose;
        ctx.update_scope = Flag::Two;
        ctx.tick_editor(&mut a);
        pl.apply_full_appearance(&a.state(&ctx, View::Editor).unwrap())
            .unwrap();
        assert_eq!(
            (get(&pl, "char").frame(), get(&pl, "char.char").frame()),
            (bank, inner)
        );
    }
    for (f, k) in [
        (NearHandId, 7),
        (FarHandId, 8),
        (HeadOrientationFrame, 3),
        (FigureRotation, 90),
        (ExpressionPresetId, 3),
        (Eye1Id, 8),
        (Eye2Id, 9),
        (EyeCameraMode, 2),
    ] {
        a.character[f] = k;
    }
    ctx.editor.posture_mode = Flag::Two;
    ctx.update_scope = Flag::Two;
    ctx.tick_editor(&mut a);
    pl.apply_full_appearance(&a.state(&ctx, View::Editor).unwrap())
        .unwrap();
    assert_eq!(
        [
            "char",
            "char.char",
            "char.char.handx.handx",
            "char.char.backhand.handx",
            "char.char.head",
            "char.char.backhair",
            "char.char.head.head.eye1",
            "char.char.head.head.eye2",
            "char.char.head.head.eye1.eye1",
            "char.char.head.head.eye2.eye2"
        ]
        .map(|s| get(&pl, s).frame()),
        [1, 1, 1, 2, 1, 1, 35, 9, 2, 3]
    );
    assert_eq!(get(&pl, "char").matrix.b, 0.);
}
#[test]
fn l03_l04_l05_local_adjustments_and_scale_tables() {
    let m = rig(
        &[
            ("char.char.head.head.eye1", 1),
            ("char.char.head.head.hat", 1),
            ("char.char.backhair.backhair", 1),
        ],
        &[],
    );
    let (mut a, mut ctx) = actor();
    for (f, n) in [
        (Eye1OffsetX, 4),
        (Eye1OffsetY, -2),
        (Eye1Rotation, 15),
        (Eye1ScaleStepX, 12),
        (Eye1ScaleStepY, 11),
        (HatOffsetX, 3),
        (HatOffsetY, -4),
        (HatScaleStepX, 12),
        (HatScaleStepY, 6),
        (FigureWidthStep, 25),
        (FigureHeightStep, 20),
        (HeadWidthStep, 26),
        (HeadHeightStep, 11),
    ] {
        a.character[f] = n;
    }
    ctx.tick_editor(&mut a);
    let s = a.state(&ctx, View::Editor).unwrap();
    let mut pl = Player::new(&m).unwrap();
    pl.apply_full_appearance(&s).unwrap();
    let eye = get(&pl, "char.char.head.head.eye1").matrix;
    assert_eq!(eye.point(0., 0.), (-3.5, -34.5));
    approx(eye.b.atan2(eye.a).to_degrees(), 15.);
    approx(eye.a.hypot(eye.b), 0.55);
    approx(eye.c.hypot(eye.d), 1.5);
    let hat = get(&pl, "char.char.head.head.hat").matrix;
    assert_eq!((hat.tx, hat.ty, hat.a, hat.d), (7., -66., 0.48, 1.));
    for (p, x, y) in [
        ("char", 0.45, 0.97),
        ("char.char.head.head", 1.30, 0.70),
        ("char.char.backhair.backhair", 1.30, 0.70),
    ] {
        let m = get(&pl, p).matrix;
        approx(m.a.hypot(m.b), x);
        approx(m.c.hypot(m.d), y);
    }
    assert_eq!(s.runtime.emote_height_offset, 118);
}
#[test]
fn l06_l08_pose_exceptions_and_studio_reflection() {
    let m = rig(&[("char.char.weapon.weapon", 2), ("char.chatx", 1)], &[]);
    let mut pl = Player::new(&m).unwrap();
    let (mut a, ctx) = actor();
    a.character[NearPropId] = 0;
    a.character[ShowNearHand] = 1;
    a.studio.actor_presence = 2;
    a.studio.studio_facing = 2;
    a.studio.studio_zoom_step = 17;
    let mut s = a.state(&ctx, View::Studio).unwrap();
    for (pose, on) in [
        (420, false),
        (421, true),
        (504, true),
        (505, false),
        (528, false),
        (529, true),
        (532, true),
        (533, false),
    ] {
        s.character[PoseId] = pose;
        pl.apply_full_appearance(&s).unwrap();
        assert_eq!(get(&pl, "char.char.weapon").visible, on);
    }
    assert_eq!(
        (
            pl.root().matrix.a,
            pl.root().matrix.d,
            get(&pl, "char.chatx").matrix.a
        ),
        (-0.4, 0.4, -1.)
    );
}
#[test]
fn l09_label_is_not_frame_number_and_end_script_loops() {
    let m = rig(
        &[("char.char.wings", 95), ("char.char.cape", 60)],
        &[("char.char.wings", 51, "ani2")],
    );
    let mut pl = Player::new(&m).unwrap();
    let rw = "actor.figure.pose.wings";
    let rc = "actor.figure.pose.cape";
    pl.apply_request(&FrameRequest::new(rw, FrameAction::PlayLabel("ani2".into())).unwrap())
        .unwrap();
    pl.select_animation(rc, 0).unwrap();
    assert_eq!(get(&pl, "char.char.wings").frame(), 51);
    for _ in 0..37 {
        pl.tick_animation(rw).unwrap();
    }
    assert_eq!(get(&pl, "char.char.wings").frame(), 88);
    pl.tick_animation(rw).unwrap();
    assert_eq!(get(&pl, "char.char.wings").frame(), 51);
    pl.tick_animation(rc).unwrap();
    assert!(!get(&pl, "char.char.cape").is_playing());
    assert_eq!(get(&pl, "char.char.cape").frame(), 1);
    for selection in [3, -1] {
        let error = pl.select_animation(rw, selection).unwrap_err().to_string();
        assert!(
            error.contains(&format!("N4: unknown label ani{selection} ")),
            "{error}"
        );
        assert_eq!(get(&pl, "char.char.wings").frame(), 51);
    }
}
#[test]
fn l10_l11_short_receivers_and_zero_vs_no_request() {
    let hair = "char.char.head.head.fronthair.fronthair.fronthair.c3";
    let m = rig(
        &[
            (hair, 4),
            ("char.char.body.shirt", 97),
            ("char.char.belt.shirt", 66),
        ],
        &[],
    );
    let (mut a, ctx) = actor();
    a.studio.actor_presence = 2;
    let mut pl = Player::new(&m).unwrap();
    for (v, w) in [(66, 66), (67, 66), (97, 66), (12, 12), (67, 66)] {
        a.character[ShirtId] = v;
        pl.apply_full_appearance(&a.state(&ctx, View::Editor).unwrap())
            .unwrap();
        assert_eq!(get(&pl, "char.char.belt.shirt").frame(), w);
        assert_eq!(get(&pl, "char.char.body.shirt").frame(), v as u16);
    }
    for (v, view, expected) in [
        (4, View::Editor, 4),
        (5, View::Editor, 4),
        (0, View::Editor, 4),
        (0, View::Studio, 1),
    ] {
        a.character[HairHighlightFrame] = v;
        pl.apply_full_appearance(&a.state(&ctx, view).unwrap())
            .unwrap();
        assert_eq!(
            (get(&pl, hair).frame(), get(&pl, hair).visible),
            (expected, v != 0)
        );
    }
}
#[test]
fn l12_l39_fourth_head_order_and_editor_only_visibility() {
    let m = rig(
        &[
            ("char", 25),
            ("char.char", 25),
            ("char.char.head.head", 4),
            ("char.char.shield.shield", 4),
            ("char.shadow", 2),
        ],
        &[],
    );
    let (mut a, mut ctx) = actor();
    a.character[HeadOrderFrame] = 2;
    a.character[ShieldId] = 1;
    a.character[ShadowId] = 1;
    a.studio.actor_presence = 2;
    let mut pl = Player::new(&m).unwrap();
    ctx.enter_map(&mut a, MapMode::Third);
    pl.apply_full_appearance(&a.state(&ctx, View::Editor).unwrap())
        .unwrap();
    assert_eq!(get(&pl, "char.char.head.head").frame(), 4);
    assert!(get(&pl, "char.char.head").visible);
    assert!(!get(&pl, "char.char.shield.shield").visible && !get(&pl, "char.shadow").visible);
    let mut studio = Player::new(&m).unwrap();
    studio
        .apply_full_appearance(&a.state(&ctx, View::Studio).unwrap())
        .unwrap();
    assert!(get(&studio, "char.char.shield.shield").visible && get(&studio, "char.shadow").visible);
    assert_eq!(get(&studio, "char.char.head.head").frame(), 1);
    ctx.return_from_map(&mut a, 1);
    pl.apply_full_appearance(&a.state(&ctx, View::Editor).unwrap())
        .unwrap();
    assert_eq!(get(&pl, "char.char.head.head").frame(), 2);
}
#[test]
fn l38_blink_changes_local_state_not_ancestry() {
    let eye = "char.char.head.head.eye1";
    let m = rig(
        &[
            ("char.char.head.head.eye1.eye1", 1),
            ("char.char.head.head.eye1.blinkx", 1),
            ("char.char.head.head.eye1.highlight", 1),
        ],
        &[],
    );
    let (mut a, mut ctx) = actor();
    a.character[EyeHighlightMode] = 1;
    a.character[ShowFace] = 2;
    let mut pl = Player::new(&m).unwrap();
    for (n, closed) in [(2, true), (0, false)] {
        ctx.editor.blink_countdown = n;
        let s = a.state(&ctx, View::Editor).unwrap();
        pl.apply_full_appearance(&s).unwrap();
        pl.blink(&s).unwrap();
        assert_eq!(get(&pl, &format!("{eye}.blinkx")).visible, closed);
        assert_eq!(get(&pl, &format!("{eye}.eye1")).visible, !closed);
        assert_eq!(get(&pl, &format!("{eye}.highlight")).visible, !closed);
        assert!(pl.draw_list().commands.is_empty());
    }
}
#[test]
fn c01_c02_c03_c04_composed_tints_and_alpha() {
    let shirt = "char.char.body.shirt.c1";
    let belt = "char.char.belt.shirt.c1";
    let eye = "char.char.head.head.eye1.eye1.c1";
    let m = rig(&[(shirt, 1), (belt, 1), (eye, 1)], &[]);
    let mut s = state();
    let mut pl = Player::new(&m).unwrap();
    s.character[ShirtRgb1] = Rgb::parse("0x123456").unwrap();
    s.character[BodyTintStep] = 0;
    pl.apply_full_appearance(&s).unwrap();
    assert_eq!(color(&pl, shirt, 73.), [18., 52., 86., 73.]);
    assert_eq!(get(&pl, shirt).color, get(&pl, belt).color);
    s.character[ShirtRgb1] = Rgb::parse("0x204060").unwrap();
    s.character[BodyTintRgb] = Rgb::parse("0x010305").unwrap();
    s.character[BodyTintStep] = 10;
    pl.apply_full_appearance(&s).unwrap();
    assert_eq!(color(&pl, shirt, 255.), [17., 34., 51., 255.]);
    s.character[Eye1Rgb1] = Rgb::parse("0x445566").unwrap();
    s.character[BodyTintStep] = 20;
    s.character[BodyTintRgb] = Rgb::parse("0xC80A14").unwrap();
    pl.apply_full_appearance(&s).unwrap();
    assert_eq!(color(&pl, eye, 128.), [200., 10., 20., 128.]);
    let ct = ColorTransform::tint(0xffffffff, 0).unwrap();
    assert_eq!(ct, ColorTransform::IDENTITY);
    assert_eq!(ct.apply([7., 9., 11., 29.]), [7., 9., 11., 29.]);
}
#[test]
fn c05_c06_outline_and_hair_channels_are_independent() {
    let shirt = "char.char.body.shirt.c2";
    let eye = "char.char.head.head.eye1.eye1.c2";
    let tips = "char.char.head.head.fronthair.fronthair.fronthair.c3";
    let main = "char.char.head.head.fronthair.fronthair.fronthair.c5";
    let m = rig(&[(shirt, 1), (eye, 1), (tips, 1), (main, 1)], &[]);
    let mut s = state();
    s.character[ShowOutlines] = 2;
    s.character[HairHighlightFrame] = 0;
    for (key, val) in [
        (ShirtRgb2, "0xABCDEF"),
        (Eye1Rgb2, "0x102030"),
        (FrontHairRgb3, "0x010203"),
        (HairTipsRgb, "0x112233"),
    ] {
        s.character[key] = Rgb::parse(val).unwrap();
    }
    let mut pl = Player::new(&m).unwrap();
    pl.apply_full_appearance(&s).unwrap();
    for (route, col, on) in [
        (shirt, 0xabcdef, false),
        (eye, 0x102030, true),
        (main, 0x010203, true),
        (tips, 0x112233, false),
    ] {
        assert_eq!(
            (get(&pl, route).color, get(&pl, route).visible),
            (tint(col), on)
        );
    }
}
#[test]
fn c07_effects_do_not_inherit_body_tint() {
    let m = rig(&[("char.shadow", 1), ("char.fx", 1), ("char.fx2", 1)], &[]);
    let mut s = state();
    for (f, n) in [
        (ShadowId, 1),
        (Effect1Id, 1),
        (Effect2Id, 1),
        (Effect1TintStep, 0),
        (Effect2TintStep, 20),
        (BodyTintStep, 20),
    ] {
        s.character[f] = n;
    }
    s.character[BodyTintRgb] = Rgb::parse("0xFF0000").unwrap();
    s.character[Effect2TintRgb] = Rgb::parse("0x0000FF").unwrap();
    let mut pl = Player::new(&m).unwrap();
    pl.apply_full_appearance(&s).unwrap();
    for (route, want) in [
        ("char.shadow", [255., 0., 0., 255.]),
        ("char.fx", [12., 34., 56., 255.]),
        ("char.fx2", [0., 0., 255., 255.]),
    ] {
        let id = get(&pl, route).children().next().unwrap().symbol();
        let dl = pl.draw_list();
        assert_eq!(
            dl.commands
                .iter()
                .find(|d| d.symbol_id == id)
                .unwrap()
                .color
                .apply([12., 34., 56., 255.]),
            want
        );
    }
}

#[test]
fn static_banks_use_state_without_a_tick_and_report_unverified_poses() {
    let m = rig(
        &[
            ("char", 25),
            ("char.char", 25),
            ("char.char.handx.handx", 8),
            ("char.char.backhand.handx", 8),
        ],
        &[],
    );
    let mut pl = Player::new(&m).unwrap();
    let mut s = state();
    for bank in 1..=25 {
        for frame in [1, if bank == 25 { 3 } else { 25 }] {
            s.character[PoseId] = (bank - 1) * 25 + frame;
            apply_static(&mut pl, &s);
            assert_eq!(
                (get(&pl, "char").frame(), get(&pl, "char.char").frame()),
                (bank as u16, frame as u16)
            );
        }
    }
    for (pose, warning) in [(160, "N7"), (604, "N2")] {
        s.character[PoseId] = pose;
        apply_static(&mut pl, &s);
        assert!(pl
            .warnings()
            .any(|w| w.contains(warning) && w.contains(&pose.to_string())));
    }
    s.character[PoseId] = 529;
    s.character[NearHandId] = 7;
    s.character[FarHandId] = 8;
    if let chara_core::Pass::Editor(e) = &mut s.runtime.pass {
        e.posture_mode = Flag::Two;
    }
    apply_static(&mut pl, &s);
    assert_eq!(
        [
            "char",
            "char.char",
            "char.char.handx.handx",
            "char.char.backhand.handx"
        ]
        .map(|p| get(&pl, p).frame()),
        [1, 1, 1, 2]
    );
    assert_eq!(s.character[PoseId], 529);
}

#[test]
fn all_face_presets_select_before_camera_without_overriding_eye_presence() {
    let eye1 = "char.char.head.head.eye1";
    let eye2 = "char.char.head.head.eye2";
    let m = rig(
        &[
            (eye1, 103),
            (eye2, 103),
            ("char.char.head.head.eye1.eye1", 3),
            ("char.char.head.head.eye2.eye2", 3),
            ("char.char.head.head.eye1.highlight", 1),
            ("char.char.head.head.eye1.blinkx", 1),
        ],
        &[],
    );
    let mut pl = Player::new(&m).unwrap();
    let mut s = state();
    s.character[Eye1Id] = 7;
    s.character[Eye2Id] = 9;
    let fixed = [
        37, 38, 39, 44, 50, 58, 43, 40, 41, 42, 46, 91, 49, 47, 48, 51, 52, 53, 54, 55, 56, 57, 59,
        60, 89, 90, 91, 92, 94, 96, 98, 99, 103,
    ];
    for (i, expected) in [
        (7, 9),
        (35, 35),
        (35, 9),
        (7, 35),
        (34, 34),
        (34, 9),
        (7, 34),
    ]
    .into_iter()
    .chain(fixed.map(|n| (n, n)))
    .enumerate()
    {
        s.character[ExpressionPresetId] = i as i32 + 1;
        apply_static(&mut pl, &s);
        assert_eq!((get(&pl, eye1).frame(), get(&pl, eye2).frame()), expected);
    }
    s.character[ExpressionPresetId] = 0;
    s.character[Eye1Id] = 0;
    s.character[EyeCameraMode] = -1;
    s.character[EyeHighlightMode] = 1;
    apply_static(&mut pl, &s);
    assert_eq!(get(&pl, eye1).frame(), 103); // Unknown preset does not navigate either eye.
    assert!(!get(&pl, eye1).visible && get(&pl, eye2).visible);
    assert_eq!(get(&pl, "char.char.head.head.eye1.eye1").frame(), 2);
    assert_eq!(get(&pl, "char.char.head.head.eye2.eye2").frame(), 3);
    assert!(get(&pl, "char.char.head.head.eye1.highlight").visible);
    assert!(!get(&pl, "char.char.head.head.eye1.blinkx").visible);
}

#[test]
fn all_group_switches_are_local_and_face_does_not_control_blush() {
    let flags = [
        (ShowHead, "head"),
        (ShowFace, "head.head.eye1"),
        (ShowHair, "head.head.rearhair"),
        (ShowBody, "body"),
        (ShowNearShoulder, "shoulder"),
        (ShowNearHand, "handx"),
        (ShowFarShoulder, "backshoulder"),
        (ShowFarHand, "backhand"),
        (ShowNearThigh, "thigh"),
        (ShowNearFoot, "foot"),
        (ShowFarThigh, "backthigh"),
        (ShowFarFoot, "backfoot"),
    ];
    let routes = flags.map(|(_, r)| format!("char.char.{r}"));
    let mut clips: Vec<_> = routes.iter().map(|s| (s.as_str(), 1)).collect();
    clips.extend([
        ("char.char.head.head.blush", 1),
        ("char.char.head.head.eyebrow1.eyebrow1", 1),
        ("char.char.body.logo.c1", 1),
        ("char.char.handx.sleeves", 1),
    ]);
    let m = rig(&clips, &[]);
    let mut s = state();
    for (f, _) in flags {
        s.character[f] = 1;
    }
    for f in [BlushId, Eye1Id, RearHairId] {
        s.character[f] = 1;
    }
    s.character[Brow1Id] = -2;
    s.character[NearSleeveId] = -1;
    s.character[LogoId] = 0;
    let mut pl = Player::new(&m).unwrap();
    for (active, (f, _)) in flags.iter().enumerate() {
        s.character[*f] = 8;
        apply_static(&mut pl, &s);
        for (i, r) in routes.iter().enumerate() {
            assert_eq!(get(&pl, r).visible, i != active, "{f:?}: {r}");
        }
        assert!(
            get(&pl, "char.char.head.head.blush").visible
                && get(&pl, "char.char.handx.sleeves").visible
        );
        assert!(get(&pl, "char.char.head.head.eyebrow1").visible);
        assert_eq!(
            get(&pl, "char.char.head.head.eyebrow1.eyebrow1").visible,
            *f != ShowFace
        );
        assert!(!get(&pl, "char.char.body.logo").visible);
        s.character[*f] = 1;
    }
}

#[test]
fn pet_marker_and_eye_share_a_definition_not_a_visibility_flag() {
    let only = |id, sid, name| tl(id, vec![frame(vec![p(1, sid, name)])]);
    let m = Movie::from_snapshots(tree(vec![
        tl(
            1,
            vec![
                frame(vec![p(1, 2, "char"), p(2, 8, "pet")]),
                frame(vec![p(1, 8, "pet"), p(2, 2, "char")]),
            ],
        ),
        only(2, 3, "char"),
        only(3, 4, "head"),
        only(4, 5, "head"),
        only(5, 6, "eye1"),
        only(6, 16984, "eye1"),
        only(16984, 184, "c2"),
        only(8, 184, "chatpos"),
        only(184, 183, ""),
    ]));
    let mut s = state();
    s.character[ShowOutlines] = 2;
    s.character[EquippedPetDepthMode] = 2;
    for slot in [0, 3] {
        let mut pl = Player::new(&m).unwrap();
        s.character[EquippedPetSlot] = slot;
        apply_static(&mut pl, &s);
        assert!(!get(&pl, "pet").visible);
        assert_eq!(ids(&pl.draw_list()), [183]);
        assert_eq!(pl.warnings().any(|s| s.contains("N5/V4")), slot != 0);
        if slot > 0 {
            assert_eq!(pl.root().frame(), 2);
            assert!(!get(&pl, "pet.chatpos").visible);
        }
    }
}

#[test]
fn replaces_local_translation_inherits_ancestor_and_preserves_unwritten_scale() {
    let eye = "char.char.head.head.eye1";
    let m = rig(&[(eye, 1)], &[]);
    let mut pl = Player::new(&m).unwrap();
    pl.at_mut(&dot("char.char.head")).unwrap().matrix = Matrix::local(17., -10., 2., 3., 0.);
    pl.at_mut(&dot(eye)).unwrap().matrix = Matrix::local(88., 99., 4., 6., 0.);
    let mut s = state();
    for (f, k) in [
        (FigureRotation, 0),
        (Eye1OffsetX, 3),
        (Eye1OffsetY, -2),
        (Eye1ScaleStepX, 12),
        (Eye1ScaleStepY, 99),
        (Eye1Rotation, 0),
        (EditorFacing, 2),
    ] {
        s.character[f] = k;
    }
    for _ in 0..2 {
        apply_static(&mut pl, &s);
        let local = get(&pl, eye).matrix;
        assert_eq!(
            (local.tx, local.ty, local.a, local.d),
            (-4.5, -34.5, 0.55, 6.)
        );
        let world = pl.draw_list().commands[0].world;
        approx(world.tx, -1.1 * (17. - 9.));
        approx(world.ty, 425. + 1.1 * (-10. - 103.5));
        approx(world.a, -1.1 * 2. * 0.55);
        approx(world.d, 1.1 * 3. * 6.);
    }
}

#[test]
fn no_prop_setters_in_special_ranges_but_inner_selector_still_clamps() {
    let near = "char.char.weapon.weapon";
    let far = "char.char.backweapon.weapon";
    let m = rig(&[(near, 3), (far, 3)], &[]);
    let mut s = state();
    for f in [NearPropId, FarPropId] {
        s.character[f] = 0;
    }
    for (pose, front, back) in [
        (450, true, false),
        (451, true, true),
        (456, true, true),
        (457, true, false),
        (505, false, false),
        (529, true, false),
    ] {
        let mut pl = Player::new(&m).unwrap();
        s.character[PoseId] = pose;
        let authored = Matrix::local(40., 50., 2., 3., 27.);
        for route in [near, far] {
            pl.goto(&dot(route), 3).unwrap();
            pl.at_mut(&dot(route)).unwrap().matrix = authored;
        }
        apply_static(&mut pl, &s);
        for (route, special) in [(near, front), (far, back)] {
            let n = get(&pl, route);
            assert_eq!(n.frame(), 1);
            assert_eq!(n.matrix == authored, special);
            assert_eq!(get(&pl, route.rsplit_once('.').unwrap().0).visible, special);
        }
    }
}

#[test]
fn fx_visibility_is_on_the_child_and_invalid_tint_retains_the_shared_strength() {
    let m = rig(
        &[("char.fx.fx", 2), ("char.fx2.fx", 2), ("char.shadow", 1)],
        &[],
    );
    let mut s = state();
    for (f, k) in [
        (Effect1Id, 2),
        (Effect2Id, 0),
        (ShadowId, 1),
        (BodyTintStep, 10),
        (Effect1TintStep, 21),
        (Effect2TintStep, 20),
    ] {
        s.character[f] = k;
    }
    s.character[Effect1TintRgb] = Rgb::parse("0x010305").unwrap();
    s.character[Effect2TintRgb] = Rgb::parse("0x0000FF").unwrap();
    let mut pl = Player::new(&m).unwrap();
    apply_static(&mut pl, &s);
    assert_eq!(
        get(&pl, "char.fx").color.apply([32., 64., 96., 77.]),
        [17., 34., 51., 77.]
    );
    assert_eq!(get(&pl, "char.fx2").color, tint(0xff));
    assert!(get(&pl, "char.fx2").visible && !get(&pl, "char.fx2.fx").visible);
    assert!(pl
        .warnings()
        .any(|w| w.contains("V3") && w.contains("effect1TintStep=21")));
}

#[test]
fn static_fringe_targets_the_selected_angle_variant_with_separate_tip_and_main_rgb() {
    let fringe = "char.char.head.head.fronthair";
    let m = Movie::from_snapshots(tree(vec![
        tl(1, vec![frame(vec![p(1, 2, "char")])]),
        tl(2, vec![frame(vec![p(1, 3, "char")])]),
        tl(3, vec![frame(vec![p(1, 4, "head")])]),
        tl(4, vec![frame(vec![p(1, 5, "head")])]),
        tl(5, vec![frame(vec![p(1, 6, "fronthair")])]),
        tl(6, vec![frame(vec![p(1, 7, "fronthair")]); 2]),
        tl(
            7,
            vec![
                frame(vec![p(1, 8, "fronthair")]),
                frame(vec![p(1, 9, "fronthair")]),
            ],
        ),
        tl(8, vec![frame(vec![p(1, 80, "")])]),
        tl(
            9,
            vec![
                frame(vec![p(1, 90, "")]),
                frame(vec![p(1, 10, "c3"), p(2, 95, "c5")]),
            ],
        ),
        tl(
            10,
            vec![frame(vec![p(1, 91, "")]), frame(vec![p(1, 92, "")])],
        ),
    ]));
    let mut pl = Player::new(&m).unwrap();
    pl.goto(&dot(fringe), 2).unwrap();
    let mut s = state();
    for (f, k) in [
        (FrontHairAngleFrame, 2),
        (FrontHairId, 9),
        (HairHighlightFrame, 2),
        (FrontHairAnimation, 8),
        (BodyTintStep, 0),
    ] {
        s.character[f] = k;
    }
    s.character[HairTipsRgb] = Rgb::parse("0x010305").unwrap();
    s.character[FrontHairRgb3] = Rgb::parse("0x204060").unwrap();
    apply_static(&mut pl, &s);
    assert_eq!(get(&pl, fringe).frame(), 1);
    assert_eq!(ids(&pl.draw_list()), [92, 95]);
    let dl = pl.draw_list();
    assert_eq!(dl.commands[0].color, tint(0x010305));
    assert_eq!(dl.commands[1].color, tint(0x204060));
    assert!(pl.warnings().any(|w| w.contains("(ID 9): 9 -> 2")));
    s.character[HairHighlightFrame] = 0;
    apply_static(&mut pl, &s);
    assert_eq!(ids(&pl.draw_list()), [95]);
    assert_eq!(
        get(&pl, &format!("{fringe}.fronthair.fronthair.c3")).frame(),
        2
    );
}
