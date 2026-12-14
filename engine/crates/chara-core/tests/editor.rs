use chara_core::*;
use std::collections::BTreeSet;
use FieldValue::{Integer, Text};

fn name(s: &str) -> Field {
    Field::from_name(s).unwrap()
}

fn timer(e: &EditorSession) -> i32 {
    let Pass::Editor(pass) = e.state(e.active_slot()).unwrap().runtime.pass else {
        unreachable!()
    };
    pass.blink_countdown
}

#[test]
fn blink_counts_after_decrement_and_rearms_reproducibly_only_for_documented_speeds() {
    let targets = AnimationReceivers {
        eyes_visible: true,
        ..Default::default()
    };
    for (speed, min) in [(1, 50), (2, 40), (3, 30), (4, 20), (5, 10), (6, 5), (7, 0)] {
        let mut e = EditorSession::default();
        let code = e.export_offline_code(0).unwrap();
        let mut tokens: Vec<_> = code.split('|').collect();
        let speed_text = speed.to_string();
        tokens[103] = &speed_text;
        e.import_offline_code(0, &tokens.join("|"), ImportChoice::Full, ColorChoice::One)
            .unwrap();
        let mut runs = vec![];
        for _ in 0..2 {
            e.reset_animation(BlinkSeed::new(31).unwrap());
            assert!(!e.advance_animation_ticks(28, &targets));
            assert_eq!(timer(&e), 3);
            assert!(e.advance_animation_ticks(1, &targets) && e.animation_phase().eyes_closed);
            assert!(!e.advance_animation_ticks(1, &targets) && e.animation_phase().eyes_closed);
            assert!(e.advance_animation_ticks(1, &targets) && !e.animation_phase().eyes_closed);
            let mut counters = vec![timer(&e)];
            if min != 0 {
                for _ in 0..20 {
                    let n = timer(&e);
                    assert!((min..6 * min).contains(&n));
                    assert!(!e.advance_animation_ticks(n as u16, &targets));
                    counters.push(timer(&e));
                }
            } else {
                assert_eq!(timer(&e), 0);
                assert!(!e.advance_animation_ticks(4, &targets));
                assert_eq!(timer(&e), -4);
            }
            runs.push(counters);
        }
        assert_eq!(runs[0], runs[1]);
    }
}

#[test]
fn disabled_blink_freezes_closed_hidden_eyes_do_not_request_redraw() {
    let mut e = EditorSession::default();
    let targets = AnimationReceivers {
        eyes_visible: true,
        ..Default::default()
    };
    assert!(!e.advance_animation_ticks(44, &targets));
    assert_eq!(timer(&e), 25);
    e.set_field(0, name("blinkSpeedStep"), Integer(1)).unwrap();
    assert!(!e.advance_animation_ticks(23, &AnimationReceivers::default()));
    e.set_field(0, name("blinkSpeedStep"), Integer(0)).unwrap();
    assert!(!e.advance_animation_ticks(500, &targets));
    assert_eq!(timer(&e), 2);
    assert!(e.animation_phase().eyes_closed);
    e.set_field(0, name("blinkSpeedStep"), Integer(1)).unwrap();
    assert!(e.advance_animation_ticks(2, &targets));
}

#[test]
fn cancelled_edits_preserve_phase_successful_replacement_restarts_only_the_active_actor() {
    let mut e = EditorSession::default();
    let targets = AnimationReceivers {
        lengths: [308; 6],
        visible: [true; 6],
        eyes_visible: true,
    };
    let code = e.export_offline_code(0).unwrap();
    assert!(e.advance_animation_ticks(4, &targets));
    let phase = e.animation_phase();
    e.set_animation_paused(true);
    assert!(!e.advance_animation_ticks(50, &targets));
    e.set_active_slot(0).unwrap();
    e.set_field(9, name("poseId"), Integer(2)).unwrap();
    assert!(e.set_field(0, name("poseId"), Integer(-1)).is_err());
    assert!(e
        .import_offline_code(0, "bad", ImportChoice::Full, ColorChoice::One)
        .is_err());
    assert_eq!(e.animation_phase(), phase);
    e.set_animation_paused(false);
    for edit in 0..7 {
        assert!(e.advance_animation_ticks(3, &targets));
        match edit {
            0 => e.set_field(0, name("poseId"), Integer(2)).unwrap(),
            1 => e.set_field(0, name("capeAnimation"), Integer(2)).unwrap(),
            2 => e
                .import_offline_code(0, &code, ImportChoice::Full, ColorChoice::One)
                .unwrap(),
            3 => e.copy_slot(9, 0).unwrap(),
            4 => e.reset_slot(0).unwrap(),
            5 => e.set_active_slot(2).unwrap(),
            _ => e
                .import_save_payload(&e.export_save_payload().unwrap())
                .unwrap(),
        }
        assert_eq!(
            (e.animation_phase(), timer(&e)),
            (AnimationPhase::default(), 25)
        );
    }
}

