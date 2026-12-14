use crate::{
    account_level, unit_level, Active, AllySlot, CompatMode, Element, Error, Modifiers, Passive,
    PetId, PetSlot, PetTeam, Rank, UnitId, UnitTeam,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BaseStats {
    pub hp: u32,
    pub atk: u32,
    pub def: u32,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Unit {
    pub element: Element,
    pub active: Active,
    pub passive: Passive,
    pub base: BaseStats,
}
#[derive(Clone, Debug)]
pub struct CatalogRow {
    pub id: UnitId,
    pub label: String,
    pub unit: Unit,
}
#[derive(Clone, Debug)]
pub struct Catalog(Vec<CatalogRow>);
impl Catalog {
    pub fn new(rows: Vec<CatalogRow>) -> Result<Self, Error> {
        if rows.len() != 277 {
            return Err(Error::Length("catalog", rows.len()));
        }
        for (i, row) in rows.iter().enumerate() {
            if row.id.index() != i {
                return Err(Error::Invalid("catalog IDs must be contiguous in order"));
            }
            if row.unit.base.hp == 0 {
                return Err(Error::Invalid("zero base HP"));
            }
        }
        Ok(Self(rows))
    }
    pub fn row(&self, id: UnitId) -> &CatalogRow {
        &self.0[id.index()]
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct OwnedUnit {
    pub copies: Option<u8>,
    pub xp: u64,
    pub active_rank: Rank,
    pub passive_rank: Rank,
}
impl OwnedUnit {
    pub fn from_counts(copies: i64, xp: i64, active: i64, passive: i64) -> Result<Self, Error> {
        Ok(Self {
            copies: match copies {
                -1 => None,
                n @ 0..=20 => Some(n as u8),
                n => return Err(Error::Value("copies", n.into())),
            },
            xp: unsigned("unit XP", xp)?,
            active_rank: Rank::try_from(active)?,
            passive_rank: Rank::try_from(passive)?,
        })
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Settings {
    pub auto: bool,
    pub fast: bool,
    pub repeat: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Collection {
    pub account_xp: u64,
    pub unit_team: UnitTeam,
    pub pet_team: PetTeam,
    pub settings: Settings,
    pub unit_teams: [[Option<UnitId>; 7]; 10],
    pub pet_teams: [[Option<PetId>; 10]; 6],
    pub units: [OwnedUnit; 277],
    pub stock: [u64; 150],
}

/// Integer tokens already decoded by the caller. Only the documented main indices are read.
pub struct Tokens<'a> {
    pub main: &'a [i64],
    pub copies: &'a [i64],
    pub xp: &'a [i64],
    pub active: &'a [i64],
    pub passive: &'a [i64],
    pub pets: &'a [i64],
}
fn unsigned(name: &'static str, n: i64) -> Result<u64, Error> {
    u64::try_from(n).map_err(|_| Error::Value(name, n.into()))
}
pub(crate) fn switch(n: i64) -> Result<bool, Error> {
    match n {
        1 => Ok(false),
        2 => Ok(true),
        _ => Err(Error::Value("switch", n.into())),
    }
}

pub(crate) fn load_teams<
    T: Copy + TryFrom<i64, Error = Error>,
    const TEAMS: usize,
    const SLOTS: usize,
>(
    start: usize,
    at: impl Fn(usize) -> i64,
) -> Result<[[Option<T>; SLOTS]; TEAMS], Error> {
    let mut teams = [[None; SLOTS]; TEAMS];
    for (i, slot) in teams.iter_mut().flatten().enumerate() {
        let n = at(start + i);
        if n != 0 {
            *slot = Some(T::try_from(n)?);
        }
    }
    Ok(teams)
}
pub(crate) fn pet_redirect(teams: &mut [[Option<PetId>; 10]; 6], mode: CompatMode) {
    if mode == CompatMode::Legacy {
        teams[1][1] = teams[2][1];
        teams[2][1] = Some(PetId(2));
    }
}
pub(crate) fn passive_redirect(mode: CompatMode, i: usize) -> bool {
    mode == CompatMode::Legacy && matches!(i, 5 | 59..=68)
}

impl Collection {
    pub fn load(t: Tokens<'_>, mode: CompatMode) -> Result<Self, Error> {
        if t.main.len() < 301 {
            return Err(Error::Length("main", t.main.len()));
        }
        for (name, slice, n) in [
            ("copies", t.copies, 277),
            ("xp", t.xp, 277),
            ("active", t.active, 277),
            ("passive", t.passive, 277),
            ("pets", t.pets, 150),
        ] {
            if slice.len() != n {
                return Err(Error::Length(name, slice.len()));
            }
        }
        let unit_teams = load_teams(171, |i| t.main[i])?;
        let mut pet_teams = load_teams(241, |i| t.main[i])?;
        pet_redirect(&mut pet_teams, mode);
        let mut units = [OwnedUnit {
            copies: None,
            xp: 0,
            active_rank: Rank(1),
            passive_rank: Rank(1),
        }; 277];
        for (i, u) in units.iter_mut().enumerate() {
            *u = OwnedUnit::from_counts(t.copies[i], t.xp[i], t.active[i], t.passive[i])?;
            if passive_redirect(mode, i) {
                u.passive_rank = Rank(1);
            }
        }
        let mut stock = [0; 150];
        for (cell, &n) in stock.iter_mut().zip(t.pets) {
            *cell = unsigned("pet stock", n)?;
        }
        Ok(Self {
            account_xp: unsigned("account XP", t.main[13])?,
            unit_team: UnitTeam::try_from(t.main[166])?,
            pet_team: PetTeam::try_from(t.main[167])?,
            settings: Settings {
                auto: switch(t.main[168])?,
                fast: switch(t.main[169])?,
                repeat: switch(t.main[170])?,
            },
            unit_teams,
            pet_teams,
            units,
            stock,
        })
    }
    pub fn total_unit_level(&self) -> u32 {
        self.units
            .iter()
            .filter(|u| u.copies.is_some())
            .map(|u| u32::from(unit_level(u.xp).level))
            .sum()
    }
    pub fn account_level(&self) -> u16 {
        account_level(self.account_xp).level
    }
    pub fn equip_unit(&mut self, slot: AllySlot, id: Option<UnitId>) -> Result<(), Error> {
        if id.is_some_and(|id| self.units[id.index()].copies.is_none()) {
            return Err(Error::Invalid("unit not owned"));
        }
        equip(
            &mut self.unit_teams[self.unit_team.index()],
            slot.index(),
            id,
        )
    }
    pub fn equip_pet(&mut self, slot: PetSlot, id: Option<PetId>) -> Result<(), Error> {
        if id.is_some_and(|id| self.stock[id.index()] == 0) {
            return Err(Error::Invalid("pet not owned"));
        }
        equip(&mut self.pet_teams[self.pet_team.index()], slot.index(), id)
    }
    pub fn party(&self, catalog: &Catalog) -> Result<PartyInput, Error> {
        let mut party = PartyInput {
            pets: self.pet_teams[self.pet_team.index()],
            stock: self.stock,
            ..Default::default()
        };
        for (i, id) in self.unit_teams[self.unit_team.index()].iter().enumerate() {
            if let Some(id) = id {
                let u = self.units[id.index()];
                party.units[i] = Some(Member::new(*id, catalog.row(*id).unit, u)?);
            }
        }
        Ok(party)
    }
}
fn equip<T: Copy + Eq>(team: &mut [Option<T>], i: usize, id: Option<T>) -> Result<(), Error> {
    if i == 0 && id.is_none() {
        return Err(Error::Invalid("cannot remove leader"));
    }
    if team[i] == id {
        return Ok(());
    }
    if id.is_some() {
        if team[0] == id {
            return Err(Error::Invalid("cannot displace leader"));
        }
        if let Some(j) = team.iter().position(|v| *v == id) {
            team[j] = team[i];
        }
    }
    team[i] = id;
    Ok(())
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Member {
    pub id: UnitId,
    pub unit: Unit,
    pub active_rank: Rank,
    pub passive_rank: Rank,
    level: u16,
    copies: u8,
}
impl Member {
    pub fn new(id: UnitId, unit: Unit, saved: OwnedUnit) -> Result<Self, Error> {
        Self::at_level(id, unit, saved, unit_level(saved.xp).level)
    }
    pub(crate) fn at_level(
        id: UnitId,
        unit: Unit,
        saved: OwnedUnit,
        level: u16,
    ) -> Result<Self, Error> {
        let copies = saved
            .copies
            .ok_or(Error::Invalid("equipped unit not owned"))?;
        if copies > 20 || unit.base.hp == 0 {
            return Err(Error::Invalid("invalid unit growth input"));
        }
        Ok(Self {
            id,
            unit,
            active_rank: saved.active_rank,
            passive_rank: saved.passive_rank,
            level,
            copies,
        })
    }
    pub fn level(self) -> u16 {
        self.level
    }
    pub fn copy_factor(self) -> f64 {
        1. + f64::from(self.copies) * 0.05
    }
    pub fn grown(self) -> [i64; 3] {
        let b = self.unit.base;
        [(b.hp, 10.), (b.atk, 10.), (b.def, 50.)].map(|(base, k)| {
            let b = f64::from(base);
            if self.level == 1 {
                (b * self.copy_factor()).floor() as i64
            } else {
                i64::from(base)
                    + (f64::from(self.level) * b / k * self.copy_factor()).floor() as i64
            }
        })
    }
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PartyInput {
    pub units: [Option<Member>; 7],
    pub pets: [Option<PetId>; 10],
    pub stock: [u64; 150],
}
impl Default for PartyInput {
    fn default() -> Self {
        Self {
            units: [None; 7],
            pets: [None; 10],
            stock: [0; 150],
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlotStats {
    pub member: Member,
    pub hp_on_build: i64,
    pub atk: i64,
    pub def: i64,
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Group {
    pub hp_pct: u16,
    pub stats: Modifiers,
    pub extra_capacity: u16,
    pub speed_units: u8,
}
impl Default for Group {
    fn default() -> Self {
        Self {
            hp_pct: 0,
            stats: Modifiers {
                crit_rate: 5.,
                crit_factor: 1.5,
                ..Default::default()
            },
            extra_capacity: 0,
            speed_units: 0,
        }
    }
}
#[derive(Clone, Debug, PartialEq)]
pub struct Formation {
    pub slots: [Option<SlotStats>; 7],
    pet_values: [u16; 150],
    pub group: Group,
}
impl Default for Formation {
    fn default() -> Self {
        Self {
            slots: [None; 7],
            pet_values: std::array::from_fn(|i| 1 + (i % 5) as u16),
            group: Group::default(),
        }
    }
}
fn pet_family(i: usize) -> usize {
    if i < 120 {
        i / 24
    } else {
        (i - 120) / 6
    }
}
impl Formation {
    pub fn pet_values(&self) -> &[u16; 150] {
        &self.pet_values
    }
    /// Exactly one pass; old slot passives, current pets and newly read individual stats.
    pub fn rebuild(&mut self, party: &PartyInput) {
        for (i, (&n, v)) in party.stock.iter().zip(&mut self.pet_values).enumerate() {
            if n == 0 {
                continue;
            }
            let n = n.min(100) as u16;
            *v = [
                3 + n / 20,
                2 + n / 20,
                1 + n / 25,
                1 + n / 50,
                2 + 2 * (n / 25),
            ][pet_family(i)]
                * if i < 120 { 1 } else { 2 };
        }
        let mut pets = [0u16; 5];
        for id in party.pets.iter().flatten() {
            pets[pet_family(id.index())] += self.pet_values[id.index()];
        }
        let mut group = Group {
            hp_pct: pets[0],
            stats: Modifiers {
                atk_pct: pets[1].into(),
                def: pets[2].into(),
                crit_rate: 5. + f64::from(pets[3]),
                crit_factor: 1.5 + f64::from(pets[4]) * 0.01,
            },
            ..Default::default()
        };
        let mut passive_crit = 0.;
        for old in self.slots.iter().flatten() {
            let r = old.member.passive_rank.get();
            match old.member.unit.passive.get() {
                1 => group.stats.atk_pct += f64::from(2 * r),
                2 => group.stats.def += f64::from(2 * r),
                3 => group.stats.crit_rate += f64::from(2 * r),
                4 => passive_crit += [0.1, 0.2, 0.3, 0.4, 0.5][usize::from(r - 1)],
                5 => group.hp_pct += 3 * r,
                6 => {
                    group.extra_capacity += 5 * r;
                    group.speed_units += 1;
                }
                _ => unreachable!(),
            }
        }
        group.stats.crit_factor += passive_crit;
        self.group = group;
        self.slots = party.units.map(|m| {
            m.map(|member| {
                let [hp, atk, def] = member.grown();
                SlotStats {
                    member,
                    atk,
                    def,
                    hp_on_build: (hp as f64 * (f64::from(group.hp_pct) * 0.01 + 1.)).trunc() as i64,
                }
            })
        });
    }
}
