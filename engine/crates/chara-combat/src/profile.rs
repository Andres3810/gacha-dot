//! Logical combat projection; opaque tokens and unrelated keys belong to the caller.
use crate::*;
use chara_core::load_int32_token;
pub use chara_core::{DataValue, SaveData};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(usize)]
pub enum Difficulty {
    #[default]
    Easy,
    Hard,
}
impl Difficulty {
    pub fn other(self) -> Self {
        match self {
            Self::Easy => Self::Hard,
            Self::Hard => Self::Easy,
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Series {
    pub hp: i64,
    pub tries: i64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Profile {
    pub account_xp: i64,
    pub balances: [i64; 4],
    pub materials: [i64; 9],
    pub options: [i64; 3],
    pub story: i64,
    pub towers: [i64; 6],
    pub gate: i64,
    pub training: [i64; 3],
    pub shadow_token: i64,
    pub bosses: [[Series; 30]; 2],
    pub copies: [i64; 277],
    pub unit_xp: [i64; 277],
    pub active: [i64; 277],
    pub passive: [i64; 277],
    pub stock: [i64; 150],
    pub settings: Settings,
    pub unit_team: UnitTeam,
    pub pet_team: PetTeam,
    pub teams: [[Option<UnitId>; 7]; 10],
    pub pets: [[Option<PetId>; 10]; 6],
    template: SaveData,
}
fn fields<'a>(save: &'a SaveData, key: &'static str, count: usize) -> Result<Vec<&'a str>, Error> {
    let Some(DataValue::Text(text)) = save.get(key) else {
        return Err(Error::Invalid(key));
    };
    let v: Vec<_> = text.split('|').collect();
    if v.len() != count {
        return Err(Error::Length(key, v.len()));
    }
    Ok(v)
}
fn number(s: &str) -> i64 {
    i64::from(load_int32_token(s))
}
fn numbers<const N: usize>(save: &SaveData, key: &'static str) -> Result<[i64; N], Error> {
    let v = fields(save, key, N)?;
    Ok(std::array::from_fn(|i| number(v[i])))
}
fn text(values: impl IntoIterator<Item = impl ToString>) -> DataValue {
    DataValue::Text(
        values
            .into_iter()
            .map(|x| x.to_string())
            .collect::<Vec<_>>()
            .join("|"),
    )
}
impl Profile {
    /// A closed outer gate does not interpret any payload. Supply initialization separately.
    pub fn load(data: &SaveData, mode: CompatMode) -> Result<Option<Self>, Error> {
        let open = chara_core::save_gate_is_open(data);
        if open {
            Self::from_template(data, mode).map(Some)
        } else {
            Ok(None)
        }
    }
    /// Caller-supplied full logical image, also usable for first-run defaults.
    pub fn from_template(data: &SaveData, mode: CompatMode) -> Result<Self, Error> {
        let main = fields(data, "mainstring", 475)?;
        let m = |i: usize| number(main[i]);
        let o = fields(data, "ostring", 50)?;
        let teams = formation::load_teams(171, m)?;
        let mut pets = formation::load_teams(241, m)?;
        formation::pet_redirect(&mut pets, mode);
        let mut passive = numbers(data, "pastring")?;
        for (i, v) in passive.iter_mut().enumerate() {
            if formation::passive_redirect(mode, i) {
                *v = 1;
            }
        }
        Ok(Self {
            account_xp: m(13),
            balances: std::array::from_fn(|i| number(o[i])),
            materials: std::array::from_fn(|i| m(15 + i)),
            options: [m(10), m(11), m(14)],
            story: m(24),
            towers: std::array::from_fn(|i| m(25 + i)),
            gate: m(31),
            training: std::array::from_fn(|i| m(32 + i)),
            shadow_token: m(35),
            bosses: std::array::from_fn(|d| {
                std::array::from_fn(|i| Series {
                    hp: m(36 + d * 30 + i),
                    tries: m(401 + d * 30 + i),
                })
            }),
            copies: numbers(data, "cstring")?,
            unit_xp: numbers(data, "xpstring")?,
            active: numbers(data, "skstring")?,
            passive,
            stock: numbers(data, "pstring")?,
            settings: Settings {
                auto: formation::switch(m(168))?,
                fast: formation::switch(m(169))?,
                repeat: formation::switch(m(170))?,
            },
            unit_team: UnitTeam::try_from(m(166))?,
            pet_team: PetTeam::try_from(m(167))?,
            teams,
            pets,
            template: data.clone(),
        })
    }
    pub fn emit(&self) -> SaveData {
        let mut out = self.template.clone();
        let mut m: Vec<_> = fields(&out, "mainstring", 475)
            .expect("validated template")
            .into_iter()
            .map(str::to_owned)
            .collect();
        let mut o: Vec<_> = fields(&out, "ostring", 50)
            .expect("validated template")
            .into_iter()
            .map(str::to_owned)
            .collect();
        for (i, v) in self.balances.iter().enumerate() {
            o[i] = v.to_string();
        }
        for (i, v) in [10, 11, 14].into_iter().zip(self.options) {
            m[i] = v.to_string();
        }
        m[13] = self.account_xp.to_string();
        for (i, v) in self.materials.iter().enumerate() {
            m[15 + i] = v.to_string();
        }
        m[24] = self.story.to_string();
        for (i, v) in self.towers.iter().enumerate() {
            m[25 + i] = v.to_string();
        }
        m[31] = self.gate.to_string();
        for (i, v) in self.training.iter().enumerate() {
            m[32 + i] = v.to_string();
        }
        m[35] = self.shadow_token.to_string();
        for (d, bank) in self.bosses.iter().enumerate() {
            for (i, b) in bank.iter().enumerate() {
                m[36 + d * 30 + i] = b.hp.to_string();
                m[401 + d * 30 + i] = b.tries.to_string();
            }
        }
        m[166] = self.unit_team.get().to_string();
        m[167] = self.pet_team.get().to_string();
        for (i, on) in [self.settings.auto, self.settings.fast, self.settings.repeat]
            .into_iter()
            .enumerate()
        {
            m[168 + i] = (1 + u8::from(on)).to_string();
        }
        for (i, id) in self.teams.iter().flatten().enumerate() {
            m[171 + i] = id.map_or(0, UnitId::get).to_string();
        }
        for (i, id) in self.pets.iter().flatten().enumerate() {
            m[241 + i] = id.map_or(0, PetId::get).to_string();
        }
        out.insert("firsttime".into(), DataValue::Number(2.));
        out.insert("mainstring".into(), text(m));
        out.insert("ostring".into(), text(o));
        for (key, v) in [
            ("cstring", &self.copies[..]),
            ("xpstring", &self.unit_xp),
            ("skstring", &self.active),
            ("pastring", &self.passive),
            ("pstring", &self.stock),
        ] {
            out.insert(key.into(), text(v));
        }
        out
    }
    pub fn enter_home(&mut self) {
        for v in self.balances.iter_mut().chain(&mut self.materials) {
            *v = (*v).clamp(0, 99_999_999);
        }
    }
    pub fn level(&self) -> u16 {
        account_level(self.account_xp.max(0) as u64).level
    }
    pub fn slots(&self) -> [Option<UnitId>; 7] {
        self.teams[self.unit_team.index()]
    }
    pub fn levels(&self) -> [Option<u16>; 7] {
        self.slots()
            .map(|u| u.map(|id| unit_level(self.unit_xp[id.index()].max(0) as u64).level))
    }
    pub fn party(&self, catalog: &Catalog) -> Result<PartyInput, Error> {
        let mut p = PartyInput {
            pets: self.pets[self.pet_team.index()],
            ..Default::default()
        };
        for (v, &n) in p.stock.iter_mut().zip(&self.stock) {
            *v = u64::try_from(n).map_err(|_| Error::Value("pet stock", n.into()))?;
        }
        for (i, slot) in self.slots().into_iter().enumerate() {
            if let Some(id) = slot {
                let j = id.index();
                p.units[i] =
                    Some(Member::new(
                        id,
                        catalog.row(id).unit,
                        OwnedUnit {
                            copies: Some(u8::try_from(self.copies[j]).map_err(|_| {
                                Error::Value("equipped copies", self.copies[j].into())
                            })?),
                            xp: self.unit_xp[j].max(0) as u64,
                            active_rank: Rank::try_from(self.active[j])?,
                            passive_rank: Rank::try_from(self.passive[j])?,
                        },
                    )?);
            }
        }
        Ok(p)
    }
}
