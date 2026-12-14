use chara_core::*;

fn code(i: usize) -> String {
    (0..FIELD_COUNT)
        .map(|k| match k {
            0..=9 => format!("  Δ{i}.{k}\n***"),
            10..=278 => (-(i as i32 * 1000 + k as i32)).to_string(),
            _ => format!("{:06x}", (i + 1) * 500 + k),
        })
        .collect::<Vec<_>>()
        .join("|")
}

fn local(code: &str) -> String {
    code.split('|')
        .enumerate()
        .map(|(k, v)| {
            if k < 279 {
                v.to_owned()
            } else {
                format!("0x{v}")
            }
        })
        .collect::<Vec<_>>()
        .join("|")
}

// Independent historical fixture: ten local records, including per-slot metadata, no reserves.
fn v1() -> String {
    let mut records = vec!["editor-v1|legacy|9|495|40".into()];
    records.extend((0..10).map(|i| {
        format!(
            "{}|{}|{}",
            i % 2,
            if i == 0 {
                String::new()
            } else {
                (i as i32 - 15).to_string()
            },
            local(&code(i))
        )
    }));
    records.join("¦")
}

#[test]
fn migration_v1_preserves_all_ten_records_and_replaces_prior_reserves_with_clean_defaults() {
    let old = v1();
    let mut e = EditorSession::default();
    e.swap_reserve(8, 89).unwrap();
    e.import_save_payload(&old).unwrap();
    let saved = e.export_save_payload().unwrap();
    let records: Vec<_> = saved.split('¦').collect();
    assert_eq!(records.len(), 101);
    assert_eq!(
        records[..11].join("¦"),
        old.replacen("editor-v1", "editor-v2", 1)
    );
    assert_eq!(
        (
            e.active_slot(),
            e.mode,
            e.scene().background,
            e.scene().foreground
        ),
        (9, CompatMode::Legacy, 495, 40)
    );
    for i in 0..10 {
        assert_eq!(e.export_offline_code(i).unwrap(), code(i));
        assert_eq!(e.code_applied(i).unwrap(), i % 2 == 1);
        assert_eq!(
            e.state(i).unwrap().runtime.legacy_pet_shadow,
            (i != 0).then_some(i as i32 - 15)
        );
    }
    let first = e.reserve_code(0).unwrap();
    for (i, r) in e.reserves().iter().enumerate() {
        let label = format!("Default{}", i + 1);
        assert_eq!(
            (r.label(), r.display_name()),
            (label.as_str(), label.as_str())
        );
        let v = e.reserve_code(i).unwrap();
        assert_eq!(
            v.split_once('|').unwrap(),
            (label.as_str(), first.split_once('|').unwrap().1)
        );
        assert!(v.split('|').skip(1).take(9).all(str::is_empty));
        assert_eq!(v.split('|').count(), 445);
    }
    assert!(e.set_active_slot(10).is_err());
    assert!(e.reserve(90).is_err());
}

#[test]
fn v2_restores_90_distinct_records_and_independent_labels_without_legacy_holes() {
    let mut e = EditorSession::default();
    let mut records = vec![v1().replacen("editor-v1", "editor-v2", 1)];
    records.extend((0..90).map(|i| format!("alias {i}\n🌟|{}", code(i + 10))));
    let saved = records.join("¦");
    e.import_save_payload(&saved).unwrap();
    assert_eq!(e.export_save_payload().unwrap(), saved);
    for i in 0..90 {
        let r = e.reserve(i).unwrap();
        assert_eq!(r.label(), format!("alias {i}\n🌟"));
        assert_eq!(r.display_name(), code(i + 10).split('|').next().unwrap());
        assert_eq!(e.reserve_code(i).unwrap(), code(i + 10));
    }
    let neighbor = e.reserve_code(88).unwrap();
    e.swap_reserve(9, 89).unwrap();
    assert_eq!(e.export_offline_code(9).unwrap(), code(99));
    assert_eq!(e.reserve_code(89).unwrap(), code(9));
    assert_eq!(
        e.reserve(89).unwrap().label(),
        code(9).split('|').next().unwrap()
    );
    assert_eq!(e.reserve_code(88).unwrap(), neighbor);
    assert_eq!(e.state(9).unwrap().slot_id.get(), 10);
    assert_eq!(e.state(9).unwrap().runtime.legacy_pet_shadow, Some(-6));
    assert!(e.code_applied(9).unwrap());
    e.swap_reserve(9, 89).unwrap();
    assert_eq!(e.export_offline_code(9).unwrap(), code(9));
    assert_eq!(e.reserve_code(89).unwrap(), code(99));
}

