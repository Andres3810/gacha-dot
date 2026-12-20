use crate::{
    AllySlot, Boss, Enemy, EnemySlot, Error, Formation, Hit, Modifiers, PartyInput, Pattern,
    Settings, SlotStats, Wave,
};
use std::ops::RangeInclusive;

mod effects;
mod impact;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Side {
    Ally,
    Enemy,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Target {
    Ally(AllySlot),
    Enemy(EnemySlot),
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Draw {
    Composition(crate::Bank, u8),
    InitialAlly,
    TargetAlly,
    Critical(Target),
    HitSound,
    CriticalSound,
    Summon(Side),
    Heal(AllySlot),
    MonsterStun(EnemySlot),
    BossStun,
    Gem(EnemySlot),
    Gold(EnemySlot),
    GoldExtra(EnemySlot),
    Chest(EnemySlot, u8),
}
pub trait DrawSource {
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u16>) -> Result<u16, Error>;
}
/// Opt-in local port stream, not a reconstruction of the player's RNG.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SeededDraws(u64);
impl SeededDraws {
    pub fn new(seed: u64) -> Self {
        Self(seed)
    }
}
impl DrawSource for SeededDraws {
    fn draw(&mut self, _: Draw, range: RangeInclusive<u16>) -> Result<u16, Error> {
        if range.is_empty() {
            return Err(Error::Invalid("empty draw range"));
        }
        let z = chara_core::splitmix64(&mut self.0);
        bounded_draw((z >> 11) as f64 / 9_007_199_254_740_992., range)
    }
}
/// Map a supplied binary64 fraction in [0, 1) to one inclusive draw, without owning a PRNG.
pub fn bounded_draw(u: f64, range: RangeInclusive<u16>) -> Result<u16, Error> {
    if !(0.0..1.0).contains(&u) || range.is_empty() {
        return Err(Error::Invalid("invalid uniform draw or range"));
    }
    let width = u32::from(*range.end()) - u32::from(*range.start()) + 1;
    Ok(*range.start() + (u * f64::from(width)).floor() as u16)
}
impl<F: FnMut(Draw, RangeInclusive<u16>) -> Result<u16, Error>> DrawSource for F {
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u16>) -> Result<u16, Error> {
        self(usage, range)
    }
}
pub(crate) fn roll(
    src: &mut impl DrawSource,
    draw: Draw,
    range: RangeInclusive<u16>,
) -> Result<u16, Error> {
    let v = src.draw(draw, range.clone())?;
    if !range.contains(&v) {
        return Err(Error::DrawOutside {
            draw,
            value: v,
            min: *range.start(),
            max: *range.end(),
        });
    }
    Ok(v)
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Outcome {
    Defeat = 1,
    Victory,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Request {
    Basic(Target),
    Cast(AllySlot),
    BossCast(Pattern),
    SkillAnimation(AllySlot),
    Stun(EnemySlot),
    Sound(Draw, u16),
    Hit(Target, Hit),
    Death(Target),
    Drop {
        slot: EnemySlot,
        gem: bool,
        gold_extra: Option<u16>,
        chests: [bool; 3],
    },
    SideDelay(u8),
    NextWave,
    End(Outcome),
}
#[derive(Clone, Copy, Debug)]
pub enum Event<'a> {
    Prepare(&'a PartyInput, &'a Wave),
    EnableInput,
    Settings(Settings),
    Menu,
    Select(AllySlot),
    Mark(EnemySlot),
    Dispatch,
    BasicImpact,
    EnemySkillImpact,
    EnemySkillEnd,
    PlaySkillAnimation,
    Effect,
    SkillImpact,
    SkillEndTick,
    EndSkill,
    BossEffect,
    MpTick,
    SideDelayTick,
    ApplyRegisters,
    CloseWave,
    AdvanceWave,
    Complete,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Life {
    pub hp: i64,
    pub max: i64,
    pub alive: bool,
}
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct EnemySlotState {
    pub template: Option<Enemy>,
    pub life: Life,
    pub stats: Modifiers,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Mp {
    pub balance: i32,
    pub limit: i32,
    pub countdown: i32,
    pub speed: u8,
    pub ready: [u16; 7],
    pub registered: bool,
}
impl Mp {
    fn change(&mut self, delta: i32) {
        self.balance = self.balance.saturating_add(delta).clamp(0, self.limit);
    }
    fn tick(&mut self, fast: bool) {
        let v = if fast { 2 } else { 1 };
        self.countdown -= v;
        if self.countdown < 1 {
            self.change(2);
            self.countdown = 40 - 5 * i32::from(self.speed);
        }
        for cd in &mut self.ready {
            if *cd < 360 {
                *cd += v as u16;
            }
        }
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Gates {
    pub input: bool,
    pub wave: bool,
    pub dispatch: bool,
    pub effect: bool,
    pub hit: bool,
    pub area: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct State {
    pub formation: Formation,
    pub group: Modifiers,
    pub allies: [Life; 7],
    pub enemies: [EnemySlotState; 5],
    pub mp: Mp,
    pub wave: u16,
    pub wave_count: u16,
    pub prepared_wave: u16,
    pub outcome: Option<Outcome>,
    pub settings: Settings,
    pub gates: Gates,
    pub side: Side,
    pub cursor: u8,
    pub marked_enemy: Option<EnemySlot>,
    pub marked_ally: AllySlot,
    pub pending: Option<AllySlot>,
    pub boss: Option<Boss>,
    pub boss_phase: u8,
    pub boss_opening: bool,
    pub monster_stun: [bool; 5],
    pub boss_stun: bool,
    pub scalar: i64,
    pub by_slot: [i64; 7],
    pub power: f64,
    pub skill_state: bool,
    pub side_delay: Option<u8>,
    pub delay_aux: u8,
    pub skill_end_ticks: Option<u8>,
}
#[derive(Clone, Debug, PartialEq)]
pub struct Battle {
    state: State,
}

impl Battle {
    /// Battle entry, before the first Prepare event. MP uses the *prior* aggregate.
    pub fn new(
        prior: Formation,
        account_level: u16,
        wave_count: u16,
        settings: Settings,
    ) -> Result<Self, Error> {
        if !(1..=200).contains(&account_level) || wave_count == 0 {
            return Err(Error::Invalid("invalid account level or wave count"));
        }
        let g = prior.group;
        g.stats.validate()?;
        if g.speed_units > 7 || g.extra_capacity > 175 {
            return Err(Error::Invalid("invalid prior MP aggregate"));
        }
        let limit = 49 + i32::from(account_level) + i32::from(g.extra_capacity);
        Ok(Self {
            state: State {
                prepared_wave: 0,
                formation: prior,
                group: g.stats,
                allies: [Life::default(); 7],
                enemies: [EnemySlotState::default(); 5],
                mp: Mp {
                    balance: (limit + 1) / 2,
                    limit,
                    countdown: 50,
                    speed: g.speed_units,
                    ready: [360; 7],
                    registered: false,
                },
                wave: 1,
                wave_count,
                outcome: None,
                settings,
                gates: Gates {
                    area: true,
                    hit: true,
                    ..Default::default()
                },
                side: Side::Ally,
                cursor: 1,
                marked_enemy: None,
                marked_ally: AllySlot(1),
                pending: None,
                boss: None,
                boss_phase: 1,
                boss_opening: false,
                monster_stun: [false; 5],
                boss_stun: false,
                scalar: 1,
                by_slot: [1; 7],
                power: 1.,
                skill_state: false,
                side_delay: None,
                delay_aux: 20,
                skill_end_ticks: None,
            },
        })
    }
    pub fn snapshot(&self) -> &State {
        &self.state
    }

    /// Resume a logical snapshot, including stale slots, damage registers and outstanding timers.
    pub fn from_snapshot(state: State) -> Result<Self, Error> {
        let s = &state;
        if s.wave == 0
            || s.wave > s.wave_count
            || !(s.wave - 1..=s.wave).contains(&s.prepared_wave)
            || !(1..=4).contains(&s.boss_phase)
            || !(1..=if s.side == Side::Ally { 8 } else { 6 }).contains(&s.cursor)
            || s.side_delay == Some(0)
            || s.skill_end_ticks == Some(0)
            || s.mp.limit < 0
            || !(0..=s.mp.limit).contains(&s.mp.balance)
            || s.mp.speed > 7
            || !(1..=50).contains(&s.mp.countdown)
            || s.mp.ready.iter().any(|&v| v > 361)
            || !s.power.is_finite()
            || s.power < 0.
            || s.scalar < 0
            || s.by_slot.iter().any(|&v| v < 0)
        {
            return Err(Error::Invalid("invalid battle snapshot registers"));
        }
        s.group.validate()?;
        s.formation.group.stats.validate()?;
        for life in &s.allies {
            if life.max < 0 || life.max < life.hp || (life.alive && life.hp < 0) {
                return Err(Error::Invalid("invalid ally life"));
            }
        }
        Wave {
            enemies: s.enemies.map(|e| e.template),
            boss: s.boss,
        }
        .validate()?;
        for e in &s.enemies {
            if (e.life.alive && e.life.hp < 0)
                || e.life.max < 0
                || (e.template.is_none() && (e.life.hp > 0 || e.life.alive))
            {
                return Err(Error::Invalid("invalid enemy life"));
            }
            e.stats.validate()?;
        }
        if s.pending.is_some() {
            s.caster()?;
        }
        Ok(Self { state })
    }

    /// Exact per-event replay: wrong, missing or surplus draws do not commit the event.
    pub fn step(&mut self, event: Event<'_>, draws: &[(Draw, u16)]) -> Result<Vec<Request>, Error> {
        let mut tape = draws.iter();
        let mut next = self.clone();
        let out = next.reduce(event, &mut |usage, _| {
            let &(actual, value) = tape.next().ok_or(Error::MissingDraw(usage))?;
            if actual != usage {
                return Err(Error::WrongDraw {
                    expected: usage,
                    actual,
                });
            }
            Ok(value)
        })?;
        if tape.len() != 0 {
            return Err(Error::UnusedDraws(tape.len()));
        }
        *self = next;
        Ok(out)
    }
    /// Streamed alternative. The battle commits only on success; the source owns its own cursor.
    pub fn deliver(
        &mut self,
        event: Event<'_>,
        src: &mut impl DrawSource,
    ) -> Result<Vec<Request>, Error> {
        let mut next = self.clone();
        let out = next.reduce(event, src)?;
        *self = next;
        Ok(out)
    }

    fn reduce(
        &mut self,
        event: Event<'_>,
        src: &mut impl DrawSource,
    ) -> Result<Vec<Request>, Error> {
        let s = &mut self.state;
        let mut out = Vec::new();
        match event {
            Event::Prepare(p, w) => {
                if s.prepared_wave == s.wave {
                    return Err(Error::Invalid("wave already prepared"));
                }
                w.validate()?;
                s.formation.rebuild(p);
                s.group = s.formation.group.stats;
                if s.prepared_wave == 0 {
                    s.allies = s.formation.slots.map(|u| {
                        u.map_or(Life::default(), |u| Life {
                            hp: u.hp_on_build,
                            max: u.hp_on_build,
                            alive: true,
                        })
                    });
                }
                s.enemies = w.enemies.map(|template| {
                    template.map_or(EnemySlotState::default(), |e| EnemySlotState {
                        template,
                        life: Life {
                            hp: e.hp,
                            max: e.max_hp,
                            alive: true,
                        },
                        stats: e.stats,
                    })
                });
                s.marked_enemy = s.first_enemy();
                // The occupied secret body remains a basic-attack target even at imported HP 0/0.
                if s.marked_enemy.is_none()
                    && w.enemies[0].is_some_and(|e| e.id == 101 && e.max_hp == 0)
                {
                    s.marked_enemy = Some(EnemySlot(1));
                }
                s.marked_ally = s.target_ally(roll(src, Draw::InitialAlly, 1..=7)?);
                s.boss = w.boss;
                s.boss_opening = w.boss.is_some();
                s.side = if s.boss_opening {
                    Side::Enemy
                } else {
                    Side::Ally
                };
                s.cursor = 1;
                s.side_delay = None;
                s.delay_aux = 20;
                s.gates.input = false;
                s.gates.wave = true;
                s.gates.dispatch = true;
                s.gates.hit = true;
                s.mp.registered = true;
                s.menu();
                s.prepared_wave = s.wave;
            }
            Event::EnableInput => s.gates.input = s.gates.wave,
            Event::Settings(settings) => {
                s.settings = settings;
                s.menu();
            }
            Event::Menu => s.menu(),
            Event::Select(slot) => {
                if s.gates.input && !s.settings.auto && !s.boss_opening && s.eligible(slot) {
                    s.pending = Some(slot);
                }
            }
            Event::Mark(slot) => {
                if s.gates.input
                    && s.enemies[slot.index()].life.alive
                    && s.enemies[slot.index()].life.hp > 0
                {
                    s.marked_enemy = Some(slot);
                }
            }
            Event::Dispatch => s.dispatch(src, &mut out)?,
            Event::MpTick => {
                if s.gates.input && s.mp.registered {
                    s.mp.tick(s.settings.fast);
                }
            }
            Event::SideDelayTick => {
                if let Some(t) = &mut s.side_delay {
                    *t -= 1;
                    if *t == 0 {
                        s.side_delay = None;
                        s.cursor = 1;
                        s.side = if s.side == Side::Ally {
                            Side::Enemy
                        } else {
                            Side::Ally
                        };
                        s.delay_aux = if s.settings.fast { 50 } else { 100 };
                        s.dispatch(src, &mut out)?;
                    }
                }
            }
            Event::BasicImpact => s.basic_impact(false, src, &mut out)?,
            Event::EnemySkillImpact => s.basic_impact(true, src, &mut out)?,
            Event::EnemySkillEnd => {
                s.boss_opening = false;
                s.dispatch(src, &mut out)?;
            }
            Event::PlaySkillAnimation => s.play_skill(&mut out)?,
            Event::Effect => s.effect(src, &mut out)?,
            Event::BossEffect => s.boss_effect(),
            Event::SkillImpact => s.skill_impact(src, &mut out)?,
            Event::ApplyRegisters => s.apply(false, src, &mut out)?,
            Event::EndSkill => s.end_skill(src, &mut out)?,
            Event::SkillEndTick => {
                if let Some(t) = &mut s.skill_end_ticks {
                    *t -= 1;
                    if *t == 0 {
                        s.end_skill(src, &mut out)?;
                    }
                }
            }
            Event::CloseWave | Event::Complete => {
                s.gates.input = false;
                s.gates.wave = false;
                s.gates.dispatch = false;
                s.mp.registered = false;
            }
            Event::AdvanceWave => {
                if s.gates.wave || s.prepared_wave != s.wave || s.wave >= s.wave_count {
                    return Err(Error::Invalid("cannot advance wave"));
                }
                s.wave += 1;
            }
        }
        Ok(out)
    }
}
impl State {
    fn menu(&mut self) {
        self.group.normalize();
        for e in &mut self.enemies {
            if e.template.is_some() {
                e.stats.normalize();
            }
        }
        if self.settings.repeat {
            self.settings.auto = true;
            self.settings.fast = true;
        }
    }
    fn first_enemy(&self) -> Option<EnemySlot> {
        self.enemies
            .iter()
            .position(|e| e.life.hp > 0)
            .map(|i| EnemySlot(i as u16 + 1))
    }
    fn target_ally(&self, start: u16) -> AllySlot {
        let mut slot = AllySlot(start);
        for _ in 1..7 {
            if self.allies[slot.index()].hp > 0 {
                break;
            }
            slot = AllySlot(slot.get() % 7 + 1);
        }
        slot
    }
    fn eligible(&self, slot: AllySlot) -> bool {
        let i = slot.index();
        self.formation.slots[i].is_some_and(|u| {
            self.allies[i].hp > 0
                && self.mp.ready[i] >= 360
                && self.mp.balance >= i32::from(u.member.unit.active.cost())
        })
    }
    fn caster(&self) -> Result<(AllySlot, SlotStats), Error> {
        let slot = self.pending.ok_or(Error::Invalid("missing caster"))?;
        Ok((
            slot,
            self.formation.slots[slot.index()].ok_or(Error::Invalid("empty caster slot"))?,
        ))
    }
    fn pattern(&self) -> Pattern {
        self.boss
            .filter(|_| self.cursor == 1)
            .map_or(Pattern::Basic, |b| {
                b.actions[usize::from(self.boss_phase - 1)]
            })
    }
    fn sound(
        &self,
        draw: Draw,
        max: u16,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        out.push(Request::Sound(draw, roll(src, draw, 1..=max)?));
        Ok(())
    }
    fn dispatch(&mut self, src: &mut impl DrawSource, out: &mut Vec<Request>) -> Result<(), Error> {
        if !self.gates.dispatch || !self.gates.wave || self.side_delay.is_some() {
            return Ok(());
        }
        if self.settings.auto && !self.boss_opening {
            self.pending = (1..=7).map(AllySlot).find(|&s| self.eligible(s));
        }
        if let Some(slot) = self.pending.filter(|_| !self.boss_opening) {
            if self.allies[slot.index()].alive {
                let (_, u) = self.caster()?;
                self.mp.change(-i32::from(u.member.unit.active.cost()));
                self.mp.ready[slot.index()] = 0;
                self.mp.registered = false;
                self.gates.dispatch = false;
                self.gates.effect = true;
                self.skill_state = true;
                out.push(Request::Cast(slot));
                self.sound(Draw::Summon(Side::Ally), 3, src, out)?;
                return Ok(());
            }
            self.pending = None;
        }
        self.skill_state = false;
        let last = if self.side == Side::Ally { 7 } else { 5 };
        while self.cursor <= last {
            let i = usize::from(self.cursor - 1);
            if self.side == Side::Ally && self.formation.slots[i].is_some() && self.allies[i].hp > 0
            {
                out.push(Request::Basic(Target::Ally(AllySlot(u16::from(
                    self.cursor,
                )))));
                return Ok(());
            }
            if self.side == Side::Enemy
                && self.enemies[i].template.is_some()
                && self.enemies[i].life.hp > 0
            {
                let slot = EnemySlot(u16::from(self.cursor));
                let free = if self.boss.is_some() {
                    !self.boss_stun || (i > 0 && !self.monster_stun[i])
                } else {
                    !self.monster_stun[i]
                };
                if !free {
                    if self.boss.is_some() && i == 0 {
                        self.boss_stun = false;
                    } else {
                        self.monster_stun[i] = false;
                    }
                    out.push(Request::Stun(slot));
                } else if self.pattern() != Pattern::Basic {
                    out.push(Request::BossCast(self.pattern()));
                    self.sound(Draw::Summon(Side::Enemy), 3, src, out)?;
                } else {
                    out.push(Request::Basic(Target::Enemy(slot)));
                }
                return Ok(());
            }
            self.cursor += 1;
        }
        if self.side == Side::Enemy {
            self.boss_phase = self.boss_phase % 4 + 1;
        }
        let delay = if self.settings.fast { 8 } else { 15 };
        self.side_delay = Some(delay);
        out.push(Request::SideDelay(delay));
        Ok(())
    }
    fn play_skill(&mut self, out: &mut Vec<Request>) -> Result<(), Error> {
        let (slot, u) = self.caster()?;
        out.push(Request::SkillAnimation(slot));
        self.skill_end_ticks = match u.member.unit.active.get() {
            21 => Some(10),
            22..=24 => Some(12),
            11..=20 if self.first_enemy().is_some() => Some(12),
            _ => None,
        };
        Ok(())
    }
    fn end_skill(
        &mut self,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        self.gates.effect = false;
        self.power = 1.;
        self.gates.area = true;
        self.gates.hit = true;
        self.pending = None;
        self.skill_state = false;
        self.skill_end_ticks = None;
        self.mp.registered = true;
        self.gates.dispatch = true;
        self.dispatch(src, out)
    }
}
