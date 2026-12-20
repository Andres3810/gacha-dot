use crate::{
    anim_rig::Rig,
    animation::{evaluate_at, AnimationClip, EvaluatedAnimPose},
    clip::compose_colored_clip,
    compose_clip, encode_draw_list_v1, AnimGeometry, CharacterPlan, ClipSnapshot, ColorTransform,
    DrawList, DrawListV1Parameters, LayerTree, Movie, PartAnchor, Player,
};
use chara_core::{
    animation_loop, AnimationPhase, AnimationReceivers, Character, ColorField, CompatMode,
    EditorSession, NumberField, ANIMATED, ANIMATION_FIELDS,
};
use std::{collections::BTreeMap, error::Error};

type Result<T> = std::result::Result<T, Box<dyn Error>>;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum TimelineRole {
    Actor,
    Base,
    Backdrop,
    Foreground,
}

/// Resource lifetime is independent of the logical session (including save/restore).
#[derive(Default)]
pub struct EditorTimelines(BTreeMap<TimelineRole, Movie>);

pub struct AnimLayout {
    pub json: String,
    pub owners: Vec<crate::animation::Part>,
    pub mask_owners: Vec<Vec<crate::animation::Part>>,
    pub registrations: crate::Registrations,
}

impl EditorTimelines {
    pub fn load(&mut self, role: TimelineRole, tree: LayerTree) -> Result<()> {
        let root = tree.root_symbol();
        use TimelineRole::*;
        if !matches!(
            (role, root),
            (Actor, 24343) | (Base, 24708) | (Backdrop, 25165) | (Foreground, 25648 | 25649)
        ) {
            return Err(format!("unexpected {role:?} root: {root}").into());
        }
        if self
            .0
            .iter()
            .any(|(r, m)| *r != role && m.tree().swf_sha256() != tree.swf_sha256())
        {
            return Err("timeline source hash differs from the other loaded roles".into());
        }
        self.0.insert(role, Movie::from_snapshots(tree));
        Ok(())
    }

    fn movie(&self, role: TimelineRole) -> Result<&Movie> {
        self.0
            .get(&role)
            .ok_or_else(|| format!("{role:?} timelines not loaded").into())
    }

    /// Resolve only direct unambiguous members, against the selected bank, pose and face.
    pub fn animation_receivers(&self, editor: &EditorSession) -> Result<AnimationReceivers> {
        let movie = self.movie(TimelineRole::Actor)?;
        let state = editor.state(editor.active_slot())?;
        let mut player = Player::new(movie)?;
        player.apply_plan(&CharacterPlan::editor_with_mods(
            &state,
            editor.mod_catalog(),
        )?)?;
        let receiver = |route: &str| {
            let mut node = player.root();
            let mut visible = node.visible;
            for name in route.split('.') {
                // As in snapshot plan evaluation, never override an ambiguous member.
                node = node.member(name).ok().flatten()?;
                visible &= node.visible;
            }
            Some((node, visible))
        };
        let mut targets = AnimationReceivers::default();
        for (i, target) in ANIMATED.iter().enumerate() {
            let selection = state.character[ANIMATION_FIELDS[i]];
            let Some((start, _)) = animation_loop(selection) else {
                continue;
            };
            let Some((node, visible)) = receiver(crate::bindings::literal(target).unwrap()) else {
                continue;
            };
            if let Some(t) = movie.tree().timeline(node.symbol()) {
                let label = format!("ani{selection}");
                let mut matches = t
                    .frames
                    .iter()
                    .enumerate()
                    .filter(|(_, f)| f.labels.contains(&label));
                if matches.next().map(|(i, _)| i + 1) == Some(usize::from(start))
                    && matches.next().is_none()
                {
                    targets.lengths[i] = t.frames.len() as u16;
                    targets.visible[i] = visible;
                }
            }
        }
        for (eye, highlight) in [("eye1", "highlight"), ("eye2", "highlight2")] {
            if let Some((node, true)) = receiver(&format!("char.char.head.head.{eye}")) {
                targets.eyes_visible |= [eye, "blinkx", highlight].into_iter().any(|name| {
                    (name != highlight || state.character[NumberField::EyeHighlightMode] == 1)
                        && node.member(name).ok().flatten().is_some()
                });
            }
        }
        Ok(targets)
    }

    pub fn compose_character(&self, editor: &EditorSession, slot: usize) -> Result<String> {
        self.compose_preview(editor, slot, None, false)
    }

    pub fn compose_preview(
        &self,
        editor: &EditorSession,
        slot: usize,
        pet: Option<&crate::PetAppearance>,
        standing: bool,
    ) -> Result<String> {
        self.render_actor(editor, slot, pet, standing, &EvaluatedAnimPose::default())
    }

