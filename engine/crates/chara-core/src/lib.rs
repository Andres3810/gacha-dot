//! Pure logical character state and local/offline codecs. No filesystem or player runtime.
mod animation;
mod codec;
mod editor;
mod fields;
mod local;
mod mod_catalog;
mod state;
pub use animation::*;
pub use codec::*;
pub use editor::*;
pub use fields::*;
pub use local::*;
pub use mod_catalog::*;
pub use state::*;

/// Reproducible port stream; no claim about the AIR player's generator.
pub fn splitmix64(state: &mut u64) -> u64 {
    *state = state.wrapping_add(0x9e37_79b9_7f4a_7c15);
    let mut z = *state;
    z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    z ^ (z >> 31)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CompatMode {
    Strict,
    Legacy,
}

impl std::str::FromStr for CompatMode {
    type Err = &'static str;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "strict" => Ok(Self::Strict),
            "legacy" => Ok(Self::Legacy),
            _ => Err("must be strict or legacy"),
        }
    }
}

impl CompatMode {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Strict => "strict",
            Self::Legacy => "legacy",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Error {
    pub key: String,
    pub slot: Option<usize>,
    pub index: Option<usize>,
    pub reason: &'static str,
}
impl Error {
    fn new(key: &str, slot: Option<usize>, index: Option<usize>, reason: &'static str) -> Self {
        Self {
            key: key.into(),
            slot,
            index,
            reason,
        }
    }
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{} (slot {:?}, index {:?}): {}",
            self.key, self.slot, self.index, self.reason
        )
    }
}
impl std::error::Error for Error {}
