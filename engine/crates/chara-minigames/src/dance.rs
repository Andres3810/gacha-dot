//! Lemo & Yuni Dance! The host delivers individual presses and named local pulses
//! (NV1/NV2); opening the exit dialog does not change either clock or input gate.

pub use crate::arcade::ResultEvent;
use crate::arcade::{ArcadeState, Difficulty, Game, PendingResult, Preview};
use std::{fmt, ops::RangeInclusive};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Side {
    Left,
    Right,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Direction {
    Up = 1,
    Right,
    Down,
    Left,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InvalidDirection(pub i64);

impl fmt::Display for InvalidDirection {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "direction {} is outside 1..=4", self.0)
    }
}

impl std::error::Error for InvalidDirection {}

impl TryFrom<i64> for Direction {
    type Error = InvalidDirection;

    fn try_from(id: i64) -> Result<Self, Self::Error> {
        match id {
            1 => Ok(Self::Up),
            2 => Ok(Self::Right),
            3 => Ok(Self::Down),
            4 => Ok(Self::Left),
            _ => Err(InvalidDirection(id)),
        }
    }
}

impl Direction {
    pub fn cue_frame(self, side: Side) -> u8 {
        self as u8 + if side == Side::Right { 4 } else { 0 }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Draw {
    Provisional(Side, u8), // positions are one-based
    Target(Side, u8),
    Length,
}

pub trait NoteSource {
    /// One bounded, inclusive draw. Only the local draw order is known (NV3).
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u8>) -> u8;
}

fn targets(rng: &mut impl NoteSource, usage: fn(Side, u8) -> Draw) -> [[Direction; 5]; 2] {
    [Side::Left, Side::Right].map(|side| {
        std::array::from_fn(|i| {
            let n = rng.draw(usage(side, i as u8 + 1), 1..=4);
            Direction::try_from(i64::from(n)).expect("direction draw outside 1..=4")
        })
    })
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Mark {
    Untried = 0,
    Initial,
    Hit,
    Miss,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pad {
    pub targets: [Direction; 5],
    pub marks: [Mark; 5],
    /// Next position, 1 through notes_per_side + 1.
    pub cursor: u8,
    pub last: Option<Direction>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pulse {
    ReadyFrame54,
    Demo,
    Response,
    Interval,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EndReason {
    OutOfLives,
    ConfirmedExit,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Snapshot {
    pub ended: Option<EndReason>,
    /// An outstanding board callback, independent of the results clip (D03/D12).
    pub callback: Option<Pulse>,
    pub play_enabled: bool,
    pub answer_enabled: bool,
    pub exit_dialog: bool,
    pub preview: Preview,
    pub lives: i64,
    pub round: u64,
    pub left: Pad,
    pub right: Pad,
    pub tier: u8,
    pub notes_per_side: u8,
    pub cues: [u8; 5],
    pub phase_left: u8,
    pub response_limit: i16,
    pub response_left: i16,
    /// Last requested scale; not a claim about how the renderer handles it (NV4).
    pub bar_scale: Option<f64>,
}

impl Snapshot {
    pub fn life_frame(&self) -> i64 {
        if self.lives > 0 {
            self.lives
        } else {
            6
        }
    }

    fn pending_notes(&self) -> u8 {
        let end = self.notes_per_side + 1;
        (end - self.left.cursor) + (end - self.right.cursor)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input {
    Press(Side, Direction),
    OpenExit,
    /// Both No and Close dismiss the same overlay.
    DismissExit,
    ConfirmExit,
}

/// Logical presentation requests, in delivery order; sound is up to the host.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    Cue {
        position: u8,
        left: Direction,
        right: Direction,
    },
    ControlsEntering,
    ResponseOpened,
    Pressed {
        side: Side,
        position: u8,
        direction: Direction,
        hit: bool,
    },
    RoundComplete,
    TimedOut,
    IntervalClosing,
    /// Restart both dancers and request results from local frame 2.
    Finished(EndReason),
    /// Confirmation repeats the dancer request after the final refresh.
    RestartDancers,
}

fn response_limit(d: Difficulty, r: u64) -> i16 {
    const EASY_LATE: [i16; 15] = [50, 45, 40, 35, 30, 25, 22, 20, 18, 16, 14, 12, 10, 8, 6];
    const HARD_LATE: [i16; 11] = [25, 23, 21, 19, 17, 15, 13, 11, 9, 7, 5];
    match (d, r) {
        (Difficulty::Easy, ..=50) => 200 - 2 * r as i16,
        (Difficulty::Easy, ..=100) => 100 - r as i16,
        (Difficulty::Easy, _) => EASY_LATE[((r - 101) / 10).min(14) as usize],
        (Difficulty::Hard, ..=25) => 100 - 2 * r as i16,
        (Difficulty::Hard, ..=50) => 50 - r as i16,
        (Difficulty::Hard, _) => HARD_LATE[((r - 51) / 5).min(10) as usize],
    }
}

/// (demo tier, minimum length, maximum length), shared by both pads.
fn demo_band(d: Difficulty, r: u64) -> (u8, u8, u8) {
    use Difficulty::{Easy, Hard};
    match (d, r) {
        (Easy, ..=2) => (1, 1, 1),
        (Easy, ..=10) => (2, 1, 2),
        (Easy, ..=20) => (3, 2, 3),
        (Easy, ..=30) => (4, 2, 3),
        (Easy, ..=40) => (5, 3, 3),
        (Easy, ..=50) => (6, 3, 4),
        (Hard, ..=5) => (2, 2, 3),
        (Hard, ..=10) => (3, 3, 3),
        (Hard, ..=15) => (4, 3, 4),
        (Hard, ..=20) => (5, 3, 4),
        (Hard, ..=25) => (6, 4, 4),
        _ => (7, 4, 4),
    }
}

pub struct LemoYuniDance {
    board: Snapshot,
    pending: Option<PendingResult>,
}

impl LemoYuniDance {
    pub fn new(d: Difficulty, rng: &mut impl NoteSource) -> Self {
        Self::at_entry(d, 40, targets(rng, Draw::Provisional))
    }

    fn at_entry(d: Difficulty, phase_left: u8, notes: [[Direction; 5]; 2]) -> Self {
        let [left, right] = notes.map(|targets| Pad {
            targets,
            marks: [Mark::Initial; 5],
            cursor: 1,
            last: None,
        });
        Self {
            board: Snapshot {
                ended: None,
                callback: Some(Pulse::ReadyFrame54),
                play_enabled: false,
                answer_enabled: false,
                exit_dialog: false,
                preview: Preview::at_score(Game::LemoYuniDance, d, 0),
                lives: 5,
                round: 1,
                left,
                right,
                tier: 1,
                notes_per_side: 1,
                cues: [1; 5],
                phase_left,
                response_limit: 120,
                response_left: 120,
                bar_scale: None,
            },
            pending: None,
        }
    }

    pub fn snapshot(&self) -> &Snapshot {
        &self.board
    }

    /// Enter the board again, without visiting home or touching the economy.
    pub fn retry(&mut self, rng: &mut impl NoteSource) -> bool {
        if self.board.ended.is_none() {
            return false;
        }
        *self = Self::at_entry(
            self.board.preview.difficulty(),
            self.board.phase_left,
            targets(rng, Draw::Provisional),
        );
        true
    }

    /// Deliver a local results frame, not a draw call. Re-entry cannot mint a
    /// second payment, even after a second request to start results (NV5).
    pub fn results_frame(&mut self, frame: u8, state: &mut ArcadeState) -> Option<ResultEvent> {
        self.board.ended?;
        crate::arcade::results_frame(frame, &mut self.pending, state)
    }

    pub fn input(&mut self, input: Input) -> Vec<Event> {
        let b = &mut self.board;
        let mut events = Vec::new();
        match input {
            Input::Press(side, direction) => {
                let pad = match side {
                    Side::Left => &mut b.left,
                    Side::Right => &mut b.right,
                };
                pad.last = Some(direction);
                if b.play_enabled && b.answer_enabled && pad.cursor <= b.notes_per_side {
                    let position = pad.cursor;
                    let i = usize::from(position - 1);
                    let hit = direction == pad.targets[i];
                    pad.marks[i] = if hit { Mark::Hit } else { Mark::Miss };
                    pad.cursor += 1;
                    if !hit {
                        b.lives -= 1;
                    }
                    events.push(Event::Pressed {
                        side,
                        position,
                        direction,
                        hit,
                    });
                    self.refresh(u64::from(hit), EndReason::OutOfLives, &mut events);
                }
            }
            Input::OpenExit if b.ended.is_none() => b.exit_dialog = true,
            Input::DismissExit => b.exit_dialog = false,
            Input::ConfirmExit if b.ended.is_none() || b.exit_dialog => {
                b.lives = 0;
                b.exit_dialog = false;
                if b.callback == Some(Pulse::Interval) {
                    b.callback = None;
                }
                self.refresh(0, EndReason::ConfirmedExit, &mut events);
                events.push(Event::RestartDancers);
            }
            _ => {}
        }
        events
    }

    fn refresh(&mut self, points: u64, reason: EndReason, events: &mut Vec<Event>) {
        let b = &mut self.board;
        b.preview = Preview::at_score(
            Game::LemoYuniDance,
            b.preview.difficulty(),
            b.preview.score() + points,
        );
        if b.lives <= 0 {
            b.play_enabled = false;
            if matches!(b.callback, Some(Pulse::Demo | Pulse::Response)) {
                b.callback = None;
            }
            if b.ended.is_none() {
                b.ended = Some(reason);
                self.pending = Some(PendingResult::from_final_preview(b.preview));
            }
            events.push(Event::Finished(reason));
        }
    }

    fn prepare(&mut self, rng: &mut impl NoteSource, events: &mut Vec<Event>) {
        let b = &mut self.board;
        if !b.play_enabled {
            return;
        }
        let notes = targets(rng, Draw::Target);
        for (pad, targets) in [&mut b.left, &mut b.right].into_iter().zip(notes) {
            pad.targets = targets;
            pad.marks = [Mark::Untried; 5];
            pad.cursor = 1;
        }
        let d = b.preview.difficulty();
        b.response_limit = response_limit(d, b.round);
        let (tier, low, high) = demo_band(d, b.round);
        b.tier = tier;
        let n = if low == high {
            low
        } else {
            let n = rng.draw(Draw::Length, low..=high);
            assert!(
                (low..=high).contains(&n),
                "length draw {n} outside {low}..={high}"
            );
            n
        };
        b.notes_per_side = n;
        let spacing = 22 - 2 * tier;
        b.cues = std::array::from_fn(|i| n.saturating_sub(i as u8) * spacing);
        b.phase_left = b.cues[0];
        let reason = b.ended.unwrap_or(EndReason::OutOfLives);
        self.refresh(0, reason, events);
        // A late ready notice can finish again in refresh, then still register demo (NV1).
        self.board.response_left = self.board.response_limit;
        self.board.callback = Some(Pulse::Demo);
    }

    /// Only the named callback advances; switching callbacks never spends a
    /// pulse of the new phase. Unregistered deliveries do nothing.
    pub fn pulse(&mut self, pulse: Pulse, rng: &mut impl NoteSource) -> Vec<Event> {
        let b = &mut self.board;
        let mut events = Vec::new();
        if b.callback != Some(pulse) {
            return events;
        }
        match pulse {
            Pulse::ReadyFrame54 => {
                b.play_enabled = true;
                self.prepare(rng, &mut events);
            }
            Pulse::Demo => {
                if let Some(i) = b.cues.iter().position(|&cue| cue == b.phase_left) {
                    events.push(Event::Cue {
                        position: i as u8 + 1,
                        left: b.left.targets[i],
                        right: b.right.targets[i],
                    });
                }
                b.phase_left -= 1;
                if b.phase_left == 5 {
                    events.push(Event::ControlsEntering);
                }
                if b.phase_left == 0 {
                    b.answer_enabled = true;
                    b.callback = Some(Pulse::Response);
                    events.push(Event::ResponseOpened);
                }
            }
            Pulse::Response => self.response(&mut events),
            Pulse::Interval => {
                b.phase_left -= 1;
                if b.phase_left == 10 {
                    b.bar_scale = Some(1.0);
                    events.push(Event::IntervalClosing);
                }
                if b.phase_left == 0 {
                    b.round += 1;
                    b.phase_left = 40;
                    b.callback = None;
                    self.prepare(rng, &mut events);
                }
            }
        }
        events
    }

    fn response(&mut self, events: &mut Vec<Event>) {
        self.board.response_left -= 1;
        let pending = self.board.pending_notes();
        if pending == 0 {
            self.close_round(Event::RoundComplete, events);
        }
        if self.board.response_left < 1 {
            self.board.lives += 2 - i64::from(pending);
            self.close_round(Event::TimedOut, events);
        }
        let b = &mut self.board;
        b.bar_scale = Some(if b.response_limit == 0 {
            f64::NEG_INFINITY
        } else {
            f64::from(b.response_left) / f64::from(b.response_limit)
        });
    }

    fn close_round(&mut self, signal: Event, events: &mut Vec<Event>) {
        self.board.answer_enabled = false;
        self.board.phase_left = 30;
        events.push(signal);
        self.refresh(0, EndReason::OutOfLives, events);
        // Registration follows refresh, including when that refresh requested results.
        self.board.callback = Some(Pulse::Interval);
    }
}

#[cfg(test)]
mod tests;