    fn sample(clip: Option<&AnimationClip>, t: f64) -> Result<EvaluatedAnimPose> {
        if !t.is_finite() {
            return Err("expected finite seconds".into());
        }
        Ok(match clip {
            Some(c) => evaluate_at(c, t)?,
            None => EvaluatedAnimPose::default(),
        })
    }
    pub fn compose_animated_actor(
        &self,
        editor: &EditorSession,
        slot: usize,
        clip: Option<&AnimationClip>,
        t_sec: f64,
    ) -> Result<String> {
        self.render_actor(editor, slot, None, false, &Self::sample(clip, t_sec)?)
    }
    pub fn anim_part_anchors(
        &self,
        editor: &EditorSession,
        slot: usize,
        clip: Option<&AnimationClip>,
        t_sec: f64,
        geometry: &AnimGeometry,
    ) -> Result<Vec<PartAnchor>> {
        let pose = Self::sample(clip, t_sec)?;
        let (player, _) = self.actor(editor, slot, None, false, &pose)?;
        Ok(Rig::new(&player, &pose)?.anchors(
            &player,
            geometry,
            clip.map_or(&[], |c| c.regions.as_slice()),
        )?)
    }
    pub fn anim_layout(
        &self,
        editor: &EditorSession,
        slot: usize,
        pose: &EvaluatedAnimPose,
    ) -> Result<AnimLayout> {
        let (player, state) = self.actor(editor, slot, None, false, pose)?;
        let rig = Rig::new(&player, pose)?;
        let raw = rig.rest_list(&player);
        let (owners, commands) = raw.commands.into_iter().unzip();
        let (mask_owners, masks) = raw.masks.into_iter().map(|g| g.into_iter().unzip()).unzip();
        let pasted = editor.code_applied(slot)?;
        let json = encode_draw_list_v1(
            &DrawList { commands, masks },
            player.movie.tree().swf_sha256(),
            &state,
            editor.mode,
            pasted,
            &player.snapshot_warnings(pasted).collect::<Vec<_>>(),
        )?;
        Ok(AnimLayout {
            json,
            owners,
            mask_owners,
            registrations: rig.registrations,
        })
    }
    fn actor(
        &self,
        editor: &EditorSession,
        slot: usize,
        pet: Option<&crate::PetAppearance>,
        standing: bool,
        pose: &EvaluatedAnimPose,
    ) -> Result<(Player<'_>, chara_core::CharacterState)> {
        let movie = self.movie(TimelineRole::Actor)?;
        let mut state = editor.state(slot)?;
        if standing {
            state.character[NumberField::PoseId] = 1;
        } else if let Some(id) = pose.base_pose {
            state.character[NumberField::PoseId] = i32::from(id);
        }

        let mut player = Player::new(movie)?;
        let phase = if !standing && slot == editor.active_slot() {
            editor.animation_phase()
        } else {
            AnimationPhase::default()
        };
        player.apply_plan(&CharacterPlan::live_editor(
            &state,
            phase,
            pet,
            editor.mod_catalog(),
            pose,
        )?)?;
        Ok((player, state))
    }
    fn render_actor(
        &self,
        editor: &EditorSession,
        slot: usize,
        pet: Option<&crate::PetAppearance>,
        standing: bool,
        pose: &EvaluatedAnimPose,
    ) -> Result<String> {
        let (player, state) = self.actor(editor, slot, pet, standing, pose)?;
        let pasted = editor.code_applied(slot)?;
        let list = if pose.parts.is_empty() {
            player.draw_list()
        } else {
            Rig::new(&player, pose)?.draw_list(&player)
        };
        encode_draw_list_v1(
            &list,
            player.movie.tree().swf_sha256(),
            &state,
            editor.mode,
            pasted,
            &player.snapshot_warnings(pasted).collect::<Vec<_>>(),
        )
    }

    pub fn compose_background(&self, editor: &EditorSession) -> Result<String> {
        let scene = editor.scene();
        let role = if scene.base_frame().is_some() {
            TimelineRole::Base
        } else {
            TimelineRole::Backdrop
        };
        let tree = self.movie(role)?.tree();
        let c = editor.state(editor.active_slot())?.character;
        let frame = i64::from(scene.background);
        let (clip, tint) = if role == TimelineRole::Base {
            let colors = [
                ("bg1", tint(&c, ColorField::BackgroundPrimaryRgb, 20)?),
                ("bg2", tint(&c, ColorField::BackgroundSecondaryRgb, 20)?),
            ];
            (
                compose_colored_clip(tree, tree.root_symbol(), frame, &[], &colors)?,
                ColorTransform::IDENTITY,
            )
        } else {
            (
                compose_clip(tree, tree.root_symbol(), frame, &[])?,
                tint(
                    &c,
                    ColorField::BackgroundTintRgb,
                    c[NumberField::BackgroundTintStep],
                )?,
            )
        };
        scene_json(tree, clip, tint, editor.mode)
    }

