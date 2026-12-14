use crate::{Character, CompatMode, Error, NumberField::*, RawCharacter, ANIMATED, TARGETS};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlotId(u8);
impl SlotId {
    pub fn new(n: i32) -> Result<Self, Error> {
        if (1..=10).contains(&n) {
            Ok(Self(n as u8))
        } else {
            Err(Error::new("slotId", None, None, "slot outside 1..10"))
        }
    }
    pub fn get(self) -> usize {
        self.0 as usize
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BlinkSeed(i32);
impl BlinkSeed {
    pub fn get(self) -> i32 {
        self.0
    }
    pub fn new(n: i32) -> Result<Self, Error> {
        if (20..=49).contains(&n) {
            Ok(Self(n))
        } else {
            Err(Error::new(
                "blinkCountdown",
                None,
                None,
                "initial value outside 20..49",
            ))
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Flag {
    One = 1,
    Two = 2,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Zoom {
    One = 1,
    Two,
    Three,
    Four,
    Five,
    Png = 10,
    Map = 11,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum MapMode {
    Normal = 1,
    First,
    Second,
    Third,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MapSnapshot {
    pub pose_id: i32,
    pub editor_zoom: Zoom,
    pub figure_width_step: i32,
    pub figure_height_step: i32,
    pub head_order_frame: i32,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BodyMap {
    pub mode: MapMode,
    pub saved: MapSnapshot,
}
impl Default for BodyMap {
    fn default() -> Self {
        Self {
            mode: MapMode::Normal,
            saved: MapSnapshot {
                pose_id: 1,
                editor_zoom: Zoom::One,
                figure_width_step: 1,
                figure_height_step: 1,
                head_order_frame: 1,
            },
        }
    }
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EditorPass {
    pub body_map: BodyMap,
    pub editor_zoom: Zoom,
    pub posture_mode: Flag,
    pub pose_update_gate: Flag,
    pub geometry_gate: Flag,
    pub adjustment_gate: Flag,
    pose_bank_offset: i32,
    pub blink_countdown: i32,
}
impl EditorPass {
    pub fn new(seed: BlinkSeed) -> Self {
        Self {
            body_map: BodyMap::default(),
            editor_zoom: Zoom::One,
            posture_mode: Flag::One,
            pose_update_gate: Flag::One,
            geometry_gate: Flag::One,
            adjustment_gate: Flag::One,
            pose_bank_offset: 0,
            blink_countdown: seed.0,
        }
    }
    pub fn pose_bank_offset(&self) -> i32 {
        self.pose_bank_offset
    }
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StudioPass {
    pub studio_pose_update: Flag,
    studio_bank_offset: i32,
    pub studio_blink_countdown: i32,
}
impl StudioPass {
    pub fn studio_bank_offset(&self) -> i32 {
        self.studio_bank_offset
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Studio<T = String> {
    pub actor_presence: i32,
    pub studio_facing: i32,
    pub chat_text: T,
    pub studio_zoom_step: i32,
    pub scene_x: f64,
    pub scene_y: f64,
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Pass {
    Editor(EditorPass),
    Studio(StudioPass),
}
#[derive(Clone, Debug, PartialEq)]
pub struct Runtime {
    pub update_scope: Flag,
    pub emote_height_offset: i32,
    pub tint_strength: f64,
    pub legacy_pet_shadow: Option<i32>,
    pub pass: Pass,
}
#[derive(Clone, Debug, PartialEq)]
pub struct CharacterState {
    pub adjust: crate::Adjustments,
    pub slot_id: SlotId,
    pub character: Character,
    pub studio: Studio,
    pub runtime: Runtime,
    pub frame_requests: Vec<FrameRequest>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum FrameAction {
    StopAt(i64),
    PlayLabel(String),
}
/// A request has exactly one action and never records an observed frame.
/// ```compile_fail
/// use chara_core::{FrameAction, FrameRequest};
/// FrameRequest::new("actor", FrameAction::StopAt(0), FrameAction::PlayLabel("ani2".into()));
/// ```
/// ```compile_fail
/// use chara_core::{FrameAction, FrameRequest};
/// let mut request = FrameRequest::new("actor", FrameAction::StopAt(2)).unwrap();
/// request.current_frame = 2;
/// ```
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FrameRequest {
    target: &'static str,
    action: FrameAction,
}
impl FrameRequest {
    pub fn new(target: &str, action: FrameAction) -> Result<Self, Error> {
        let target = TARGETS
            .iter()
            .copied()
            .find(|s| *s == target)
            .ok_or_else(|| Error::new("target", None, None, "unknown frame target"))?;
        if let FrameAction::PlayLabel(label) = &action {
            let n = label
                .strip_prefix("ani")
                .map(|s| s.strip_prefix('-').unwrap_or(s));
            if !ANIMATED.contains(&target)
                || !n.is_some_and(|s| {
                    !s.is_empty() && !s.starts_with('0') && s.bytes().all(|b| b.is_ascii_digit())
                })
            {
                return Err(Error::new(
                    "playLabel",
                    None,
                    None,
                    "invalid animation target or label",
                ));
            }
        }
        Ok(Self { target, action })
    }
    pub fn target(&self) -> &'static str {
        self.target
    }
    pub fn action(&self) -> &FrameAction {
        &self.action
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Actor {
    slot: SlotId,
    pub character: RawCharacter,
    pub studio: Studio<Option<String>>,
    pub legacy_pet_shadow: Option<i32>,
    studio_bank_offset: i32,
    pub studio_blink_countdown: i32,
    pub frame_requests: Vec<FrameRequest>,
    emote_height_offset: i32,
}
impl Actor {
    pub fn new(slot: SlotId, seed: BlinkSeed) -> Self {
        let i = slot.get() - 1;
        Self {
            slot,
            character: RawCharacter::initial(slot),
            studio: Studio {
                actor_presence: 1,
                studio_facing: 1,
                chat_text: Some(String::new()),
                studio_zoom_step: 1,
                scene_x: [80., 180., 280., 380., 480., 580., 680., 780., 780., 780.][i],
                scene_y: [414., 436., 414., 436., 414., 436., 414., 436., 436., 436.][i],
            },
            legacy_pet_shadow: None,
            studio_bank_offset: 1,
            studio_blink_countdown: seed.0,
            frame_requests: Vec::new(),
            emote_height_offset: 1,
        }
    }
    pub fn slot(&self) -> SlotId {
        self.slot
    }
    pub fn state(&self, ctx: &Context, view: View) -> Result<CharacterState, Error> {
        let s = &self.studio;
        if !s.scene_x.is_finite() || !s.scene_y.is_finite() {
            return Err(Error::new(
                "studio",
                Some(self.slot.get()),
                None,
                "non-finite coordinate",
            ));
        }
        Ok(CharacterState {
            adjust: crate::Adjustments::default(),
            slot_id: self.slot,
            character: self.character.checked(self.slot)?,
            studio: Studio {
                actor_presence: s.actor_presence,
                studio_facing: s.studio_facing,
                chat_text: s.chat_text.clone().ok_or_else(|| {
                    Error::new("chatText", Some(self.slot.get()), None, "undefined text")
                })?,
                studio_zoom_step: s.studio_zoom_step,
                scene_x: s.scene_x,
                scene_y: s.scene_y,
            },
            runtime: Runtime {
                update_scope: ctx.update_scope,
                emote_height_offset: self.emote_height_offset,
                tint_strength: f64::from(ctx.tint_step) / 20.,
                legacy_pet_shadow: self.legacy_pet_shadow,
                pass: match view {
                    View::Editor => Pass::Editor(ctx.editor.clone()),
                    View::Studio => Pass::Studio(StudioPass {
                        studio_pose_update: ctx.studio_pose_update,
                        studio_bank_offset: self.studio_bank_offset,
                        studio_blink_countdown: self.studio_blink_countdown,
                    }),
                },
            },
            frame_requests: self.frame_requests.clone(),
        })
    }
    fn stop(&mut self, target: &'static str, n: impl Into<i64>) {
        self.frame_requests.push(
            FrameRequest::new(target, FrameAction::StopAt(n.into())).expect("documented target"),
        );
    }
    fn tick_studio(&mut self, pose_update: Flag) {
        self.frame_requests.clear();
        if self.studio.actor_presence != 2 {
            return;
        }
        if pose_update == Flag::Two {
            self.studio_bank_offset = self.pose(self.studio_bank_offset);
        }
        self.geometry(View::Studio);
    }
    fn pose(&mut self, previous_offset: i32) -> i32 {
        let p = self.character[PoseId];
        let offset = if let Some((bank, offset)) = pose_bank(p) {
            self.stop("actor.figure", bank);
            offset
        } else {
            previous_offset
        };
        self.stop("actor.figure.pose", i64::from(p) - i64::from(offset));
        offset
    }
    pub fn set_emote_height_offset(&mut self, n: i32) -> Result<(), Error> {
        if n != 1 && !EMOTE_HEIGHTS.contains(&n) {
            return Err(Error::new(
                "emoteHeightOffset",
                Some(self.slot.get()),
                None,
                "unknown height offset",
            ));
        }
        self.emote_height_offset = n;
        Ok(())
    }
    pub fn highlight_visible(&self) -> bool {
        self.character[HairHighlightFrame] != 0
    }
    // Only the phase-one geometry families; requests describe arguments, not resulting frames.
    fn geometry(&mut self, view: View) {
        if let Some(offset) = emote_height(self.character[HeadHeightStep]) {
            self.emote_height_offset = offset;
        }
        if view == View::Editor {
            self.stop(
                "actor.figure.pose.head.head",
                self.character[HeadOrderFrame],
            );
        }
        self.stop(
            "actor.figure.pose.head.head.fronthair.fronthair.fronthair",
            self.character[FrontHairId],
        );
        if self.highlight_visible() || view == View::Studio {
            self.stop(
                "actor.figure.pose.head.head.fronthair.fronthair.fronthair.c3",
                self.character[HairHighlightFrame],
            );
        }
        self.stop("actor.figure.pose.torso.shirt", self.character[ShirtId]);
        self.stop("actor.figure.pose.waist.shirt", self.character[ShirtId]);
        self.stop(
            "actor.figure.pose.nearProp.weapon",
            self.character[NearPropId],
        );
        self.stop(
            "actor.figure.pose.farProp.weapon",
            self.character[FarPropId],
        );
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum View {
    Editor,
    Studio,
}

/// The final bank contains only poses 601..=603. An unknown pose leaves the bank unchanged.
pub fn pose_bank(pose: i32) -> Option<(i32, i32)> {
    (1..=603).contains(&pose).then(|| {
        let offset = (pose - 1) / 25;
        (offset + 1, offset * 25)
    })
}
const EMOTE_HEIGHTS: [i32; 20] = [
    150, 153, 156, 159, 161, 164, 167, 170, 172, 175, 118, 121, 124, 128, 132, 135, 138, 141, 144,
    147,
];
pub fn emote_height(step: i32) -> Option<i32> {
    EMOTE_HEIGHTS
        .get(usize::try_from(i64::from(step) - 1).ok()?)
        .copied()
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Context {
    pub editor: EditorPass,
    pub update_scope: Flag,
    pub studio_pose_update: Flag,
    tint_step: u8,
    pub customizer_open: bool,
    pub blinking_attached: bool,
}
impl Context {
    pub fn new(seed: BlinkSeed) -> Self {
        Self {
            editor: EditorPass::new(seed),
            update_scope: Flag::One,
            studio_pose_update: Flag::One,
            tint_step: 0,
            customizer_open: false,
            blinking_attached: true,
        }
    }
    pub fn tick_studio(&mut self, actors: &mut [Actor]) {
        for a in actors {
            a.tick_studio(self.studio_pose_update);
        }
        self.studio_pose_update = Flag::One;
    }
    pub fn set_tint_step(&mut self, step: u8) -> Result<(), Error> {
        if step > 20 {
            return Err(Error::new(
                "tintStrength",
                None,
                None,
                "tint step outside 0..20",
            ));
        }
        self.tint_step = step;
        Ok(())
    }
    pub fn tick_editor(&mut self, actor: &mut Actor) {
        actor.frame_requests.clear();
        let full = self.update_scope == Flag::Two;
        let stand = self.editor.posture_mode == Flag::Two;
        if stand || (full && self.editor.pose_update_gate == Flag::One) {
            if stand {
                actor.stop("actor.figure", 1);
                actor.stop("actor.figure.pose", 1);
            } else {
                self.editor.pose_bank_offset = actor.pose(self.editor.pose_bank_offset);
            }
        }
        if self.editor.geometry_gate == Flag::One
            && (full || self.editor.adjustment_gate == Flag::One)
        {
            actor.geometry(View::Editor);
        }
        self.update_scope = Flag::One;
    }
    pub fn enter_map(&mut self, actor: &mut Actor, mode: MapMode) {
        self.customizer_open = false;
        self.editor.body_map.mode = mode;
        if mode == MapMode::Normal {
            return;
        }
        let c = &mut actor.character;
        self.editor.body_map.saved = MapSnapshot {
            pose_id: c[PoseId],
            editor_zoom: self.editor.editor_zoom,
            figure_width_step: c[FigureWidthStep],
            figure_height_step: c[FigureHeightStep],
            head_order_frame: c[HeadOrderFrame],
        };
        c[FigureWidthStep] = 1;
        c[FigureHeightStep] = 1;
        c[PoseId] = 599 + mode as i32;
        if mode == MapMode::Third {
            c[HeadOrderFrame] = 4;
            self.editor.editor_zoom = Zoom::Two;
        } else {
            self.editor.editor_zoom = Zoom::Map;
        }
        self.editor.posture_mode = Flag::One;
        self.editor.pose_update_gate = Flag::One;
        self.update_scope = Flag::Two;
        self.tick_editor(actor);
        for target in ANIMATED {
            actor.stop(target, 1);
        }
        self.blinking_attached = false;
    }
    pub fn return_from_map(&mut self, actor: &mut Actor, customizer_page: u32) {
        self.customizer_open = customizer_page >= 1;
        if self.editor.body_map.mode == MapMode::Normal {
            return;
        }
        let s = self.editor.body_map.saved;
        let c = &mut actor.character;
        c[PoseId] = s.pose_id;
        c[FigureWidthStep] = s.figure_width_step;
        c[FigureHeightStep] = s.figure_height_step;
        c[HeadOrderFrame] = s.head_order_frame;
        self.editor.editor_zoom = s.editor_zoom;
        self.editor.posture_mode = Flag::One;
        self.editor.pose_update_gate = Flag::One;
        self.editor.body_map.mode = MapMode::Normal;
        self.update_scope = Flag::Two;
        self.tick_editor(actor);
        self.blinking_attached = true;
    }
    pub fn begin_png(&mut self, actor: &mut Actor) {
        self.editor.body_map.saved.editor_zoom = self.editor.editor_zoom;
        self.editor.editor_zoom = Zoom::Png;
        self.enter_map(actor, self.editor.body_map.mode);
    }
    pub fn finish_png(&mut self, actor: &mut Actor, page: u32) {
        self.editor.editor_zoom = self.editor.body_map.saved.editor_zoom;
        self.return_from_map(actor, page);
    }
    pub fn close_ui(&mut self) {
        self.customizer_open = false;
    }
    pub(crate) fn allow_output(
        &self,
        mode: CompatMode,
        key: &str,
        slot: Option<usize>,
    ) -> Result<(), Error> {
        if mode == CompatMode::Strict && self.editor.body_map.mode != MapMode::Normal {
            Err(Error::new(
                key,
                slot,
                None,
                "restore body map before strict serialization or sanitation",
            ))
        } else {
            Ok(())
        }
    }
}
