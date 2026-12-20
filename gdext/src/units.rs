use crate::{reply, Result};
use chara_combat::{units::*, BaseStats, Collection, OwnedUnit, PetId, Unit, UnitId};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct UnitsSession {
    rules: Option<Rules>,
}

fn record(v: &Variant, keys: &[&str]) -> Result<AnyDictionary> {
    let d = v.try_to::<AnyDictionary>()?;
    if d.len() != keys.len() || !keys.iter().all(|k| d.contains_key(*k)) {
        return Err(format!("expected exactly {}", keys.join(", ")).into());
    }
    Ok(d)
}

pub(super) fn text(v: &Variant) -> Result<String> {
    if v.get_type() != VariantType::STRING {
        return Err("expected string".into());
    }
    Ok(v.try_to::<GString>()?.to_string())
}

fn integer(v: &Variant) -> Result<i64> {
    if v.get_type() != VariantType::INT {
        return Err("expected INT".into());
    }
    Ok(v.try_to()?)
}

// Godot JSON parses numbers as doubles. This exception is confined to configure().
fn index_int(v: &Variant) -> Result<i64> {
    if v.get_type() != VariantType::FLOAT {
        return integer(v);
    }
    let n = v.try_to::<f64>()?;
    if n.fract() != 0.0 || n.abs() > 9_007_199_254_740_991.0 {
        return Err("expected an exact JSON integer".into());
    }
    Ok(n as i64)
}

fn count(v: &Variant) -> Result<u64> {
    Ok(index_int(v)?.try_into()?)
}

fn fixed<T, const N: usize>(v: &Variant, parse: impl Fn(&Variant) -> Result<T>) -> Result<[T; N]> {
    let a = v.try_to::<AnyArray>()?;
    if a.len() != N {
        return Err(format!("expected {N} entries, got {}", a.len()).into());
    }
    let values = a
        .iter_shared()
        .map(|v| parse(&v))
        .collect::<Result<Vec<_>>>()?;
    values
        .try_into()
        .map_err(|_| format!("expected {N} entries").into())
}

fn slot<T: TryFrom<i64, Error = chara_combat::Error>>(n: i64) -> Result<Option<T>> {
    Ok(if n == 0 { None } else { Some(n.try_into()?) })
}

fn collection(v: &Variant, number: fn(&Variant) -> Result<i64>) -> Result<Collection> {
    let d = record(
        v,
        &[
            "copies",
            "xp",
            "active",
            "passive",
            "stock",
            "parties",
            "pet_parties",
            "party",
            "pet_party",
        ],
    )?;
    let vector = |key: &str| fixed::<_, 277>(&d.at(key), number);
    let copies = vector("copies")?;
    let xp = vector("xp")?;
    let active = vector("active")?;
    let passive = vector("passive")?;
    let units = (0..277)
        .map(|i| OwnedUnit::from_counts(copies[i], xp[i], active[i], passive[i]))
        .collect::<std::result::Result<Vec<_>, _>>()?
        .try_into()
        .map_err(|_| "expected 277 unit entries")?;
    let c = Collection {
        units,
        stock: fixed(&d.at("stock"), |v| Ok(number(v)?.try_into()?))?,
        unit_teams: fixed(&d.at("parties"), |t| fixed(t, |id| slot(number(id)?)))?,
        pet_teams: fixed(&d.at("pet_parties"), |t| fixed(t, |id| slot(number(id)?)))?,
        unit_team: number(&d.at("party"))?.try_into()?,
        pet_team: number(&d.at("pet_party"))?.try_into()?,
        // Account and settings are not part of the nine-field snapshot.
        account_xp: 0,
        settings: Default::default(),
    };
    c.validate_units()?;
    Ok(c)
}

pub(super) fn live_state(v: &Variant) -> Result<Collection> {
    collection(v, integer)
}

pub(super) fn wallet(v: &Variant) -> Result<Wallet> {
    let d = record(
        v,
        &["account_xp", "gems", "gold", "tickets", "bits", "materials"],
    )?;
    Ok(Wallet {
        account_xp: integer(&d.at("account_xp"))?,
        balances: [
            integer(&d.at("gems"))?,
            integer(&d.at("gold"))?,
            integer(&d.at("tickets"))?,
            integer(&d.at("bits"))?,
        ],
        materials: fixed(&d.at("materials"), integer)?,
    })
}

