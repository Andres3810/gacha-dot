mod common;
use chara_compositor::*;
use chara_core::*;
use common::{frame, p, tl};

fn item(cat: ModCategory, n: i32, mode: ModMode, images: ModImages) -> ModEntry {
    ModEntry {
        reference: format!("pack:{}", cat.name()),
        category: cat,
        target_id: n,
        mode,
        images,
        offset: [2., -3.],
        scale: 1.5,
        fit_size: None,
        flip_x: true,
    }
}

fn field(s: &mut EditorSession, field: NumberField, n: i32) {
    s.set_field(0, Field::Number(field), FieldValue::Integer(n))
        .unwrap();
}

#[test]
fn fit_is_resolution_independent_and_raw_preserves_texels() {
    let mut e = item(ModCategory::Hat, 1, ModMode::Override, ModImages::Image);
    let paint = |e: &ModEntry| {
        compose_mod_item(e, [0; 3], true, ColorTransform::IDENTITY).commands[0].world
    };
    assert_eq!(paint(&e), Matrix::local(2., -3., -1.5, 1.5, 0.));
    for w in [128, 512, 1024] {
        e.fit_size = Some([w, w / 2]);
        let m = paint(&e);
        let w = f64::from(w);
        assert_eq!(m.point(w / 2., w / 4.), (-94., 21.));
        assert_eq!(m.point(-w / 2., -w / 4.), (98., -75.));
    }
}

#[test]
fn extended_geometry_reflects_local_axes_before_the_actor_mirror() {
    use NumberField::*;
    let mut s = EditorSession::default();
    let movie = common::rig(&[("char.char.head.head.hat", 1)], &[]);
    field(&mut s, HatId, 1);
    for (flip, actor) in [(0, 1), (1, 1), (2, 1), (3, 1), (1, 2), (2, 2)] {
        s.set_adjustments(
            0,
            &[
                (
                    HatScaleStepX,
                    Adjustment {
                        value: -17,
                        flips: flip & 1,
                    },
                ),
                (
                    HatScaleStepY,
                    Adjustment {
                        value: 40,
                        flips: flip & 2,
                    },
                ),
                (
                    HatOffsetX,
                    Adjustment {
                        value: 305,
                        flips: 0,
                    },
                ),
            ],
        )
        .unwrap();
        field(&mut s, EditorFacing, actor);
        let state = s.state(0).unwrap();
        let mut p = Player::new(&movie).unwrap();
        p.apply_plan(&CharacterPlan::editor(&state).unwrap())
            .unwrap();
        let m = p
            .at(&common::dot("char.char.head.head.hat"))
            .unwrap()
            .matrix;
        common::approx(m.tx, 309.);
        common::approx(m.a, if flip & 1 != 0 { -0.12 } else { 0.12 });
        common::approx(m.d, if flip & 2 != 0 { -2.4 } else { 2.4 });
        let world = p.draw_list().commands[0].world;
        assert_eq!(
            world.a * world.d - world.b * world.c < 0.,
            (flip == 1 || flip == 2) ^ (actor == 2)
        );
    }
}

#[test]
fn paint_replaces_one_selector_preserving_siblings_parent_ink_depth_and_masks() {
    let mut mask = p(2, 600, "");
    mask.clip_depth = Some(3);
    let mut far = p(3, 8, "shoe");
    far.matrix = Matrix::local(7., 4., -2., 3., 90.);
    far.color = ColorTransform {
        multipliers: [0.5, 0.8, 0.2, 0.25],
        offsets: [7., 11., 2., 4.],
    };
    let mut near = p(1, 8, "shoe");
    near.matrix = Matrix::local(-4., 22., 1., 1., 0.);
    let movie = Movie::from_snapshots(common::tree(vec![
        tl(1, vec![frame(vec![p(1, 2, "char")])]),
        tl(2, vec![frame(vec![p(1, 3, "char")])]),
        tl(3, vec![frame(vec![p(1, 4, "foot"), p(2, 5, "backfoot")])]),
        tl(4, vec![frame(vec![near])]),
        tl(
            5,
            vec![frame(vec![p(1, 901, ""), mask, far.clone(), p(4, 902, "")])],
        ),
        tl(8, vec![frame(vec![p(1, 900, "")])]),
    ]));
    let mut s = EditorSession::default();
    let entry = item(ModCategory::Shoes, 89, ModMode::Add, ModImages::Layers);
    s.set_mod_catalog(ModCatalog::new(vec![entry.clone()]).unwrap());
    field(&mut s, NumberField::NearShoeId, 1);
    field(&mut s, NumberField::FarShoeId, 89);
    field(&mut s, NumberField::BodyTintStep, 0);
    field(&mut s, NumberField::ShowOutlines, 1);
    for (f, rgb) in [
        (ColorField::FarShoeRgb1, "0x102030"),
        (ColorField::FarShoeRgb2, "0x112233"),
        (ColorField::FarShoeRgb3, "0x223344"),
    ] {
        s.set_field(
            0,
            Field::Color(f),
            FieldValue::Rgb(Rgb::parse(rgb).unwrap()),
        )
        .unwrap();
    }
    let render = |s: &EditorSession| {
        let mut player = Player::new(&movie).unwrap();
        let state = s.state(0).unwrap();
        player
            .apply_plan(&CharacterPlan::editor_with_mods(&state, s.mod_catalog()).unwrap())
            .unwrap();
        let world = ["char", "char", "backfoot", "shoe"]
            .iter()
            .fold(
                (player.root(), player.root().matrix),
                |(node, world), name| {
                    let child = node.member(name).unwrap().unwrap();
                    (child, world.compose(child.matrix))
                },
            )
            .1;
        (player.draw_list(), world)
    };
    let (list, world) = render(&s);
    assert_eq!(common::ids(&list), [900, 901, 0, 0, 0, 902]);
    assert_eq!(list.masks[0][0].symbol_id, 600);
    for (i, (key, rgb)) in [("base", 0x102030), ("sub", 0x223344), ("outline", 0x112233)]
        .iter()
        .enumerate()
    {
        let cmd = &list.commands[2 + i];
        assert_eq!(cmd.mod_resource, Some(format!("pack:shoes/{key}")));
        assert_eq!(
            cmd.world,
            world.compose(Matrix::local(2., -3., -1.5, 1.5, 0.))
        );
        assert_eq!(cmd.masks, [0]);
        assert_eq!(cmd.color, far.color.compose(common::tint(*rgb)));
    }
    field(&mut s, NumberField::ShowOutlines, 2);
    assert_eq!(common::ids(&render(&s).0), [900, 901, 0, 0, 902]);
    s.set_mod_catalog(
        ModCatalog::new(vec![ModEntry {
            images: ModImages::Image,
            ..entry
        }])
        .unwrap(),
    );
    let color = render(&s).0.commands[2].color;
    assert_eq!(color.multipliers, [1., 1., 1., 0.25]);
    assert_eq!(color.offsets, [0., 0., 0., 4.]);
    field(&mut s, NumberField::ShowFarFoot, 2);
    assert_eq!(common::ids(&render(&s).0), [900]);
}

