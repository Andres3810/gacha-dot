use chara_core::{ColorChoice::*, CompatMode::*, ImportChoice::*, NumberField::*, TextField::*, *};

fn slot(n: i32) -> SlotId {
    SlotId::new(n).unwrap()
}
fn seed() -> BlinkSeed {
    BlinkSeed::new(31).unwrap()
}
fn actor() -> Actor {
    Actor::new(slot(1), seed())
}
fn context() -> Context {
    Context::new(seed())
}
fn base() -> Vec<String> {
    (0..445)
        .map(|i| match i {
            0..=9 => format!("T{i}"),
            20 => "2".into(),
            10..=278 => i.to_string(),
            _ => PALETTE[i - 279].into(),
        })
        .collect()
}
fn join(v: &[String]) -> String {
    v.join("|")
}
fn init() -> InitialState {
    let opaque = |n| join(&vec!["0".into(); n]);
    InitialState {
        layout: Layouts::new(
            &opaque(475),
            &opaque(403),
            std::array::from_fn(|_| opaque(1163)),
            [100; 15],
        )
        .unwrap(),
        reserve_template: ReserveTemplate::new(&join(&base())).unwrap(),
        editor_blink: seed(),
        studio_blinks: [seed(); 10],
    }
}
fn saved(g: &Game, mode: CompatMode) -> SaveData {
    let mut d = SaveData::new();
    g.save_into(&mut d, mode).unwrap();
    d
}
fn text<'a>(d: &'a SaveData, key: &str) -> &'a str {
    match &d[key] {
        DataValue::Text(s) => s,
        _ => panic!("expected text key {key}"),
    }
}
fn map_ready() -> (Actor, Context) {
    let mut a = actor();
    let mut c = context();
    for (f, n) in [
        (PoseId, 26),
        (FigureWidthStep, 5),
        (FigureHeightStep, 6),
        (HeadOrderFrame, 2),
    ] {
        a.character[f] = n;
    }
    c.editor.editor_zoom = Zoom::Three;
    (a, c)
}
fn four(a: &Actor) -> [i32; 4] {
    [FigureWidthStep, FigureHeightStep, PoseId, HeadOrderFrame].map(|f| a.character[f])
}
fn wire_four(s: &str) -> [i32; 4] {
    let v: Vec<_> = s.split('|').collect();
    [14, 15, 16, 20].map(|i| v[i].parse().unwrap())
}
fn stops(a: &Actor, target: &str) -> Vec<i64> {
    a.frame_requests
        .iter()
        .filter(|r| r.target() == target)
        .filter_map(|r| match r.action() {
            FrameAction::StopAt(n) => Some(*n),
            _ => None,
        })
        .collect()
}
fn mapped_game() -> Game {
    let mut g = init().game();
    let (a, c) = map_ready();
    g.context = c;
    *g.actor_mut(slot(1)) = a;
    let (c, a) = g.active_parts().unwrap();
    c.enter_map(a, MapMode::Third);
    g
}
fn pasted(a: &mut Actor, v: &[String], color: ColorChoice) -> Result<(), Error> {
    import_pasted(a, &join(v), Legacy, color, str::to_owned)
}

#[test]
fn standing_without_a_full_refresh_keeps_the_stored_pose_and_bank_offset() {
    let (mut a, mut c) = map_ready();
    c.update_scope = Flag::Two;
    c.tick_editor(&mut a);
    c.editor.posture_mode = Flag::Two;
    c.tick_editor(&mut a);
    assert_eq!(stops(&a, "actor.figure"), [1]);
    assert_eq!(stops(&a, "actor.figure.pose"), [1]);
    assert_eq!((a.character[PoseId], c.editor.pose_bank_offset()), (26, 25));
}

