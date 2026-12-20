use chara_core::*;

fn entry(key: &str, category: ModCategory, id: i32, mode: ModMode) -> ModEntry {
    ModEntry {
        reference: key.into(),
        category,
        mode,
        target_id: id,
        images: ModImages::Image,
        offset: [1., 2.],
        scale: 1.,
        fit_size: None,
        flip_x: false,
    }
}

#[test]
fn adjustments_round_trip_atomically_with_reserves_but_not_in_offline_codes() {
    use NumberField::*;
    let mut s = EditorSession::default();
    let offline = s.export_offline_code(0).unwrap();
    let ext = Adjustment {
        value: -17,
        flips: 1,
    };
    s.set_adjustments(0, &[(HatScaleStepX, ext)]).unwrap();
    assert!(s.export_offline_code(0).is_err());
    s.swap_reserve(0, 89).unwrap();
    s.copy_reserve(1, 89, ImportChoice::Full, ColorChoice::One)
        .unwrap();
    let local = s.export_save_payload().unwrap();
    let mut other = EditorSession::default();
    other.import_save_payload(&local).unwrap();
    assert_eq!(other.adjustment(1, HatScaleStepX).unwrap(), ext);
    other.swap_reserve(2, 89).unwrap();
    assert_eq!(other.adjustment(2, HatScaleStepX).unwrap(), ext);
    let before = other.export_save_payload().unwrap();
    assert!(other
        .import_save_payload(&local.replace(",-17,1", ",500,1"))
        .is_err());
    assert_eq!(other.export_save_payload().unwrap(), before);
    other
        .set_adjustments(1, &[(HatScaleStepX, Adjustment::default())])
        .unwrap();
    assert_eq!(other.export_offline_code(1).unwrap(), offline);
    other
        .set_adjustments(
            1,
            &[(
                HatScaleStepX,
                Adjustment {
                    value: -1,
                    flips: 0,
                },
            )],
        )
        .unwrap();
    assert_eq!(
        other
            .export_offline_code(1)
            .unwrap()
            .split('|')
            .nth(HatScaleStepX.index()),
        Some("20")
    );
}

#[test]
fn priority_is_ordered_and_add_ids_are_dense_per_category() {
    use ModCategory::*;
    use ModMode::*;
    let rows = vec![
        entry("a:hat", Hat, 12, Override),
        entry("a:new", Hat, 121, Add),
        entry("b:new", Object, 387, Add),
        entry("b:top", Hat, 12, Override),
        entry("b:another", Hat, 122, Add),
    ];
    let c = ModCatalog::new(rows.clone()).unwrap();
    assert_eq!(c.get(Hat, 12).unwrap().reference, "b:top");
    assert_eq!(c.get(Hat, 121).unwrap().reference, "a:new");
    assert_eq!(c.get(Object, 387).unwrap().reference, "b:new");
    assert_eq!(c.effective_range(Hat), (0, 122));
    for mut bad in [
        entry("b:another", Hat, 5, Override),
        entry("b:hole", Hat, 124, Add),
        entry("b:outside", Hat, 121, Override),
        entry("bad/dir:key", Hat, 6, Override),
        entry("key:bad:triple", Hat, 6, Override),
        entry("bad:scale", Hat, 6, Override),
    ] {
        if bad.reference == "bad:scale" {
            bad.scale = f64::NAN;
        }
        let mut invalid = rows.clone();
        invalid.push(bad);
        assert!(ModCatalog::new(invalid).is_err());
    }
    assert!(ModCatalog::new(vec![entry("a:bad", Shirt, 1, Add)]).is_err());
}

#[test]
fn live_payload_uses_runtime_ids_even_in_reserves_and_retains_catalog_on_restore() {
    use ModCategory::*;
    use ModMode::*;
    let mut s = EditorSession::default();
    let vanilla = s.export_offline_code(9).unwrap();
    let catalog = || {
        ModCatalog::new(vec![
            entry("a:base", Shirt, 1, Override),
            entry("a:gloves", Gloves, 19, Add),
            entry("b:extra", Scarf, 118, Add),
        ])
        .unwrap()
    };
    s.set_mod_catalog(catalog());
    assert_eq!(s.export_offline_code(9).unwrap(), vanilla);
    for (f, n) in [(NumberField::FarGloveId, 19), (NumberField::Scarf2Id, 118)] {
        s.set_field(9, Field::Number(f), FieldValue::Integer(n))
            .unwrap();
    }
    assert!(s.export_offline_code(9).is_err());
    assert!(s
        .set_field(
            9,
            Field::Number(NumberField::NearGloveId),
            FieldValue::Integer(20)
        )
        .is_err());
    s.swap_reserve(9, 89).unwrap();
    s.copy_reserve(3, 89, ImportChoice::Full, ColorChoice::One)
        .unwrap();
    let live = s.export_save_payload().unwrap();
    let mut restored = EditorSession::default();
    restored.set_mod_catalog(catalog());
    restored.import_save_payload(&live).unwrap();
    assert_eq!(restored.export_save_payload().unwrap(), live);
    assert_eq!(
        restored.mod_catalog().get(Scarf, 118).unwrap().reference,
        "b:extra"
    );
    assert_eq!(
        restored.reserve(89).unwrap().fields()[NumberField::Scarf2Id],
        118
    );
    assert_eq!(
        restored
            .get_field(3, Field::Number(NumberField::FarGloveId))
            .unwrap(),
        FieldValue::Integer(19)
    );
    assert!(restored.import_save_payload("invalid").is_err());
    assert!(restored.export_offline_code(3).is_err());
    restored.set_mod_catalog(ModCatalog::default());
    assert_eq!(
        restored
            .mod_catalog()
            .field_bounds(Field::Number(NumberField::NearGloveId)),
        (Some(0), None)
    );
}
