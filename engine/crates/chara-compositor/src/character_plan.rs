use crate::{
    bindings::{literal, CHANNELS, SELECTORS},
    invalid, ColorTransform, Error, Matrix, Player, Result,
};
use chara_core::{
    AnimationPhase, Character, CharacterState, ColorField, EditorPass, Flag, FrameAction,
    FrameRequest, MapMode,
    NumberField::{self, *},
    Pass, Zoom, ANIMATED,
};
use std::collections::BTreeMap;

/// Resolved local writes for a static actor. A missing property means no setter, not identity.
#[derive(Default)]
pub(super) struct NodePlan {
    pub replacement: Option<Vec<crate::DrawCommand>>,
    pub frames: Vec<i64>,
    pub visible: Option<bool>,
    pub color: Option<ColorTransform>,
    pub transform: LocalTransform,
    pub record_head: bool,
    pub head_offset: Option<(f64, f64)>,
    pub children: BTreeMap<String, NodePlan>,
}

#[derive(Default)]
pub(super) struct LocalTransform {
    pub x: Option<f64>,
    pub y: Option<f64>,
    pub sx: Option<f64>,
    pub sy: Option<f64>,
    pub rotation: Option<f64>,
}

impl LocalTransform {
    /// Replace only specified local properties. Keep the angle between the two authored axes.
    pub(super) fn apply(&self, m: &mut Matrix) -> Option<&'static str> {
        m.tx = self.x.unwrap_or(m.tx);
        m.ty = self.y.unwrap_or(m.ty);
        if self.sx.is_none() && self.sy.is_none() && self.rotation.is_none() {
            return None;
        }
        let (x, y) = (m.a.hypot(m.b), m.c.hypot(m.d));
        let reflected = m.a * m.d < m.b * m.c;
        let skewed = (m.a * m.c + m.b * m.d).abs() > f64::EPSILON * 8. * x * y;
        let degenerate = x == 0. || y == 0.;
        let diagnostic = if degenerate {
            Some("degenerate local axes")
        } else if reflected || skewed {
            Some("reflected or skewed local axes")
        } else {
            None
        };
        if let (Some(sx), Some(sy), Some(degrees)) = (self.sx, self.sy, self.rotation) {
            *m = Matrix::local(m.tx, m.ty, sx, sy, degrees);
            return diagnostic;
        }
        // Use signed X for the exterior mirror. A collapsed axis has no known direction.
        let sign = if reflected { -1. } else { 1. };
        let angle = (sign * m.b).atan2(sign * m.a);
        if let Some(sx) = self.sx.filter(|_| x != 0.) {
            m.a *= sx / (sign * x);
            m.b *= sx / (sign * x);
        }
        if let Some(sy) = self.sy.filter(|_| y != 0.) {
            m.c *= sy / y;
            m.d *= sy / y;
        }
        if let Some(degrees) = self.rotation.filter(|_| x != 0.) {
            let (sin, cos) = (degrees.to_radians() - angle).sin_cos();
            (m.a, m.b) = (cos * m.a - sin * m.b, sin * m.a + cos * m.b);
            (m.c, m.d) = (cos * m.c - sin * m.d, sin * m.c + cos * m.d);
        }
        diagnostic
    }
}

#[derive(Default)]
pub struct CharacterPlan {
    pub(super) root: NodePlan,
    pub(super) warnings: Vec<String>,
}

/// Appearance from the equipped inventory record, never inferred from an offline code.
pub struct PetAppearance {
    pub model: u16,
    pub colors: [u32; 4],
    pub outline: bool,
    pub tint_rgb: u32,
    pub tint_step: i32,
}

const BODY: [&str; 19] = [
    "backhair",
    "backfoot",
    "backhand",
    "backweapon",
    "backshoulder",
    "backthigh",
    "belt",
    "body",
    "cape",
    "foot",
    "handx",
    "head",
    "scarf",
    "shield.shield",
    "shoulder",
    "tail",
    "thigh",
    "weapon",
    "wings",
];
const S: [f64; 20] = [
    1., 1.05, 1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.40, 1.45, 1.50, 0.55, 0.60, 0.65, 0.70, 0.75,
    0.80, 0.85, 0.90, 0.95,
];
const T: [f64; 20] = [
    0.80, 0.84, 0.88, 0.92, 0.96, 1., 1.03, 1.06, 1.09, 1.12, 1.15, 0.48, 0.51, 0.54, 0.57, 0.60,
    0.64, 0.68, 0.72, 0.76,
];
const SIZE: [f64; 30] = [
    1., 1.03, 1.06, 1.09, 1.12, 1.15, 1.18, 1.21, 1.24, 1.27, 0.70, 0.73, 0.76, 0.79, 0.82, 0.85,
    0.88, 0.91, 0.94, 0.97, 0.65, 0.60, 0.55, 0.50, 0.45, 1.30, 1.35, 1.40, 1.45, 1.50,
];
fn scale(table: &[f64], c: &Character, f: NumberField) -> Option<f64> {
    table
        .get(usize::try_from(i64::from(c[f]) - 1).ok()?)
        .copied()
}
fn tick_scale(table: &[f64], tick: i32) -> Option<f64> {
    Some(match tick {
        n @ -17..=-10 => table[11] + f64::from(n + 9) * (table[11] - 0.15 * table[0]) / 8.,
        n @ 11..=40 => table[10] + f64::from(n - 10) * (3. * table[0] - table[10]) / 30.,
        n @ -9..=-1 => table[(n + 20) as usize],
        n @ 0..=10 => table[n as usize],
        _ => return None,
    })
}

