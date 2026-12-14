use super::*;
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct Adjustment {
    pub value: i32,
    pub flips: u8,
}

#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub struct Adjustments(BTreeMap<usize, Adjustment>);

// The field index addresses one authored control, not an extra offline column.
fn scale_axes(i: usize) -> u8 {
    match i {
        84 | 85 | 88 => 3,
        109 | 114 | 119 | 124 | 129 | 134 | 139 | 144 | 149 | 154 | 159 | 164 | 169 | 174 | 179
        | 184 | 189 | 192 | 195 | 200 | 207 | 211 | 250 | 254 => 1,
        110 | 115 | 120 | 125 | 130 | 135 | 140 | 145 | 150 | 155 | 160 | 165 | 170 | 175 | 180
        | 185 | 190 | 193 | 196 | 201 | 208 | 212 | 251 | 255 => 2,
        _ => 0,
    }
}

fn position(i: usize) -> bool {
    matches!(i,107|108|112|113|117|118|122|123|127|128|132|133|137|138|142|143|147|148|152|153|157|158|162|163|167|168|172|173|177|178|182|183|187|188|198|199|205|206|209|210|248|249|252|253|257..=260|271..=276)
}

impl Adjustments {
    pub fn get(&self, f: NumberField) -> Option<Adjustment> {
        self.0.get(&f.index()).copied()
    }

    pub(super) fn inherit(&mut self, src: &Self, choice: ImportChoice, colors: ColorChoice) {
        self.0.retain(|i, _| !choice.writes(*i, colors));
        self.0.extend(
            src.0
                .iter()
                .filter(|(i, _)| choice.writes(**i, colors))
                .map(|(&i, &a)| (i, a)),
        );
    }

    pub(super) fn clear_fields(&mut self, seen: &[bool; FIELD_COUNT]) {
        self.0.retain(|i, _| !seen[*i]);
    }
}

fn error() -> Error {
    Error::new("adjust", None, None, "invalid piece adjustment")
}

/// Scale ticks are monotonic: -9..=10 select the original 20 frames in size order.
fn project(f: NumberField, a: Adjustment) -> Result<(i32, bool), Error> {
    let axes = scale_axes(f.index());
    if a.flips & !axes != 0 {
        return Err(error());
    }
    if axes != 0 {
        if !(-17..=40).contains(&a.value) {
            return Err(error());
        }
        let tick = a.value.clamp(-9, 10);
        Ok((
            if tick < 0 { 21 + tick } else { 1 + tick },
            tick != a.value || a.flips != 0,
        ))
    } else if position(f.index()) && (-900..=900).contains(&a.value) {
        let (Some(lo), Some(hi)) = Field::Number(f).bounds() else {
            return Err(error());
        };
        let n = a.value.clamp(lo, hi);
        Ok((n, n != a.value))
    } else {
        Err(error())
    }
}

impl EditorSession {
    pub fn adjustment(&self, slot: usize, f: NumberField) -> Result<Adjustment, Error> {
        let s = self.slot(slot)?;
        if let Some(a) = s.adjust.get(f) {
            return Ok(a);
        }
        let n = s.actor.character[f];
        let value = if scale_axes(f.index()) != 0 {
            if n > 11 {
                n - 21
            } else {
                n.saturating_sub(1)
            }
        } else if position(f.index()) {
            n
        } else {
            return Err(error());
        };
        Ok(Adjustment { value, flips: 0 })
    }

    pub fn set_adjustments(
        &mut self,
        slot: usize,
        edits: &[(NumberField, Adjustment)],
    ) -> Result<(), Error> {
        self.slot(slot)?;
        let mut seen = [false; FIELD_COUNT];
        for &(f, a) in edits {
            project(f, a)?;
            if std::mem::replace(&mut seen[f.index()], true) {
                return Err(error());
            }
        }
        let s = &mut self.slots[slot];
        for &(f, a) in edits {
            let (n, extra) = project(f, a)?;
            s.actor.character[f] = n;
            if extra {
                s.adjust.0.insert(f.index(), a);
            } else {
                s.adjust.0.remove(&f.index());
            }
        }
        Ok(())
    }

    pub fn iter_adjustments(
        &self,
        slot: usize,
    ) -> Result<impl Iterator<Item = (usize, Adjustment)> + '_, Error> {
        Ok(self.slot(slot)?.adjust.0.iter().map(|(&k, &v)| (k, v)))
    }

    pub(super) fn append_adjust_header(&self, dest: &mut String) {
        use std::fmt::Write;
        let mut first = true;
        for (r, map) in self
            .slots
            .iter()
            .map(|s| &s.adjust)
            .chain(self.reserves.iter().map(|s| &s.adjust))
            .enumerate()
        {
            for (i, a) in &map.0 {
                dest.push_str(if first { "|adjust=" } else { ";" });
                first = false;
                write!(dest, "{r},{i},{},{}", a.value, a.flips).expect("writing String");
            }
        }
    }

    pub(super) fn read_adjust_header(&mut self, header: &str) -> Result<(), Error> {
        for term in header.strip_prefix("adjust=").ok_or_else(error)?.split(';') {
            let mut parts = term.split(',');
            let mut n = || {
                parts
                    .next()
                    .and_then(|s| s.parse::<i32>().ok())
                    .ok_or_else(error)
            };
            let r = usize::try_from(n()?).map_err(|_| error())?;
            let i = usize::try_from(n()?).map_err(|_| error())?;
            let Some(Field::Number(f)) = Field::from_index(i) else {
                return Err(error());
            };
            let a = Adjustment {
                value: n()?,
                flips: u8::try_from(n()?).map_err(|_| error())?,
            };
            let (expected, extra) = project(f, a)?;
            let (fields, map) = if r < EDITOR_SLOTS {
                let s = &mut self.slots[r];
                (&s.actor.character, &mut s.adjust)
            } else {
                let s = self.reserves.get_mut(r - EDITOR_SLOTS).ok_or_else(error)?;
                (&s.fields, &mut s.adjust)
            };
            if parts.next().is_some()
                || !extra
                || fields[f] != expected
                || map.0.insert(i, a).is_some()
            {
                return Err(error());
            }
        }
        Ok(())
    }
}