#[test]
fn pet_inventory_selects_the_model_and_object_renders_without_an_actor() {
    let mut trees = EditorTimelines::default();
    trees
        .load(
            TimelineRole::Actor,
            LayerTree::new(
                "a".repeat(64),
                24343,
                vec![
                    tl(24343, vec![frame(vec![p(1, 2, "pet")])]),
                    tl(2, vec![frame(vec![p(1, 90, "c1")])]),
                ],
            )
            .unwrap(),
        )
        .unwrap();
    let pet = item(ModCategory::Pet, 239, ModMode::Add, ModImages::Layers);
    let object = item(
        ModCategory::Object,
        386,
        ModMode::Override,
        ModImages::Layers,
    );
    let mut s = EditorSession::default();
    s.set_mod_catalog(ModCatalog::new(vec![pet, object.clone()]).unwrap());
    let record = PetAppearance {
        model: 239,
        colors: [0x112233, 0x223344, 0xcdcdcd, 0x445566],
        outline: false,
        tint_rgb: 0xffffff,
        tint_step: 0,
    };
    field(&mut s, NumberField::EquippedPetSlot, 7);
    let preview = trees.compose_preview(&s, 0, Some(&record), false).unwrap();
    assert!(
        preview.contains("pack:pet/base")
            && preview.contains("pack:pet/sub")
            && !preview.contains("pack:pet/outline")
            && !preview.contains("\"symbol_id\":90")
    );
    assert!(!trees
        .compose_character(&s, 0)
        .unwrap()
        .contains("mod_resource"));
    let tint = ColorTransform::tint(0x010103, 10).unwrap();
    let object = compose_mod_item(&object, [0x102030, 0xaabbcc, 0x334455], true, tint);
    assert_eq!(object.commands.len(), 3);
    assert_eq!(
        object.commands[0].color,
        tint.compose(common::tint(0x102030))
    );
    assert_eq!(
        object.commands[2].mod_resource.as_deref(),
        Some("pack:object/outline")
    );
}

#[test]
fn stylized_slot_icons_do_not_gain_equipment_layers() {
    let tree = LayerTree::new(
        "a".repeat(64),
        25837,
        vec![
            tl(
                25837,
                vec![frame(
                    (1..=10)
                        .map(|i| p(i, 25833, &format!("charslot{i}")))
                        .collect(),
                )],
            ),
            tl(
                25833,
                vec![frame(vec![p(1, 25831, "char"), p(2, 800, "namex")])],
            ),
            tl(
                25831,
                vec![frame(vec![
                    p(1, 700, "eye1"),
                    p(2, 701, "c1"),
                    p(3, 702, "c3"),
                ])],
            ),
        ],
    )
    .unwrap();
    let mut s = EditorSession::default();
    let hat = NumberField::HatId;
    field(&mut s, hat, 75);
    let vanilla = compose_slot_bar(&tree, &s).unwrap();
    s.set_mod_catalog(
        ModCatalog::new(vec![item(
            ModCategory::Hat,
            75,
            ModMode::Override,
            ModImages::Image,
        )])
        .unwrap(),
    );
    let art = compose_slot_bar(&tree, &s).unwrap();
    assert_eq!(art, vanilla);
    s.set_mod_catalog(ModCatalog::default());
    assert_eq!(compose_slot_bar(&tree, &s).unwrap(), vanilla);
}