#[test]
fn l18_map_writes_live_values_then_restores() {
    let (mut a, mut c) = map_ready();
    c.enter_map(&mut a, MapMode::Third);
    let saved = c.editor.body_map.saved;
    assert_eq!(
        (
            saved.pose_id,
            saved.editor_zoom,
            saved.figure_width_step,
            saved.figure_height_step,
            saved.head_order_frame
        ),
        (26, Zoom::Three, 5, 6, 2)
    );
    for (target, n) in [
        ("actor.figure", 25),
        ("actor.figure.pose", 3),
        ("actor.figure.pose.head.head", 4),
    ] {
        assert_eq!(stops(&a, target), [n]);
    }
    assert!(!c.blinking_attached);
    let local = encode_local_slot(&a, &c, Legacy).unwrap();
    let code = export_offline(&a, &c, Legacy).unwrap();
    c.return_from_map(&mut a, 1);
    assert_eq!(four(&a), [5, 6, 26, 2]);
    assert_eq!(c.editor.editor_zoom, Zoom::Three);
    assert_eq!(c.editor.body_map.mode, MapMode::Normal);
    assert!(c.blinking_attached);
    assert_eq!(wire_four(&local), [1, 1, 603, 4]);
    assert_eq!(wire_four(&code), [1, 1, 603, 4]);
    assert_eq!(
        wire_four(&encode_local_slot(&a, &c, Legacy).unwrap()),
        [5, 6, 26, 2]
    );
}
#[test]
fn l19_return_uses_mode_not_old_backup_or_page() {
    for page in [0, 2] {
        let (mut a, mut c) = map_ready();
        c.editor.posture_mode = Flag::Two;
        c.enter_map(&mut a, MapMode::Third);
        c.return_from_map(&mut a, page);
        assert_eq!(c.customizer_open, page > 0);
        assert_eq!(c.editor.posture_mode, Flag::One);
        assert_eq!(four(&a), [5, 6, 26, 2]);
        a.character[PoseId] = 80;
        c.return_from_map(&mut a, page);
        assert_eq!(a.character[PoseId], 80);
    }
}
#[test]
fn l20_pose_change_is_not_a_return() {
    let (mut a, mut c) = map_ready();
    c.enter_map(&mut a, MapMode::Third);
    a.character[PoseId] = 51;
    c.update_scope = Flag::Two;
    c.tick_editor(&mut a);
    assert_eq!(four(&a), [1, 1, 51, 4]);
    assert_eq!(c.editor.body_map.mode, MapMode::Third);
    c.return_from_map(&mut a, 1);
    assert_eq!(four(&a), [5, 6, 26, 2]);
    let mut v = base();
    v[16] = "603".into();
    let old = c.editor.body_map;
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(c.editor.body_map, old);
}
#[test]
fn l21_full_hair_and_undo_do_not_pop_backup() {
    let (mut a, mut c) = map_ready();
    let mut v = base();
    v[16] = "52".into();
    v[20] = "3".into();
    v[43] = "45".into();
    c.enter_map(&mut a, MapMode::Third);
    let undo = export_offline(&a, &c, Legacy).unwrap();
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(
        (
            a.character[PoseId],
            a.character[HeadOrderFrame],
            a.legacy_pet_shadow
        ),
        (52, 4, Some(3))
    );
    import_direct(&mut a, &undo, Legacy, Hair, One).unwrap();
    assert_eq!(a.character[PoseId], 52);
    c.return_from_map(&mut a, 1);
    assert_eq!(four(&a), [5, 6, 26, 2]);
    assert_eq!(a.character[ShirtId], 45);
    c.enter_map(&mut a, MapMode::Third);
    import_direct(&mut a, &undo, Legacy, Full, One).unwrap();
    assert_eq!(c.editor.body_map.mode, MapMode::Third);
    assert_eq!(a.legacy_pet_shadow, Some(4));
}
#[test]
fn l22_close_ui_vs_close_and_save() {
    let mut g = mapped_game();
    let mut d = SaveData::new();
    g.editor_event(EditorEvent::CloseUi, &mut d, Legacy)
        .unwrap();
    assert!(d.is_empty());
    assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 4]);
    g.editor_event(EditorEvent::CloseCustomizer, &mut d, Legacy)
        .unwrap();
    assert_eq!(wire_four(text(&d, "charstring1")), [1, 1, 603, 1]);
    assert_eq!(g.context.editor.body_map.mode, MapMode::Third);
}
#[test]
fn l23_map_registers_are_global() {
    let mut g = mapped_game();
    g.select(slot(2), Legacy).unwrap();
    let (c, a) = g.active_parts().unwrap();
    c.return_from_map(a, 1);
    assert_eq!(four(a), [5, 6, 26, 2]);
    assert_eq!(c.editor.editor_zoom, Zoom::Three);
    assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 4]);
}
#[test]
fn l24_navigation_does_not_restore() {
    for event in [
        EditorEvent::LeaveHome,
        EditorEvent::Studio,
        EditorEvent::StudioAndSave,
    ] {
        let mut g = mapped_game();
        let mut d = SaveData::new();
        g.editor_event(event, &mut d, Legacy).unwrap();
        assert_eq!(!d.is_empty(), event == EditorEvent::StudioAndSave);
        assert_eq!(
            g.actor(slot(1)).character[HeadOrderFrame],
            if event == EditorEvent::LeaveHome {
                4
            } else {
                1
            }
        );
        assert_eq!(g.context.editor.body_map.mode, MapMode::Third);
        g.editor_event(EditorEvent::EnterHome, &mut d, Legacy)
            .unwrap();
        assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 1]);
        assert_eq!(g.context.editor.body_map, BodyMap::default());
    }
    let mut g = mapped_game();
    g.apply_scene(1, Legacy).unwrap();
    assert_eq!(g.context.editor.body_map.mode, MapMode::Third);
    assert_eq!(g.actor(slot(1)).character[HeadOrderFrame], 4);
}
#[test]
fn l25_lifecycle_no_write_restart_from_supplied_data() {
    let i = init();
    let mut g = mapped_game();
    let captured = saved(&g, Legacy);
    let mut d = SaveData::new();
    let previous = g.context.clone();
    for event in [
        EditorEvent::Pause,
        EditorEvent::Resume,
        EditorEvent::Back,
        EditorEvent::MenuKey,
    ] {
        g.editor_event(event, &mut d, Legacy).unwrap();
        assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 4]);
        assert_eq!(g.context, previous);
        assert!(d.is_empty());
    }
    i.load_into(&mut g, &captured, Legacy, Reload::Normal)
        .unwrap();
    assert_eq!(g.context.editor.body_map.mode, MapMode::Normal);
    assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 4]);
    g.editor_event(EditorEvent::EnterHome, &mut d, Legacy)
        .unwrap();
    assert_eq!(four(g.actor(slot(1))), [1, 1, 603, 1]);
}
#[test]
fn l26_png_shares_zoom_and_overwrites_map_registers() {
    let (mut a, mut c) = map_ready();
    c.begin_png(&mut a);
    assert_eq!(c.editor.editor_zoom, Zoom::Png);
    c.finish_png(&mut a, 0);
    assert_eq!(c.editor.editor_zoom, Zoom::Three);
    assert_eq!(four(&a), [5, 6, 26, 2]);
    c.enter_map(&mut a, MapMode::Third);
    c.begin_png(&mut a);
    let s = c.editor.body_map.saved;
    assert_eq!(
        (
            s.pose_id,
            s.editor_zoom,
            s.figure_width_step,
            s.figure_height_step,
            s.head_order_frame
        ),
        (603, Zoom::Png, 1, 1, 4)
    );
    c.finish_png(&mut a, 0);
    assert_eq!(four(&a), [1, 1, 603, 4]);
    assert_eq!(c.editor.editor_zoom, Zoom::Png);
}
#[test]
fn l27_other_maps_leave_order_unchanged() {
    for (m, p) in [(MapMode::First, 601), (MapMode::Second, 602)] {
        let (mut a, mut c) = map_ready();
        c.enter_map(&mut a, m);
        assert_eq!(four(&a), [1, 1, p, 2]);
        assert_eq!(c.editor.editor_zoom, Zoom::Map);
        c.return_from_map(&mut a, 1);
        assert_eq!(four(&a), [5, 6, 26, 2]);
        let backup = c.editor.body_map.saved;
        c.enter_map(&mut a, MapMode::Normal);
        assert_eq!(c.editor.body_map.saved, backup);
        assert_eq!(four(&a), [5, 6, 26, 2]);
    }
}
#[test]
fn l28_shirt_request_not_clamped_to_short_layer() {
    let mut a = actor();
    let mut c = context();
    for prev in [2, 19] {
        a.character[ShirtId] = prev;
        c.tick_editor(&mut a);
        for n in [66, 67, 97, 98] {
            a.character[ShirtId] = n;
            c.tick_editor(&mut a);
            assert!(a.state(&c, View::Editor).is_ok());
            for target in [
                "actor.figure.pose.torso.shirt",
                "actor.figure.pose.waist.shirt",
            ] {
                assert_eq!(stops(&a, target), [i64::from(n)]);
            }
        }
    }
    assert_eq!(button_range(ShirtId), Some((1, 97)));
}
#[test]
fn l29_out_of_range_pose_retains_previous_bank() {
    for (p, inner) in [(26, 579), (1, 604)] {
        let mut a = actor();
        let mut c = context();
        a.character[PoseId] = p;
        c.update_scope = Flag::Two;
        c.tick_editor(&mut a);
        a.character[PoseId] = 604;
        c.update_scope = Flag::Two;
        c.tick_editor(&mut a);
        assert!(stops(&a, "actor.figure").is_empty());
        assert_eq!(stops(&a, "actor.figure.pose"), [inner]);
    }
    assert_eq!(button_range(PoseId), Some((1, 600)));
}
#[test]
fn l30_highlight_zero_and_homonymous_prop() {
    let mut a = actor();
    let mut c = context();
    a.studio.actor_presence = 2;
    a.character[NearPropId] = 288;
    let target = "actor.figure.pose.head.head.fronthair.fronthair.fronthair.c3";
    for k in [0, 5] {
        a.character[HairHighlightFrame] = k;
        c.tick_editor(&mut a);
        assert_eq!(a.highlight_visible(), k != 0);
        assert_eq!(stops(&a, target), if k == 0 { vec![] } else { vec![5] });
        c.tick_studio(std::slice::from_mut(&mut a));
        assert_eq!(stops(&a, target), [i64::from(k)]);
        assert_eq!(stops(&a, "actor.figure.pose.nearProp.weapon"), [288]);
    }
}
#[test]
fn l31_local_and_offline_map_load_before_sanitation() {
    let (mut a, mut ctx) = map_ready();
    ctx.enter_map(&mut a, MapMode::Third);
    let local = encode_local_slot(&a, &ctx, Legacy).unwrap();
    let code = export_offline(&a, &ctx, Legacy).unwrap();
    let mut l = actor();
    let mut o = Actor::new(slot(2), seed());
    l.character[HeadOrderFrame] = 3;
    o.character[HeadOrderFrame] = 3;
    decode_local_slot(&mut l, &local, Legacy).unwrap();
    import_direct(&mut o, &code, Legacy, Full, One).unwrap();
    assert_eq!(
        (
            l.character[PoseId],
            l.character[HeadOrderFrame],
            l.legacy_pet_shadow
        ),
        (603, 4, None)
    );
    assert_eq!(
        (
            o.character[PoseId],
            o.character[HeadOrderFrame],
            o.legacy_pet_shadow
        ),
        (603, 3, Some(4))
    );
    for (x, y) in local.split('|').skip(279).zip(code.split('|').skip(279)) {
        assert_eq!(x.strip_prefix("0x"), Some(y));
    }
}
#[test]
fn l32_requested_frames_are_exclusive_ordered_and_not_observations() {
    let mut a = actor();
    assert!(a.frame_requests.is_empty());
    let t = "actor.figure.pose.wings";
    for label in ["ani0", "2", "ani01", "ani-0"] {
        assert!(FrameRequest::new(t, FrameAction::PlayLabel(label.into())).is_err());
    }
    assert!(FrameRequest::new("unmapped", FrameAction::StopAt(0)).is_err());
    assert!(FrameRequest::new("actor", FrameAction::PlayLabel("ani2".into())).is_err());
    for action in [
        FrameAction::PlayLabel("ani2".into()),
        FrameAction::StopAt(0),
    ] {
        a.frame_requests.push(FrameRequest::new(t, action).unwrap());
    }
    let s = a.state(&context(), View::Editor).unwrap();
    assert_eq!(s.frame_requests, a.frame_requests);
    assert_eq!(
        s.frame_requests[0].action(),
        &FrameAction::PlayLabel("ani2".into())
    );
    assert_eq!(stops(&a, t), [0]);
}

