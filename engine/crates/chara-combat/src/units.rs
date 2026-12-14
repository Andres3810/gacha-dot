//! Live Units snapshots. Only the caller supplies the cold collection and all progression tables.
use crate::{
    AllySlot, Collection, Error, Member, OwnedUnit, PetId, PetSlot, PetTeam, Profile, Rank, Unit,
    UnitId, UnitTeam,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Level {
    pub start: u64,
    pub width: u64,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Price {
    pub gold: u64,
    pub materials: [u64; 3],
}

#[derive(Debug, Clone, Copy)]
pub struct Enhance {
    pub xp: [u64; 3],
    pub gold_each: u64,
    pub max_items: u64,
}

#[derive(Debug, Clone, Copy)]
pub struct Tier {
    pub level: usize,
    pub cap_xp: u64,
    pub next_xp: Option<u64>,
    pub price: Price,
}

pub struct Rules {
    levels: [Level; 100],
    tiers: [Tier; 6],
    enhance: Enhance,
    active: [Price; 5],
    passive: [Price; 5],
}

#[derive(Debug, Clone, Copy)]
pub enum Action {
    Enhance(UnitId, [u64; 3]),
    Awaken(UnitId),
    Active(UnitId),
    Passive(UnitId),
    Party(UnitTeam),
    PetParty(PetTeam),
    Equip(AllySlot, Option<UnitId>),
    EquipPet(PetSlot, Option<PetId>),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inventory {
    pub collection: Collection,
    pub gold: u64,
    pub materials: [u64; 9],
}

impl Inventory {
    fn pay(&mut self, family: usize, price: Price) -> Result<(), Error> {
        let stock = &mut self.materials[family..family + 3];
        if self.gold < price.gold || stock.iter().zip(price.materials).any(|(&n, cost)| n < cost) {
            return Err(Error::Invalid("insufficient gold or materials"));
        }
        self.gold -= price.gold;
        for (n, cost) in stock.iter_mut().zip(price.materials) {
            *n -= cost;
        }
        Ok(())
    }
}

/// A provisional basket. Dropping/resetting it never changes the caller's inventory.
#[derive(Default, Debug, Clone, Copy, PartialEq, Eq)]
pub struct Basket(pub [u64; 3]);

impl Basket {
    pub fn select(&mut self, grade: usize, rules: &Rules, stock: &[u64; 9]) -> Result<(), Error> {
        if !(1..=3).contains(&grade) {
            return Err(Error::Invalid("enhance grade"));
        }
        let mut next = *self;
        let n = &mut next.0[grade - 1];
        *n = n.checked_add(1).ok_or(Error::Invalid("enhance quantity"))?;
        next.price(rules, stock)?;
        *self = next;
        Ok(())
    }

    pub fn price(self, rules: &Rules, stock: &[u64; 9]) -> Result<Price, Error> {
        let count = self.0.into_iter().try_fold(0u64, u64::checked_add);
        let count = count
            .filter(|n| (1..=rules.enhance.max_items).contains(n))
            .ok_or(Error::Invalid("enhance batch size"))?;
        if self.0.iter().zip(stock).any(|(qty, held)| qty > held) {
            return Err(Error::Invalid("insufficient enhance materials"));
        }
        Ok(Price {
            gold: count
                .checked_mul(rules.enhance.gold_each)
                .ok_or(Error::Invalid("enhance cost overflow"))?,
            materials: self.0,
        })
    }
}

impl Rules {
    pub fn new(
        levels: [Level; 100],
        tiers: [Tier; 6],
        enhance: Enhance,
        active: [Price; 5],
        passive: [Price; 5],
    ) -> Result<Self, Error> {
        if levels[0].start != 0
            || levels
                .iter()
                .any(|l| l.width == 0 || l.start > i64::MAX as u64)
            || levels
                .windows(2)
                .any(|w| w[0].start.checked_add(w[0].width) != Some(w[1].start))
        {
            return Err(Error::Invalid("discontinuous unit levels"));
        }
        let mut previous = 0;
        for tier in tiers {
            if tier.level <= previous
                || tier.level > levels.len()
                || tier.cap_xp != levels[tier.level - 1].start
                || tier.next_xp != levels.get(tier.level).map(|l| l.start)
            {
                return Err(Error::Invalid("inconsistent awakening tier"));
            }
            previous = tier.level;
        }
        if previous != levels.len()
            || enhance.xp.contains(&0)
            || enhance.gold_each == 0
            || enhance.max_items == 0
        {
            return Err(Error::Invalid("invalid terminal tier or enhance rules"));
        }
        Ok(Self {
            levels,
            tiers,
            enhance,
            active,
            passive,
        })
    }

    pub fn level(&self, xp: u64) -> usize {
        self.levels.partition_point(|l| l.start <= xp)
    }

    /// Unit-card growth uses the configured curve, without current party bonuses.
    pub fn member(&self, id: UnitId, unit: Unit, saved: OwnedUnit) -> Result<Member, Error> {
        Member::at_level(id, unit, saved, self.level(saved.xp) as u16)
    }

    /// Mutate only after every precondition for this action has succeeded.
    pub fn apply(&self, inventory: &mut Inventory, action: Action) -> Result<(), Error> {
        use Action::*;
        let c = &mut inventory.collection;
        let id = match action {
            Party(t) => {
                c.unit_team = t;
                return Ok(());
            }
            PetParty(t) => {
                c.pet_team = t;
                return Ok(());
            }
            Equip(s, id) => return c.equip_unit(s, id),
            EquipPet(s, id) => return c.equip_pet(s, id),
            Enhance(id, _) | Awaken(id) | Active(id) | Passive(id) => id,
        };
        let unit = c.units[id.index()];
        if unit.copies.is_none() {
            return Err(Error::Invalid("unit not owned"));
        }
        let level = self.level(unit.xp);
        let tier = self.tiers[self.tiers.partition_point(|t| t.level < level)];
        match action {
            Enhance(_, items) => {
                if level == tier.level {
                    return Err(Error::Invalid("enhance at tier cap"));
                }
                let price = Basket(items).price(self, &inventory.materials)?;
                let xp = items
                    .into_iter()
                    .zip(self.enhance.xp)
                    .fold(unit.xp, |xp, (n, gain)| {
                        xp.saturating_add(n.saturating_mul(gain))
                    });
                inventory.pay(0, price)?;
                inventory.collection.units[id.index()].xp = xp.min(tier.cap_xp);
            }
            Awaken(_) => {
                let xp = tier
                    .next_xp
                    .filter(|_| level == tier.level)
                    .ok_or(Error::Invalid("awakening unavailable"))?;
                inventory.pay(6, tier.price)?;
                inventory.collection.units[id.index()].xp = xp;
            }
            Active(_) | Passive(_) => {
                let active = matches!(action, Active(_));
                let (rank, prices) = if active {
                    (unit.active_rank, &self.active)
                } else {
                    (unit.passive_rank, &self.passive)
                };
                let next = Rank::new(rank.index() + 2)?;
                inventory.pay(3, prices[rank.index()])?;
                let u = &mut inventory.collection.units[id.index()];
                if active {
                    u.active_rank = next;
                } else {
                    u.passive_rank = next;
                }
            }
            _ => unreachable!(),
        }
        Ok(())
    }
}

fn validate_team<T: Copy + Eq>(team: &[Option<T>], owned: impl Fn(T) -> bool) -> Result<(), Error> {
    if team[0].is_none() {
        return Err(Error::Invalid("missing team leader"));
    }
    for (i, slot) in team.iter().enumerate() {
        if slot.is_some_and(|id| !owned(id) || team[..i].contains(slot)) {
            return Err(Error::Invalid("unowned or repeated team member"));
        }
    }
    Ok(())
}

impl Collection {
    /// Validate a complete Units snapshot without repairing or compacting any formation.
    pub fn validate_units(&self) -> Result<(), Error> {
        if self.stock.iter().any(|&n| n > 100)
            || self
                .units
                .iter()
                .any(|u| u.copies.is_some_and(|n| n > 20) || u.xp > i64::MAX as u64)
        {
            return Err(Error::Invalid("invalid unit progress or pet stock"));
        }
        for t in &self.unit_teams {
            validate_team(t, |id| self.units[id.index()].copies.is_some())?;
        }
        for t in &self.pet_teams {
            validate_team(t, |id| self.stock[id.index()] != 0)?;
        }
        Ok(())
    }
}

pub struct Wallet {
    pub account_xp: i64,
    pub balances: [i64; 4],
    pub materials: [i64; 9],
}

impl Profile {
    /// Overlay live values, not serialized tokens. Do not reload the campaign or advance its formation.
    pub fn load_units(&mut self, c: &Collection, w: Wallet) -> Result<(), Error> {
        c.validate_units()?;
        if w.account_xp < 0 || w.balances.iter().chain(&w.materials).any(|&n| n < 0) {
            return Err(Error::Invalid("negative live wallet"));
        }
        self.copies = c.units.map(|u| u.copies.map_or(-1, i64::from));
        self.unit_xp = c.units.map(|u| u.xp as i64);
        self.active = c.units.map(|u| u.active_rank.get().into());
        self.passive = c.units.map(|u| u.passive_rank.get().into());
        self.stock = c.stock.map(|n| n as i64);
        self.teams = c.unit_teams;
        self.pets = c.pet_teams;
        self.unit_team = c.unit_team;
        self.pet_team = c.pet_team;
        self.account_xp = w.account_xp;
        self.balances = w.balances;
        self.materials = w.materials;
        Ok(())
    }
}
