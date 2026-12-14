//! One call to `step` delivers ordered inputs, then one frame pulse (NV1/NV2).
//! The adapter owns hit-testing and the RNG stream (NV5), including interleaving
//! with other systems. There is no inferred frame rate, seed or global clock.

use crate::arcade::{Difficulty, Game, PendingResult, Preview};
use std::{fmt, ops::RangeInclusive};

pub const HOLE_COUNT: usize = 14;

/// One-based board address, including at the adapter boundary.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HoleId(u8);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InvalidHole(pub i64);

impl fmt::Display for InvalidHole {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "hole {} is outside 1..={HOLE_COUNT}", self.0)
    }
}

impl std::error::Error for InvalidHole {}

impl TryFrom<i64> for HoleId {
    type Error = InvalidHole;

    fn try_from(id: i64) -> Result<Self, Self::Error> {
        if (1..=HOLE_COUNT as i64).contains(&id) {
            Ok(Self(id as u8))
        } else {
            Err(InvalidHole(id))
        }
    }
}

impl HoleId {
    pub fn number(self) -> u8 {
        self.0
    }
    fn index(self) -> usize {
        usize::from(self.0 - 1)
    }
    fn from_index(i: usize) -> Self {
        Self(i as u8 + 1)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Draw {
    Provisional,
    InitialWait(HoleId),
    Occupant(HoleId),
    DuckSound(HoleId),
    NextWait(HoleId),
}

pub trait SpawnSource {
    /// Return an integer in `range` (both endpoints included). A PRNG adapter
    /// supplies uniform draws; deterministic tapes need not be random.
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u8>) -> u8;
}

fn draw(rng: &mut impl SpawnSource, usage: Draw, low: u8, high: u8) -> u8 {
    let n = rng.draw(usage, low..=high);
    assert!(
        (low..=high).contains(&n),
        "{usage:?}: draw {n} outside {low}..={high}"
    );
    n
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Occupant {
    MascotA,
    MascotB,
    Duck,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Waiting,
    Exposed,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hole {
    pub phase: Phase,
    /// Last variant selected; only a live target while exposed.
    pub occupant: Occupant,
    pub ticks_left: u8,
    pub pressed: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EndReason {
    OutOfLives,
    ConfirmedExit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RunState {
    Preparing,
    Playing,
    Finished(EndReason),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Snapshot {
    pub state: RunState,
    pub exit_dialog: bool,
    pub lives: i8,
    pub preview: Preview,
    pub pace: u8,
    pub holes: [Hole; HOLE_COUNT],
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input {
    EnablePlay,
    Press(HoleId),
    OpenExit,
    CancelExit,
    ConfirmExit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    Captured,
    DuckPressed,
    MascotExpired,
    DuckExpired,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    /// A confirmed exit requests visual rest for all holes, not a logical reset.
    RestBoard,
    Appeared(HoleId, Occupant),
    Resolved(HoleId, Occupant, Outcome),
    Finished(EndReason),
}

fn pace(d: Difficulty, score: u64) -> u8 {
    let band = (score.saturating_sub(1) / 10).min(20) as u8;
    match d {
        Difficulty::Easy => 1 + band,
        Difficulty::Hard if band < 10 => 10 + 2 * band,
        Difficulty::Hard => 19 + band,
    }
}

fn next_wait(s: u8) -> (u8, u8) {
    (46 - s, 165 - 2 * s)
}

pub struct MascotWhack {
    board: Snapshot,
    exit_confirmed: bool,
    pending: Option<PendingResult>,
}

impl MascotWhack {
    pub fn new(d: Difficulty, rng: &mut impl SpawnSource) -> Self {
        draw(rng, Draw::Provisional, 1, 6);
        let holes = std::array::from_fn(|i| Hole {
            phase: Phase::Waiting,
            occupant: Occupant::MascotA,
            pressed: false,
            ticks_left: draw(rng, Draw::InitialWait(HoleId::from_index(i)), 1, 200),
        });
        Self {
            board: Snapshot {
                state: RunState::Preparing,
                exit_dialog: false,
                lives: 5,
                preview: Preview::at_score(Game::MascotWhack, d, 0),
                pace: 1,
                holes,
            },
            exit_confirmed: false,
            pending: None,
        }
    }

    pub fn snapshot(&self) -> &Snapshot {
        &self.board
    }

    /// Deliver results frame 37 separately from `step`. Only one ticket is
    /// available per run (port policy, not a claim about player re-entry; NV3).
    pub fn take_result(&mut self) -> Option<PendingResult> {
        self.pending.take()
    }

    pub fn step(&mut self, inputs: &[Input], rng: &mut impl SpawnSource) -> Vec<Event> {
        let mut events = Vec::new();
        let board = &mut self.board;
        if matches!(board.state, RunState::Finished(_)) {
            return events;
        }
        for &input in inputs {
            match input {
                Input::EnablePlay => board.state = RunState::Playing,
                Input::Press(h) => board.holes[h.index()].pressed = true,
                Input::OpenExit => board.exit_dialog = true,
                Input::CancelExit => board.exit_dialog = false,
                Input::ConfirmExit => {
                    // Already-delivered input, not a hit-test against the dialog.
                    board.exit_dialog = false;
                    board.lives = 0;
                    self.exit_confirmed = true;
                    events.push(Event::RestBoard);
                }
            }
        }
        if board.state == RunState::Preparing {
            return events;
        }

        let d = board.preview.difficulty();
        board.pace = pace(d, board.preview.score());
        let (low, high) = next_wait(board.pace);
        let (window, species_max) = match d {
            Difficulty::Easy => (60, 8),
            Difficulty::Hard => (50, 7),
        };
        for (i, hole) in board.holes.iter_mut().enumerate() {
            let id = HoleId::from_index(i);
            // Both initial waits and reloads are positive; zero always transitions below.
            hole.ticks_left -= 1;
            let pressed = std::mem::take(&mut hole.pressed);
            match hole.phase {
                Phase::Waiting if hole.ticks_left == 0 => {
                    hole.occupant = match draw(rng, Draw::Occupant(id), 1, species_max) {
                        1 => Occupant::Duck,
                        _ if id.number() <= 7 => Occupant::MascotA,
                        _ => Occupant::MascotB,
                    };
                    hole.phase = Phase::Exposed;
                    hole.ticks_left = window;
                    events.push(Event::Appeared(id, hole.occupant));
                }
                Phase::Exposed if pressed || hole.ticks_left == 0 => {
                    let outcome = match (hole.occupant, pressed) {
                        (Occupant::Duck, true) => {
                            draw(rng, Draw::DuckSound(id), 1, 2);
                            Outcome::DuckPressed
                        }
                        (Occupant::Duck, false) => Outcome::DuckExpired,
                        (_, true) => Outcome::Captured,
                        (_, false) => Outcome::MascotExpired,
                    };
                    let points = match outcome {
                        Outcome::Captured | Outcome::DuckExpired => 1,
                        Outcome::DuckPressed | Outcome::MascotExpired => {
                            board.lives -= 1;
                            0
                        }
                    };
                    board.preview =
                        Preview::at_score(Game::MascotWhack, d, board.preview.score() + points);
                    hole.phase = Phase::Waiting;
                    hole.ticks_left = draw(rng, Draw::NextWait(id), low, high);
                    events.push(Event::Resolved(id, hole.occupant, outcome));
                }
                _ => {}
            }
        }
        if board.lives < 1 {
            let reason = if self.exit_confirmed {
                EndReason::ConfirmedExit
            } else {
                EndReason::OutOfLives
            };
            board.state = RunState::Finished(reason);
            self.pending = Some(PendingResult::from_final_preview(board.preview));
            events.push(Event::Finished(reason));
        }
        events
    }
}

#[cfg(test)]
mod tests;
