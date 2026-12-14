//! Bundle-driven draw resolution. All changes are staged before the first reveal.
mod catalog;
pub use catalog::*;
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    Invalid(&'static str),
    Insufficient,
    Overflow,
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "gacha: {self:?}")
    }
}
impl std::error::Error for Error {}
type Result<T> = std::result::Result<T, Error>;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Unit,
    Pet,
    Material,
    Ticket,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Currency {
    Gems,
    Tickets,
    Gold,
}
#[derive(Default, Clone, Debug, PartialEq, Eq)]
pub struct Stock {
    pub gems: i64,
    pub gold: i64,
    pub tickets: i64,
    pub counter: i64,
    pub units: BTreeMap<u16, u8>,
    pub pets: BTreeMap<u16, u8>,
    pub materials: [i64; 9],
}
impl Stock {
    fn validate(&self) -> Result<()> {
        if [self.gems, self.gold, self.tickets, self.counter]
            .iter()
            .chain(&self.materials)
            .any(|v| *v < 0)
            || self
                .units
                .iter()
                .any(|(id, lb)| !(1..=277).contains(id) || *lb > 20)
            || self
                .pets
                .iter()
                .any(|(id, level)| !(1..=150).contains(id) || *level > 100)
        {
            return Err(Error::Invalid("stock"));
        }
        Ok(())
    }
}

pub trait Draws {
    fn sample(&mut self, first: u16, last: u16) -> Result<u16>;
    fn finish(&self) -> Result<()> {
        Ok(())
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Seed(pub u64);
impl Draws for Seed {
    fn sample(&mut self, first: u16, last: u16) -> Result<u16> {
        let width = last.checked_sub(first).ok_or(Error::Invalid("range"))?;
        let word = chara_core::splitmix64(&mut self.0);
        Ok(first + ((u128::from(word) * (u128::from(width) + 1)) >> 64) as u16)
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Tape<'a>(pub &'a [u16]);
impl Draws for Tape<'_> {
    fn sample(&mut self, _: u16, _: u16) -> Result<u16> {
        let (v, rest) = self
            .0
            .split_first()
            .ok_or(Error::Invalid("tape exhausted"))?;
        self.0 = rest;
        Ok(*v)
    }
    fn finish(&self) -> Result<()> {
        if self.0.is_empty() {
            Ok(())
        } else {
            Err(Error::Invalid("unused tape"))
        }
    }
}
fn roll(rng: &mut impl Draws, first: u16, last: u16) -> Result<u16> {
    let v = rng.sample(first, last)?;
    if !(first..=last).contains(&v) {
        return Err(Error::Invalid("draw outside range"));
    }
    Ok(v)
}
#[derive(Debug, PartialEq, Eq)]
pub struct Item {
    pub kind: Kind,
    pub id: u16,
    pub before: i64,
    pub after: i64,
    pub gold: i64,
}
#[derive(Debug, PartialEq, Eq)]
pub struct Receipt {
    pub items: Vec<Item>,
    pub gems: i64,
    pub gold: i64,
    pub tickets: i64,
    pub counter: i64,
    pub overflow_gold: i64,
}
#[derive(Debug)]
pub struct Settlement<R> {
    receipt: Receipt,
    rng: R,
}
impl<R> Settlement<R> {
    /// Moves the receipt and advanced stream out exactly once. Discard both on I/O failure.
    pub fn consume(self) -> (Receipt, R) {
        (self.receipt, self.rng)
    }
}

impl Catalog {
    pub fn prepare<R: Draws>(
        &self,
        page: u8,
        pulls: u8,
        stock: &Stock,
        mut rng: R,
    ) -> Result<Settlement<R>> {
        stock.validate()?;
        let page = self
            .pages
            .get(usize::from(page).wrapping_sub(1))
            .ok_or(Error::Invalid("page"))?;
        let offer = page
            .offers
            .iter()
            .find(|o| o.pulls == pulls)
            .ok_or(Error::Invalid("offer"))?;
        let mut next = stock.clone();
        let balance = match offer.currency {
            Currency::Gems => &mut next.gems,
            Currency::Tickets => &mut next.tickets,
            Currency::Gold => &mut next.gold,
        };
        if *balance < offer.cost {
            return Err(Error::Insufficient);
        }
        *balance -= offer.cost;
        next.counter = next
            .counter
            .checked_add(i64::from(offer.counter))
            .ok_or(Error::Overflow)?;
        let mut items = Vec::with_capacity(usize::from(pulls));
        let mut overflow_gold = 0;
        for _ in 0..pulls {
            let r = roll(&mut rng, 1, 1000)?;
            let band = page
                .bands
                .iter()
                .find(|b| r <= b.through)
                .ok_or(Error::Invalid("incomplete bands"))?;
            let i = if band.pools.len() == 1 {
                0
            } else {
                usize::from(roll(&mut rng, 0, band.pools.len() as u16 - 1)?)
            };
            let pool = &self.pools[&band.pools[i]];
            let id = match &pool.selection {
                Selection::Fixed(id) => *id,
                Selection::Range { first, count } => first + roll(&mut rng, 0, count - 1)?,
                Selection::Choices(ids) => {
                    ids[usize::from(roll(&mut rng, 0, ids.len() as u16 - 1)?)]
                }
            };
            let (before, after, gold) = match pool.kind {
                Kind::Unit | Kind::Pet => {
                    let (map, missing, cap, pay) = if pool.kind == Kind::Unit {
                        (&mut next.units, -1, 20, self.overflow[2])
                    } else {
                        (
                            &mut next.pets,
                            0,
                            100,
                            self.overflow[usize::from(band.through == 900)],
                        )
                    };
                    let before = map.get(&id).map_or(missing, |n| i64::from(*n));
                    if before == cap {
                        (before, before, pay)
                    } else {
                        map.insert(id, (before + 1) as u8);
                        (before, before + 1, 0)
                    }
                }
                Kind::Material | Kind::Ticket => {
                    // Index IDs are grade-major; mainstring stores family-major counters.
                    let k = usize::from(id - 1);
                    let n = if pool.kind == Kind::Ticket {
                        &mut next.tickets
                    } else {
                        &mut next.materials[k % 3 * 3 + k / 3]
                    };
                    let before = *n;
                    *n = n.checked_add(1).ok_or(Error::Overflow)?;
                    (before, *n, 0)
                }
            };
            overflow_gold += gold;
            items.push(Item {
                kind: pool.kind,
                id,
                before,
                after,
                gold,
            });
        }
        rng.finish()?;
        next.gold = next
            .gold
            .checked_add(overflow_gold)
            .ok_or(Error::Overflow)?;
        Ok(Settlement {
            rng,
            receipt: Receipt {
                items,
                gems: next.gems - stock.gems,
                gold: next.gold - stock.gold,
                tickets: next.tickets - stock.tickets,
                counter: next.counter - stock.counter,
                overflow_gold,
            },
        })
    }
}
