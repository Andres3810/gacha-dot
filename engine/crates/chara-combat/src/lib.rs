//! Deterministic combat rules. The host supplies the catalog, waves, ordered callbacks and draws.
pub mod battle;
pub mod campaign;
pub mod formation;
pub mod modes;
pub mod preparation;
pub mod profile;
pub mod rules;
pub mod units;
pub mod wave;

pub use battle::*;
pub use campaign::*;
pub use chara_core::CompatMode;
pub use formation::*;
pub use modes::*;
pub use preparation::*;
pub use profile::*;
pub use rules::*;
pub use wave::*;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Error {
    Invalid(&'static str),
    Value(&'static str, i128),
    Length(&'static str, usize),
    MissingDraw(Draw),
    WrongDraw {
        expected: Draw,
        actual: Draw,
    },
    DrawOutside {
        draw: Draw,
        value: u16,
        min: u16,
        max: u16,
    },
    UnusedDraws(usize),
    MissingData(&'static str, u16, u16),
    Preparation {
        code: u16,
        phase: &'static str,
    },
}

impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "combat: {self:?}")
    }
}
impl std::error::Error for Error {}

macro_rules! ids {
    ($($name:ident: $max:literal),* $(,)?) => {$(
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
        pub struct $name(u16);
        impl $name {
            pub fn new(id: usize) -> Result<Self, Error> {
                if (1..=$max).contains(&id) { Ok(Self(id as u16)) }
                else { Err(Error::Value(stringify!($name), id as i128)) }
            }
            pub const fn get(self) -> u16 { self.0 }
            pub const fn index(self) -> usize { self.0 as usize - 1 }
        }
        impl TryFrom<i64> for $name {
            type Error = Error;
            fn try_from(n: i64) -> Result<Self, Error> {
                if (1..=$max).contains(&n) { Ok(Self(n as u16)) }
                else { Err(Error::Value(stringify!($name), n.into())) }
            }
        }
    )*};
}
ids!(UnitId:277, PetId:150, Active:24, Passive:6, Rank:5, Element:8,
    AllySlot:7, EnemySlot:5, PetSlot:10, UnitTeam:10, PetTeam:6);
