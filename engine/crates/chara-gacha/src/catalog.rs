use crate::{Currency, Error, Kind, Result};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug)]
pub enum Selection {
    Fixed(u16),
    Range { first: u16, count: u16 },
    Choices(Vec<u16>),
}
#[derive(Clone, Debug)]
pub struct Pool {
    pub kind: Kind,
    pub selection: Selection,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Offer {
    pub mode: u8,
    pub pulls: u8,
    pub cost: i64,
    pub currency: Currency,
    pub counter: u8,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Family {
    Standard,
    Elemental,
    Ticket,
    Gold,
    Featured,
}
#[derive(Clone, Debug)]
pub struct Band {
    pub through: u16,
    pub pools: Vec<String>,
}
#[derive(Clone, Debug)]
pub struct Banner {
    pub page: u8,
    pub family: Family,
    pub offers: Vec<Offer>,
    pub preview: Vec<u16>,
    pub bands: Vec<Band>,
}
#[derive(Debug)]
pub struct Catalog {
    pub(crate) pages: Vec<Banner>,
    pub(crate) pools: BTreeMap<String, Pool>,
    pub(crate) overflow: [i64; 3],
}

use Kind::{Material, Pet, Ticket, Unit};
// Inclusive thresholds and selection *shapes*. All actual reward IDs are supplied by the host.
type Rule = (u16, usize, Kind);
const STANDARD: &[Rule] = &[
    (800, 1, Pet),
    (900, 1, Pet),
    (990, 5, Unit),
    (1000, 2, Unit),
];
const ELEMENT: &[Rule] = &[
    (800, 1, Pet),
    (900, 1, Pet),
    (940, 5, Unit),
    (990, 1, Unit),
    (996, 1, Unit),
    (1000, 2, Unit),
];
const FEATURE: &[Rule] = &[
    (800, 1, Pet),
    (900, 1, Pet),
    (960, 5, Unit),
    (990, 1, Unit),
    (996, 1, Unit),
    (1000, 2, Unit),
];
const TICKETS: &[Rule] = &[(900, 5, Unit), (1000, 2, Unit)];
const GOLD: &[Rule] = &[
    (810, 1, Material),
    (960, 1, Material),
    (996, 1, Material),
    (1000, 1, Ticket),
];

impl Catalog {
    pub fn new(
        pages: Vec<Banner>,
        pools: BTreeMap<String, Pool>,
        overflow: [i64; 3],
    ) -> Result<Self> {
        let bad = Error::Invalid("catalog");
        if pages.len() != 18 || pools.len() != 38 || overflow != [200, 500, 2000] {
            return Err(bad);
        }
        for (key, pool) in &pools {
            if !key.starts_with(|c: char| c.is_ascii_lowercase())
                || !key
                    .bytes()
                    .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'_')
            {
                return Err(bad);
            }
            let max = match pool.kind {
                Pet => 150,
                Unit => 277,
                Material => 9,
                Ticket => 1,
            };
            let valid = |id: &u16| (1..=max).contains(id);
            let ok = match &pool.selection {
                Selection::Fixed(id) => valid(id),
                Selection::Choices(ids) => ids.len() == 3 && ids.iter().all(valid),
                Selection::Range { first, count } => {
                    *count > 0
                        && valid(first)
                        && first.checked_add(count - 1).is_some_and(|end| end <= max)
                }
            };
            if !ok {
                return Err(bad);
            }
        }
        let mut used = BTreeSet::new();
        for (i, page) in pages.iter().enumerate() {
            let (family, rules, currency, base_mode, price) = match i {
                0 => (Family::Standard, STANDARD, Currency::Gems, 1, 5),
                1..=5 => (Family::Elemental, ELEMENT, Currency::Gems, 6, 5),
                6 => (Family::Ticket, TICKETS, Currency::Tickets, 4, 1),
                7 => (Family::Gold, GOLD, Currency::Gold, 9, 1000),
                _ => (Family::Featured, FEATURE, Currency::Gems, 6, 5),
            };
            let sizes: &[u8] = if family == Family::Ticket {
                &[1, 10]
            } else {
                &[1, 10, 40]
            };
            if usize::from(page.page) != i + 1
                || page.family != family
                || page.bands.len() != rules.len()
                || page.offers.len() != sizes.len()
                || page.preview.len() > 5
                || page.preview.iter().any(|id| !(1..=277).contains(id))
            {
                return Err(bad);
            }
            for (j, (&n, o)) in sizes.iter().zip(&page.offers).enumerate() {
                let expected = Offer {
                    mode: base_mode + j as u8,
                    pulls: n,
                    cost: price * i64::from(n),
                    currency,
                    counter: if currency == Currency::Gold { 0 } else { n },
                };
                if *o != expected {
                    return Err(bad);
                }
            }
            for (j, (band, &(through, count, kind))) in page.bands.iter().zip(rules).enumerate() {
                if band.through != through
                    || band.pools.len() != count
                    || band.pools.iter().collect::<BTreeSet<_>>().len() != count
                {
                    return Err(bad);
                }
                for key in &band.pools {
                    let pool = pools.get(key).ok_or(bad)?;
                    let shape_ok = match (&pool.selection, family, j) {
                        (Selection::Fixed(_), Family::Elemental | Family::Featured, 4)
                        | (Selection::Fixed(1), Family::Gold, 3)
                        | (Selection::Choices(_), Family::Featured, 3) => true,
                        (Selection::Range { first, count }, Family::Gold, 0..=2) => {
                            *first == 1 + 3 * j as u16 && *count == 3
                        }
                        (Selection::Range { .. }, _, _) => {
                            kind != Ticket
                                && !(matches!(family, Family::Elemental | Family::Featured)
                                    && (j == 4 || (family == Family::Featured && j == 3)))
                        }
                        _ => false,
                    };
                    if pool.kind != kind || !shape_ok {
                        return Err(bad);
                    }
                    used.insert(key);
                }
            }
            if family != Family::Gold {
                let std = &pages[0].bands;
                let general = if family == Family::Ticket { 0 } else { 2 };
                if page.bands[general].pools != std[2].pools
                    || page.bands.last().map(|b| &b.pools) != Some(&std[3].pools)
                    || (family != Family::Ticket
                        && (page.bands[0].pools != std[0].pools
                            || page.bands[1].pools != std[1].pools))
                    || (family == Family::Elemental
                        && page.bands[3].pools[0] != std[2].pools[i - 1])
                {
                    return Err(bad);
                }
            }
        }
        if used.len() != pools.len() {
            return Err(bad);
        }
        Ok(Self {
            pages,
            pools,
            overflow,
        })
    }
}