#[test]
fn rejects_damaged_historical_and_current_envelopes_without_partial_commit() {
    let mut e = EditorSession::default();
    let old = v1();
    e.import_save_payload(&old).unwrap();
    e.swap_reserve(8, 44).unwrap();
    let before = e.export_save_payload().unwrap();
    let (head, last) = before.rsplit_once('¦').unwrap();
    let (last_without_rgb, _) = last.rsplit_once('|').unwrap();
    for bad in [
        old.rsplit_once('¦').unwrap().0.into(),
        format!("{old}¦{last}"),
        old.replacen("¦1|-14|", "¦2|-14|", 1),
        old.replacen("¦1|-14|", "¦1|overflow|", 1),
        old.replacen("editor-v1", "editor-v2", 1),
        before.replacen("editor-v2", "editor-v1", 1),
        head.into(),
        format!("{before}¦{last}"),
        format!("{head}¦{last_without_rgb}|0x123456"),
        format!(
            "{head}¦name|{}",
            code(99).replacen("-99010", "2147483648", 1)
        ),
        format!("{head}¦name|{}", code(99).replacen("-99010", "1.5", 1)),
        format!("{head}¦name|{}", code(99).replacen('Δ', "¦", 1)),
    ] {
        assert!(e.import_save_payload(&bad).is_err());
        assert_eq!(e.export_save_payload().unwrap(), before);
    }
    let err = e
        .import_save_payload(&format!("{head}¦{last_without_rgb}|bad"))
        .unwrap_err();
    assert_eq!(
        (err.key.as_str(), err.slot, err.index),
        ("extraslotstring", Some(90), Some(444))
    );
}

#[test]
fn copy_projects_existing_masks_from_live_fields_preserving_reserve_and_metadata() {
    use ColorChoice::*;
    use ImportChoice::*;
    let mut e = EditorSession::default();
    e.import_save_payload(&v1()).unwrap();
    e.swap_reserve(2, 45).unwrap();
    for scope in [Full, Clothes, Hair, Colors] {
        for colors in [One, Two, Three] {
            e.copy_slot(1, 3).unwrap();
            e.copy_reserve(3, 45, scope, colors).unwrap();
            let original = code(1);
            let source = code(2);
            let actual = e.export_offline_code(3).unwrap();
            for (k, ((dst, src), got)) in original
                .split('|')
                .zip(source.split('|'))
                .zip(actual.split('|'))
                .enumerate()
            {
                let changed = match scope {
                    Full => k < 279 || colors != Two,
                    Clothes => {
                        matches!(k, 43..=66 | 192..=201)
                            || colors == One && (346..=411).contains(&k)
                    }
                    Hair => {
                        matches!(k, 22..=26 | 204..=215)
                            || colors == One && (281..=297).contains(&k)
                    }
                    Colors => k >= 281 && colors != Two,
                };
                assert_eq!(
                    got,
                    if changed { src } else { dst },
                    "{scope:?}/{colors:?} at {k}"
                );
            }
            assert_eq!(e.reserve_code(45).unwrap(), source);
            assert!(e.code_applied(3).unwrap());
            assert_eq!(e.state(3).unwrap().runtime.legacy_pet_shadow, Some(-14));
        }
    }
}

#[test]
fn invalid_or_inactive_swaps_leave_animation_alone_and_active_swap_restarts_it() {
    let mut e = EditorSession::default();
    let targets = AnimationReceivers {
        lengths: [308; 6],
        visible: [true; 6],
        eyes_visible: true,
    };
    assert!(e.advance_animation_ticks(5, &targets));
    let phase = e.animation_phase();
    e.set_animation_paused(true);
    let before = e.export_save_payload().unwrap();
    for (slot, reserve) in [(0, 90), (10, 0), (usize::MAX, usize::MAX)] {
        assert!(e.swap_reserve(slot, reserve).is_err());
        assert!(e
            .copy_reserve(slot, reserve, ImportChoice::Full, ColorChoice::One)
            .is_err());
    }
    assert_eq!(e.export_save_payload().unwrap(), before);
    e.swap_reserve(9, 89).unwrap();
    assert_eq!(e.animation_phase(), phase);
    e.swap_reserve(0, 89).unwrap();
    assert_eq!(e.animation_phase(), AnimationPhase::default());
    assert!(e.animation_paused());
}