#[test]
fn l52_all_ten_slots_round_trip_in_wire_order() {
    let initial = init();
    let mut g = initial.game();
    g.first_time = 2;
    g.selection = 8;
    let mut expected = Vec::new();
    for n in 1..=10 {
        let a = g.actor_mut(slot(n));
        let mut v = Vec::new();
        for (i, &f) in TextField::ALL.iter().enumerate() {
            let s = format!("S{n}T{i}");
            a.character[f] = Some(s.clone());
            v.push(s);
        }
        for (i, &f) in NumberField::ALL.iter().enumerate() {
            let x = n * 1000 + 10 + i as i32;
            a.character[f] = x;
            v.push(x.to_string());
        }
        for (i, &f) in ColorField::ALL.iter().enumerate() {
            let s = format!("0x{:06X}", n * 1000 + 279 + i as i32);
            a.character[f] = Some(s.clone());
            v.push(s);
        }
        expected.push(v);
    }
    for m in [Legacy, Strict] {
        let data = saved(&g, m);
        let mut loaded = initial.game();
        assert_eq!(
            initial
                .load_into(&mut loaded, &data, m, Reload::Normal)
                .unwrap(),
            LoadStatus::Loaded
        );
        for n in 1..=10 {
            let s = text(&data, &format!("charstring{n}"));
            assert_eq!(s.matches('|').count(), 444);
            assert_eq!(s.split('|').collect::<Vec<_>>(), expected[n as usize - 1]);
            assert_eq!(loaded.actor(slot(n)).character, g.actor(slot(n)).character);
            assert_eq!(loaded.actor(slot(n)).legacy_pet_shadow, None);
        }
        assert_eq!(loaded.selection, 8);
    }
}
#[test]
fn l53_gate_missing_key_short_string_and_partial_legacy_load() {
    let i = init();
    let mut g = i.game();
    g.actor_mut(slot(1)).character[DisplayName] = Some("changed".into());
    let mut data = saved(&g, Legacy);
    data.remove("firsttime");
    assert_eq!(
        i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap(),
        LoadStatus::Initialized
    );
    assert_ne!(
        g.actor(slot(1)).character[DisplayName].as_deref(),
        Some("changed")
    );
    data.insert("firsttime".into(), DataValue::Text("2".into()));
    let second = data.remove("charstring2").unwrap();
    let e = i
        .load_into(&mut g, &data, Legacy, Reload::Normal)
        .unwrap_err();
    assert_eq!((e.key.as_str(), e.slot), ("charstring2", Some(2)));
    assert_eq!(
        g.actor(slot(1)).character[DisplayName].as_deref(),
        Some("changed")
    );
    data.insert("charstring2".into(), second);
    data.insert("charstring1".into(), DataValue::Text("A".into()));
    let prev = g.actor(slot(1)).clone();
    assert!(i.load_into(&mut g, &data, Strict, Reload::Normal).is_err());
    assert_eq!(&prev, g.actor(slot(1)));
    i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap();
    let a = g.actor_mut(slot(1));
    assert_eq!(a.character[DisplayName].as_deref(), Some("A"));
    assert_eq!(a.character[AgeText], None);
    assert_eq!(a.character[PoseId], 0);
    assert_eq!(a.character[ColorField::SkinRgb1], None);
    assert!(a.state(&context(), View::Editor).is_err());
    decode_local_slot(a, "", Legacy).unwrap();
    assert_eq!(a.character[DisplayName].as_deref(), Some(""));
    data.insert("charstring1".into(), DataValue::Number(42.));
    i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap();
    assert_eq!(
        g.actor(slot(1)).character[DisplayName].as_deref(),
        Some("42")
    );
}
#[test]
fn l54_all_reserve_pairs_written_vs_recovered() {
    let initial = init();
    let defaults = initial.game();
    let mut g = initial.game();
    for (j, r) in g.reserves.iter_mut().enumerate() {
        let n = j + 1;
        let mut tokens = base();
        tokens[0] = format!("C{n}");
        tokens[1] = format!("birthday{n}");
        *r = Reserve {
            label: Some(format!("R{n}")),
            code: Some(join(&tokens)),
        };
    }
    let data = saved(&g, Legacy);
    for m in [Legacy, Strict] {
        let mut loaded = initial.game();
        initial
            .load_into(&mut loaded, &data, m, Reload::Normal)
            .unwrap();
        let output = saved(&loaded, m);
        for j in 0..90 {
            let gap = m == Legacy && (j == 5 || (59..=68).contains(&j));
            assert_eq!(
                loaded.reserves[j],
                if gap {
                    defaults.reserves[j].clone()
                } else {
                    g.reserves[j].clone()
                }
            );
        }
        for (key, sep) in [("extranamestring", '|'), ("extraslotstring", '¦')] {
            let out = text(&output, key);
            assert_eq!(out.split(sep).count(), 90);
            assert_eq!(
                out.split(sep)
                    .zip(text(&data, key).split(sep))
                    .filter(|(a, b)| a != b)
                    .count(),
                if m == Legacy { 11 } else { 0 }
            );
        }
        initial
            .load_into(&mut loaded, &data, m, Reload::Special)
            .unwrap();
        assert_eq!(loaded.reserves, defaults.reserves);
    }
}
#[test]
fn l55_unescaped_main_and_nested_delimiters() {
    let i = init();
    let mut g = i.game();
    let a = g.actor_mut(slot(1));
    a.character[DisplayName] = Some("A|B".into());
    a.character[BirthdayText] = Some("C".into());
    let mut v = base();
    v[3] = "P¦Q".into();
    let code = join(&v);
    g.reserves[0].code = Some(code.clone());
    let mut before = SaveData::new();
    before.insert("unrelated".into(), DataValue::Number(123.));
    let mut output = before.clone();
    assert!(g.save_into(&mut output, Strict).is_err());
    assert_eq!(output, before);
    let data = saved(&g, Legacy);
    let last = text(&data, "charstring1").split('|').nth(444).unwrap();
    i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap();
    let c = &g.actor(slot(1)).character;
    assert_eq!(
        [DisplayName, BirthdayText, AgeText].map(|f| c[f].as_deref()),
        [Some("A"), Some("B"), Some("C")]
    );
    assert_eq!(c[ColorField::Effect2TintRgb].as_deref(), Some(last));
    let (left, right) = code.split_once('¦').unwrap();
    assert_eq!(g.reserves[0].code.as_deref(), Some(left));
    assert_eq!(g.reserves[1].code.as_deref(), Some(right));
    assert_eq!(g.reserves[1].label.as_deref(), Some("Default2"));
}
#[test]
fn l56_sanitize_selected_slot_only() {
    let i = init();
    let mut g = i.game();
    for n in [1, 2] {
        let c = &mut g.actor_mut(slot(n)).character;
        c[PoseId] = 603;
        c[HeadOrderFrame] = 9;
        c[Eye1Rotation] = 42;
        c[Eye2Rotation] = 1;
        for (f, s) in [
            (ColorField::Effect2TintRgb, "undefined"),
            (ColorField::SkinRgb1, "0xFFDBEF"),
            (ColorField::ShirtRgb1, "0x352E2B"),
        ] {
            c[f] = Some(s.into());
        }
    }
    let data = saved(&g, Legacy);
    let first = g.actor(slot(1)).character.clone();
    let old = g.actor(slot(2)).character.clone();
    i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap();
    assert_eq!(&first, &g.actor(slot(1)).character);
    assert!(g.sanitize_active(Strict).is_err());
    assert_eq!(&first, &g.actor(slot(1)).character);
    assert!(g.sanitize_active(Legacy).unwrap());
    let c = &g.actor(slot(1)).character;
    assert_eq!(
        [PoseId, HeadOrderFrame, Eye1Rotation, Eye2Rotation].map(|f| c[f]),
        [603, 1, 0, 1]
    );
    assert_eq!(c[ColorField::Effect2TintRgb].as_deref(), Some("0x020202"));
    assert_eq!(c[ColorField::SkinRgb1].as_deref(), Some("0xFFDBEF"));
    assert_eq!(c[ColorField::ShirtRgb1].as_deref(), Some("0x020202"));
    assert_eq!(old, g.actor(slot(2)).character);
}
#[test]
fn l57_scene_placement_and_separate_snapshot() {
    let i = init();
    let mut g = i.game();
    let a = g.actor_mut(slot(3));
    a.studio.scene_x = -7.75;
    a.studio.scene_y = 8.5;
    a.studio.chat_text = Some("only in scene".into());
    a.character[HeadOrderFrame] = 2;
    a.character[PoseId] = 52;
    assert!(g.save_into(&mut SaveData::new(), Strict).is_err());
    g.capture_scene(15, Legacy).unwrap();
    let d = saved(&g, Legacy);
    assert_eq!(text(&d, "scenestring").split('|').nth(65), Some("-7.75"));
    assert_eq!(
        text(&d, "extrascenestring")
            .split('¦')
            .nth(14)
            .unwrap()
            .split('|')
            .nth(1065),
        Some("52")
    );
    i.load_into(&mut g, &d, Legacy, Reload::Normal).unwrap();
    let a = g.actor_mut(slot(3));
    assert_eq!((a.studio.scene_x, a.studio.scene_y), (-7., 8.));
    a.character[PoseId] = 53;
    a.character[HeadOrderFrame] = 3;
    a.studio.scene_x = 123.;
    let code = export_offline(a, &context(), Legacy).unwrap();
    assert!(!code.contains("only in scene"));
    g.apply_scene(15, Legacy).unwrap();
    let a = g.actor(slot(3));
    assert_eq!(
        (
            a.character[PoseId],
            a.character[HeadOrderFrame],
            a.studio.scene_x
        ),
        (52, 3, -7.)
    );
}
#[test]
fn l58_all_offline_tokens_and_full_round_trip() {
    let v = base();
    let code = join(&v);
    let mut a = actor();
    a.character[HeadOrderFrame] = 2;
    pasted(&mut a, &v, One).unwrap();
    let c = context();
    assert_eq!(
        export_offline(&a, &c, Legacy)
            .unwrap()
            .split('|')
            .collect::<Vec<_>>(),
        v
    );
    let local = encode_local_slot(&a, &c, Legacy).unwrap();
    let expected: Vec<_> = v
        .iter()
        .enumerate()
        .map(|(i, s)| {
            if i >= 279 {
                format!("0x{s}")
            } else {
                s.clone()
            }
        })
        .collect();
    assert_eq!(local.split('|').collect::<Vec<_>>(), expected);
    let mut b = Actor::new(slot(2), seed());
    b.character[HeadOrderFrame] = 2;
    import_pasted(&mut b, &code, Legacy, One, str::to_owned).unwrap();
    assert_eq!(a.character, b.character);
    assert_eq!(b.legacy_pet_shadow, Some(2));
    assert_eq!(export_offline(&b, &c, Legacy).unwrap(), code);
}
#[test]
fn l59_index_20_is_not_216() {
    let mut v = base();
    v[20] = "3".into();
    let mut a = actor();
    a.legacy_pet_shadow = Some(8);
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(
        (
            a.character[HeadOrderFrame],
            a.legacy_pet_shadow,
            a.character[EquippedPetShadowId]
        ),
        (1, Some(3), 216)
    );
    assert_eq!(
        export_offline(&a, &context(), Legacy)
            .unwrap()
            .split('|')
            .nth(20),
        Some("1")
    );
    let mut b = actor();
    b.legacy_pet_shadow = Some(8);
    import_pasted(&mut b, &join(&v), Strict, One, str::to_owned).unwrap();
    assert_eq!(
        (b.character[HeadOrderFrame], b.legacy_pet_shadow),
        (3, Some(8))
    );
    let local = encode_local_slot(&b, &context(), Strict).unwrap();
    decode_local_slot(&mut a, &local, Legacy).unwrap();
    assert_eq!(
        (a.character[HeadOrderFrame], a.legacy_pet_shadow),
        (3, Some(3))
    );
}
#[test]
fn l60_text_preserved_ui_filter_and_editor_lengths_are_separate() {
    let mut v = base();
    v[0] = "  name  ".into();
    v[3] = "Ñandú ¦ \"A\"".into();
    let mut a = actor();
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(a.character[Biography].as_deref(), Some(v[3].as_str()));
    assert_eq!(a.character[DisplayName].as_deref(), Some("  name  "));
    assert!(export_offline(&a, &context(), Strict).is_err());
    for name in ["A|B", "X***Y", "blocked"] {
        v[0] = name.into();
        let source = join(&v);
        assert_eq!(
            source.matches('|').count(),
            if name == "A|B" { 445 } else { 444 }
        );
        let prev = a.clone();
        assert!(import_pasted(&mut a, &source, Legacy, One, |s| s
            .replace("blocked", "*******"))
        .is_err());
        assert_eq!(a, prev);
    }
    v[0] = "X".repeat(25);
    assert!(check_profile_input(DisplayName, &v[0], str::to_owned).is_err());
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(a.character[DisplayName].as_ref().unwrap().len(), 25);
    assert!(check_profile_input(Biography, "A¦B", str::to_owned).is_err());
    assert!(check_profile_input(AgeText, "12345", str::to_owned).is_ok());
    import_pasted(&mut a, &join(&v), Legacy, One, |s| s.replace('X', "Y")).unwrap();
    assert_eq!(a.character[DisplayName].as_deref(), Some(v[0].as_str()));
}
#[test]
fn l61_missing_last_rgb_vs_empty() {
    let mut v = base();
    v.pop();
    let short = join(&v);
    for (s, count, rgb) in [
        (short.clone(), 443, "0xundefined"),
        (short + "|", 444, "0x"),
    ] {
        let mut a = actor();
        let old = a.clone();
        assert_eq!(s.matches('|').count(), count);
        assert!(import_pasted(&mut a, &s, Legacy, One, str::to_owned).is_err());
        assert_eq!(a, old);
        assert!(import_direct(&mut a, &s, Strict, Full, One).is_err());
        assert_eq!(a, old);
        import_direct(&mut a, &s, Legacy, Full, One).unwrap();
        assert_eq!(
            a.character[ColorField::Effect2TintRgb].as_deref(),
            Some(rgb)
        );
    }
}
#[test]
fn l62_extra_offline_token() {
    let s = join(&base());
    let extra = s.clone() + "|COLA";
    let mut a = actor();
    let mut b = a.clone();
    assert!(import_pasted(&mut a, &extra, Legacy, One, str::to_owned).is_err());
    assert_eq!(a, b);
    import_direct(&mut a, &extra, Legacy, Full, One).unwrap();
    import_direct(&mut b, &s, Legacy, Full, One).unwrap();
    assert_eq!(a, b);
}
#[test]
fn l63_legacy_int32_and_strict_errors() {
    let mut v = base();
    for (i, s) in [
        (0, ""),
        (43, ""),
        (44, "texto"),
        (107, "-3.9"),
        (108, "2147483648"),
        (16, "604"),
        (224, "9"),
    ] {
        v[i] = s.into();
    }
    let mut a = actor();
    let old = a.clone();
    let e = import_pasted(&mut a, &join(&v), Strict, One, str::to_owned).unwrap_err();
    assert_eq!(e.index, Some(43));
    assert_eq!(a, old);
    pasted(&mut a, &v, One).unwrap();
    assert_eq!(a.character[DisplayName].as_deref(), Some(""));
    assert_eq!(
        [
            ShirtId,
            JacketId,
            Eye1OffsetX,
            Eye1OffsetY,
            PoseId,
            ShowFace
        ]
        .map(|f| a.character[f]),
        [0, 0, -3, i32::MIN, 604, 9]
    );
    for (s, n) in [
        ("4294967297", 1),
        ("-4294967297", -1),
        (" 0xFFFFFFFF ", -1),
        ("1e20", 1661992960),
        ("NaN", 0),
    ] {
        v[43] = s.into();
        pasted(&mut a, &v, One).unwrap();
        assert_eq!(a.character[ShirtId], n);
    }
}
#[test]
fn l64_palette_checked_even_if_colors_disabled() {
    let mut v = base();
    let mut a = actor();
    let old = a.clone();
    for s in ["ffffff", "123456", "0xFFFFFF", "", " FFFFFF"] {
        v[444] = s.into();
        assert_eq!(pasted(&mut a, &v, Two).unwrap_err().index, Some(444));
        assert_eq!(a, old);
    }
    v[444] = "FFFFFF".into();
    pasted(&mut a, &v, Two).unwrap();
    assert_eq!(
        a.character[ColorField::Effect2TintRgb],
        old.character[ColorField::Effect2TintRgb]
    );
    v[444] = "123456".into();
    import_direct(&mut a, &join(&v), Strict, Full, One).unwrap();
    assert_eq!(
        a.character[ColorField::Effect2TintRgb].as_deref(),
        Some("0x123456")
    );
}
#[test]
fn l65_partial_masks_all_445_positions() {
    let v = base();
    let c = context();
    for choice in [Clothes, Hair, Colors, Full] {
        for colors in [One, Two, Three] {
            let mut a = actor();
            let orig = export_offline(&a, &c, Legacy).unwrap();
            let mut want: Vec<_> = orig.split('|').map(String::from).collect();
            let ranges: &[(usize, usize)] = match (choice, colors) {
                (Clothes, One) => &[(43, 66), (192, 201), (346, 411)],
                (Clothes, _) => &[(43, 66), (192, 201)],
                (Hair, One) => &[(22, 26), (204, 215), (281, 297)],
                (Hair, _) => &[(22, 26), (204, 215)],
                (Colors, Two) => &[],
                (Colors, _) => &[(281, 444)],
                (Full, Two) => &[(0, 19), (21, 278)],
                (Full, _) => &[(0, 19), (21, 444)],
            };
            for &(lo, hi) in ranges {
                want[lo..=hi].clone_from_slice(&v[lo..=hi]);
            }
            import_direct(&mut a, &join(&v), Legacy, choice, colors).unwrap();
            assert_eq!(export_offline(&a, &c, Legacy).unwrap(), join(&want));
        }
    }
}
#[test]
fn l66_map_serialization_strict_deferral_vs_live_writes() {
    let (mut a, mut ctx) = map_ready();
    a.character[PoseId] = 52;
    ctx.enter_map(&mut a, MapMode::Third);
    let code = export_offline(&a, &ctx, Legacy).unwrap();
    let local = encode_local_slot(&a, &ctx, Legacy).unwrap();
    assert!(export_offline(&a, &ctx, Strict).is_err());
    assert!(encode_local_slot(&a, &ctx, Strict).is_err());
    let mut b = actor();
    b.character[HeadOrderFrame] = 3;
    import_direct(&mut b, &code, Legacy, Full, One).unwrap();
    assert_eq!(
        (
            b.character[PoseId],
            b.character[HeadOrderFrame],
            b.legacy_pet_shadow
        ),
        (603, 3, Some(4))
    );
    ctx.return_from_map(&mut a, 0);
    assert_eq!(four(&a), [5, 6, 52, 2]);
    assert!(export_offline(&a, &ctx, Strict).is_ok());
    assert_eq!(wire_four(&code), [1, 1, 603, 4]);
    assert_eq!(wire_four(&local), [1, 1, 603, 4]);
    let mut g = mapped_game();
    assert!(g.sanitize_active(Strict).is_err());
    assert_eq!(g.actor(slot(1)).character[HeadOrderFrame], 4);
    let mut d = SaveData::new();
    g.editor_event(EditorEvent::CloseCustomizer, &mut d, Legacy)
        .unwrap();
    assert_eq!(wire_four(text(&d, "charstring1")), [1, 1, 603, 1]);
}

