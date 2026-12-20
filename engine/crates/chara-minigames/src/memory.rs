//! Memory Match. Each pulse delivers exactly one subscribed callback; the host
//! chooses the order of the clock, pair check, inputs and results timeline.

mod deal;
use deal::Dealer;
pub use deal::{face_bank, Deal, DealError, ReplayDeal, SLOT_COUNT};

pub use crate::arcade::ResultEvent;
use crate::arcade::{ArcadeState, Difficulty, Game, PendingResult, Preview};
use std::{fmt, num::NonZeroU64};

/// One of the 18 registered handlers, not necessarily an active card.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlotId(u8);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InvalidSlot(pub i64);

impl fmt::Display for InvalidSlot {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "slot {} is outside 1..={SLOT_COUNT}", self.0)
    }
}

impl std::error::Error for InvalidSlot {}

impl TryFrom<i64> for SlotId {
    type Error = InvalidSlot;

    fn try_from(n: i64) -> Result<Self, Self::Error> {
        if (1..=SLOT_COUNT as i64).contains(&n) {
            Ok(Self(n as u8))
        } else {
            Err(InvalidSlot(n))
        }
    }
}

impl SlotId {
    pub fn number(self) -> u8 {
        self.0
    }
    fn index(self) -> usize {
        usize::from(self.0 - 1)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input {
    Press(SlotId),
    OpenExit,
    DismissExit,
    ConfirmExit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pulse {
    ReadyFrame54,
    Preview,
    Clock,
    Check,
    StageInterval,
    Loss,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Callbacks {
    pub ready: bool,
    pub preview: bool,
    pub clock: bool,
    pub check: bool,
    pub stage_interval: bool,
    pub loss: bool,
}

impl Callbacks {
    pub fn contains(&self, pulse: Pulse) -> bool {
        match pulse {
            Pulse::ReadyFrame54 => self.ready,
            Pulse::Preview => self.preview,
            Pulse::Clock => self.clock,
            Pulse::Check => self.check,
            Pulse::StageInterval => self.stage_interval,
            Pulse::Loss => self.loss,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EndReason {
    OutOfLives,
    ConfirmedExit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    Open(u8),
    Close(u8),
    FullBar,
    /// Open the cover, show this saved key, and request the optional flip sound.
    Picked {
        slot: u8,
        key: u16,
    },
    PairCredited,
    StageComplete {
        bonus: u8,
    },
    LifeLost,
    Redealt,
    Finished(EndReason),
}

#[derive(Clone, Debug, PartialEq)]
pub struct Snapshot {
    pub preview: Preview,
    pub ended: Option<EndReason>,
    pub callbacks: Callbacks,
    pub exit_dialog: bool,
    pub preview_enabled: bool,
    pub pick_enabled: bool,
    pub lives: u8,
    pub stage: u64,
    pub deal: Deal,
    pub marked: [bool; SLOT_COUNT],
    pub credited_pairs: u8,
    pub pending_match: bool,
    pub first: Option<SlotId>,
    pub second: Option<SlotId>,
    pub last_accepted: Option<SlotId>,
    pub time_left: u16,
    pub phase_left: u8,
    pub last_time_bonus: u8,
    pub bar_scale: Option<f64>,
}

pub struct MemoryMatch {
    board: Snapshot,
    dealer: Dealer,
    pending: Option<PendingResult>,
}

impl Snapshot {
    /// Stage visible after this callback; check transport limits before consuming the pair.
    pub fn stage_after(&self, pulse: Pulse) -> Result<u64, DealError> {
        if pulse == Pulse::Check
            && self.callbacks.check
            && self.phase_left == 0
            && self.pending_match
            && self.credited_pairs + 1 == self.deal.pairs_needed()
        {
            self.stage.checked_add(1).ok_or(DealError::StageOverflow)
        } else {
            Ok(self.stage)
        }
    }
}

impl MemoryMatch {
    pub fn new(d: Difficulty, seed: u64) -> Self {
        Self::at_stage(d, NonZeroU64::MIN, seed, None).expect("autonomous deal has a valid bank")
    }

    /// Entry at frame 76 (stage 1), or a fresh checkpoint in the same entry state.
    pub fn at_stage(
        d: Difficulty,
        stage: NonZeroU64,
        seed: u64,
        replay: Option<&ReplayDeal>,
    ) -> Result<Self, DealError> {
        let mut dealer = Dealer(seed);
        let deal = dealer.deal(d, stage.get(), replay)?;
        Ok(Self {
            board: Snapshot {
                preview: Preview::at_score(Game::MemoryMatch, d, 0),
                ended: None,
                callbacks: Callbacks {
                    ready: true,
                    preview: true,
                    ..Default::default()
                },
                preview_enabled: false,
                pick_enabled: false,
                exit_dialog: false,
                lives: 3,
                stage: stage.get(),
                time_left: deal.time_limit,
                deal,
                phase_left: 60,
                credited_pairs: 0,
                last_time_bonus: 0,
                marked: [false; SLOT_COUNT],
                pending_match: false,
                first: None,
                second: None,
                last_accepted: None,
                bar_scale: None,
            },
            dealer,
            pending: None,
        })
    }

    pub fn snapshot(&self) -> &Snapshot {
        &self.board
    }

    /// A new run, not a home entry. Keep the mode and continue the dealer's stream.
    pub fn retry(&mut self, replay: Option<&ReplayDeal>) -> Result<bool, DealError> {
        if self.board.ended.is_none() {
            return if replay.is_some() {
                Err(DealError::UnexpectedReplay)
            } else {
                Ok(false)
            };
        }
        *self = Self::at_stage(
            self.board.preview.difficulty(),
            NonZeroU64::MIN,
            self.dealer.0,
            replay,
        )?;
        Ok(true)
    }

    pub fn results_frame(&mut self, frame: u8, state: &mut ArcadeState) -> Option<ResultEvent> {
        self.board.ended?;
        crate::arcade::results_frame(frame, &mut self.pending, state)
    }

    fn finish(&mut self, reason: EndReason, events: &mut Vec<Event>) {
        if self.board.ended.is_none() {
            self.board.ended = Some(reason);
            self.pending = Some(PendingResult::from_final_preview(self.board.preview));
        }
        events.push(Event::Finished(reason));
    }

    pub fn input(&mut self, input: Input) -> Vec<Event> {
        let b = &mut self.board;
        let mut events = Vec::new();
        match input {
            Input::Press(slot)
                if b.pick_enabled && !b.marked[slot.index()] && b.first != Some(slot) =>
            {
                let key = b.deal.keys[slot.index()];
                b.last_accepted = Some(slot);
                events.push(Event::Picked { slot: slot.0, key });
                if let Some(first) = b.first {
                    b.second = Some(slot);
                    b.pending_match = b.deal.keys[first.index()] == key;
                    b.phase_left = if b.pending_match {
                        b.marked[first.index()] = true;
                        b.marked[slot.index()] = true;
                        1
                    } else {
                        12
                    };
                    b.pick_enabled = false;
                    b.callbacks.check = true;
                } else {
                    b.first = Some(slot);
                }
            }
            Input::OpenExit if b.ended.is_none() => b.exit_dialog = true,
            Input::DismissExit => b.exit_dialog = false,
            Input::ConfirmExit if b.ended.is_none() || b.exit_dialog => {
                b.lives = 0;
                b.exit_dialog = false;
                b.preview_enabled = false;
                b.callbacks.preview = false;
                b.callbacks.clock = false;
                b.callbacks.check = false;
                b.callbacks.loss = false;
                self.finish(EndReason::ConfirmedExit, &mut events);
            }
            _ => {}
        }
        events
    }

    /// Replay is accepted only on the pulse that actually deals (I50 or L40).
    /// An invalid replay leaves the entire session, including its RNG, unchanged.
    pub fn pulse(
        &mut self,
        pulse: Pulse,
        replay: Option<&ReplayDeal>,
    ) -> Result<Vec<Event>, DealError> {
        let b = &mut self.board;
        let mut events = Vec::new();
        let subscribed = b.callbacks.contains(pulse);
        if subscribed && matches!(pulse, Pulse::Loss | Pulse::StageInterval) && b.phase_left == 1 {
            let deal = self.dealer.deal(b.preview.difficulty(), b.stage, replay)?;
            b.marked[..deal.requested.len()].fill(false);
            b.time_left = deal.time_limit;
            b.deal = deal;
            b.credited_pairs = 0;
            b.phase_left = 60;
            b.pick_enabled = false;
            b.first = None;
            b.second = None;
            b.callbacks.loss = false;
            b.callbacks.stage_interval = false;
            b.callbacks.preview = true;
            events.push(Event::Redealt);
            return Ok(events);
        }
        if replay.is_some() {
            return Err(DealError::UnexpectedReplay);
        }
        if !subscribed {
            return Ok(events);
        }
        match pulse {
            Pulse::ReadyFrame54 => {
                b.callbacks.ready = false;
                b.preview_enabled = true;
            }
            Pulse::Preview if b.preview_enabled => {
                if b.phase_left == 0 {
                    b.pick_enabled = true;
                    b.first = None;
                    b.second = None;
                    b.callbacks.clock = true;
                    b.callbacks.preview = false;
                } else {
                    b.phase_left -= 1;
                    sweep(b, false, &mut events);
                }
            }
            Pulse::Preview => {}
            Pulse::Clock if b.time_left > 0 => {
                b.time_left -= 1;
                b.bar_scale = Some(f64::from(b.time_left) / f64::from(b.deal.time_limit));
            }
            Pulse::Clock => {
                b.lives -= 1;
                b.pick_enabled = false;
                b.phase_left = 40;
                b.callbacks.check = false;
                b.callbacks.clock = false;
                events.push(Event::LifeLost);
                if b.lives == 0 {
                    self.finish(EndReason::OutOfLives, &mut events);
                } else {
                    b.callbacks.loss = true;
                }
            }
            Pulse::Check if b.phase_left > 0 => b.phase_left -= 1,
            Pulse::Check => {
                let stage = b.stage_after(pulse)?;
                self.resolve(stage, &mut events);
            }
            Pulse::StageInterval => {
                b.phase_left -= 1;
                sweep(b, true, &mut events);
            }
            Pulse::Loss => {
                b.phase_left -= 1;
                if b.phase_left == 20 {
                    for slot in [b.first, b.second].into_iter().flatten() {
                        events.push(Event::Close(slot.0));
                    }
                    for (i, &marked) in b.marked[..b.deal.requested.len()].iter().enumerate() {
                        if marked {
                            events.push(Event::Close(i as u8 + 1));
                        }
                    }
                }
            }
        }
        Ok(events)
    }

    fn resolve(&mut self, stage: u64, events: &mut Vec<Event>) {
        let b = &mut self.board;
        let first = b.first.take().expect("subscribed check has first slot");
        let second = b.second.take().expect("subscribed check has second slot");
        b.callbacks.check = false;
        b.pick_enabled = true;
        if !b.pending_match {
            events.extend([Event::Close(first.0), Event::Close(second.0)]);
            return;
        }
        b.pending_match = false;
        b.credited_pairs += 1;
        events.push(Event::PairCredited);
        let mut score = b.preview.score() + 1;
        if stage != b.stage {
            b.stage = stage;
            let bonus = 1
                + (1..=4)
                    .filter(|j| b.time_left > j * b.deal.time_limit / 5)
                    .count() as u8;
            b.last_time_bonus = bonus;
            score += u64::from(bonus);
            b.credited_pairs = 0;
            b.phase_left = 50;
            b.pick_enabled = false;
            b.callbacks.stage_interval = true;
            b.callbacks.clock = false;
            events.push(Event::StageComplete { bonus });
        }
        b.preview = Preview::at_score(Game::MemoryMatch, b.preview.difficulty(), score);
        // A delivered check can still credit after confirmation, but never rearm payment.
        if self.pending.is_some() {
            self.pending = Some(PendingResult::from_final_preview(b.preview));
        }
    }
}

// Group slots in delivery order; countdowns for opening, preview close and stage close.
struct Group(&'static [u8], u8, u8, u8);
const SWEEPS: [&[Group]; 6] = [
    &[
        Group(&[1], 59, 14, 33),
        Group(&[2, 5], 56, 11, 30),
        Group(&[3, 6], 53, 8, 27),
        Group(&[4, 7], 50, 5, 24),
        Group(&[8], 47, 2, 21),
    ],
    &[
        Group(&[1], 59, 16, 33),
        Group(&[2], 56, 13, 31),
        Group(&[3, 7], 53, 10, 28),
        Group(&[4, 8], 50, 7, 26),
        Group(&[5, 9], 47, 4, 24),
        Group(&[6, 10], 44, 1, 22),
    ],
    &[
        Group(&[1], 59, 16, 33),
        Group(&[2, 5], 56, 13, 31),
        Group(&[3, 6, 9], 53, 10, 28),
        Group(&[4, 7, 10], 50, 7, 26),
        Group(&[8, 11], 47, 4, 24),
        Group(&[12], 44, 1, 22),
    ],
    &[
        Group(&[1, 5], 59, 16, 33),
        Group(&[2, 6], 56, 13, 31),
        Group(&[3, 7, 11], 53, 10, 28),
        Group(&[4, 8, 12], 50, 7, 26),
        Group(&[9, 13], 47, 4, 24),
        Group(&[10, 14], 44, 1, 22),
    ],
    &[
        Group(&[1, 2], 59, 13, 33),
        Group(&[3, 7, 8], 57, 11, 31),
        Group(&[4, 9, 13], 55, 9, 29),
        Group(&[4, 8, 12], 53, 7, 27),
        Group(&[5, 10, 14], 51, 5, 25),
        Group(&[6, 11, 15], 49, 3, 23),
        Group(&[12, 16], 47, 1, 21),
    ],
    &[
        Group(&[1], 59, 15, 35),
        Group(&[2, 7], 57, 13, 33),
        Group(&[3, 8, 13], 55, 11, 31),
        Group(&[4, 9, 14], 53, 9, 29),
        Group(&[5, 10, 15], 51, 7, 27),
        Group(&[6, 11, 16], 49, 5, 25),
        Group(&[12, 17], 47, 3, 23),
        Group(&[18], 45, 1, 21),
    ],
];

fn sweep(b: &mut Snapshot, stage_close: bool, events: &mut Vec<Event>) {
    let layout = b.deal.layout;
    for (i, &Group(slots, open, cover, complete)) in
        SWEEPS[usize::from(layout - 1)].iter().enumerate()
    {
        let opening = !stage_close && b.phase_left == open;
        if !opening && b.phase_left != if stage_close { complete } else { cover } {
            continue;
        }
        if i == 0
            && (opening
                || if stage_close {
                    (4..=5).contains(&layout)
                } else {
                    (2..=5).contains(&layout)
                })
        {
            b.bar_scale = Some(1.0);
            events.push(Event::FullBar);
        }
        let turn = if opening { Event::Open } else { Event::Close };
        events.extend(slots.iter().copied().map(turn));
    }
}

#[cfg(test)]
mod tests;
