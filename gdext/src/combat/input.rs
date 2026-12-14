use super::*;

pub(super) fn text(v: &Variant) -> Result<String> {
    Ok(v.try_to::<GString>()?.to_string())
}

fn field(d: &AnyDictionary, key: &str) -> Result<Variant> {
    d.get(key).ok_or_else(|| format!("missing {key}").into())
}

fn record(v: &Variant, keys: &[&str]) -> Result<AnyDictionary> {
    let d = v.try_to::<AnyDictionary>()?;
    for (key, _) in d.iter_shared() {
        if !keys.contains(&text(&key)?.as_str()) {
            return Err(format!("unexpected field: {key}").into());
        }
    }
    for key in keys {
        field(&d, key)?;
    }
    Ok(d)
}

fn number<T: TryFrom<i64>>(v: &Variant) -> Result<T> {
    let n = v.try_to::<i64>()?;
    T::try_from(n).map_err(|_| format!("integer out of range: {n}").into())
}

fn list<T>(v: &Variant, parse: impl Fn(&Variant) -> Result<T>) -> Result<Vec<T>> {
    v.try_to::<AnyArray>()?
        .iter_shared()
        .map(|v| parse(&v))
        .collect()
}

fn fixed<T, const N: usize>(v: &Variant, parse: impl Fn(&Variant) -> Result<T>) -> Result<[T; N]> {
    list(v, parse)?
        .try_into()
        .map_err(|v: Vec<T>| format!("expected {N} entries, got {}", v.len()).into())
}

pub(super) fn catalog(v: &Variant) -> Result<Catalog> {
    Ok(Catalog::new(list(v, |v| {
        let d = record(
            v,
            &[
                "id", "label", "element", "active", "passive", "hp", "atk", "def",
            ],
        )?;
        Ok(CatalogRow {
            id: number(&field(&d, "id")?)?,
            label: text(&field(&d, "label")?)?,
            unit: Unit {
                element: number(&field(&d, "element")?)?,
                active: number(&field(&d, "active")?)?,
                passive: number(&field(&d, "passive")?)?,
                base: BaseStats {
                    hp: number(&field(&d, "hp")?)?,
                    atk: number(&field(&d, "atk")?)?,
                    def: number(&field(&d, "def")?)?,
                },
            },
        })
    })?)?)
}

const STRINGS: [&str; 7] = [
    "mainstring",
    "ostring",
    "cstring",
    "xpstring",
    "skstring",
    "pastring",
    "pstring",
];

// Opaque save fields are copied on import and emission. Live handles can retain the
// session itself. Bound the expanded copy, not just the number of distinct containers.
fn check_save_value(v: &Variant, depth: usize, remaining: &mut usize) -> Result<()> {
    if depth > 64 {
        return Err("save container is cyclic or nested too deeply".into());
    }
    *remaining = remaining
        .checked_sub(1)
        .ok_or("opaque save fields too large")?;
    match v.get_type() {
        VariantType::ARRAY => {
            for item in v.try_to::<AnyArray>()?.iter_shared() {
                check_save_value(&item, depth + 1, remaining)?;
            }
        }
        VariantType::DICTIONARY => {
            for (key, value) in v.try_to::<AnyDictionary>()?.iter_shared() {
                check_save_value(&key, depth + 1, remaining)?;
                check_save_value(&value, depth + 1, remaining)?;
            }
        }
        VariantType::OBJECT | VariantType::CALLABLE | VariantType::SIGNAL | VariantType::RID => {
            return Err("save image cannot contain live Godot handles".into());
        }
        _ => (),
    }
    Ok(())
}