/// Percentage relative to Reset, using the same non-linear curve as the receiver.
pub fn adjust_percent(field: NumberField, tick: i32) -> Option<i32> {
    let table = match field.index() {
        149 | 150 | 154 | 155 | 159 | 160 | 164 | 165 | 169 | 170 | 174 | 175 | 179 | 180 | 184
        | 185 | 189 | 190 | 211 | 212 | 250 | 251 | 254 | 255 => &T,
        _ => &S,
    };
    Some((100. * tick_scale(table, tick)? / table[0]).round() as i32)
}

fn adjusted_scale(table: &[f64], state: &CharacterState, f: NumberField, axis: u8) -> Option<f64> {
    let Some(edit) = state.adjust.get(f) else {
        return scale(table, &state.character, f);
    };
    let v = tick_scale(table, edit.value)?;
    Some(if edit.flips & axis != 0 { -v } else { v })
}
fn rgb(c: &Character, f: ColorField) -> u32 {
    u32::from_str_radix(&c[f].as_str()[2..], 16).expect("typed chara-core RGB")
}
fn path(s: &str) -> Vec<&str> {
    if s.is_empty() {
        vec![]
    } else {
        s.split('.').collect()
    }
}
fn eyes(c: &Character) -> Option<(i32, i32)> {
    let (a, b) = (c[Eye1Id], c[Eye2Id]);
    Some(match c[ExpressionPresetId] {
        1 => (a, b),
        2 => (35, 35),
        3 => (35, b),
        4 => (a, 35),
        5 => (34, 34),
        6 => (34, b),
        7 => (a, 34),
        p @ 8..=40 => {
            let n = [
                37, 38, 39, 44, 50, 58, 43, 40, 41, 42, 46, 91, 49, 47, 48, 51, 52, 53, 54, 55, 56,
                57, 59, 60, 89, 90, 91, 92, 94, 96, 98, 99, 103,
            ][(p - 8) as usize];
            (n, n)
        }
        _ => return None,
    })
}

impl Player<'_> {
    /// Execute recorded core requests in order, including repeated requests. Missing receivers are errors.
    pub fn apply_request(&mut self, r: &FrameRequest) -> Result<()> {
        let p = path(
            literal(r.target()).ok_or_else(|| Error(format!("unmapped target {}", r.target())))?,
        );
        match r.action() {
            FrameAction::StopAt(k) => self.goto(&p, *k),
            FrameAction::PlayLabel(label) => self.play_label(&p, label),
        }
    }
    /// Full appearance on a live player, honoring the recorded bank/pose navigation.
    pub fn apply_full_appearance(&mut self, state: &CharacterState) -> Result<()> {
        let plan = CharacterPlan::build(state, None, None)?;
        self.apply_plan(&plan)
    }
}

impl CharacterPlan {
    /// Complete, stopped Editor preview. Does not require a prior tick or mutate the slot.
    pub fn editor(state: &CharacterState) -> Result<Self> {
        match &state.runtime.pass {
            Pass::Editor(editor) => Self::build(state, Some(editor), None),
            Pass::Studio(_) => invalid("static Editor plan requires an Editor state"),
        }
    }

    pub fn editor_with_mods(
        state: &CharacterState,
        catalog: &chara_core::ModCatalog,
    ) -> Result<Self> {
        let mut plan = Self::editor(state)?;
        plan.apply_mods(&state.character, catalog, None, false);
        Ok(plan)
    }

    pub(crate) fn live_editor(
        state: &CharacterState,
        phase: AnimationPhase,
        pet: Option<&PetAppearance>,
        catalog: &chara_core::ModCatalog,
        anim: &crate::animation::EvaluatedAnimPose,
    ) -> Result<Self> {
        let Pass::Editor(editor) = &state.runtime.pass else {
            return invalid("expected editor state");
        };
        let mut plan = Self::build(state, Some(editor), pet)?;
        for (target, frame) in ANIMATED.into_iter().zip(phase.frames) {
            if frame != 1 {
                plan.stop(literal(target).unwrap(), frame);
            }
        }
        for (route, frame) in [
            ("char.char.head.head.eye1", anim.eyes_frame),
            ("char.char.head.head.eye2", anim.eyes_frame),
            ("char.char.head.head.mouth", anim.mouth_frame),
            ("char.char.handx.handx", anim.hand_left_frame),
            ("char.char.backhand.handx", anim.hand_right_frame),
        ] {
            if let Some(n) = frame {
                plan.node(route).frames.clear();
                plan.stop(route, n);
            }
        }
        let closed = phase.eyes_closed && anim.eyes_frame.is_none();
        if closed {
            plan.blink_visibility(true, state.character[EyeHighlightMode]);
        }
        plan.apply_mods(&state.character, catalog, pet, closed);
        Ok(plan)
    }