fn array<T: ToGodot>(values: impl IntoIterator<Item = T>) -> VarArray {
    values.into_iter().map(|v| v.to_variant()).collect()
}

fn state(c: &Collection) -> VarDictionary {
    vdict! {
        "copies" => &array(c.units.iter().map(|u| u.copies.map_or(-1, i64::from))),
        "xp" => &array(c.units.iter().map(|u| u.xp as i64)),
        "active" => &array(c.units.iter().map(|u| u.active_rank.get())),
        "passive" => &array(c.units.iter().map(|u| u.passive_rank.get())),
        "stock" => &array(c.stock.map(|n| n as i64)),
        "parties" => &array(c.unit_teams.iter().map(|t| array(t.map(|id| id.map_or(0, UnitId::get))))),
        "pet_parties" => &array(c.pet_teams.iter().map(|t| array(t.map(|id| id.map_or(0, PetId::get))))),
        "party" => c.unit_team.get(), "pet_party" => c.pet_team.get()
    }
}

fn price(d: &AnyDictionary) -> Result<Price> {
    Ok(Price {
        gold: count(&d.at("gold"))?,
        materials: fixed(&d.at("materials"), count)?,
    })
}

fn initial(v: &Variant) -> Result<Collection> {
    let c = collection(v, index_int)?;
    if c.unit_team.get() != 1
        || c.pet_team.get() != 1
        || c.units.iter().any(|u| {
            u.xp != 0
                || u.active_rank.get() != 1
                || u.passive_rank.get() != 1
                || u.copies.is_some_and(|n| n != 0)
        })
        || c.stock.iter().any(|&n| n > 1)
        || c.units.iter().filter(|u| u.copies.is_some()).count() != 7
        || c.stock.iter().filter(|&&n| n == 1).count() != 10
    {
        return Err("invalid cold collection or selectors".into());
    }
    // The first team contains the owned IDs in order; all other cold teams are identical.
    let units = c
        .units
        .iter()
        .enumerate()
        .filter(|(_, u)| u.copies.is_some())
        .map(|(i, _)| i);
    let pets = c
        .stock
        .iter()
        .enumerate()
        .filter(|(_, n)| **n == 1)
        .map(|(i, _)| i);
    if !c.unit_teams[0]
        .iter()
        .copied()
        .map(|id| id.map(UnitId::index))
        .eq(units.map(Some))
        || !c.pet_teams[0]
            .iter()
            .copied()
            .map(|id| id.map(PetId::index))
            .eq(pets.map(Some))
        || c.unit_teams.iter().any(|t| t != &c.unit_teams[0])
        || c.pet_teams.iter().any(|t| t != &c.pet_teams[0])
    {
        return Err("inconsistent cold formations".into());
    }
    Ok(c)
}

fn index(v: &Variant) -> Result<(Rules, Collection)> {
    let d = record(
        v,
        &[
            "schema_version",
            "source_swf_sha256",
            "initial",
            "levels",
            "skills",
            "enhance",
            "awaken",
        ],
    )?;
    if index_int(&d.at("schema_version"))? != 1
        || text(&d.at("source_swf_sha256"))?
            != "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
    {
        return Err("unsupported units index".into());
    }
    let levels = fixed(&d.at("levels"), |v| {
        let l = record(v, &["start", "width"])?;
        Ok(Level {
            start: count(&l.at("start"))?,
            width: count(&l.at("width"))?,
        })
    })?;
    let tiers = fixed(&d.at("awaken"), |v| {
        let t = record(v, &["level", "cap_xp", "next_xp", "materials", "gold"])?;
        let next = t.at("next_xp");
        Ok(Tier {
            level: index_int(&t.at("level"))?.try_into()?,
            cap_xp: count(&t.at("cap_xp"))?,
            next_xp: if next.is_nil() {
                None
            } else {
                Some(count(&next)?)
            },
            price: price(&t)?,
        })
    })?;
    let e = record(&d.at("enhance"), &["xp", "gold_each", "max_items"])?;
    let enhance = Enhance {
        xp: fixed(&e.at("xp"), count)?,
        gold_each: count(&e.at("gold_each"))?,
        max_items: count(&e.at("max_items"))?,
    };
    let s = record(&d.at("skills"), &["active", "passive"])?;
    let prices = |key: &str| fixed(&s.at(key), |v| price(&record(v, &["materials", "gold"])?));
    Ok((
        Rules::new(
            levels,
            tiers,
            enhance,
            prices("active")?,
            prices("passive")?,
        )?,
        initial(&d.at("initial"))?,
    ))
}