pub(super) fn profile(
    image: &Variant,
    initial: &Variant,
    compat: CompatMode,
) -> Result<(Profile, VarDictionary)> {
    let supplied = image.try_to::<VarDictionary>()?;
    let mut data = SaveData::new();
    if let Some(v) = supplied.get("firsttime") {
        let marker = match v.get_type() {
            VariantType::STRING => Some(DataValue::Text(text(&v)?)),
            VariantType::INT => Some(DataValue::Number(v.try_to::<i64>()? as f64)),
            VariantType::FLOAT => Some(DataValue::Number(v.try_to::<f64>()?)),
            _ => None,
        };
        if let Some(m) = marker {
            data.insert("firsttime".into(), m);
        }
    }
    let source = if chara_core::save_gate_is_open(&data) {
        supplied
    } else {
        initial
            .try_to::<VarDictionary>()
            .map_err(|_| "closed save gate: supply a full initial image")?
    };
    for key in STRINGS {
        let value = source
            .get(key)
            .ok_or_else(|| format!("missing save field {key}"))?;
        data.insert(key.into(), DataValue::Text(text(&value)?));
    }
    let mut foreign = source.duplicate_shallow();
    for key in STRINGS.into_iter().chain(["firsttime"]) {
        foreign.remove(key);
    }
    let mut remaining = 65_536;
    check_save_value(&foreign.to_variant(), 0, &mut remaining)?;
    Ok((
        Profile::from_template(&data, compat)?,
        foreign.duplicate_deep(),
    ))
}

fn modifiers(v: &Variant) -> Result<Modifiers> {
    let [atk_pct, def, crit_rate, crit_factor] = fixed(v, |v| match v.get_type() {
        VariantType::INT => Ok(v.try_to::<i64>()? as f64),
        _ => Ok(v.try_to::<f64>()?),
    })?;
    Ok(Modifiers {
        atk_pct,
        def,
        crit_rate,
        crit_factor,
    })
}

fn entry(v: &Variant, shadow: bool) -> Result<Entry> {
    if v.get_type() == VariantType::INT {
        let id = number(v)?;
        return if id <= 51 {
            Ok(Entry::Fixed(id))
        } else {
            Err("invalid fixed training enemy".into())
        };
    }
    let d = record(v, &["bank", "suffix"])?;
    let bank = match text(&field(&d, "bank")?)?.as_str() {
        "normal" => Bank::Normal,
        "high" => Bank::High,
        "special" if !shadow => Bank::Special,
        "special_high" if !shadow => Bank::SpecialHigh,
        _ => return Err("invalid training bank".into()),
    };
    let n = number(&field(&d, "suffix")?)?;
    if !(1..=5).contains(&n) {
        return Err("training suffix outside 1..5".into());
    }
    Ok(Entry::Draw(bank, n))
}

pub(super) fn selection(
    kind: &Variant,
    id: &Variant,
    row: &Variant,
) -> Result<(Selection, ModeCatalog)> {
    let mut data = ModeCatalog::default();
    let id = number(id)?;
    let selection = match text(kind)?.as_str() {
        "story" => {
            if !row.is_nil() {
                let d = record(row, &["level", "xp", "waves"])?;
                data.story.insert(
                    id,
                    StoryRow {
                        level: number(&field(&d, "level")?)?,
                        xp: number(&field(&d, "xp")?)?,
                        waves: list(&field(&d, "waves")?, |w| fixed(w, number))?,
                    },
                );
            }
            Selection::Story(id)
        }
        "tower" => Selection::Tower {
            set: number(&field(&record(row, &["set"])?, "set")?)?,
            route: id,
        },
        "gate" if row.is_nil() => Selection::Gate(id),
        "training" => {
            if !(1..=15).contains(&id) {
                return Err("training ID outside 1..15".into());
            }
            let grade = if id <= 12 { (id - 1) % 4 + 1 } else { id };
            if !row.is_nil() {
                for (w, recipe) in row.try_to::<AnyDictionary>()?.iter_shared() {
                    let w = number(&w)?;
                    if !(1..=3).contains(&w) || matches!((grade, w), (1, 1) | (3 | 4, 2 | 3)) {
                        return Err(
                            "invalid wave or attempt to override a built-in training recipe".into(),
                        );
                    }
                    data.training
                        .insert((grade, w), fixed(&recipe, |v| entry(v, id > 12))?);
                }
            }
            Selection::Training(id)
        }
        "shadow" => {
            if !row.is_nil() {
                let d = record(
                    row,
                    &[
                        "name", "element", "portrait", "actions", "increase", "decrease",
                    ],
                )?;
                let pattern = Boss {
                    actions: fixed(&field(&d, "actions")?, |a| match a.try_to::<i64>()? {
                        1 => Ok(Pattern::Basic),
                        2 => Ok(Pattern::Area),
                        3 => Ok(Pattern::Double),
                        _ => Err("invalid boss pattern".into()),
                    })?,
                    increase: modifiers(&field(&d, "increase")?)?,
                    decrease: modifiers(&field(&d, "decrease")?)?,
                };
                data.shadows.insert(
                    id,
                    ShadowRow {
                        name: text(&field(&d, "name")?)?,
                        element: number(&field(&d, "element")?)?,
                        portrait: number::<UnitId>(&field(&d, "portrait")?)?.get(),
                        pattern,
                    },
                );
            }
            Selection::Shadow(id)
        }
        _ => return Err("invalid selection or unexpected row (000 requires illustration)".into()),
    };
    Ok((selection, data))
}

