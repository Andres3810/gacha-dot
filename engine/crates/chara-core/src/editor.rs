use crate::*;

mod adjust;
mod reserves;
pub use adjust::{Adjustment, Adjustments};
pub use reserves::EditorReserve;

pub const EDITOR_SLOTS: usize = 10;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum FieldValue {
    Text(String),
    Integer(i32),
    Rgb(Rgb),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SceneSelection {
    pub background: u16,
    /// Zero means closed; positive values address physical frames of the inner selector.
    pub foreground: u16,
}

impl SceneSelection {
    pub fn base_frame(self) -> Option<u16> {
        (2..=30)
            .contains(&self.background)
            .then_some(self.background)
    }
}

struct Slot {
    adjust: Adjustments,
    actor: Actor,
    pasted: bool,
}

fn seed() -> BlinkSeed {
    BlinkSeed::new(25).expect("documented editor preview seed")
}

impl Slot {
    fn new(id: SlotId) -> Self {
        Self {
            actor: Actor::new(id, seed()),
            adjust: Adjustments::default(),
            pasted: false,
        }
    }
}

/// Logical editor state only. Slots in this API are zero-based; core codec diagnostics
/// retain their original one-based `slot` and zero-based field `index`.
pub struct EditorSession {
    mods: ModCatalog,
    slots: Vec<Slot>,
    reserves: Box<[EditorReserve]>,
    active: usize,
    pub mode: CompatMode,
    scene: SceneSelection,
    context: Context,
    animation: AnimationClock,
}

impl Default for EditorSession {
    fn default() -> Self {
        Self {
            mods: ModCatalog::default(),
            slots: (1..=EDITOR_SLOTS as i32)
                .map(|n| Slot::new(SlotId::new(n).expect("editor slot")))
                .collect(),
            reserves: EditorReserve::clean_bank(),
            active: 0,
            mode: CompatMode::Strict,
            scene: SceneSelection {
                background: 1,
                foreground: 0,
            },
            context: Context::new(seed()),
            animation: AnimationClock::new(seed()),
        }
    }
}

impl EditorSession {
    pub fn mod_catalog(&self) -> &ModCatalog {
        &self.mods
    }
    pub fn set_mod_catalog(&mut self, catalog: ModCatalog) {
        self.mods = catalog;
    }

    pub fn animation_phase(&self) -> AnimationPhase {
        self.animation.phase
    }

    pub fn animation_paused(&self) -> bool {
        self.animation.paused
    }

    pub fn set_animation_paused(&mut self, paused: bool) {
        self.animation.paused = paused;
    }

    pub fn reset_animation(&mut self, seed: BlinkSeed) {
        let paused = self.animation.paused;
        self.animation = AnimationClock::new(seed);
        self.animation.paused = paused;
        self.context.editor.blink_countdown = seed.get();
    }

    pub fn restart_animation(&mut self) {
        self.reset_animation(self.animation.seed);
    }

    fn restart_if_active(&mut self, slot: usize) {
        if slot == self.active {
            self.restart_animation();
        }
    }

    pub fn advance_animation_ticks(&mut self, ticks: u16, targets: &AnimationReceivers) -> bool {
        self.animation.advance(
            &self.slots[self.active].actor.character,
            &mut self.context.editor.blink_countdown,
            ticks,
            targets,
        )
    }

    fn slot(&self, index: usize) -> Result<&Slot, Error> {
        self.slots
            .get(index)
            .ok_or_else(|| Error::new("editorSlot", None, Some(index), "expected slot in 0..9"))
    }

    pub fn active_slot(&self) -> usize {
        self.active
    }
    pub fn set_active_slot(&mut self, slot: usize) -> Result<(), Error> {
        self.slot(slot)?;
        if self.active != slot {
            self.active = slot;
            self.restart_if_active(slot);
        }
        Ok(())
    }

    pub fn state(&self, slot: usize) -> Result<CharacterState, Error> {
        let s = self.slot(slot)?;
        let mut state = s.actor.state(&self.context, View::Editor)?;
        state.adjust.clone_from(&s.adjust);
        Ok(state)
    }

    pub fn code_applied(&self, slot: usize) -> Result<bool, Error> {
        Ok(self.slot(slot)?.pasted)
    }
    pub fn reset_slot(&mut self, slot: usize) -> Result<(), Error> {
        self.slots[slot] = Slot::new(self.slot(slot)?.actor.slot());
        self.restart_if_active(slot);
        Ok(())
    }

    pub fn copy_slot(&mut self, from: usize, to: usize) -> Result<(), Error> {
        self.slot(to)?;
        let source = self.slot(from)?;
        let (character, shadow, pasted) = (
            source.actor.character.clone(),
            source.actor.legacy_pet_shadow,
            source.pasted,
        );
        let adjust = source.adjust.clone();
        let dest = &mut self.slots[to];
        dest.adjust = adjust;
        dest.actor.character = character;
        dest.actor.legacy_pet_shadow = shadow;
        dest.pasted = pasted;
        self.restart_if_active(to);
        Ok(())
    }

    pub fn get_field(&self, slot: usize, field: Field) -> Result<FieldValue, Error> {
        let c = &self.slot(slot)?.actor.character;
        let missing = || {
            Error::new(
                "character",
                Some(slot + 1),
                Some(field.index()),
                "undefined field",
            )
        };
        Ok(match field {
            Field::Text(f) => FieldValue::Text(c[f].clone().ok_or_else(missing)?),
            Field::Number(f) => FieldValue::Integer(c[f]),
            Field::Color(f) => FieldValue::Rgb(Rgb::parse(c[f].as_deref().ok_or_else(missing)?)?),
        })
    }

    /// UI edits use button domains in both policies; paste and restore use codec domains.
    pub fn set_fields(
        &mut self,
        slot: usize,
        edits: impl IntoIterator<Item = (Field, FieldValue)>,
    ) -> Result<(), Error> {
        let mut next = self.slot(slot)?.actor.character.clone();
        let mut seen = [false; FIELD_COUNT];
        for (field, value) in edits {
            let error =
                |reason| Error::new(field.name(), Some(slot + 1), Some(field.index()), reason);
            if std::mem::replace(&mut seen[field.index()], true) {
                return Err(error("duplicate field"));
            }
            match (field, value) {
                (Field::Number(f), FieldValue::Integer(n)) => {
                    let (min, max) = self.mods.field_bounds(field);
                    if min.is_some_and(|m| n < m) || max.is_some_and(|m| n > m) {
                        return Err(error("outside editor range"));
                    }
                    next[f] = n;
                }
                (Field::Text(f), FieldValue::Text(s)) => {
                    check_profile_input(f, &s, str::to_owned).map_err(|e| error(e.reason))?;
                    next[f] = Some(s);
                }
                (Field::Color(f), FieldValue::Rgb(rgb)) => next[f] = Some(rgb.as_str().to_owned()),
                _ => return Err(error("wrong field type")),
            }
        }
        let previous = &self.slots[slot].actor.character;
        if ANIMATION_FIELDS
            .into_iter()
            .chain([
                NumberField::PoseId,
                NumberField::HeadOrientationFrame,
                NumberField::HeadOrderFrame,
            ])
            .any(|f| previous[f] != next[f])
        {
            self.restart_if_active(slot);
        }
        self.slots[slot].actor.character = next;
        self.slots[slot].adjust.clear_fields(&seen);
        Ok(())
    }

    pub fn set_field(&mut self, slot: usize, field: Field, value: FieldValue) -> Result<(), Error> {
        self.set_fields(slot, [(field, value)])
    }

    pub fn export_offline_code(&self, slot: usize) -> Result<String, Error> {
        let actor = &self.slot(slot)?.actor;
        if self.slots[slot].adjust != Adjustments::default() {
            return Err(Error::new(
                "adjust",
                Some(slot + 1),
                None,
                "extended adjustments and flips cannot be exported in an offline code",
            ));
        }
        if !self.mods.is_empty() {
            for &f in NumberField::ALL {
                if ModCategory::binding(f)
                    .and_then(|(category, _)| self.mods.get(category, actor.character[f]))
                    .is_some_and(|e| e.mode == ModMode::Add)
                {
                    return Err(Error::new(
                        f.name(),
                        Some(slot + 1),
                        Some(f.index()),
                        "additive mod items have no portable offline ID",
                    ));
                }
            }
        }
        export_offline(actor, &self.context, self.mode)
    }

    /// A catalog selection is not a clipboard paste. Validate the whole record, but
    /// use the original preset destination for token 20 in either editor mode.
    pub fn apply_club_preset(
        &mut self,
        slot: usize,
        code: &str,
        choice: ImportChoice,
        colors: ColorChoice,
    ) -> Result<(), Error> {
        let mut actor = self.slot(slot)?.actor.clone();
        let head = NumberField::HeadOrderFrame;
        let previous = actor.character[head];
        import_direct(&mut actor, code, CompatMode::Strict, choice, colors)?;
        if choice == ImportChoice::Full {
            actor.legacy_pet_shadow = Some(std::mem::replace(&mut actor.character[head], previous));
        }
        self.slots[slot].actor = actor;
        self.slots[slot]
            .adjust
            .inherit(&Adjustments::default(), choice, colors);
        self.restart_if_active(slot);
        Ok(())
    }

    pub fn import_offline_code(
        &mut self,
        slot: usize,
        code: &str,
        choice: ImportChoice,
        colors: ColorChoice,
    ) -> Result<(), Error> {
        let mut actor = self.slot(slot)?.actor.clone();
        // This is a live string, not a UTF-8 file: preserve the entire first profile field.
        import_pasted_choice(&mut actor, code, self.mode, choice, colors, str::to_owned)?;
        // Even a legacy paste must leave a losslessly saveable editor, not a split record.
        encode_local_slot(&actor, &self.context, CompatMode::Strict)?;
        self.slots[slot].actor = actor;
        self.slots[slot].pasted = true;
        self.slots[slot]
            .adjust
            .inherit(&Adjustments::default(), choice, colors);
        self.restart_if_active(slot);
        Ok(())
    }

    pub fn scene(&self) -> SceneSelection {
        self.scene
    }
    pub fn set_background(&mut self, frame: u16) -> Result<(), Error> {
        if !(1..=495).contains(&frame) {
            return Err(Error::new(
                "background",
                None,
                None,
                "expected frame in 1..495",
            ));
        }
        self.scene.background = frame;
        Ok(())
    }
    pub fn set_foreground(&mut self, frame: u16) -> Result<(), Error> {
        if frame > 40 {
            return Err(Error::new(
                "foreground",
                None,
                None,
                "expected closed (0) or inner frame in 1..40",
            ));
        }
        self.scene.foreground = frame;
        Ok(())
    }

    /// U+00A6 cannot occur in a lossless local slot. Unlike newline it safely frames
    /// multiline profiles. Store the offline-only shadow separately from field 20.
    pub fn export_save_payload(&self) -> Result<String, Error> {
        let mut payload = format!(
            "editor-v2|{}|{}|{}|{}",
            self.mode.as_str(),
            self.active,
            self.scene.background,
            self.scene.foreground
        );
        self.append_adjust_header(&mut payload);
        for s in &self.slots {
            let local = encode_local_slot(&s.actor, &self.context, CompatMode::Strict)?;
            payload.push_str(&format!(
                "¦{}|{}|{local}",
                u8::from(s.pasted),
                s.actor
                    .legacy_pet_shadow
                    .map(|v| v.to_string())
                    .unwrap_or_default()
            ));
        }
        for (i, r) in self.reserves.iter().enumerate() {
            payload.push('¦');
            payload.push_str(r.label());
            payload.push('|');
            payload.push_str(&self.reserve_code(i)?);
        }
        Ok(payload)
    }

    pub fn import_save_payload(&mut self, payload: &str) -> Result<(), Error> {
        let invalid = || {
            Error::new(
                "editorPayload",
                None,
                None,
                "invalid session header or record count",
            )
        };
        let mut records = payload.split('¦');
        let mut header = records.next().ok_or_else(invalid)?.split('|');
        let has_reserves = match header.next() {
            Some("editor-v1") => false,
            Some("editor-v2") => true,
            _ => return Err(invalid()),
        };
        let mut token = || header.next().ok_or_else(invalid);
        let mut next = Self {
            mode: token()?.parse().map_err(|_| invalid())?,
            ..Self::default()
        };
        next.set_active_slot(token()?.parse().map_err(|_| invalid())?)?;
        next.set_background(token()?.parse().map_err(|_| invalid())?)?;
        next.set_foreground(token()?.parse().map_err(|_| invalid())?)?;
        let adjust = header.next();
        if header.next().is_some() || (!has_reserves && adjust.is_some()) {
            return Err(invalid());
        }
        for s in &mut next.slots {
            let mut record = records.next().ok_or_else(invalid)?.splitn(3, '|');
            s.pasted = match record.next() {
                Some("1") => true,
                Some("0") => false,
                _ => return Err(invalid()),
            };
            s.actor.legacy_pet_shadow = match record.next().ok_or_else(invalid)? {
                "" => None,
                n => Some(n.parse().map_err(|_| invalid())?),
            };
            decode_local_slot(
                &mut s.actor,
                record.next().ok_or_else(invalid)?,
                CompatMode::Strict,
            )?;
        }
        if has_reserves {
            for (i, reserve) in next.reserves.iter_mut().enumerate() {
                let (label, code) = records
                    .next()
                    .and_then(|r| r.split_once('|'))
                    .ok_or_else(invalid)?;
                reserve.read(i, label, code)?;
            }
        }
        if records.next().is_some() {
            return Err(invalid());
        }
        if let Some(header) = adjust {
            next.read_adjust_header(header)?;
        }
        next.reset_animation(self.animation.seed);
        next.set_animation_paused(self.animation_paused());
        next.mods = std::mem::take(&mut self.mods);
        *self = next;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn physical_scene_frames_are_independent_of_actor_fields_and_reject_invalid_selections() {
        let mut e = EditorSession::default();
        for (frame, base) in [
            (1, None),
            (2, Some(2)),
            (30, Some(30)),
            (31, None),
            (495, None),
        ] {
            e.set_background(frame).unwrap();
            assert_eq!(e.scene().base_frame(), base);
        }
        e.set_foreground(40).unwrap();
        e.set_field(
            0,
            Field::Number(NumberField::BackgroundId),
            FieldValue::Integer(2),
        )
        .unwrap();
        e.set_active_slot(9).unwrap();
        assert!(e.set_background(496).is_err());
        assert!(e.set_foreground(41).is_err());
        assert_eq!(
            e.scene(),
            SceneSelection {
                background: 495,
                foreground: 40
            }
        );
    }
}