    pub fn compose_foreground(&self, editor: &EditorSession) -> Result<String> {
        let tree = self.movie(TimelineRole::Foreground)?.tree();
        let selected = i64::from(editor.scene().foreground);
        let root = tree.root_symbol();
        let clip = match (root, selected) {
            (25649, 0) => compose_clip(tree, root, 1, &[])?,
            (25648, 0) => ClipSnapshot {
                draw_list: DrawList::default(),
                warnings: vec![],
            },
            (25649, _) => {
                let frame = tree
                    .timeline(root)
                    .and_then(|t| t.frames.get(1))
                    .ok_or("missing open foreground frame")?;
                let mut matches = frame
                    .placements
                    .iter()
                    .filter(|p| p.symbol_id == 25648 && p.name.as_deref() == Some("fgx"));
                let depth = matches.next().ok_or("missing fgx selector")?.depth;
                if matches.next().is_some() || tree.timeline(25648).is_none() {
                    return Err("invalid fgx selector".into());
                }
                compose_clip(tree, root, 2, &[(&[depth], selected)])?
            }
            _ => compose_clip(tree, root, selected, &[])?,
        };
        let c = editor.state(editor.active_slot())?.character;
        scene_json(
            tree,
            clip,
            tint(
                &c,
                ColorField::ForegroundTintRgb,
                c[NumberField::ForegroundTintStep],
            )?,
            editor.mode,
        )
    }
}

fn tint(c: &Character, field: ColorField, step: i32) -> Result<ColorTransform> {
    Ok(ColorTransform::tint(
        u32::from_str_radix(&c[field].as_str()[2..], 16)?,
        step,
    )?)
}

/// Compose the ten placed icons in situ so identical symbols can have different slot colors.
pub fn compose_slot_bar(tree: &LayerTree, editor: &EditorSession) -> Result<String> {
    use ColorField::*;
    let root = tree
        .timeline(25837)
        .filter(|_| tree.root_symbol() == 25837)
        .ok_or("missing slot bar")?;
    let slot = tree.timeline(25833).ok_or("missing slot template")?;
    let icon = tree.timeline(25831).ok_or("missing slot portrait")?;
    let portrait = slot.frames[0]
        .placements
        .iter()
        .find(|p| p.symbol_id == 25831 && p.name.as_deref() == Some("char"))
        .ok_or("missing char placement")?;
    let mut frames = Vec::new();
    let mut colors = BTreeMap::new();
    for i in 0..chara_core::EDITOR_SLOTS {
        let name = format!("charslot{}", i + 1);
        let host = root.frames[0]
            .placements
            .iter()
            .find(|p| p.symbol_id == 25833 && p.name.as_ref() == Some(&name))
            .ok_or_else(|| format!("missing {name}"))?;
        let path = vec![host.depth, portrait.depth];
        let c = editor.state(i)?.character;
        let frame = i64::from(c[NumberField::IconId]);
        frames.push((path.clone(), frame));
        let receivers = &icon.frames[usize::from(icon.clamp_frame(frame)) - 1].placements;
        let mut channels = BTreeMap::new();
        for (name, field) in [
            ("head", SkinRgb1),
            ("eye1", Eye1Rgb1),
            ("eye2", Eye2Rgb1),
            ("c1", RearHairRgb1),
            ("c2", RearHairRgb2),
            ("c3", HairTipsRgb),
            ("c5", RearHairRgb3),
        ] {
            channels.insert(name, tint(&c, field, 20)?);
        }
        if let Some(p) = receivers.iter().find(|p| {
            p.name.as_deref() == Some("c3")
                && p.visible != Some(false)
                && tree.timeline(p.symbol_id).is_some()
        }) {
            frames.push((
                vec![host.depth, portrait.depth, p.depth],
                i64::from(c[NumberField::HairHighlightFrame]),
            ));
        }
        colors.insert(path, channels);
    }
    if let Some(p) = root.frames[0]
        .placements
        .iter()
        .find(|p| p.symbol_id == 25836)
    {
        frames.push((vec![p.depth], (editor.active_slot() + 1) as i64));
    }
    let overrides: Vec<_> = frames
        .iter()
        .map(|(path, frame)| (path.as_slice(), *frame))
        .collect();
    let clip = crate::clip::compose_scoped_clip(tree, 25837, 1, &overrides, |p, path| {
        colors
            .get(path)
            .and_then(|channels| channels.get(p.name.as_deref()?))
            .copied()
            .unwrap_or(p.color)
    })?;
    scene_json(tree, clip, ColorTransform::IDENTITY, editor.mode)
}

fn scene_json(
    tree: &LayerTree,
    mut clip: ClipSnapshot,
    tint: ColorTransform,
    mode: CompatMode,
) -> Result<String> {
    if tint != ColorTransform::IDENTITY {
        for cmd in clip
            .draw_list
            .commands
            .iter_mut()
            .chain(clip.draw_list.masks.iter_mut().flatten())
        {
            cmd.color = tint.compose(cmd.color);
        }
    }
    clip.draw_list.encode_v1(
        tree.swf_sha256(),
        DrawListV1Parameters {
            mode,
            code_applied: false,
            pose: 0,
            shirt: 0,
        },
        clip.warnings.iter().map(String::as_str),
    )
}