pub(super) fn event(name: &str, arg: &Variant) -> Result<Event<'static>> {
    Ok(match name {
        "select" => Event::Select(number(arg)?),
        "mark" => Event::Mark(number(arg)?),
        "settings" => {
            let d = record(arg, &["auto", "fast", "repeat"])?;
            Event::Settings(Settings {
                auto: field(&d, "auto")?.try_to()?,
                fast: field(&d, "fast")?.try_to()?,
                repeat: field(&d, "repeat")?.try_to()?,
            })
        }
        _ if !arg.is_nil() => return Err(format!("unexpected argument to {name}").into()),
        "enable_input" => Event::EnableInput,
        "menu" => Event::Menu,
        "dispatch" => Event::Dispatch,
        "basic_impact" => Event::BasicImpact,
        "enemy_skill_impact" => Event::EnemySkillImpact,
        "enemy_skill_end" => Event::EnemySkillEnd,
        "play_skill_animation" => Event::PlaySkillAnimation,
        "effect" => Event::Effect,
        "skill_impact" => Event::SkillImpact,
        "skill_end_tick" => Event::SkillEndTick,
        "end_skill" => Event::EndSkill,
        "boss_effect" => Event::BossEffect,
        "mp_tick" => Event::MpTick,
        "side_delay_tick" => Event::SideDelayTick,
        "apply_registers" => Event::ApplyRegisters,
        "close_wave" => Event::CloseWave,
        "advance_wave" => Event::AdvanceWave,
        "complete" => Event::Complete,
        _ => return Err(format!("unknown battle event: {name}").into()),
    })
}

pub(super) struct Samples {
    pub rng: SeededDraws,
    pub count: usize,
    tape: Option<std::vec::IntoIter<u16>>,
}
impl Samples {
    pub fn new(rng: &SeededDraws, tape: &Variant) -> Result<Self> {
        let tape = if tape.is_nil() {
            None
        } else {
            Some(list(tape, number)?.into_iter())
        };
        Ok(Self {
            rng: rng.clone(),
            count: 0,
            tape,
        })
    }
    pub fn finish(&self) -> Result<()> {
        if let Some(n) = self.tape.as_ref().map(|v| v.len()).filter(|&n| n != 0) {
            return Err(Error::UnusedDraws(n).into());
        }
        Ok(())
    }
}
impl DrawSource for Samples {
    fn draw(
        &mut self,
        usage: Draw,
        range: std::ops::RangeInclusive<u16>,
    ) -> std::result::Result<u16, Error> {
        let value = match &mut self.tape {
            None => self.rng.draw(usage, range)?,
            Some(t) => t.next().ok_or(Error::MissingDraw(usage))?,
        };
        self.count += 1;
        Ok(value)
    }
}
