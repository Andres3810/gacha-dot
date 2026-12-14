use crate::arcade::Difficulty;
use std::fmt;

pub const SLOT_COUNT: usize = 18;

#[derive(Clone, Debug)]
pub struct ReplayDeal {
    /// None for Easy; 1..=7 for Hard.
    pub hard_bank: Option<u8>,
    /// The entire permuted face bank, not just the prefix used on this board.
    pub faces: Vec<u16>,
    pub destinations: Vec<u8>,
    /// Only an explicit replay can override the physical readback.
    pub keys: Option<[u16; SLOT_COUNT]>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DealError {
    InvalidBank,
    InvalidFaces,
    InvalidDestinations,
    UnexpectedReplay,
    StageOverflow,
}

impl fmt::Display for DealError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::InvalidBank => "expected no bank for Easy or a bank in 1..=7 for Hard",
            Self::InvalidFaces => "faces must permute the whole selected bank",
            Self::InvalidDestinations => "destinations must permute all active positions",
            Self::UnexpectedReplay => "this event does not deal a board",
            Self::StageOverflow => "next stage exceeds integer range",
        })
    }
}

impl std::error::Error for DealError {}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Deal {
    pub layout: u8,
    pub time_limit: u16,
    pub hard_bank: Option<u8>,
    /// One-based physical positions, in request order.
    pub destinations: Vec<u8>,
    /// Active face requests and all 18 saved keys, both in physical order.
    pub requested: Vec<u16>,
    pub keys: [u16; SLOT_COUNT],
}

impl Deal {
    pub fn pairs_needed(&self) -> u8 {
        self.layout + 3
    }
}

fn settings(d: Difficulty, stage: u64) -> (u8, u16) {
    let tier = ((stage - 1) / 3).min(3) as u8;
    match d {
        Difficulty::Easy => (
            1 + tier,
            match stage {
                ..=15 => 300,
                16..=20 => 260,
                21..=25 => 220,
                26..=30 => 180,
                _ => 150,
            },
        ),
        Difficulty::Hard => (
            3 + tier,
            match stage {
                ..=12 => 400,
                13..=15 => 360,
                16..=18 => 320,
                19..=21 => 280,
                22..=24 => 250,
                25..=29 => 220,
                _ => 200,
            },
        ),
    }
}

const BANKS: [&[(u16, u16)]; 7] = [
    &[(1, 28), (31, 32), (35, 36)],
    &[(37, 61), (67, 69), (71, 72)],
    &[(73, 96), (103, 104), (108, 108)],
    &[(109, 134), (139, 140), (144, 144)],
    &[(145, 170), (175, 176), (180, 180)],
    &[(181, 207), (211, 212), (215, 216)],
    &[(217, 242), (247, 248), (252, 252)],
];

/// Ascending admissible IDs, also used to complete a replay's unpublished suffix.
pub fn face_bank(d: Difficulty, bank: Option<u8>) -> Result<Vec<u16>, DealError> {
    let rows = match (d, bank) {
        (Difficulty::Easy, None) => &BANKS[..],
        (Difficulty::Hard, Some(n @ 1..=7)) => &BANKS[usize::from(n - 1)..usize::from(n)],
        _ => return Err(DealError::InvalidBank),
    };
    Ok(rows
        .iter()
        .flat_map(|row| row.iter().flat_map(|&(lo, hi)| lo..=hi))
        .filter(|&id| bank.is_some() || id != 20)
        .collect())
}

pub(super) struct Dealer(pub(super) u64);

impl Dealer {
    fn choice(&mut self, k: usize) -> usize {
        ((u128::from(crate::rng::next_word(&mut self.0)) * k as u128) >> 64) as usize
    }

    fn shuffle<T>(&mut self, list: &mut [T]) {
        for k in (2..=list.len()).rev() {
            list.swap(k - 1, self.choice(k));
        }
    }

    pub(super) fn deal(
        &mut self,
        d: Difficulty,
        stage: u64,
        replay: Option<&ReplayDeal>,
    ) -> Result<Deal, DealError> {
        let (layout, time_limit) = settings(d, stage);
        let n = 2 * (layout + 3);
        let hard_bank = match replay {
            Some(r) => r.hard_bank,
            None => (d == Difficulty::Hard).then(|| 1 + self.choice(7) as u8),
        };
        let mut faces = face_bank(d, hard_bank)?;
        let mut destinations: Vec<_> = (1..=n).collect();
        if let Some(r) = replay {
            if !is_permutation(&r.faces, &faces) {
                return Err(DealError::InvalidFaces);
            }
            if !is_permutation(&r.destinations, &destinations) {
                return Err(DealError::InvalidDestinations);
            }
            faces.clone_from(&r.faces);
            destinations.clone_from(&r.destinations);
        } else {
            self.shuffle(&mut faces);
            self.shuffle(&mut destinations);
        }
        let mut requested = vec![0; usize::from(n)];
        for (i, &slot) in destinations.iter().enumerate() {
            requested[usize::from(slot - 1)] = faces[i / 2];
        }
        let keys = replay.and_then(|r| r.keys).unwrap_or_else(|| {
            let mut keys = [1; SLOT_COUNT];
            keys[..requested.len()].copy_from_slice(&requested);
            keys
        });
        Ok(Deal {
            layout,
            time_limit,
            hard_bank,
            destinations,
            requested,
            keys,
        })
    }
}

fn is_permutation<T: Copy + Ord>(input: &[T], ascending: &[T]) -> bool {
    if input.len() != ascending.len() {
        return false;
    }
    let mut sorted = input.to_vec();
    sorted.sort_unstable();
    sorted == ascending
}
