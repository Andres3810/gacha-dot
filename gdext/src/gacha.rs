use crate::{reply, Result};
use chara_gacha::{
    Band, Banner, Catalog, Currency, Error, Family, Kind, Offer, Pool, Receipt, Seed, Selection,
    Stock, Tape,
};
use godot::prelude::*;
use std::collections::BTreeMap;

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct GachaSession {
    catalog: Option<Catalog>,
    seed: u64,
    pending: Option<Seed>,
}

fn field(d: &AnyDictionary, k: &str) -> Result<Variant> {
    d.get(k).ok_or_else(|| format!("missing {k}").into())
}
fn record(v: &Variant, keys: &[&str]) -> Result<AnyDictionary> {
    let d = v.try_to::<AnyDictionary>()?;
    if d.len() != keys.len() || !keys.iter().all(|k| d.contains_key(*k)) {
        return Err("invalid gacha record fields".into());
    }
    Ok(d)
}
fn list<T>(v: &Variant, max: usize, parse: impl Fn(&Variant) -> Result<T>) -> Result<Vec<T>> {
    let a = v.try_to::<AnyArray>()?;
    if a.len() > max {
        return Err("array too large".into());
    }
    a.iter_shared().map(|v| parse(&v)).collect()
}
fn text(v: &Variant) -> Result<String> {
    if v.get_type() != VariantType::STRING {
        return Err("expected string".into());
    }
    Ok(v.try_to::<GString>()?.to_string())
}
fn integer(v: &Variant) -> Result<i64> {
    if v.get_type() != VariantType::INT {
        return Err("expected integer".into());
    }
    Ok(v.try_to::<i64>()?)
}
// Only the serialized bundle admits exact JSON doubles. Runtime arguments never coerce.
fn small<T: TryFrom<i64>>(v: &Variant) -> Result<T> {
    let n = if v.get_type() == VariantType::FLOAT {
        let n = v.try_to::<f64>()?;
        if n.fract() != 0.0 || !(0.0..=65535.0).contains(&n) {
            return Err("invalid catalog integer".into());
        }
        n as i64
    } else {
        integer(v)?
    };
    T::try_from(n).map_err(|_| "catalog integer out of range".into())
}
fn offer(v: &Variant) -> Result<Offer> {
    let d = record(v, &["mode", "pulls", "cost", "currency", "counter"])?;
    Ok(Offer {
        mode: small(&field(&d, "mode")?)?,
        pulls: small(&field(&d, "pulls")?)?,
        cost: small(&field(&d, "cost")?)?,
        counter: small(&field(&d, "counter")?)?,
        currency: match text(&field(&d, "currency")?)?.as_str() {
            "gems" => Currency::Gems,
            "gold" => Currency::Gold,
            "tickets" => Currency::Tickets,
            _ => return Err("invalid currency".into()),
        },
    })
}
fn banner(v: &Variant) -> Result<Banner> {
    let d = record(v, &["page", "family", "offers", "preview", "bands"])?;
    Ok(Banner {
        page: small(&field(&d, "page")?)?,
        family: match text(&field(&d, "family")?)?.as_str() {
            "standard" => Family::Standard,
            "elemental" => Family::Elemental,
            "featured" => Family::Featured,
            "gold" => Family::Gold,
            "ticket" => Family::Ticket,
            _ => return Err("invalid family".into()),
        },
        offers: list(&field(&d, "offers")?, 3, offer)?,
        preview: list(&field(&d, "preview")?, 5, small)?,
        bands: list(&field(&d, "bands")?, 6, |v| {
            let b = record(v, &["through", "pools"])?;
            Ok(Band {
                through: small(&field(&b, "through")?)?,
                pools: list(&field(&b, "pools")?, 5, text)?,
            })
        })?,
    })
}
fn catalog(v: &Variant) -> Result<Catalog> {
    let d = record(
        v,
        &[
            "schema_version",
            "denominator",
            "source_swf_sha256",
            "overflow_gold",
            "pools",
            "banners",
        ],
    )?;
    if small::<u16>(&field(&d, "schema_version")?)? != 1
        || small::<u16>(&field(&d, "denominator")?)? != 1000
        || text(&field(&d, "source_swf_sha256")?)?
            != "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
    {
        return Err("unsupported gacha index".into());
    }
    let g = record(&field(&d, "overflow_gold")?, &["pet", "rare_pet", "unit"])?;
    let raw = field(&d, "pools")?.try_to::<AnyDictionary>()?;
    if raw.len() != 38 {
        return Err("expected 38 pools".into());
    }
    let mut pools = BTreeMap::new();
    for (key, val) in raw.iter_shared() {
        let p = val.try_to::<AnyDictionary>()?;
        let kind = match text(&field(&p, "kind")?)?.as_str() {
            "unit" => Kind::Unit,
            "pet" => Kind::Pet,
            "material" => Kind::Material,
            "ticket" => Kind::Ticket,
            _ => return Err("invalid pool kind".into()),
        };
        let selection = if p.len() == 2 && p.contains_key("fixed") {
            Selection::Fixed(small(&field(&p, "fixed")?)?)
        } else if p.len() == 2 && p.contains_key("choices") {
            Selection::Choices(list(&field(&p, "choices")?, 3, small)?)
        } else if p.len() == 3 {
            Selection::Range {
                first: small(&field(&p, "first")?)?,
                count: small(&field(&p, "count")?)?,
            }
        } else {
            return Err("invalid pool selection".into());
        };
        pools.insert(text(&key)?, Pool { kind, selection });
    }
    Ok(Catalog::new(
        list(&field(&d, "banners")?, 18, banner)?,
        pools,
        [
            small(&field(&g, "pet")?)?,
            small(&field(&g, "rare_pet")?)?,
            small(&field(&g, "unit")?)?,
        ],
    )?)
}
fn levels(v: &Variant, max: u16) -> Result<BTreeMap<u16, u8>> {
    let d = v.try_to::<AnyDictionary>()?;
    if d.len() > usize::from(max) {
        return Err("too many inventory entries".into());
    }
    d.iter_shared()
        .map(|(k, v)| {
            let s = text(&k)?;
            let id = s.parse::<u16>()?;
            if id == 0 || id > max || id.to_string() != s {
                return Err("invalid inventory key".into());
            }
            Ok((id, integer(&v)?.try_into()?))
        })
        .collect()
}
fn stock(v: &Variant) -> Result<Stock> {
    let d = record(
        v,
        &[
            "gems",
            "gold",
            "tickets",
            "counter",
            "units",
            "pets",
            "materials",
        ],
    )?;
    Ok(Stock {
        gems: integer(&field(&d, "gems")?)?,
        gold: integer(&field(&d, "gold")?)?,
        tickets: integer(&field(&d, "tickets")?)?,
        counter: integer(&field(&d, "counter")?)?,
        units: levels(&field(&d, "units")?, 277)?,
        pets: levels(&field(&d, "pets")?, 150)?,
        materials: list(&field(&d, "materials")?, 9, integer)?
            .try_into()
            .map_err(|_| "expected nine materials")?,
    })
}
fn receipt(r: Receipt) -> VarDictionary {
    let mut items = Array::<VarDictionary>::new();
    for i in r.items {
        let kind = match i.kind {
            Kind::Unit => "unit",
            Kind::Pet => "pet",
            Kind::Material => "material",
            Kind::Ticket => "ticket",
        };
        items.push(&vdict!{"kind"=>kind,"id"=>i64::from(i.id),"before"=>i.before,"after"=>i.after,"gold"=>i.gold});
    }
    let deltas = vdict! {"gems"=>r.gems,"tickets"=>r.tickets,"gold"=>r.gold,"counter"=>r.counter};
    vdict! {"items"=>&items,"deltas"=>&deltas,"gold"=>r.overflow_gold}
}