    pub(super) fn node(&mut self, route: &str) -> &mut NodePlan {
        let mut node = &mut self.root;
        for key in route.split('.').filter(|k| !k.is_empty()) {
            node = node.children.entry(key.to_owned()).or_default();
        }
        node
    }
    fn stop(&mut self, route: &str, frame: impl Into<i64>) {
        self.node(route).frames.push(frame.into());
    }
    fn show(&mut self, route: &str, visible: bool) {
        self.node(route).visible = Some(visible);
    }
    fn build(
        state: &CharacterState,
        static_editor: Option<&EditorPass>,
        pet: Option<&PetAppearance>,
    ) -> Result<Self> {
        let mut plan = Self::default();
        let c = &state.character;
        let editor = match &state.runtime.pass {
            Pass::Editor(e) => Some(e),
            Pass::Studio(_) => None,
        };
        let on = editor.is_some() || state.studio.actor_presence == 2;
        plan.root.visible = Some(on);
        if !on {
            return Ok(plan);
        }
        let stand = editor.is_some_and(|e| e.posture_mode == Flag::Two);
        if let Some(editor) = static_editor {
            if stand {
                plan.stop("char", 1);
                plan.stop("char.char", 1);
            } else {
                let mut offset = editor.pose_bank_offset();
                if let Some((bank, base)) = chara_core::pose_bank(c[PoseId]) {
                    plan.stop("char", bank);
                    offset = base;
                } else {
                    plan.warnings.push(format!(
                        "NO VERIFICADO N2: pose {} outside 1..603; retaining bank offset {offset}",
                        c[PoseId]
                    ));
                }
                plan.stop("char.char", i64::from(c[PoseId]) - i64::from(offset));
            }
            for target in ANIMATED {
                plan.stop(literal(target).unwrap(), 1);
            }
            for field in [
                WingAnimation,
                CapeAnimation,
                TailAnimation,
                BackHairAnimation,
                FrontHairAnimation,
            ] {
                if !(0..=11).contains(&c[field]) {
                    plan.warnings.push(format!("NO VERIFICADO N4: {} requests ani{} outside the documented labels; static stop at 1",field.name(),c[field]));
                }
            }
            plan.pet(c, pet)?;
        } else {
            for r in &state.frame_requests {
                if matches!(r.target(), "actor.figure" | "actor.figure.pose") {
                    if let FrameAction::StopAt(frame) = r.action() {
                        plan.stop(literal(r.target()).unwrap(), *frame);
                    }
                }
            }
        }
        if !stand && c[PoseId] == 160 {
            plan.warnings.push(
                "NO VERIFICADO N7: pose 160 (bank 7, frame 10) frame action not executed".into(),
            );
        }
        let preset = eyes(c);
        plan.stop("char.char.head", 1);
        for &(route, f) in SELECTORS {
            let value = match f {
                HeadOrderFrame if editor.is_none() => continue,
                HeadOrientationFrame | NearHandId if stand => 1,
                FarHandId if stand => 2,
                Eye1Id | Eye2Id => match preset {
                    Some((left, right)) => {
                        if f == Eye1Id {
                            left
                        } else {
                            right
                        }
                    }
                    None => continue,
                },
                HairHighlightFrame if c[f] == 0 && editor.is_some() => continue,
                ShadowId | Effect1Id | Effect2Id if c[f] < 1 => continue,
                EmoteId if c[f] < 2 => continue,
                _ => c[f],
            };
            if matches!(f, Pupil1Id | Pupil2Id) {
                let (which, n) = if f == Pupil1Id {
                    ("eye1", 2)
                } else {
                    ("eye2", 3)
                };
                plan.stop(
                    &format!("char.char.head.head.{which}.{which}"),
                    if c[EyeCameraMode] == 1 { 1 } else { n },
                );
            }
            plan.stop(route, value);
            if matches!(f, NearWristwearId | FarWristwearId) {
                plan.stop(route, value);
            }
        }
        plan.geometry(state, stand)?;
        plan.visibility(state);
        for &(route, key, outline) in CHANNELS {
            let node = plan.node(route);
            node.color = Some(ColorTransform::with_tint(rgb(c, key), 1.));
            if outline {
                node.visible = Some(c[ShowOutlines] == 1);
            }
        }
        let mut strength = state.runtime.tint_strength;
        let mut tint = |field: NumberField, color| {
            let step = c[field];
            if (0..=20).contains(&step) {
                strength = f64::from(step) / 20.;
            } else {
                plan.warnings.push(format!(
                    "NO VERIFICADO V3: {}={step}; retaining tintStrength {strength}",
                    field.name()
                ));
            }
            ColorTransform::with_tint(rgb(c, color), strength)
        };
        let body = tint(BodyTintStep, ColorField::BodyTintRgb);
        let fx = tint(Effect1TintStep, ColorField::Effect1TintRgb);
        let fx2 = tint(Effect2TintStep, ColorField::Effect2TintRgb);
        for branch in BODY {
            plan.node(&format!("char.char.{branch}")).color = Some(body);
        }
        for (route, ct) in [("char.shadow", body), ("char.fx", fx), ("char.fx2", fx2)] {
            plan.node(route).color = Some(ct);
        }
        Ok(plan)
    }
    fn pet(&mut self, c: &Character, record: Option<&PetAppearance>) -> Result<()> {
        self.show("pet", c[EquippedPetSlot] > 0 && record.is_some());
        if c[EquippedPetSlot] < 1 {
            return Ok(());
        }
        if let Some(pet) = record {
            if pet.model == 0 {
                return invalid("expected positive pet model");
            }
            self.stop("pet", pet.model);
            self.node("pet").color = Some(ColorTransform::tint(pet.tint_rgb, pet.tint_step)?);
            for (route, rgb) in ["pet.c1", "pet.c2", "pet.c3", "pet.c4"]
                .into_iter()
                .zip(pet.colors)
            {
                self.node(route).color = Some(ColorTransform::with_tint(rgb, 1.));
            }
            self.show("pet.c4", pet.outline);
        } else {
            self.warnings.push(format!(
                "NO VERIFICADO N5/V4: equipped pet slot {} has no inventory record; pet omitted",
                c[EquippedPetSlot]
            ));
        }
        if matches!(c[EquippedPetDepthMode], 1 | 2) {
            self.stop("", c[EquippedPetDepthMode]);
        }
        self.show("pet.chatpos", false);
        self.show("pet.shadow", c[EquippedPetShadowId] > 0);
        if c[EquippedPetShadowId] > 0 {
            self.stop("pet.shadow", c[EquippedPetShadowId]);
        }
        self.node("pet").transform = LocalTransform {
            x: Some(-60. + f64::from(c[EquippedPetOffsetX])),
            y: Some(7. + f64::from(c[EquippedPetOffsetY])),
            sx: scale(&S, c, EquippedPetScaleStepX),
            sy: scale(&S, c, EquippedPetScaleStepY),
            rotation: Some(f64::from(c[EquippedPetRotation])),
        };
        Ok(())
    }
    fn geometry(&mut self, state: &CharacterState, stand: bool) -> Result<()> {
        let c = &state.character;
        let offset = |f: NumberField| f64::from(state.adjust.get(f).map_or(c[f], |a| a.value));
        let (sx, sy, x, y) = match &state.runtime.pass {
            Pass::Editor(e) => {
                let (z, y) = match e.editor_zoom {
                    Zoom::One => (1.1, 425.),
                    Zoom::Two => (1.5, 480.),
                    Zoom::Three => (2., 555.),
                    Zoom::Four => (2.5, 630.),
                    Zoom::Five => (3., 710.),
                    Zoom::Png => (2.5, 900.),
                    Zoom::Map => (1.3, 460.),
                };
                (if c[EditorFacing] == 1 { z } else { -z }, z, None, y)
            }
            Pass::Studio(_) => {
                let st = &state.studio;
                let z = match st.studio_zoom_step {
                    n @ 1..=16 => f64::from(10 + (n - 1) * 2) / 10.,
                    n @ 17..=22 => f64::from(n - 13) / 10.,
                    n => return invalid(format!("unknown studio zoom {n}")),
                };
                (
                    if st.studio_facing == 1 { z } else { -z },
                    z,
                    Some(st.scene_x),
                    st.scene_y,
                )
            }
        };
        self.root.transform = LocalTransform {
            x,
            y: Some(y),
            sx: Some(sx),
            sy: Some(sy),
            rotation: None,
        };
        if matches!(state.runtime.pass, Pass::Studio(_)) {
            self.node("char.chatx").transform.sx = Some(sx.signum());
        }
        self.node("char").transform = LocalTransform {
            sx: scale(&SIZE, c, FigureWidthStep),
            sy: scale(&SIZE[..20], c, FigureHeightStep),
            rotation: Some(if stand {
                0.
            } else {
                f64::from(c[FigureRotation])
            }),
            ..Default::default()
        };
        for s in ["char.char.head.head", "char.char.backhair.backhair"] {
            let m = &mut self.node(s).transform;
            m.sx = scale(&SIZE, c, HeadWidthStep);
            m.sy = scale(&SIZE[..20], c, HeadHeightStep);
        }
        #[rustfmt::skip]
        let adjustments = [
            ("head.head.eye1",-7.5,-32.5,Eye1OffsetX,Eye1OffsetY,Eye1ScaleStepX,Eye1ScaleStepY,Eye1Rotation,&S),
            ("head.head.eye2",33.5,-32.5,Eye2OffsetX,Eye2OffsetY,Eye2ScaleStepX,Eye2ScaleStepY,Eye2Rotation,&S),
            ("head.head.eye1.eye1.pupil.pupil",0.,0.,Pupil1OffsetX,Pupil1OffsetY,Pupil1ScaleStepX,Pupil1ScaleStepY,Pupil1Rotation,&S),
            ("head.head.eye2.eye2.pupil.pupil",0.,0.,Pupil2OffsetX,Pupil2OffsetY,Pupil2ScaleStepX,Pupil2ScaleStepY,Pupil2Rotation,&S),
            ("head.head.eyebrow1",-11.5,-59.,Brow1OffsetX,Brow1OffsetY,Brow1ScaleStepX,Brow1ScaleStepY,Brow1Rotation,&S),
            ("head.head.eyebrow2",33.5,-58.5,Brow2OffsetX,Brow2OffsetY,Brow2ScaleStepX,Brow2ScaleStepY,Brow2Rotation,&S),
            ("head.head.mouth",13.,-7.,MouthOffsetX,MouthOffsetY,MouthScaleStepX,MouthScaleStepY,MouthRotation,&S),
            ("head.head.nose",19.,-17.,NoseOffsetX,NoseOffsetY,NoseScaleStepX,NoseScaleStepY,NoseRotation,&S),
            ("head.head.hat",4.,-62.,HatOffsetX,HatOffsetY,HatScaleStepX,HatScaleStepY,HatRotation,&T),
            ("head.head.glasses",10.,-25.,GlassesOffsetX,GlassesOffsetY,GlassesScaleStepX,GlassesScaleStepY,GlassesRotation,&T),
            ("head.head.other1",2.,-62.,HeadExtra1OffsetX,HeadExtra1OffsetY,HeadExtra1ScaleStepX,HeadExtra1ScaleStepY,HeadExtra1Rotation,&T),
            ("head.head.other2",2.,-62.,HeadExtra2OffsetX,HeadExtra2OffsetY,HeadExtra2ScaleStepX,HeadExtra2ScaleStepY,HeadExtra2Rotation,&T),
            ("head.head.other3",2.,-62.,HeadExtra3OffsetX,HeadExtra3OffsetY,HeadExtra3ScaleStepX,HeadExtra3ScaleStepY,HeadExtra3Rotation,&T),
            ("head.head.other4",2.,-62.,HeadExtra4OffsetX,HeadExtra4OffsetY,HeadExtra4ScaleStepX,HeadExtra4ScaleStepY,HeadExtra4Rotation,&T),
            ("head.head.accessory1",-12.,-13.,FaceExtra1OffsetX,FaceExtra1OffsetY,FaceExtra1ScaleStepX,FaceExtra1ScaleStepY,FaceExtra1Rotation,&T),
            ("head.head.accessory2",-12.,-13.,FaceExtra2OffsetX,FaceExtra2OffsetY,FaceExtra2ScaleStepX,FaceExtra2ScaleStepY,FaceExtra2Rotation,&T),
            ("head.head.accessory3",-12.,-13.,FaceExtra3OffsetX,FaceExtra3OffsetY,FaceExtra3ScaleStepX,FaceExtra3ScaleStepY,FaceExtra3Rotation,&T),
            ("head.head.ahoge",-4.,-93.,TuftOffsetX,TuftOffsetY,TuftScaleStepX,TuftScaleStepY,TuftRotation,&T),
            ("backhair.backhair.backhair.backhair",0.,0.,LooseHairOffsetX,LooseHairOffsetY,LooseHairScaleStepX,LooseHairScaleStepY,LooseHairRotation,&T),
            ("backhair.backhair.ponytail.ponytail",21.,-43.,PonytailOffsetX,PonytailOffsetY,PonytailScaleStepX,PonytailScaleStepY,PonytailRotation,&T),
            ("cape.cape.cape",0.,0.,CapeOffsetX,CapeOffsetY,CapeScaleStepX,CapeScaleStepY,CapeRotation,&S),
            ("tail.tail.tail",0.,0.,TailOffsetX,TailOffsetY,TailScaleStepX,TailScaleStepY,TailRotation,&S),
            ("wings.wing1.wing",0.,0.,WingPairOffsetX,WingPairOffsetY,WingPairScaleStepX,WingPairScaleStepY,WingPairRotation,&S),
            ("wings.wing2.wing",0.,0.,WingPairOffsetX,WingPairOffsetY,WingPairScaleStepX,WingPairScaleStepY,WingPairRotation,&S),
            ("weapon.weapon",0.,0.,NearPropOffsetX,NearPropOffsetY,NearPropScaleStep,NearPropScaleStep,NearPropRotation,&S),
            ("backweapon.weapon",0.,0.,FarPropOffsetX,FarPropOffsetY,FarPropScaleStep,FarPropScaleStep,FarPropRotation,&S),
            ("shield.shield",0.,0.,ShieldOffsetX,ShieldOffsetY,ShieldScaleStep,ShieldScaleStep,ShieldRotation,&S),
        ];
        for (route, x, y, xf, yf, rx, ys, angle, table) in adjustments {
            if (xf == NearPropOffsetX && matches!(c[PoseId],421..=504|529..=532))
                || (xf == FarPropOffsetX && matches!(c[PoseId], 451..=456))
            {
                continue;
            }
            self.node(&format!("char.char.{route}")).transform = LocalTransform {
                x: Some(x + offset(xf)),
                y: Some(y + offset(yf)),
                sx: adjusted_scale(table, state, rx, 1),
                sy: adjusted_scale(table, state, ys, 2),
                rotation: Some(f64::from(c[angle])),
            };
        }
        for (route, x, y, xf, yf, xfactor, yfactor) in [
            (
                "char.char.head.head.fronthair",
                8.,
                -81.,
                FrontHairOffsetX,
                FrontHairOffsetY,
                FrontHairScaleStepX,
                FrontHairScaleStepY,
            ),
            (
                "char.fx.fx",
                0.,
                0.,
                Effect1OffsetX,
                Effect1OffsetY,
                Effect1ScaleStepX,
                Effect1ScaleStepY,
            ),
            (
                "char.fx2.fx",
                0.,
                0.,
                Effect2OffsetX,
                Effect2OffsetY,
                Effect2ScaleStepX,
                Effect2ScaleStepY,
            ),
        ] {
            self.node(route).transform = LocalTransform {
                x: Some(x + offset(xf)),
                y: Some(y + offset(yf)),
                sx: adjusted_scale(&S, state, xfactor, 1),
                sy: adjusted_scale(&S, state, yfactor, 2),
                rotation: None,
            };
        }
        if matches!(state.runtime.pass, Pass::Editor(_)) {
            for (route, f) in [("char.fx", Effect1Rotation), ("char.fx2", Effect2Rotation)] {
                self.node(route).transform.rotation = Some(f64::from(c[f]));
            }
        }
        const BLUSH_Y: [f64; 15] = [
            -21., -23., -25., -27., -29., -31., -33., -35., -37., -9., -11., -13., -15., -17., -19.,
        ];
        self.node("char.char.head.head.blush").transform.y = scale(&BLUSH_Y, c, BlushPositionStep);
        if c[EmoteId] >= 2 {
            self.node("char.char.head").record_head = true;
            let height = chara_core::emote_height(c[HeadHeightStep])
                .unwrap_or(state.runtime.emote_height_offset);
            let special = c[EmoteId] == 10;
            let node = self.node("char.emote");
            node.transform.sx = Some(if special { -1. } else { sx.signum() });
            node.head_offset = Some((
                if special { 72. } else { -50. },
                (if special { 90. } else { 70. }) - f64::from(height),
            ));
        }
        if matches!(state.runtime.pass, Pass::Studio(_)) {
            self.studio_chat(state);
        }
        Ok(())
    }