#[test]
fn catalog_resolves_every_index_and_preserves_palette_order_and_exclusions() {
    let fields: Vec<_> = Field::catalog().collect();
    assert_eq!(fields.len(), 445);
    let mut e = EditorSession::default();
    for (i, &field) in fields.iter().enumerate() {
        assert_eq!(field.index(), i);
        assert_eq!(Field::from_index(i), Some(field));
        assert_eq!(Field::from_name(field.name()), Some(field));
        let value = match field {
            Field::Text(_) => Text("A".into()),
            Field::Color(_) => FieldValue::Rgb(Rgb::parse("0xB19A63").unwrap()),
            Field::Number(_) => Integer(field.bounds().0.unwrap_or(-42)),
        };
        e.set_field(1, field, value.clone()).unwrap();
        assert_eq!(e.get_field(1, field).unwrap(), value);
    }
    assert_eq!(
        (fields[43].original(), fields[43].bounds()),
        ("shirt", (Some(1), Some(97)))
    );
    assert_eq!(fields[55].bounds(), (Some(0), None));
    assert_eq!(fields[10].bounds(), (None, None));
    assert!(Field::from_index(usize::MAX).is_none());
    assert!(Field::from_name("shirt").is_none());
    let ui = BTreeSet::from(UI_PALETTE);
    let offline = BTreeSet::from(PALETTE);
    assert_eq!((ui.len(), offline.len()), (336, 334));
    assert!(offline.is_subset(&ui));
    assert_eq!((UI_PALETTE[264], UI_PALETTE[331]), ("B19A63", "352E2B"));
    assert_eq!(
        ui.difference(&offline).copied().collect::<Vec<_>>(),
        ["352E2B", "B19A63"]
    );
}

#[test]
fn edits_are_atomic_and_slot_identity_survives_copy_and_reset() {
    let mut e = EditorSession::default();
    let shirt = name("shirtId");
    let blink = name("blinkSpeedStep");
    e.set_active_slot(9).unwrap();
    e.set_field(9, shirt, Integer(97)).unwrap();
    for edits in [
        vec![(shirt, Integer(3)), (name("poseId"), Integer(601))],
        vec![(shirt, Integer(2)), (shirt, Integer(3))],
        vec![(shirt, Text("2".into()))],
        vec![(name("displayName"), Text("a|b".into()))],
    ] {
        assert!(e.set_fields(9, edits).is_err());
        assert_eq!(e.get_field(9, shirt).unwrap(), Integer(97));
    }
    e.copy_slot(9, 0).unwrap();
    assert_eq!(e.get_field(0, blink).unwrap(), Integer(1));
    assert_eq!(e.state(0).unwrap().slot_id.get(), 1);
    e.reset_slot(0).unwrap();
    assert_eq!(e.get_field(0, blink).unwrap(), Integer(0));
    assert_eq!(e.get_field(9, shirt).unwrap(), Integer(97));
    assert!(e.reset_slot(10).is_err());
    assert!(e.copy_slot(11, 0).is_err());
    assert!(e.set_active_slot(usize::MAX).is_err());
    assert_eq!(e.active_slot(), 9);
}

#[test]
fn catalog_is_not_a_paste_and_routes_the_shadow_without_changing_editor_policy() {
    for mode in [CompatMode::Legacy, CompatMode::Strict] {
        let mut e = EditorSession::default();
        e.mode = mode;
        let base = e.export_offline_code(1).unwrap();
        let mut fields: Vec<_> = base.split('|').collect();
        fields[0] = "***";
        fields[20] = "3";
        fields[346] = "123456";
        let code = fields.join("|");
        assert!(e
            .import_offline_code(1, &code, ImportChoice::Full, ColorChoice::One)
            .is_err());
        e.apply_club_preset(1, &code, ImportChoice::Full, ColorChoice::One)
            .unwrap();
        assert_eq!(e.state(1).unwrap().runtime.legacy_pet_shadow, Some(3));
        assert_eq!(e.get_field(1, name("headOrderFrame")).unwrap(), Integer(1));
        assert!(!e.code_applied(1).unwrap());
        fields[20] = "1";
        assert_eq!(e.export_offline_code(1).unwrap(), fields.join("|"));
        let before = e.export_save_payload().unwrap();
        fields[444] = "bad";
        assert!(e
            .apply_club_preset(1, &fields.join("|"), ImportChoice::Hair, ColorChoice::Two)
            .is_err());
        assert_eq!(e.export_save_payload().unwrap(), before);
        assert_eq!(e.mode, mode);
    }
}

