//! Game 3. Input, board ticks, clip callbacks and settlement are separate
//! deliveries. Collision uses the display state at the instant of each query.

pub mod collision;
pub use crate::arcade::ResultEvent;
use crate::arcade::{ArcadeState, Difficulty, Game, PendingResult, Preview};
pub use collision::{Clip, Quality, Query, Target, Twips};
use std::ops::RangeInclusive;

pub const SLOT_COUNT: usize = 10;
const INITIAL_X: [f64; SLOT_COUNT] = [
    1239.4, 1313.15, 1386.9, 1460.65, 1534.45, 1608.2, 1681.95, 1755.7, 1829.45, 1903.2,
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Side {
    Left,
    Right,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Draw {
    ProvisionalX(u8),
    ProvisionalWait(u8),
    LifeWait(u8),
    LifeX(u8),
    SpawnHeading(u8),
    LegLength(u8),
    LegHeading(u8),
    RespawnWait(u8),
    RespawnX(u8),
    Message,
    Icon,
    ChatDelay,
}

/// Each call supplies one unit-interval sample encoded as `word / 2^64`.
/// Even a singleton interval consumes a word. Replays may also answer or
/// record individual collision queries; by default these use the stage grid.
pub trait Source {
    fn sample(&mut self, usage: Draw, range: RangeInclusive<u16>) -> u64;
    fn intersects(&mut self, query: Query) -> bool {
        query.intersects()
    }
}

pub struct LocalRng(u64);

impl LocalRng {
    pub fn new(seed: u64) -> Self {
        Self(seed)
    }
}

impl Source for LocalRng {
    fn sample(&mut self, _: Draw, _: RangeInclusive<u16>) -> u64 {
        crate::rng::next_word(&mut self.0)
    }
}

fn draw(src: &mut impl Source, usage: Draw, lo: u16, hi: u16) -> u16 {
    let word = src.sample(usage, lo..=hi);
    lo + ((u128::from(word) * u128::from(hi - lo + 1)) >> 64) as u16
}

fn heading(src: &mut impl Source, usage: Draw) -> Side {
    if draw(src, usage, 1, 2) == 1 {
        Side::Left
    } else {
        Side::Right
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pose {
    Run,
    Death,
    Respawn,
    Spawn,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Runner {
    pub world_x: i64,
    pub spawn_left: u16,
    pub heading: Option<Side>,
    pub leg_left: u8,
    pub death_left: u8,
    pub still_left: u8,
    pub clip: Clip,
    /// Last request, not an inferred local animation clock.
    pub pose: Pose,
    pub marker_visible: bool,
    pub marker_x: Option<f64>,
}

impl Runner {
    fn query(self, slot: u8, target: Target, quality: Quality, ground: Twips) -> Query {
        Query {
            slot,
            target,
            quality,
            ground,
            world_x: self.world_x,
            clip: self.clip,
        }
    }

    fn show(&mut self, visible: bool) {
        self.clip.visible = visible;
        self.marker_visible = visible;
    }

    fn request(&mut self, slot: u8, pose: Pose, events: &mut Vec<Event>) {
        self.pose = pose;
        events.push(Event::Runner(slot, pose));
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Message {
    Intro(u8),
    Roll(u8),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ChatRow {
    pub message: Message,
    pub icon: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Popup {
    Idle,
    BeforeDamage,
    AfterDamage,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EndReason {
    OutOfLives,
    ConfirmedExit,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Snapshot {
    pub quality: Quality,
    pub preview: Preview,
    pub ended: Option<EndReason>,
    pub ready_pending: bool,
    pub play_enabled: bool,
    pub tick_registered: bool,
    pub exit_dialog: bool,
    pub popup: Popup,
    pub lives: i8,
    pub ammo: u8,
    pub shot_wait: u8,
    pub reload_left: u8,
    pub reload_visible: bool,
    pub reload_scale: Option<f64>,
    pub boost_left: u8,
    pub boost_bar: Option<f64>,
    pub pan: Option<Side>,
    pub back: Twips,
    pub ground: Twips,
    pub front: Twips,
    pub camera_x: f64,
    pub camera_marker_x: Option<f64>,
    pub runners: [Runner; SLOT_COUNT],
    pub threat: u8,
    pub threat_scale: f64,
    pub chat_left: u8,
    pub message_roll: u8,
    pub icon_pick: u8,
    pub chat: [ChatRow; 6],
}

impl Snapshot {
    fn entry(d: Difficulty, quality: Quality, src: &mut impl Source) -> Self {
        let mut runners = std::array::from_fn(|i| Runner {
            world_x: draw(src, Draw::ProvisionalX(i as u8 + 1), 550, 1749).into(),
            spawn_left: 0,
            heading: None,
            leg_left: 0,
            death_left: 0,
            still_left: 0,
            clip: Clip {
                x: Twips::from_pixels(INITIAL_X[i]),
                y: Twips(5863),
                mirrored: false,
                visible: true,
                has_geometry: true,
            },
            pose: Pose::Run,
            marker_visible: false,
            marker_x: None,
        });
        for (i, r) in runners.iter_mut().enumerate() {
            let wait = (50 * i as u16).max(1);
            r.spawn_left = draw(src, Draw::ProvisionalWait(i as u8 + 1), wait, wait);
        }
        let mut b = Self {
            quality,
            preview: Preview::at_score(Game::UsagiVsNeko, d, 0),
            ended: None,
            ready_pending: true,
            play_enabled: false,
            tick_registered: false,
            exit_dialog: false,
            popup: Popup::Idle,
            lives: 3,
            ammo: 20,
            shot_wait: 0,
            reload_left: 0,
            reload_visible: false,
            reload_scale: None,
            boost_left: 0,
            boost_bar: None,
            pan: None,
            back: Twips(-8419),
            ground: Twips(-19339),
            front: Twips(-34089),
            camera_x: 900.0,
            camera_marker_x: None,
            runners,
            threat: 0,
            threat_scale: 0.0,
            chat_left: 100,
            message_roll: 1,
            icon_pick: 1,
            chat: std::array::from_fn(|i| ChatRow {
                message: Message::Intro(i as u8 + 1),
                icon: 1 + (i % 2) as u8,
            }),
        };
        b.prepare_life(src);
        b
    }

    fn prepare_life(&mut self, src: &mut impl Source) {
        let stride = if self.preview.difficulty() == Difficulty::Hard {
            20
        } else {
            50
        };
        for (i, r) in self.runners.iter_mut().enumerate() {
            let wait = (stride * i as u16).max(5);
            r.spawn_left = draw(src, Draw::LifeWait(i as u8 + 1), wait, wait);
        }
        for (i, r) in self.runners.iter_mut().enumerate() {
            r.world_x = draw(src, Draw::LifeX(i as u8 + 1), 550, 1749).into();
            r.heading = None;
            r.leg_left = 0;
            r.death_left = 0;
        }
        self.threat = 0;
        self.threat_scale = 0.0;
        self.tick_registered = true;
    }

    fn chat(&mut self, src: &mut impl Source, score: u64, events: &mut Vec<Event>) {
        self.message_roll = draw(src, Draw::Message, 1, 100) as u8;
        self.icon_pick = draw(src, Draw::Icon, 3, 70) as u8;
        self.chat.rotate_right(1);
        self.chat[0] = ChatRow {
            message: Message::Roll(self.message_roll),
            icon: self.icon_pick,
        };
        events.push(Event::Chat(self.chat[0], score));
    }

    fn reload(&mut self) {
        self.reload_left = 74;
        self.reload_visible = true;
    }

    fn timers(&mut self, src: &mut impl Source, events: &mut Vec<Event>) {
        if self.reload_left > 0 {
            self.reload_left -= 1;
            self.reload_scale = Some(f64::from(self.reload_left) / 74.0);
            if self.reload_left == 1 {
                self.reload_left = 0;
                self.ammo = 20;
            }
        }
        self.shot_wait = self.shot_wait.saturating_sub(1);
        self.reload_visible = self.reload_left > 0;
        self.reload_left = self.reload_left.saturating_sub(1);
        self.boost_bar = (self.boost_left > 0).then(|| f64::from(self.boost_left) / 20.0);
        self.boost_left = self.boost_left.saturating_sub(1);
        self.chat_left -= 1;
        if self.chat_left == 0 {
            self.chat(src, self.preview.score(), events);
            self.chat_left = draw(src, Draw::ChatDelay, 5, 34) as u8;
        }
    }

    fn move_camera(&mut self) {
        let speed = 18.0 + f64::from(self.boost_left);
        let step = match self.pan {
            Some(Side::Left) if self.ground.0 < 0 => speed,
            Some(Side::Right) if self.ground.0 > -36000 => -speed,
            _ => 0.0,
        };
        if step != 0.0 {
            self.back = Twips::from_pixels(self.back.pixels() + step / 4.0);
            self.ground = Twips::from_pixels(self.ground.pixels() + step);
            self.front = Twips::from_pixels(self.front.pixels() + step * 2.0);
        }
        self.camera_x = self.ground.pixels();
        self.camera_marker_x = Some(-225.0 - self.camera_x / 4.0);
    }

    fn visit(&mut self, i: usize, src: &mut impl Source, events: &mut Vec<Event>) {
        let slot = i as u8 + 1;
        let r = &mut self.runners[i];
        if r.spawn_left > 1 {
            r.show(false);
            r.spawn_left -= 1;
            if r.spawn_left == 2 {
                events.push(Event::RunnerPortrait(3));
                r.clip.y = Twips(5860);
                r.heading = Some(heading(src, Draw::SpawnHeading(slot)));
                r.death_left = 0;
                r.still_left = 11;
                r.request(slot, Pose::Spawn, events);
            }
        } else if r.death_left == 0 {
            r.show(true);
            if r.still_left > 1 {
                r.still_left -= 1;
            } else {
                if r.leg_left > 1 {
                    r.leg_left -= 1;
                } else {
                    r.leg_left = draw(src, Draw::LegLength(slot), 48, 247) as u8;
                    r.heading = Some(heading(src, Draw::LegHeading(slot)));
                }
                if let Some(side) = r.heading {
                    let right = side == Side::Right;
                    r.clip.mirrored = right;
                    r.request(slot, Pose::Run, events);
                    r.world_x += if right { 10 } else { -10 };
                    if src.intersects(r.query(slot, Target::Wall(side), self.quality, self.ground))
                    {
                        r.heading = Some(if right { Side::Left } else { Side::Right });
                    }
                }
            }
        } else {
            r.death_left -= 1;
            if r.death_left == 1 {
                let (lo, hi) = match self.preview.difficulty() {
                    Difficulty::Easy => (250, 399),
                    Difficulty::Hard => (120, 239),
                };
                r.spawn_left = draw(src, Draw::RespawnWait(slot), lo, hi);
                r.world_x = draw(src, Draw::RespawnX(slot), 550, 1749).into();
                r.clip.y = Twips(0);
                r.death_left = 0;
                r.show(false);
            }
        }
        r.clip.x = Twips::from_pixels(r.world_x as f64 + self.camera_x);
        r.marker_x = Some(-343.0 + r.world_x as f64 / 3.95);
    }

    fn suspend(&mut self, events: &mut Vec<Event>) {
        for (i, r) in self.runners.iter_mut().enumerate() {
            if r.spawn_left <= 1 {
                r.request(i as u8 + 1, Pose::Respawn, events);
            }
        }
        self.play_enabled = false;
        self.tick_registered = false;
    }

    fn tick(&mut self, src: &mut impl Source, events: &mut Vec<Event>) {
        self.timers(src, events);
        self.move_camera();
        for i in 0..SLOT_COUNT {
            self.visit(i, src, events);
        }
        if self.runners.iter().any(|r| r.spawn_left <= 1) {
            self.threat += 1;
            if self.threat > 130 {
                self.popup = Popup::BeforeDamage;
                events.push(Event::StartPopup);
                self.suspend(events);
            }
        }
        self.threat_scale = f64::from(self.threat) / 130.0;
    }

    fn fire(&mut self, src: &mut impl Source, events: &mut Vec<Event>) {
        self.ammo -= 1;
        self.shot_wait = 7;
        events.push(Event::Shot);
        if self.ammo == 0 {
            self.reload();
        }
        let mut score = self.preview.score();
        for i in 0..SLOT_COUNT {
            let slot = i as u8 + 1;
            let r = &mut self.runners[i];
            if r.death_left == 0
                && src.intersects(r.query(slot, Target::Aim, self.quality, self.ground))
            {
                r.heading = None;
                r.death_left = 10;
                r.request(slot, Pose::Death, events);
                self.threat = self.threat.saturating_sub(15);
                score += 1;
                events.push(Event::Hit {
                    slot,
                    threat: self.threat,
                    score,
                });
                self.chat(src, score, events);
                events.push(Event::RunnerPortrait(4));
            }
        }
        self.preview = Preview::at_score(Game::UsagiVsNeko, self.preview.difficulty(), score);
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input {
    ZoneEnter(Side),
    ZoneLeaveOrRelease,
    KeyDown(Side),
    KeyUp(Side),
    Boost,
    Fire,
    Reload,
    OpenExit,
    DismissExit,
    ConfirmExit,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pulse {
    ReadyFrame54,
    Tick,
    PopupFrame3,
    PopupFrame37,
    PopupFrame51,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    ReleaseZone(u8),
    Shot,
    Runner(u8, Pose),
    RunnerPortrait(u8),
    Chat(ChatRow, u64),
    Hit { slot: u8, threat: u8, score: u64 },
    StartPopup,
    RivalPortrait(u8),
    LifeLost(i8),
    LifePrepared,
    Finished(EndReason),
}

pub struct UsagiVsNeko<S = LocalRng> {
    board: Snapshot,
    source: S,
    pending: Option<PendingResult>,
}

impl UsagiVsNeko {
    pub fn new(d: Difficulty, quality: Quality, seed: u64) -> Self {
        Self::with_source(d, quality, LocalRng::new(seed))
    }
}

impl<S: Source> UsagiVsNeko<S> {
    pub fn with_source(d: Difficulty, quality: Quality, mut source: S) -> Self {
        Self {
            board: Snapshot::entry(d, quality, &mut source),
            source,
            pending: None,
        }
    }

    pub fn snapshot(&self) -> &Snapshot {
        &self.board
    }

    pub fn retry(&mut self) -> bool {
        if self.board.ended.is_none() {
            return false;
        }
        self.board = Snapshot::entry(
            self.board.preview.difficulty(),
            self.board.quality,
            &mut self.source,
        );
        self.pending = None;
        true
    }

    pub fn results_frame(&mut self, frame: u8, state: &mut ArcadeState) -> Option<ResultEvent> {
        self.board.ended?;
        crate::arcade::results_frame(frame, &mut self.pending, state)
    }

    fn finish(&mut self, reason: EndReason, events: &mut Vec<Event>) {
        let b = &mut self.board;
        b.lives = 0;
        b.suspend(events);
        if b.ended.is_none() {
            b.ended = Some(reason);
            self.pending = Some(PendingResult::from_final_preview(b.preview));
        }
        events.push(Event::Finished(reason));
    }

    pub fn input(&mut self, input: Input) -> Vec<Event> {
        let b = &mut self.board;
        let mut events = Vec::new();
        match input {
            Input::ZoneEnter(_) | Input::ZoneLeaveOrRelease if !b.play_enabled => {}
            Input::KeyDown(side) | Input::ZoneEnter(side) => {
                b.pan = Some(side);
                events.push(Event::ReleaseZone(2));
            }
            Input::KeyUp(_) | Input::ZoneLeaveOrRelease => {
                b.pan = None;
                events.push(Event::ReleaseZone(1));
            }
            Input::Boost if b.play_enabled && b.boost_left == 0 => b.boost_left = 20,
            Input::Reload if b.play_enabled && b.ammo < 20 && b.reload_left == 0 => b.reload(),
            Input::Fire
                if b.play_enabled && b.ammo > 0 && b.shot_wait == 0 && b.reload_left == 0 =>
            {
                b.fire(&mut self.source, &mut events);
                if self.pending.is_some() {
                    self.pending = Some(PendingResult::from_final_preview(b.preview));
                }
            }
            Input::OpenExit if b.ended.is_none() => b.exit_dialog = true,
            Input::DismissExit => b.exit_dialog = false,
            Input::ConfirmExit if b.ended.is_none() || b.exit_dialog => {
                b.exit_dialog = false;
                self.finish(EndReason::ConfirmedExit, &mut events);
            }
            _ => {}
        }
        events
    }

    pub fn pulse(&mut self, pulse: Pulse) -> Vec<Event> {
        let b = &mut self.board;
        let mut events = Vec::new();
        match pulse {
            Pulse::ReadyFrame54 if b.ready_pending => {
                b.ready_pending = false;
                b.play_enabled = true;
            }
            Pulse::Tick if b.tick_registered && b.play_enabled => {
                b.tick(&mut self.source, &mut events)
            }
            Pulse::PopupFrame3 if b.popup == Popup::BeforeDamage => {
                events.push(Event::RivalPortrait(2))
            }
            Pulse::PopupFrame37 if b.popup == Popup::BeforeDamage => {
                b.popup = Popup::AfterDamage;
                b.lives -= 1;
                events.push(Event::LifeLost(b.lives));
                if b.lives <= 0 {
                    self.finish(EndReason::OutOfLives, &mut events);
                }
            }
            Pulse::PopupFrame51 if b.popup == Popup::AfterDamage => {
                b.popup = Popup::Idle;
                if b.lives > 0 {
                    events.push(Event::RivalPortrait(1));
                    b.play_enabled = true;
                    b.prepare_life(&mut self.source);
                    events.push(Event::LifePrepared);
                }
            }
            _ => {}
        }
        events
    }
}

#[cfg(test)]
mod tests;