    fn studio_chat(&mut self, state: &CharacterState) {
        const CHAT_FONT: [f64; 20] = [
            0., 2., -2., -2., 1., 1., -1., -1., 3., 3., 1., 1., -2., 2., 2., 0., 1., 0., 0., 2.,
        ];
        const NAME_FONT: [f64; 20] = [
            0., 2., 0., 0., 2., 2., 1., 1., 3., 3., 2., 2., -1., 2., 1., 0., 1., 0., 0., 3.,
        ];
        let c = &state.character;
        self.node("char.char.head").record_head = true;
        self.node("char.chatx").head_offset = Some((0., -160.));
        let text = &state.studio.chat_text;
        self.show("char.chatx.chatx", !text.is_empty());
        if !text.is_empty() {
            self.stop("char.chatx", c[ChatStyleId]);
            self.stop("char.chatx.chatx", c[BubbleId]);
            let lines = text.replace("\r\n", "\n").split(['\n', '\r']).count();
            let (frame, y) = match lines {
                1 => (
                    match text.encode_utf16().count() {
                        0..=5 => 1,
                        6..=7 => 2,
                        8..=10 => 3,
                        _ => 4,
                    },
                    -12.,
                ),
                2 => (5, -27.),
                3 => (6, -40.),
                4 => (7, -57.),
                _ => (8, -76.),
            };
            self.stop("char.chatx.chatx.chatx", frame);
            self.node("char.chatx.chatx.chatx.chatx").transform.y =
                scale(&CHAT_FONT, c, ChatFontId).map(|dy| y + dy);
        }
        if !c[chara_core::TextField::DisplayName].is_empty() {
            let style = match c[ChatStyleId] {
                1 | 13 => 29.,
                6 => -6.,
                8 => 30.,
                _ => 0.,
            };
            self.node("char.chatx.namex").transform.y =
                scale(&NAME_FONT, c, NameFontId).map(|dy| 4. + dy + style);
            self.show(
                "char.chatx.namex",
                matches!(c[ChatStyleId], 1 | 3 | 6 | 8 | 11 | 13),
            );
        }
    }
    fn visibility(&mut self, state: &CharacterState) {
        let c = &state.character;
        let mode = match &state.runtime.pass {
            Pass::Editor(e) => e.body_map.mode,
            Pass::Studio(_) => MapMode::Normal,
        };
        let pose = c[PoseId];
        let near = matches!(pose,421..=504|529..=532);
        let far = matches!(pose, 451..=456);
        for (name, mut on) in [
            ("head", c[ShowHead] == 1),
            ("backhair", c[ShowHead] == 1 && c[ShowHair] == 1),
            ("body", c[ShowBody] == 1),
            ("belt", c[ShowBody] == 1),
            ("scarf", c[ShowBody] == 1),
            ("wings", c[ShowBody] == 1),
            ("shoulder", c[ShowNearShoulder] == 1),
            ("backshoulder", c[ShowFarShoulder] == 1),
            ("handx", c[ShowNearHand] == 1),
            ("backhand", c[ShowFarHand] == 1),
            ("thigh", c[ShowNearThigh] == 1),
            ("backthigh", c[ShowFarThigh] == 1),
            ("foot", c[ShowNearFoot] == 1),
            ("backfoot", c[ShowFarFoot] == 1),
            (
                "weapon",
                c[ShowNearHand] == 1 && (near || c[NearPropId] > 0),
            ),
            (
                "backweapon",
                c[ShowFarHand] == 1 && (far || c[FarPropId] > 0),
            ),
            ("shield", c[ShowFarHand] == 1 && c[ShieldId] > 0),
        ] {
            on = match mode {
                MapMode::Third if name != "shield" => name == "head",
                MapMode::First if matches!(name, "wings" | "weapon" | "backweapon" | "shield") => {
                    false
                }
                MapMode::Second
                    if !matches!(name, "wings" | "weapon" | "backweapon" | "shield") =>
                {
                    false
                }
                _ => on,
            };
            self.show(&format!("char.char.{name}"), on);
        }
        if mode == MapMode::Third {
            self.show("char.char.shield.shield", false);
        }
        if matches!(mode, MapMode::First | MapMode::Third) {
            self.show("char.char.cape", false);
            self.show("char.char.tail", false);
        }
        for &(route, f) in SELECTORS {
            if matches!(
                f,
                NearSleeveId
                    | FarSleeveId
                    | NearSockId
                    | FarSockId
                    | NearGloveId
                    | FarGloveId
                    | NearWristwearId
                    | FarWristwearId
                    | NearKneeId
                    | FarKneeId
                    | NearShoulderId
                    | FarShoulderId
                    | NearShoeId
                    | FarShoeId
                    | JacketId
                    | Belt1Id
                    | Belt2Id
                    | Scarf1Id
                    | Scarf2Id
                    | Wing1Id
                    | Wing2Id
                    | GlassesId
                    | HatId
                    | FaceExtra1Id
                    | FaceExtra2Id
                    | FaceExtra3Id
                    | HeadExtra1Id
                    | HeadExtra2Id
                    | HeadExtra3Id
                    | HeadExtra4Id
                    | LooseHairId
                    | PonytailId
                    | Pupil1Id
                    | Pupil2Id
                    | BlushId
            ) {
                self.show(route, c[f] != 0);
            }
        }
        for (route, f) in [
            ("fronthair.fronthair.fronthair", FrontHairId),
            ("rearhair", RearHairId),
            ("ahoge.ahoge", TuftId),
        ] {
            self.show(
                &format!("char.char.head.head.{route}"),
                c[ShowHair] == 1 && c[f] > 0,
            );
        }
        for (route, on) in [
            (
                "char.char.tail.tail.tail",
                c[TailId] > 0 && c[ShowBody] == 1,
            ),
            (
                "char.char.cape.cape.cape",
                c[CapeId] > 0 && c[ShowBody] == 1,
            ),
        ] {
            self.show(route, on);
        }
        self.show("char.char.body.logo", c[LogoId] != 0);
        self.show("char.shadow", mode == MapMode::Normal && c[ShadowId] > 0);
        self.show("char.fx.fx", c[Effect1Id] > 0);
        self.show("char.fx2.fx", c[Effect2Id] > 0);
        self.show("char.emote", c[EmoteId] >= 2);
        if matches!(state.runtime.pass, Pass::Editor(_)) {
            self.show("char.chatx", false);
        }
        for (name, on) in [
            ("eye1", c[Eye1Id] != 0),
            ("eye2", c[Eye2Id] != 0),
            ("eyebrow1.eyebrow1", c[Brow1Id] != 0),
            ("eyebrow2.eyebrow2", c[Brow2Id] != 0),
            ("mouth", c[MouthId] >= 1),
            ("nose", c[NoseId] >= 1),
            ("faceshadow", c[FaceShadowId] >= 1),
        ] {
            self.show(
                &format!("char.char.head.head.{name}"),
                c[ShowFace] == 1 && on,
            );
        }
        self.blink_visibility(false, c[EyeHighlightMode]);
        self.show(
            "char.char.head.head.fronthair.fronthair.fronthair.c3",
            c[HairHighlightFrame] != 0,
        );
    }