fn action(v: &Variant) -> Result<Action> {
    let dict = v.try_to::<AnyDictionary>()?;
    let kind = text(&dict.get("kind").ok_or("missing action kind")?)?;
    let d = record(
        v,
        match kind.as_str() {
            "enhance" => &["kind", "id", "items"],
            "awaken" | "active" | "passive" => &["kind", "id"],
            "party" | "pet_party" => &["kind", "team"],
            "equip" | "equip_pet" => &["kind", "slot", "id"],
            _ => return Err("unknown Units action".into()),
        },
    )?;
    let n = |key: &str| integer(&d.at(key));
    Ok(match kind.as_str() {
        "enhance" => Action::Enhance(
            n("id")?.try_into()?,
            fixed(&d.at("items"), |v| Ok(integer(v)?.try_into()?))?,
        ),
        "awaken" => Action::Awaken(n("id")?.try_into()?),
        "active" => Action::Active(n("id")?.try_into()?),
        "passive" => Action::Passive(n("id")?.try_into()?),
        "party" => Action::Party(n("team")?.try_into()?),
        "pet_party" => Action::PetParty(n("team")?.try_into()?),
        "equip" => Action::Equip(n("slot")?.try_into()?, slot(n("id")?)?),
        "equip_pet" => Action::EquipPet(n("slot")?.try_into()?, slot(n("id")?)?),
        _ => return Err("unknown Units action".into()),
    })
}

#[godot_api]
impl UnitsSession {
    #[func]
    fn member(
        &self,
        id: Variant,
        base_row: Variant,
        xp: Variant,
        copies: Variant,
        active: Variant,
        passive: Variant,
    ) -> VarDictionary {
        reply((|| {
            let rules = self.rules.as_ref().ok_or("units index not configured")?;
            let id = UnitId::try_from(integer(&id)?)?;
            let row = record(
                &base_row,
                &[
                    "id", "label", "element", "active", "passive", "hp", "atk", "def",
                ],
            )?;
            let n = |key: &str| integer(&row.at(key));
            if n("id")? != i64::from(id.get()) || text(&row.at("label"))?.is_empty() {
                return Err("invalid unit base row identity".into());
            }
            let base = Unit {
                element: n("element")?.try_into()?,
                active: n("active")?.try_into()?,
                passive: n("passive")?.try_into()?,
                base: BaseStats {
                    hp: n("hp")?.try_into()?,
                    atk: n("atk")?.try_into()?,
                    def: n("def")?.try_into()?,
                },
            };
            let m = rules.member(
                id,
                base,
                OwnedUnit::from_counts(
                    integer(&copies)?,
                    integer(&xp)?,
                    integer(&active)?,
                    integer(&passive)?,
                )?,
            )?;
            let [hp, atk, def] = m.grown();
            Ok(
                vdict! { "level" => m.level(), "hp" => hp, "atk" => atk, "def" => def, "mp" => m.unit.active.cost() },
            )
        })())
    }
    #[func]
    fn configure(&mut self, index: Variant) -> VarDictionary {
        reply((|| {
            let (rules, initial) = self::index(&index)?;
            self.rules = Some(rules);
            Ok(vdict! { "initial" => &state(&initial) })
        })())
    }

    #[func]
    fn apply(
        &self,
        state: Variant,
        gold: Variant,
        materials: Variant,
        action: Variant,
    ) -> VarDictionary {
        reply((|| {
            let rules = self.rules.as_ref().ok_or("units index not configured")?;
            let mut inv = Inventory {
                collection: live_state(&state)?,
                gold: integer(&gold)?.try_into()?,
                materials: fixed(&materials, |v| Ok(integer(v)?.try_into()?))?,
            };
            rules.apply(&mut inv, self::action(&action)?)?;
            Ok(
                vdict! { "state" => &self::state(&inv.collection), "gold" => inv.gold as i64, "materials" => &array(inv.materials.map(|n| n as i64)) },
            )
        })())
    }
}
