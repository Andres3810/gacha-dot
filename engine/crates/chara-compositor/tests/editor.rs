mod common;
use chara_compositor::*;
use chara_core::{ColorField, EditorSession, Field, FieldValue, NumberField, Rgb};
use common::{frame, p, tl};

fn load(trees: &mut EditorTimelines, role: TimelineRole, root: u16, timelines: Vec<Timeline>) {
    trees
        .load(
            role,
            LayerTree::new("a".repeat(64), root, timelines).unwrap(),
        )
        .unwrap();
}

#[test]
fn equipped_inventory_model_replaces_the_marker_but_not_other_instances_of_its_leaf() {
    let mut trees = EditorTimelines::default();
    load(
        &mut trees,
        TimelineRole::Actor,
        24343,
        vec![
            tl(
                24343,
                vec![
                    frame(vec![p(1, 183, ""), p(2, 8, "pet")]),
                    frame(vec![p(1, 8, "pet"), p(2, 183, "")]),
                ],
            ),
            tl(
                8,
                vec![
                    frame(vec![p(1, 90, "c1")]),
                    frame(vec![p(1, 91, "c1"), p(2, 183, "chatpos"), p(3, 92, "c4")]),
                ],
            ),
        ],
    );
    let mut editor = EditorSession::default();
    for (field, value) in [
        (NumberField::EquippedPetSlot, 7),
        (NumberField::EquippedPetDepthMode, 2),
    ] {
        editor
            .set_field(0, Field::Number(field), FieldValue::Integer(value))
            .unwrap();
    }
    let pet = PetAppearance {
        model: 2,
        colors: [0x123456; 4],
        outline: false,
        tint_rgb: 0xffffff,
        tint_step: 0,
    };
    let rendered = trees
        .compose_preview(&editor, 0, Some(&pet), false)
        .unwrap();
    let symbols: Vec<_> = rendered
        .split("\"symbol_id\":")
        .skip(1)
        .map(|s| s.split(',').next().unwrap())
        .collect();
    assert_eq!(symbols, ["91", "183"]);
    assert!(rendered.contains("\"offsets\":[18,52,86,0]"));
    let offline_only = trees.compose_character(&editor, 0).unwrap();
    assert!(offline_only.contains("N5/V4") && !offline_only.contains("\"symbol_id\":91,"));
}

#[test]
fn portrait_receivers_are_scoped_to_their_slot_and_selected_icon() {
    use ColorField::*;
    let slots = (1..=10)
        .map(|i| p(i * 20 - 18, 25833, &format!("charslot{i}")))
        .collect();
    let channels = [
        ("head", SkinRgb1),
        ("eye1", Eye1Rgb1),
        ("eye2", Eye2Rgb1),
        ("c1", RearHairRgb1),
        ("c2", RearHairRgb2),
        ("c3", HairTipsRgb),
        ("c5", RearHairRgb3),
    ];
    let receivers: Vec<_> = channels
        .iter()
        .enumerate()
        .map(|(i, (name, _))| p(i as u16 + 1, 50 + i as u16, name))
        .collect();
    let mut hidden = receivers.clone();
    for hair in &mut hidden[3..] {
        hair.visible = Some(false);
    }
    let mut icons = vec![frame(receivers); 11];
    icons.push(frame(hidden));
    let tree = LayerTree::new(
        "a".repeat(64),
        25837,
        vec![
            tl(25837, vec![frame(slots)]),
            tl(25833, vec![frame(vec![p(2, 25831, "char")])]),
            tl(25831, icons),
            tl(
                55,
                vec![frame(vec![p(1, 70, "")]), frame(vec![p(1, 71, "")])],
            ),
        ],
    )
    .unwrap();
    let mut e = EditorSession::default();
    for i in 0..10 {
        e.set_field(
            i,
            Field::Number(NumberField::IconId),
            FieldValue::Integer(if i == 9 { 12 } else { 1 }),
        )
        .unwrap();
        e.set_field(
            i,
            Field::Number(NumberField::HairHighlightFrame),
            FieldValue::Integer(2),
        )
        .unwrap();
        for (j, (_, field)) in channels.iter().enumerate() {
            let rgb = Rgb::parse(&format!("0x{j:02x}{i:02x}ff")).unwrap();
            e.set_field(i, Field::Color(*field), FieldValue::Rgb(rgb))
                .unwrap();
        }
    }
    let draw = compose_slot_bar(&tree, &e).unwrap();
    let commands: Vec<_> = draw.split("\"symbol_id\":").skip(1).collect();
    assert_eq!(commands.len(), 9 * 7 + 3);
    for (n, cmd) in commands.iter().enumerate() {
        let (i, j) = (n / 7, n % 7);
        let id = if j == 5 { 71 } else { 50 + j };
        assert!(cmd.starts_with(&format!("{id},")));
        assert!(cmd.contains(&format!("\"offsets\":[{j},{i},255,0]")));
    }
    assert!(!draw.contains("unmatched frame override"));
}