#[test]
fn paste_validates_all_tokens_before_partial_assignment_in_both_modes() {
    let mut e = EditorSession::default();
    let base = e.export_offline_code(0).unwrap();
    let mut tokens: Vec<_> = base.split('|').collect();
    for (i, v) in [
        (0, "  Model"),
        (20, "3"),
        (22, "9"),
        (43, "2"),
        (281, "FFFFFF"),
        (346, "F0B088"),
    ] {
        tokens[i] = v;
    }
    let code = tokens.join("|");
    e.import_offline_code(0, &code, ImportChoice::Full, ColorChoice::One)
        .unwrap();
    assert_eq!(e.export_offline_code(0).unwrap(), code);
    e.import_offline_code(1, &code, ImportChoice::Clothes, ColorChoice::Two)
        .unwrap();
    assert_eq!(e.get_field(1, name("shirtId")).unwrap(), Integer(2));
    assert_ne!(
        e.state(1).unwrap().character[ColorField::ShirtRgb1].as_str(),
        "0xF0B088"
    );
    assert_ne!(e.get_field(1, name("frontHairId")).unwrap(), Integer(9));
    e.import_offline_code(1, &code, ImportChoice::Hair, ColorChoice::One)
        .unwrap();
    assert_eq!(e.get_field(1, name("frontHairId")).unwrap(), Integer(9));
    e.import_offline_code(1, &code, ImportChoice::Colors, ColorChoice::Three)
        .unwrap();
    assert_eq!(
        e.state(1).unwrap().character[ColorField::ShirtRgb1].as_str(),
        "0xF0B088"
    );
    for mode in [CompatMode::Strict, CompatMode::Legacy] {
        e.mode = mode;
        let before = e.export_save_payload().unwrap();
        for (i, v) in [(279, "B19A63"), (444, "352E2B"), (0, "***")] {
            let mut bad = tokens.clone();
            bad[i] = v;
            assert!(e
                .import_offline_code(1, &bad.join("|"), ImportChoice::Hair, ColorChoice::Two)
                .is_err());
            assert_eq!(e.export_save_payload().unwrap(), before);
        }
    }
}

#[test]
fn legacy_coercion_and_field_twenty_are_not_ui_range_checks() {
    let mut e = EditorSession::default();
    let base = e.export_offline_code(0).unwrap();
    let mut tokens: Vec<_> = base.split('|').collect();
    tokens[20] = "4";
    tokens[43] = "2.5";
    let code = tokens.join("|");
    assert_eq!(
        e.import_offline_code(0, &code, ImportChoice::Full, ColorChoice::One)
            .unwrap_err()
            .index,
        Some(43)
    );
    assert_eq!(e.export_offline_code(0).unwrap(), base);
    e.mode = CompatMode::Legacy;
    e.import_offline_code(0, &code, ImportChoice::Full, ColorChoice::One)
        .unwrap();
    assert_eq!(e.get_field(0, name("headOrderFrame")).unwrap(), Integer(1));
    assert_eq!(e.state(0).unwrap().runtime.legacy_pet_shadow, Some(4));
    assert_eq!(e.get_field(0, name("shirtId")).unwrap(), Integer(2));
    assert!(e.set_field(0, name("headOrderFrame"), Integer(4)).is_err());
    e.mode = CompatMode::Strict;
    tokens[43] = "98";
    e.import_offline_code(1, &tokens.join("|"), ImportChoice::Full, ColorChoice::One)
        .unwrap();
    assert_eq!(e.get_field(1, name("headOrderFrame")).unwrap(), Integer(4));
    assert_eq!(e.get_field(1, name("shirtId")).unwrap(), Integer(98));
}

#[test]
fn save_round_trips_ten_distinct_slots_scene_policy_and_auxiliary_state() {
    let mut e = EditorSession::default();
    e.mode = CompatMode::Legacy;
    let code = e.export_offline_code(0).unwrap();
    e.import_offline_code(3, &code, ImportChoice::Full, ColorChoice::One)
        .unwrap();
    for i in 0..10 {
        e.set_fields(
            i,
            [
                (name("displayName"), Text(format!("  Actor {i}\n\u{1f31f}"))),
                (name("shirtId"), Integer(i as i32 + 4)),
            ],
        )
        .unwrap();
    }
    e.set_field(
        9,
        name("skinRgb1"),
        FieldValue::Rgb(Rgb::parse("0x352E2B").unwrap()),
    )
    .unwrap();
    e.set_active_slot(8).unwrap();
    e.set_background(30).unwrap();
    e.set_foreground(40).unwrap();
    let payload = e.export_save_payload().unwrap();
    let mut reload = EditorSession::default();
    reload.import_save_payload(&payload).unwrap();
    assert_eq!(
        (reload.mode, reload.active_slot(), reload.scene()),
        (e.mode, 8, e.scene())
    );
    for i in 0..10 {
        assert_eq!(reload.state(i).unwrap(), e.state(i).unwrap());
        assert_eq!(reload.code_applied(i), e.code_applied(i));
    }
    assert_eq!(reload.export_save_payload().unwrap(), payload);
    for bad in [
        format!("{payload}x"),
        format!("{payload}¦"),
        payload.replacen("editor-v2", "editor-v3", 1),
        payload.replace("|8|30|40", "|10|30|40"),
        payload.replace("|8|30|40", "|8|0|40"),
    ] {
        assert!(reload.import_save_payload(&bad).is_err());
        assert_eq!(reload.export_save_payload().unwrap(), payload);
    }
}