#[godot_api]
impl GachaSession {
    #[func]
    fn configure(&mut self, index: Variant, seed: Variant) -> VarDictionary {
        reply((|| {
            if self.pending.is_some() {
                return Err("pending settlement".into());
            }
            let seed = integer(&seed)?;
            self.catalog = Some(catalog(&index)?);
            self.seed = seed as u64;
            Ok(VarDictionary::new())
        })())
    }
    #[func]
    fn prepare(
        &mut self,
        page: Variant,
        pulls: Variant,
        inventory: Variant,
        tape: Variant,
    ) -> VarDictionary {
        let result = (|| -> Result<VarDictionary> {
            if self.pending.is_some() {
                return Err("pending settlement".into());
            }
            let c = self.catalog.as_ref().ok_or("catalog not loaded")?;
            let page = integer(&page)?.try_into()?;
            let pulls = integer(&pulls)?.try_into()?;
            let s = stock(&inventory)?;
            let (r, next) = if tape.is_nil() {
                c.prepare(page, pulls, &s, Seed(self.seed))?.consume()
            } else {
                let values = list(&tape, 120, |v| Ok(integer(v)?.try_into()?))?;
                (
                    c.prepare(page, pulls, &s, Tape(&values))?.consume().0,
                    Seed(self.seed),
                )
            };
            self.pending = Some(next);
            Ok(receipt(r))
        })();
        if result
            .as_ref()
            .err()
            .and_then(|e| e.downcast_ref::<Error>())
            == Some(&Error::Insufficient)
        {
            return vdict! {"ok"=>false,"code"=>"insufficient","error"=>"Insufficient balance."};
        }
        reply(result)
    }
    #[func]
    fn finish(&mut self, committed: Variant) -> VarDictionary {
        reply((|| {
            if committed.get_type() != VariantType::BOOL {
                return Err("expected boolean".into());
            }
            let keep = committed.try_to::<bool>()?;
            let next = self.pending.take().ok_or("no pending settlement")?;
            if keep {
                self.seed = next.0;
            }
            Ok(VarDictionary::new())
        })())
    }
}
