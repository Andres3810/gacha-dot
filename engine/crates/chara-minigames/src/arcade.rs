//! Arcade projection only. The host owns the outer `firsttime` gate, unrelated
//! tokens and physical storage (NV4).

#[cfg(test)]
mod tests;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(usize)]
pub enum Game {
    LemoYuniDance = 1,
    MascotWhack = 2,
    UsagiVsNeko = 3,
    MemoryMatch = 4,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Difficulty {
    #[default]
    Easy,
    Hard,
}

impl Game {
    const ALL: [Self; 4] = [
        Self::LemoYuniDance,
        Self::MascotWhack,
        Self::UsagiVsNeko,
        Self::MemoryMatch,
    ];

    /// `highscore{k}` is at zero-based `mainstring[135 + k]`.
    pub fn record_token(self, difficulty: Difficulty) -> usize {
        135 + self as usize
            + if difficulty == Difficulty::Hard {
                10
            } else {
                0
            }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Reward {
    pub bits: i128,
    pub gems: i128,
}

/// Read-only view of the score and its *replacement*, not cumulative, reward.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Preview {
    game: Game,
    difficulty: Difficulty,
    score: u64,
    reward: Reward,
}

impl Preview {
    pub fn at_score(game: Game, difficulty: Difficulty, score: u64) -> Self {
        use Difficulty::{Easy, Hard};
        use Game::*;
        let (multiplier, divisor) = match (game, difficulty) {
            (LemoYuniDance | MemoryMatch, Easy) => (3, 10),
            (LemoYuniDance | MemoryMatch, Hard) => (4, 5),
            (MascotWhack, Easy) => (1, 20),
            (MascotWhack, Hard) => (2, 20),
            (UsagiVsNeko, Easy) => (3, 5),
            (UsagiVsNeko, Hard) => (5, 5),
        };
        let p = i128::from(score);
        Self {
            game,
            difficulty,
            score,
            reward: Reward {
                bits: p * multiplier,
                gems: p / divisor,
            },
        }
    }

    pub fn score(self) -> u64 {
        self.score
    }
    pub fn reward(self) -> Reward {
        self.reward
    }
    pub fn difficulty(self) -> Difficulty {
        self.difficulty
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Balances {
    pub gems: i128,
    pub gold: i128,
    pub gacha_tickets: i128,
    pub arcade_bits: i128,
}

const GEMS: usize = 0; // o1 in ostring
const GOLD: usize = 1; // o2
const TICKETS: usize = 2; // o3
const BITS: usize = 3; // o4

/// Logical numeric coercion on load only: empty, missing and non-finite values
/// convert to zero; finite values truncate and wrap, not clamp, to signed 32 bits.
fn loaded_int(tokens: &[&str], index: usize) -> i128 {
    let text = tokens.get(index).copied().unwrap_or("").trim();
    let number = if let Some(hex) = text.strip_prefix("0x").or_else(|| text.strip_prefix("0X")) {
        // Larger hex magnitudes, even when finite, have no low 32 bits in f64.
        if !hex.bytes().all(|digit| digit.is_ascii_hexdigit()) {
            return 0;
        }
        u128::from_str_radix(hex.trim_start_matches('0'), 16).map_or(0.0, |n| n as f64)
    } else {
        text.parse::<f64>().unwrap_or(0.0)
    };
    if !number.is_finite() {
        return 0;
    }
    i128::from((number.trunc() % 4_294_967_296.0) as i64 as i32)
}

#[derive(Debug, Default)]
pub struct ArcadeState {
    balances: Balances,
    records: [[i128; 4]; 2],
}

impl ArcadeState {
    /// Start from live balances and one game's record, without save-load coercion.
    pub fn with_record(
        game: Game,
        difficulty: Difficulty,
        record: i128,
        balances: Balances,
    ) -> Self {
        let mut state = Self {
            balances,
            ..Self::default()
        };
        state.records[difficulty as usize][game as usize - 1] = record;
        state
    }

    /// Project two present logical strings after the load gate opens. Do not
    /// substitute an empty string for a missing key. Unrelated tokens stay opaque.
    pub fn from_loaded_tokens(mainstring: &str, ostring: &str) -> Self {
        let main: Vec<_> = mainstring
            .split('|')
            .take(Game::MemoryMatch.record_token(Difficulty::Hard) + 1)
            .collect();
        let other: Vec<_> = ostring.split('|').take(BITS + 1).collect();
        let records = [Difficulty::Easy, Difficulty::Hard]
            .map(|d| Game::ALL.map(|g| loaded_int(&main, g.record_token(d))));
        Self {
            records,
            balances: Balances {
                gems: loaded_int(&other, GEMS),
                gold: loaded_int(&other, GOLD),
                gacha_tickets: loaded_int(&other, TICKETS),
                arcade_bits: loaded_int(&other, BITS),
            },
        }
    }

    pub fn balances(&self) -> Balances {
        self.balances
    }

    pub fn record(&self, game: Game, difficulty: Difficulty) -> i128 {
        self.records[difficulty as usize][game as usize - 1]
    }

    /// A home entry is not a settlement and cannot change an earlier save request.
    pub fn enter_home(&mut self) {
        let Balances {
            gems,
            gold,
            gacha_tickets,
            arcade_bits,
        } = &mut self.balances;
        for balance in [gems, gold, gacha_tickets, arcade_bits] {
            *balance = (*balance).clamp(0, 99_999_999);
        }
    }
}

/// One owned ticket per finished run. Presenting its preview is not a payment.
#[derive(Debug)]
pub struct PendingResult(Preview);

impl PendingResult {
    pub fn from_final_preview(preview: Preview) -> Self {
        Self(preview)
    }
    pub fn preview(&self) -> Preview {
        self.0
    }

    /// Results frame 37: consume the stored preview and request a logical save,
    /// including for ties, losses and zero awards. No home clamp or load coercion.
    #[must_use = "deliver the logical save request, even for a zero reward"]
    pub fn settle(self, state: &mut ArcadeState) -> SaveRequest {
        let Preview {
            game,
            difficulty,
            score,
            reward,
        } = self.0;
        let record = &mut state.records[difficulty as usize][game as usize - 1];
        let new_record = if i128::from(score) > *record {
            *record = score.into();
            Some((game.record_token(difficulty), score))
        } else {
            None
        };
        state.balances.arcade_bits += reward.bits;
        state.balances.gems += reward.gems;
        SaveRequest {
            new_record,
            balances: state.balances,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SaveRequest {
    /// (mainstring index, final score); absent means do not write a record.
    pub new_record: Option<(usize, u64)>,
    pub balances: Balances,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ResultEvent {
    SoundRequested,
    Save(SaveRequest),
    Stopped,
}

pub(crate) fn results_frame(
    frame: u8,
    pending: &mut Option<PendingResult>,
    state: &mut ArcadeState,
) -> Option<ResultEvent> {
    match frame {
        3 => Some(ResultEvent::SoundRequested),
        37 => pending.take().map(|p| ResultEvent::Save(p.settle(state))),
        44 => Some(ResultEvent::Stopped),
        _ => None,
    }
}

impl SaveRequest {
    /// Overlay the payout on a full logical save; preserve even the spelling of
    /// untouched tokens. The copies here are the balances at frame 37, not home.
    pub fn write_tokens(&self, mainstring: &mut [String; 475], ostring: &mut [String; 50]) {
        if let Some((index, score)) = self.new_record {
            mainstring[index] = score.to_string();
        }
        ostring[BITS] = self.balances.arcade_bits.to_string();
        ostring[GEMS] = self.balances.gems.to_string();
    }
}