fn animated_actor(len: u16) -> Vec<Timeline> {
    let mut defs = vec![
        tl(24343, vec![frame(vec![p(1, 2, "char")])]),
        tl(2, vec![frame(vec![p(1, 3, "char")])]),
        tl(
            3,
            vec![frame(vec![
                p(1, 4, "backhair"),
                p(2, 11, "cape"),
                p(3, 5, "head"),
                p(4, 14, "tail"),
                p(5, 15, "wings"),
            ])],
        ),
        tl(4, vec![frame(vec![p(1, 10, "backhair")])]),
        tl(5, vec![frame(vec![p(1, 6, "head")])]),
        tl(
            6,
            vec![frame(vec![p(1, 12, "ahoge"), p(2, 13, "fronthair")])],
        ),
    ];
    for id in 10..16 {
        let mut frames: Vec<_> = (1..=len)
            .map(|n| frame(vec![p(1, id * 1000 + n, "")]))
            .collect();
        for (i, start) in [2, 51, 90, 120, 140, 153, 202, 241, 271, 291, 304]
            .into_iter()
            .enumerate()
        {
            if let Some(f) = frames.get_mut(start - 1) {
                f.labels.push(format!("ani{}", i + 1));
            }
        }
        defs.push(tl(id, frames));
    }
    defs
}

#[test]
fn six_live_receivers_start_at_their_own_label_and_jump_on_the_script_frame() {
    let mut trees = EditorTimelines::default();
    load(&mut trees, TimelineRole::Actor, 24343, animated_actor(308));
    let mut e = EditorSession::default();
    let source = e.export_offline_code(0).unwrap();
    let starts = [2, 51, 90, 120, 140, 153, 202, 241, 271, 291, 304];
    let ends = [50, 89, 119, 139, 152, 201, 240, 270, 290, 303, 308];
    for selected in 0..11 {
        let mut tokens: Vec<_> = source.split('|').map(str::to_owned).collect();
        let selectors = [278, 105, 277, 277, 106, 104];
        // Rotate selections independently to detect swapped routes; front pair shares [277].
        let choices = [
            selected,
            (selected + 1) % 11,
            (selected + 2) % 11,
            (selected + 2) % 11,
            (selected + 3) % 11,
            (selected + 4) % 11,
        ];
        for (index, choice) in selectors.into_iter().zip(choices) {
            tokens[index] = (choice + 1).to_string();
        }
        e.import_offline_code(
            0,
            &tokens.join("|"),
            chara_core::ImportChoice::Full,
            chara_core::ColorChoice::One,
        )
        .unwrap();
        let targets = trees.animation_receivers(&e).unwrap();
        assert_eq!(targets.lengths, [308; 6]);
        for (n, elapsed) in [
            (1, 0),
            (
                ends[selected] - starts[selected] - 1,
                ends[selected] - starts[selected] - 1,
            ),
            (1, ends[selected] - starts[selected]),
        ] {
            assert!(e.advance_animation_ticks(n, &targets));
            let draw = trees.compose_character(&e, 0).unwrap();
            for (i, j) in choices.into_iter().enumerate() {
                let frame = starts[j] + elapsed % (ends[j] - starts[j]);
                assert!(draw.contains(&format!(
                    "\"symbol_id\":{},",
                    (10 + i) * 1000 + usize::from(frame)
                )));
            }
        }
    }
}

#[test]
fn tick_zero_is_byte_identical_and_short_or_absent_labels_never_invent_a_jump() {
    let mut e = EditorSession::default();
    e.set_fields(
        0,
        [
            (
                Field::Number(NumberField::WingAnimation),
                FieldValue::Integer(1),
            ),
            (
                Field::Number(NumberField::CapeAnimation),
                FieldValue::Integer(2),
            ),
        ],
    )
    .unwrap();
    let mut trees = EditorTimelines::default();
    let defs = animated_actor(4);
    let movie = Movie::from_snapshots(LayerTree::new("a".repeat(64), 24343, defs.clone()).unwrap());
    let mut static_player = Player::new(&movie).unwrap();
    let s = e.state(0).unwrap();
    static_player
        .apply_plan(&CharacterPlan::editor(&s).unwrap())
        .unwrap();
    let expected = encode_draw_list_v1(
        &static_player.draw_list(),
        movie.tree().swf_sha256(),
        &s,
        e.mode,
        false,
        &static_player.snapshot_warnings(false).collect::<Vec<_>>(),
    )
    .unwrap();
    load(&mut trees, TimelineRole::Actor, 24343, defs);
    let targets = trees.animation_receivers(&e).unwrap();
    assert!(!e.advance_animation_ticks(0, &targets));
    assert_eq!(trees.compose_character(&e, 0).unwrap(), expected);
    assert!(e.advance_animation_ticks(99, &targets));
    assert!(!e.advance_animation_ticks(99, &targets));
    let draw = trees.compose_character(&e, 0).unwrap();
    assert!(draw.contains("\"symbol_id\":15004,") && draw.contains("\"symbol_id\":11001,"));
    e.restart_animation();
    assert_eq!(trees.compose_character(&e, 0).unwrap(), expected);
}