    fn blink_visibility(&mut self, closed: bool, highlight_mode: i32) {
        for (eye, highlight) in [("eye1", "highlight"), ("eye2", "highlight2")] {
            let route = format!("char.char.head.head.{eye}");
            self.show(&format!("{route}.blinkx"), closed);
            self.show(&format!("{route}.{eye}"), !closed);
            self.show(
                &format!("{route}.{highlight}"),
                !closed && highlight_mode == 1,
            );
        }
    }
}
impl Player<'_> {
    /// Call at the measured post-decrement blink transitions, not at every render pass.
    pub fn blink(&mut self, state: &CharacterState) -> Result<()> {
        let timer = match &state.runtime.pass {
            Pass::Editor(e) => e.blink_countdown,
            Pass::Studio(s) => s.studio_blink_countdown,
        };
        if !matches!(timer, 0 | 2) {
            return Ok(());
        }
        let mut plan = CharacterPlan::default();
        plan.blink_visibility(timer == 2, state.character[EyeHighlightMode]);
        self.apply_plan(&plan)
    }
    pub fn select_animation(&mut self, target: &str, selection: i32) -> Result<()> {
        if !ANIMATED.contains(&target) {
            return invalid(format!("not an animation target: {target}"));
        }
        let p = path(literal(target).unwrap());
        if selection == 0 {
            self.goto(&p, 1)
        } else {
            self.play_label(&p, &format!("ani{selection}"))
        }
    }
    pub fn tick_animation(&mut self, target: &str) -> Result<()> {
        if !ANIMATED.contains(&target) {
            return invalid(format!("not an animation target: {target}"));
        }
        let p = path(literal(target).unwrap());
        let node = self.at(&p)?;
        if !node.is_playing() {
            return Ok(());
        }
        let len = self
            .movie
            .tree
            .timeline(node.symbol())
            .unwrap()
            .frames
            .len();
        let next = usize::from(node.frame()) + 1;
        if next > len {
            return Ok(());
        }
        self.goto(&p, next as i64)?;
        if let Some(i) = chara_core::ANIMATION_LOOPS
            .iter()
            .position(|&(_, end)| usize::from(end) == next)
        {
            self.play_label(&p, &format!("ani{}", i + 1))
        } else {
            self.at_mut(&p)?.playing = true;
            Ok(())
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chara_core::{Actor, BlinkSeed, Context, Rgb, SlotId, View};
    use std::collections::BTreeSet;

    #[test]
    fn every_part_gets_its_field_rgb_and_only_outlines_follow_the_switch() {
        let seed = BlinkSeed::new(25).unwrap();
        let mut state = Actor::new(SlotId::new(1).unwrap(), seed)
            .state(&Context::new(seed), View::Editor)
            .unwrap();
        for &field in ColorField::ALL {
            state.character[field] = Rgb::parse(&format!("0x{:06X}", field.index())).unwrap();
        }
        state.character[BodyTintStep] = 20;
        state.character[HairHighlightFrame] = 2;
        for enabled in [true, false] {
            state.character[ShowOutlines] = if enabled { 1 } else { 2 };
            let plan = CharacterPlan::editor(&state).unwrap();
            let mut destinations = BTreeSet::new();
            let mut sources = BTreeSet::new();
            let mut outline_count = 0;
            for &(path, field, outline) in CHANNELS {
                let node = path.split('.').fold(&plan.root, |n, key| &n.children[key]);
                assert_eq!(
                    node.color,
                    Some(ColorTransform::tint(field.index() as u32, 20).unwrap()),
                    "{path}"
                );
                if outline {
                    assert_eq!(node.visible, Some(enabled), "{path}");
                    outline_count += 1;
                } else if path.ends_with(".c2") {
                    assert_eq!(node.visible, None, "{path}");
                }
                assert!(destinations.insert(path));
                sources.insert(field.index());
            }
            assert_eq!(
                (destinations.len(), sources.len(), outline_count),
                (206, 155, 67)
            );
        }
    }
}
