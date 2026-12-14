use super::*;
use crate::codec::{decode_reserve, encode_reserve, safe_text, validate_fields};

/// A live character record, without a Studio placement, SlotId or runtime state.
pub struct EditorReserve {
    pub(super) adjust: Adjustments,
    label: String,
    pub(super) fields: RawCharacter,
}

impl EditorReserve {
    pub(super) fn clean_bank() -> Box<[Self]> {
        let mut template = RawCharacter::initial(SlotId::new(1).unwrap());
        template.texts.fill_with(|| Some(String::new()));
        (1..=RESERVE_COUNT)
            .map(|n| {
                let label = format!("Default{n}");
                let mut fields = template.clone();
                fields[TextField::DisplayName] = Some(label.clone());
                Self {
                    label,
                    fields,
                    adjust: Adjustments::default(),
                }
            })
            .collect()
    }

    pub(super) fn read(&mut self, i: usize, label: &str, code: &str) -> Result<(), Error> {
        safe_text("extranamestring", Some(i + 1), 0, label)?;
        decode_reserve(&mut self.fields, i + 1, code)?;
        self.label = label.into();
        Ok(())
    }

    pub fn label(&self) -> &str {
        &self.label
    }
    pub fn display_name(&self) -> &str {
        self.fields[TextField::DisplayName]
            .as_deref()
            .expect("valid reserve text")
    }
    pub fn icon_id(&self) -> i32 {
        self.fields[NumberField::IconId]
    }
    pub fn fields(&self) -> &RawCharacter {
        &self.fields
    }
}

impl EditorSession {
    pub fn reserves(&self) -> &[EditorReserve] {
        &self.reserves
    }

    pub fn reserve(&self, i: usize) -> Result<&EditorReserve, Error> {
        self.reserves
            .get(i)
            .ok_or_else(|| Error::new("editorReserve", None, Some(i), "expected reserve in 0..89"))
    }

    pub fn reserve_code(&self, i: usize) -> Result<String, Error> {
        encode_reserve(&self.reserve(i)?.fields, i + 1)
    }

    /// Exchange exactly the 445 fields. The physical slot, paste flag and legacy shadow stay put.
    pub fn swap_reserve(&mut self, slot: usize, reserve: usize) -> Result<(), Error> {
        let outgoing = &self.slot(slot)?.actor.character;
        let incoming = self.reserve(reserve)?;
        validate_fields(outgoing, "editorSlot", slot + 1)?;
        validate_fields(&incoming.fields, "extraslotstring", reserve + 1)?;
        let label = outgoing[TextField::DisplayName]
            .clone()
            .expect("validated text");
        let dest = &mut self.reserves[reserve];
        std::mem::swap(&mut self.slots[slot].actor.character, &mut dest.fields);
        std::mem::swap(&mut self.slots[slot].adjust, &mut dest.adjust);
        dest.label = label;
        self.restart_if_active(slot);
        Ok(())
    }

    pub fn copy_reserve(
        &mut self,
        slot: usize,
        reserve: usize,
        choice: ImportChoice,
        colors: ColorChoice,
    ) -> Result<(), Error> {
        self.slot(slot)?;
        let r = self.reserve(reserve)?;
        validate_fields(&r.fields, "extraslotstring", reserve + 1)?;
        let src = &self.reserves[reserve].fields;
        self.slots[slot]
            .adjust
            .inherit(&self.reserves[reserve].adjust, choice, colors);
        let dst = &mut self.slots[slot].actor.character;
        for f in Field::catalog().filter(|f| choice.writes(f.index(), colors)) {
            match f {
                Field::Text(t) => dst[t].clone_from(&src[t]),
                Field::Number(n) => dst[n] = src[n],
                Field::Color(c) => dst[c].clone_from(&src[c]),
            }
        }
        self.restart_if_active(slot);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn even_in_legacy_a_late_invalid_field_on_either_side_aborts_before_swap() {
        let mut e = EditorSession {
            mode: CompatMode::Legacy,
            ..Default::default()
        };
        e.slots[9].actor.character.colors[165] = None;
        for broken_slot in [true, false] {
            if !broken_slot {
                e.slots[9].actor.character.colors[165] = Some("0xa1B2c3".into());
                e.reserves[89].fields.colors[165] = Some("bad".into());
            }
            let actor = e.slots[9].actor.clone();
            let incoming = e.reserves[89].fields.clone();
            let error = e.swap_reserve(9, 89).unwrap_err();
            assert_eq!(
                (error.slot, error.index),
                (Some(if broken_slot { 10 } else { 90 }), Some(444))
            );
            assert_eq!(e.slots[9].actor, actor);
            assert_eq!(e.reserves[89].fields, incoming);
            assert_eq!(e.reserves[89].label, "Default90");
        }
    }
}