#[test]
fn live_shirt_changes_visible_leaf_only_on_the_edited_slot() {
    let mut e = EditorSession::default();
    let mut trees = EditorTimelines::default();
    assert!(trees.compose_character(&e, 0).is_err());
    load(
        &mut trees,
        TimelineRole::Actor,
        24343,
        vec![
            tl(24343, vec![frame(vec![p(1, 2, "char")])]),
            tl(2, vec![frame(vec![p(1, 3, "char")])]),
            tl(3, vec![frame(vec![p(1, 4, "body")])]),
            tl(4, vec![frame(vec![p(1, 5, "shirt")])]),
            tl(
                5,
                vec![frame(vec![p(1, 71, "")]), frame(vec![p(1, 72, "")])],
            ),
        ],
    );
    let before = trees.compose_character(&e, 9).unwrap();
    assert!(before.contains("\"symbol_id\":71,"));
    e.set_field(
        9,
        Field::Number(NumberField::ShirtId),
        FieldValue::Integer(2),
    )
    .unwrap();
    let edited = trees.compose_character(&e, 9).unwrap();
    assert!(edited.contains("\"symbol_id\":72,"));
    assert!(!edited.contains("\"symbol_id\":71,"));
    assert!(trees
        .compose_character(&e, 0)
        .unwrap()
        .contains("\"symbol_id\":71,"));
    assert!(trees.compose_character(&e, 10).is_err());
}

#[test]
fn scene_selects_the_documented_base_and_tints_each_named_child_separately() {
    let mut e = EditorSession::default();
    let mut trees = EditorTimelines::default();
    load(
        &mut trees,
        TimelineRole::Backdrop,
        25165,
        vec![tl(25165, vec![frame(vec![p(1, 91, "")])])],
    );
    assert!(trees
        .compose_background(&e)
        .unwrap()
        .contains("\"symbol_id\":91,"));
    e.set_background(2).unwrap();
    assert!(trees.compose_background(&e).is_err());
    let base = || {
        vec![tl(
            24708,
            vec![frame(vec![]), frame(vec![p(1, 82, "bg2"), p(2, 81, "bg1")])],
        )]
    };
    load(&mut trees, TimelineRole::Base, 24708, base());
    e.set_fields(
        0,
        [
            (
                Field::Color(ColorField::BackgroundPrimaryRgb),
                FieldValue::Rgb(Rgb::parse("0xFF0000").unwrap()),
            ),
            (
                Field::Color(ColorField::BackgroundSecondaryRgb),
                FieldValue::Rgb(Rgb::parse("0xFFFFFF").unwrap()),
            ),
        ],
    )
    .unwrap();
    let draw = trees.compose_background(&e).unwrap();
    let (bg2, bg1) = draw.split_once("\"symbol_id\":81,").unwrap();
    assert!(bg2.contains("\"symbol_id\":82,") && bg2.contains("\"offsets\":[255,255,255,0]"));
    assert!(bg1.contains("\"offsets\":[255,0,0,0]"));
    assert!(trees
        .load(
            TimelineRole::Base,
            LayerTree::new("b".repeat(64), 24708, base()).unwrap()
        )
        .is_err());
    assert_eq!(trees.compose_background(&e).unwrap(), draw);
}

#[test]
fn foreground_keeps_wrapper_transform_and_uses_the_actual_selector_depth() {
    let mut e = EditorSession::default();
    let mut trees = EditorTimelines::default();
    let mut child = p(37, 25648, "fgx");
    child.matrix.tx = 13.;
    let selector = || {
        tl(
            25648,
            vec![frame(vec![p(1, 81, "")]), frame(vec![p(1, 82, "")])],
        )
    };
    load(
        &mut trees,
        TimelineRole::Foreground,
        25649,
        vec![
            tl(
                25649,
                vec![frame(vec![]), frame(vec![child, p(40, 90, "")])],
            ),
            selector(),
        ],
    );
    assert!(trees
        .compose_foreground(&e)
        .unwrap()
        .contains("\"draw_calls\":0,"));
    e.set_foreground(2).unwrap();
    let draw = trees.compose_foreground(&e).unwrap();
    assert!(
        draw.contains("\"symbol_id\":82,")
            && draw.contains("\"tx\":13,")
            && draw.contains("\"symbol_id\":90,")
    );
    load(
        &mut trees,
        TimelineRole::Foreground,
        25648,
        vec![selector()],
    );
    let inner = trees.compose_foreground(&e).unwrap();
    assert!(inner.contains("\"symbol_id\":82,") && !inner.contains("\"symbol_id\":90,"));
    e.set_foreground(0).unwrap();
    assert!(trees
        .compose_foreground(&e)
        .unwrap()
        .contains("\"draw_calls\":0,"));
}