#[test]
fn strict_failure_preserves_prior_save_and_unknown_keys() {
    let i = init();
    let mut g = i.game();
    let mut data = SaveData::new();
    data.insert("unrelated".into(), DataValue::Text("opaque".into()));
    g.save_into(&mut data, Strict).unwrap();
    let before = data.clone();
    g.reserves[89].code = Some("broken".into());
    let err = g.save_into(&mut data, Strict).unwrap_err();
    assert_eq!((err.slot, err.key.as_str()), (Some(90), "extraslotstring"));
    assert_eq!(data, before);
    let mut main: Vec<_> = text(&data, "mainstring")
        .split('|')
        .map(str::to_owned)
        .collect();
    main[0] = "1".into();
    main[7] = "opaque7".into();
    main[9] = "99".into();
    data.insert("mainstring".into(), DataValue::Text(join(&main)));
    assert!(i.load_into(&mut g, &data, Strict, Reload::Normal).is_err());
    i.load_into(&mut g, &data, Legacy, Reload::Normal).unwrap();
    assert_eq!((g.first_time, g.selection), (1, 99));
    assert!(g.sanitize_active(Legacy).is_err());
    assert_eq!(
        text(&saved(&g, Legacy), "mainstring").split('|').nth(7),
        Some("opaque7")
    );
}
#[test]
fn reserve_exchange_is_direct_and_metadata_is_independent() {
    let i = init();
    let mut g = i.game();
    let mut v = base();
    v[0] = "X***Y".into();
    v[20] = "3".into();
    v[444] = "123456".into();
    g.reserves[89] = Reserve {
        label: Some("not the code name".into()),
        code: Some(join(&v)),
    };
    let old = export_offline(g.actor(slot(1)), &g.context, Legacy).unwrap();
    g.use_reserve(90, true, Full, One, Legacy).unwrap();
    assert_eq!(g.reserves[89].code.as_deref(), Some(old.as_str()));
    assert_eq!(g.reserves[89].label.as_deref(), old.split('|').next());
    let a = g.actor(slot(1));
    assert_eq!(a.character[DisplayName].as_deref(), Some("X***Y"));
    assert_eq!(
        a.character[ColorField::Effect2TintRgb].as_deref(),
        Some("0x123456")
    );
    assert_eq!(a.legacy_pet_shadow, Some(3));
    let pair = g.reserves[89].clone();
    g.use_reserve(90, false, Full, One, Legacy).unwrap();
    assert_eq!(pair, g.reserves[89]);
    assert_eq!(g.actor(slot(1)).character[DisplayName], pair.label);
}
#[test]
fn typed_projection_keeps_passes_and_initial_defaults_distinct() {
    let mut c = context();
    let mut a = actor();
    let b = Actor::new(slot(2), BlinkSeed::new(48).unwrap());
    let first = a.state(&c, View::Editor).unwrap();
    let second = b.state(&c, View::Studio).unwrap();
    assert_eq!(
        (
            first.character[BlinkSpeedStep],
            second.character[BlinkSpeedStep]
        ),
        (0, 1)
    );
    assert_eq!((first.studio.scene_y, second.studio.scene_y), (414., 436.));
    assert_eq!(first.runtime.legacy_pet_shadow, None);
    assert!(
        matches!(first.runtime.pass,Pass::Editor(e) if e.blink_countdown==31 && e.pose_bank_offset()==0)
    );
    assert!(
        matches!(second.runtime.pass,Pass::Studio(s) if s.studio_blink_countdown==48 && s.studio_bank_offset()==1)
    );
    a.character[HeadHeightStep] = 11;
    c.tick_editor(&mut a);
    c.set_tint_step(3).unwrap();
    assert!(c.set_tint_step(21).is_err());
    let s = a.state(&c, View::Editor).unwrap();
    assert_eq!(
        (s.runtime.tint_strength, s.runtime.emote_height_offset),
        (0.15, 118)
    );
    assert!(Rgb::parse("0xffEe00").is_ok());
    assert!(Rgb::parse("FFEE00").is_err());
    assert!(SlotId::new(11).is_err());
    assert!(BlinkSeed::new(50).is_err());
}
