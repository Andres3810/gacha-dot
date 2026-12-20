//! Ordered mode lifecycle. Preview, battle drops, result payment, navigation and emission are distinct.
use crate::*;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Found {
    pub gems: u32,
    pub gold: u32,
    pub chests: [u32; 3],
}
fn add(v: &mut i64, n: i64) -> Result<(), Error> {
    *v = v
        .checked_add(n)
        .ok_or(Error::Invalid("profile integer overflow"))?;
    Ok(())
}
impl Found {
    fn collect(&mut self, l: Loot, requests: &[Request]) -> Result<(), Error> {
        let plus = |v: &mut u32, n: u32| -> Result<(), Error> {
            *v = v
                .checked_add(n)
                .ok_or(Error::Invalid("loot counter overflow"))?;
            Ok(())
        };
        for r in requests {
            if let Request::Drop {
                gem,
                gold_extra,
                chests,
                ..
            } = r
            {
                plus(&mut self.gems, u32::from(*gem))?;
                if let Some(extra) = gold_extra {
                    if *extra > 99 {
                        return Err(Error::Invalid("gold extra"));
                    }
                    plus(&mut self.gold, l.gold_base + u32::from(*extra))?;
                }
                for (i, &yes) in chests.iter().enumerate() {
                    plus(&mut self.chests[i], u32::from(yes))?;
                }
            }
        }
        Ok(())
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Menu,
    Card,
    Fighting,
    Results,
    Fault(u16),
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    Story,
    Tower,
    Training,
    Shadows,
    Secret,
}
impl Selection {
    pub fn mode(self) -> Mode {
        match self {
            Self::Story(_) => Mode::Story,
            Self::Tower { .. } | Self::Gate(_) => Mode::Tower,
            Self::Training(_) => Mode::Training,
            Self::Shadow(_) => Mode::Shadows,
            Self::Secret => Mode::Secret,
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Navigation {
    Home,
    Selector(Mode),
    Reselect(Mode),
    Scene(u8),
    Retry,
}
#[derive(Clone, Debug, PartialEq)]
pub struct Results {
    pub earned_xp: u16,
    pub gems: i64,
    pub gold: i64,
    pub clear_bonus: i64,
    pub items_visible: bool,
    pub copy: Option<UnitId>,
    pub secret00: bool,
    pub after_scene: Option<u8>,
    pub account_levels: [u16; 2],
    pub before: [Option<u16>; 7],
    pub after: [Option<u16>; 7],
    pub formation: Formation,
    pub save: SaveData,
}
#[derive(Clone, Debug, PartialEq)]
pub struct RepeatTick {
    pub retry: bool,
    pub save: Option<SaveData>,
}
#[derive(Clone, Debug)]
pub struct Campaign {
    pub profile: Profile,
    mode: CompatMode,
    stage: Option<Stage>,
    card: Option<ShadowCard>,
    difficulty: Difficulty,
    phase: Phase,
    live_xp: u16,
    found: Found,
    repeat_left: Option<u8>,
    after_scene: Option<u8>,
    abandoned: bool,
}
impl Campaign {
    pub fn new(profile: Profile, mode: CompatMode) -> Self {
        Self {
            profile,
            mode,
            stage: None,
            card: None,
            difficulty: Difficulty::Easy,
            phase: Phase::Menu,
            live_xp: 0,
            found: Found::default(),
            repeat_left: None,
            after_scene: None,
            abandoned: false,
        }
    }
    pub fn phase(&self) -> Phase {
        self.phase
    }
    pub fn stage(&self) -> Result<&Stage, Error> {
        self.stage
            .as_ref()
            .ok_or(Error::Invalid("no selected stage"))
    }
    pub fn shadow_card(&self) -> Option<&ShadowCard> {
        self.card.as_ref()
    }
    pub fn live_xp(&self) -> u16 {
        self.live_xp
    }
    pub fn found(&self) -> Found {
        self.found
    }
    pub fn repeat_left(&self) -> Option<u8> {
        self.repeat_left
    }
    fn select_in(
        &mut self,
        sel: Selection,
        data: &ModeCatalog,
        d: Difficulty,
    ) -> Result<&Stage, Error> {
        let prior = self.stage.as_ref().map_or(1, |s| s.preview_first);
        let (s, c) = Stage::select(&mut self.profile, sel, data, d, prior, self.mode)?;
        if let Some(c) = c {
            self.card = Some(c);
            self.difficulty = d;
        }
        self.live_xp = s.xp;
        self.stage = Some(s);
        self.phase = Phase::Card;
        self.repeat_left = None;
        self.after_scene = None;
        self.stage()
    }
    pub fn select(&mut self, sel: Selection, data: &ModeCatalog) -> Result<&Stage, Error> {
        if sel == Selection::Secret {
            return Err(Error::Invalid("use the illustration entrance"));
        }
        self.select_in(sel, data, self.difficulty)
    }
    pub fn illustration(&mut self, id: UnitId, fight: bool) -> Result<bool, Error> {
        if !secret_prompt(&self.profile, id) || !fight {
            return Ok(false);
        }
        self.select_in(Selection::Secret, &ModeCatalog::default(), self.difficulty)?;
        Ok(true)
    }
    pub fn toggle_difficulty(&mut self, data: &ModeCatalog) -> Result<&Stage, Error> {
        let s = self.stage()?;
        if self.phase != Phase::Card
            || !matches!(s.selection, Selection::Shadow(_))
            || s.preview_first != 1
        {
            return Err(Error::Invalid("difficulty unavailable"));
        }
        self.select_in(s.selection, data, self.difficulty.other())
    }
    pub fn reset_series(&mut self, data: &ModeCatalog) -> Result<Option<SaveData>, Error> {
        let sel = self.stage()?.selection;
        if self.phase != Phase::Card || !matches!(sel, Selection::Shadow(_)) {
            return Err(Error::Invalid("not on shadow card"));
        }
        let mut next = self.clone();
        next.card.as_ref().unwrap().series(&mut next.profile).tries = 3;
        next.select(sel, data)?;
        let save = (self.mode == CompatMode::Strict).then(|| next.profile.emit());
        *self = next;
        Ok(save)
    }
    fn validate_front(&self) -> Result<(), Error> {
        let s = self.stage()?;
        if s.selection == Selection::Secret && self.card.is_none() {
            return Err(Error::Preparation {
                code: 2109,
                phase: "secret element icon before body",
            });
        }
        let p = &self.profile;
        let ok = match s.selection {
            Selection::Story(g) => p.story >= g.into(),
            Selection::Tower { set, route } => {
                p.gate >= set.into() && p.towers[usize::from(route - 1)] == i64::from(s.pick)
            }
            Selection::Gate(set) => {
                p.gate >= set.into() && p.towers.iter().all(|&f| f > i64::from(set * 10))
            }
            Selection::Training(k @ 1..=12) => {
                p.training[usize::from((k - 1) / 4)] >= i64::from((k - 1) % 4 + 1)
            }
            Selection::Training(_) => p.story >= 61,
            Selection::Shadow(j) => shadow_open(p, j),
            Selection::Secret => secret_prompt(p, UnitId(147)),
        };
        if ok {
            Ok(())
        } else {
            Err(Error::Invalid("stage no longer accessible"))
        }
    }
    fn enter(&mut self) {
        self.phase = Phase::Fighting;
        self.found = Found::default();
        self.repeat_left = None;
        self.after_scene = None;
        self.abandoned = false;
    }
    /// Start from a selected card. Only Shadows emits a pre-battle image.
    pub fn start(&mut self) -> Result<Option<SaveData>, Error> {
        if self.phase != Phase::Card {
            return Err(Error::Invalid("not on a stage card"));
        }
        if self.mode == CompatMode::Strict {
            self.validate_front()?;
        }
        let shadow = matches!(self.stage()?.selection, Selection::Shadow(_));
        if shadow {
            let c = self.card.as_ref().unwrap();
            let b = c.series(&mut self.profile);
            if c.tries_on_card < 1 || (self.mode == CompatMode::Strict && b.tries < 1) {
                return Err(Error::Invalid("no shadow attempts"));
            }
            add(&mut b.tries, -1)?;
        }
        let save = shadow.then(|| self.profile.emit());
        self.enter();
        Ok(save)
    }
    pub fn new_battle(&self, mut prior: Formation, catalog: &Catalog) -> Result<Battle, Error> {
        if self.phase != Phase::Fighting {
            return Err(Error::Invalid("no active attempt"));
        }
        if self.stage()?.selection == Selection::Secret {
            prior.rebuild(&self.profile.party(catalog)?);
        }
        Battle::new(
            prior,
            self.profile.level(),
            self.stage()?.waves,
            self.profile.settings,
        )
    }
    /// Resolve one wave. Only the two measured Legacy faults commit partial preparation RAM.
    pub fn prepare(
        &mut self,
        n: u16,
        data: &ModeCatalog,
        src: &mut impl DrawSource,
        ram: &mut PrepRam,
    ) -> Result<Prepared, Error> {
        self.prepare_with(n, data, src, ram, |_, _| Ok(()))
    }
    /// Frame 87: resolve IDs and, only on success, deliver the core's Prepare using the same source.
    pub fn setup_wave(
        &mut self,
        battle: &mut Battle,
        party: &PartyInput,
        data: &ModeCatalog,
        src: &mut impl DrawSource,
        ram: &mut PrepRam,
    ) -> Result<Prepared, Error> {
        self.prepare_with(battle.snapshot().wave, data, src, ram, |w, src| {
            battle.deliver(Event::Prepare(party, w), src).map(|_| ())
        })
    }
    fn prepare_with<S: DrawSource>(
        &mut self,
        n: u16,
        data: &ModeCatalog,
        src: &mut S,
        ram: &mut PrepRam,
        commit: impl FnOnce(&Wave, &mut S) -> Result<(), Error>,
    ) -> Result<Prepared, Error> {
        if self.phase != Phase::Fighting {
            return Err(Error::Invalid("no active attempt"));
        }
        let mut next = ram.clone();
        let result =
            self.stage()?
                .prepare(&self.profile, self.card.as_ref(), n, data, src, &mut next);
        match result {
            Ok(w) => {
                commit(&w.wave, src)?;
                *ram = next;
                if self.profile.settings.repeat {
                    self.profile.settings.auto = true;
                    self.profile.settings.fast = true;
                }
                Ok(w)
            }
            Err(err @ Error::Preparation { code, .. }) => {
                if self.mode == CompatMode::Legacy {
                    *ram = next;
                    self.phase = Phase::Fault(code);
                }
                Err(err)
            }
            Err(err) => Err(err),
        }
    }
    pub fn collect(&mut self, requests: &[Request]) -> Result<(), Error> {
        if self.phase != Phase::Fighting {
            return Err(Error::Invalid("drops outside battle"));
        }
        let mut f = self.found;
        f.collect(self.stage()?.loot, requests)?;
        self.found = f;
        Ok(())
    }
    /// Explicit checkpoint for a replay starting just before results; never rolls fictitious deaths.
    pub fn restore_found(&mut self, found: Found) -> Result<(), Error> {
        if self.phase != Phase::Fighting {
            return Err(Error::Invalid("not in battle"));
        }
        self.found = found;
        Ok(())
    }
    pub fn confirm_exit(&mut self, yes: bool) -> Result<Option<Outcome>, Error> {
        if self.phase != Phase::Fighting {
            return Err(Error::Invalid("not in battle"));
        }
        if yes {
            self.abandoned = true;
        }
        Ok(yes.then_some(Outcome::Defeat))
    }

    /// Deliver entry into results (or explicitly invoke the Legacy writer again), not a HUD read.
    pub fn results(
        &mut self,
        outcome: Outcome,
        enemy_hp: i64,
        catalog: &Catalog,
        prior: &Formation,
    ) -> Result<Results, Error> {
        if self.phase != Phase::Fighting
            && !(self.phase == Phase::Results && self.mode == CompatMode::Legacy)
        {
            return Err(Error::Invalid("result unavailable or already consumed"));
        }
        if enemy_hp < 0 || (self.abandoned && outcome != Outcome::Defeat) {
            return Err(Error::Invalid("invalid result"));
        }
        let mut next = self.clone();
        let r = next.pay(outcome, enemy_hp, catalog, prior)?;
        *self = next;
        Ok(r)
    }
    fn pay(
        &mut self,
        outcome: Outcome,
        hp: i64,
        catalog: &Catalog,
        prior: &Formation,
    ) -> Result<Results, Error> {
        let win = outcome == Outcome::Victory;
        let stage = self.stage.as_mut().unwrap();
        let p = &mut self.profile;
        let before = p.levels();
        let account = p.level();
        let mut bonus = 0;
        let mut scene = None;
        self.repeat_left = p.settings.repeat.then_some(75);
        if win {
            match stage.selection {
                Selection::Story(g) if p.story == i64::from(g) => {
                    p.story += if matches!(g, 28 | 58) {
                        scene = story_scene(g);
                        3
                    } else {
                        1
                    };
                    bonus = 10;
                }
                Selection::Tower { set, route } => {
                    let f = &mut p.towers[usize::from(route - 1)];
                    if stage.pick <= 10 * set
                        && (self.mode == CompatMode::Legacy || *f == i64::from(stage.pick))
                    {
                        add(f, 1)?;
                        bonus = 10;
                    }
                    p.settings.repeat = false;
                }
                Selection::Gate(t) if p.gate == i64::from(t) => {
                    p.gate += 1;
                    bonus = 10;
                }
                Selection::Training(k @ 1..=12) => {
                    let f = &mut p.training[usize::from((k - 1) / 4)];
                    if *f == i64::from((k - 1) % 4 + 1) {
                        *f += 1;
                        bonus = 10;
                    }
                }
                Selection::Shadow(_) => {
                    self.card.as_ref().unwrap().series(p).tries = 3;
                    p.settings.repeat = false;
                    if stage.preview_first == 3 {
                        bonus = 100;
                        stage.preview_first = 1;
                    }
                }
                _ => (),
            }
            add(&mut p.account_xp, self.live_xp.into())?;
            for u in p.slots().into_iter().flatten() {
                add(&mut p.unit_xp[u.index()], self.live_xp.into())?;
            }
        } else {
            if self.mode == CompatMode::Legacy {
                self.live_xp = 0;
            }
            if matches!(stage.selection, Selection::Shadow(_)) {
                let b = self.card.as_ref().unwrap().series(p);
                b.hp = hp;
                if b.tries == 0 {
                    b.tries = 3;
                    p.settings.repeat = false;
                }
            }
        }
        let after = p.levels();
        let mut formation = prior.clone();
        if win {
            formation.rebuild(&p.party(catalog)?);
        }
        let earned_xp = if win { self.live_xp } else { 0 };
        let gems = if win {
            i64::from(self.found.gems) + bonus
        } else {
            0
        };
        let gold = if win { i64::from(self.found.gold) } else { 0 };
        add(&mut p.balances[0], gems)?;
        add(&mut p.balances[1], gold)?;
        let mut copy = None;
        if win || self.mode == CompatMode::Legacy {
            for (&kind, n) in stage.loot.kinds.iter().zip(self.found.chests) {
                if (1..=9).contains(&kind) {
                    add(&mut p.materials[usize::from(kind - 1)], i64::from(n))?;
                }
            }
            let kind = stage.loot.kinds[0];
            if (11..=38).contains(&kind)
                && (self.mode == CompatMode::Legacy || self.found.chests[0] > 0)
            {
                let j = usize::from(kind - 10);
                let id = if self.mode == CompatMode::Strict
                    && matches!(stage.selection, Selection::Shadow(_))
                {
                    self.card.as_ref().unwrap().featured
                } else {
                    UnitId::new(match j {
                        1..=7 => 36 * j,
                        8..=14 => 35 + 36 * (j - 8),
                        _ => 253 + j - 15,
                    })?
                };
                if p.copies[id.index()] < 20 {
                    p.copies[id.index()] += 1;
                    copy = Some(id);
                }
            }
        }
        if !p.settings.repeat {
            self.repeat_left = None;
        }
        self.phase = Phase::Results;
        self.after_scene = scene;
        Ok(Results {
            earned_xp,
            gems,
            gold,
            clear_bonus: bonus,
            items_visible: win,
            copy,
            secret00: win && stage.selection == Selection::Secret,
            after_scene: scene,
            account_levels: [account, p.level()],
            before,
            after,
            formation,
            save: p.emit(),
        })
    }
    fn retry(&mut self, manual: bool) -> Result<Option<SaveData>, Error> {
        if self.phase != Phase::Results {
            return Err(Error::Invalid("retry outside results"));
        }
        if self.mode == CompatMode::Strict {
            self.validate_front()?;
        }
        let s = self.stage.as_mut().unwrap();
        let strict = self.mode == CompatMode::Strict;
        let shadow = matches!(s.selection, Selection::Shadow(_));
        if shadow {
            let c = self.card.as_ref().unwrap();
            let b = c.series(&mut self.profile);
            if strict && b.tries < 1 {
                return Err(Error::Invalid("no shadow attempts"));
            }
            if manual || strict {
                add(&mut b.tries, -1)?;
            }
            if strict {
                let first = self.profile.copies[c.featured.index()] == -1;
                s.preview_first = if first { 3 } else { 1 };
            }
            s.loot = c.loot(s.preview_first == 3);
        }
        if strict {
            self.live_xp = s.xp;
        }
        let save = (strict && shadow).then(|| self.profile.emit());
        self.enter();
        Ok(save)
    }
    pub fn manual_retry(&mut self) -> Result<Option<SaveData>, Error> {
        self.retry(true)
    }
    pub fn repeat_tick(&mut self) -> Result<RepeatTick, Error> {
        match self.repeat_left {
            None => Ok(RepeatTick {
                retry: false,
                save: None,
            }),
            Some(1) => Ok(RepeatTick {
                retry: true,
                save: self.retry(false)?,
            }),
            Some(n) => {
                self.repeat_left = Some(n - 1);
                Ok(RepeatTick {
                    retry: false,
                    save: None,
                })
            }
        }
    }
    pub fn cancel_repeat(&mut self) {
        self.repeat_left = None;
        self.profile.settings.repeat = false;
    }
    pub fn navigation(&self, retry: bool, next: bool) -> Result<Navigation, Error> {
        let mode = self.stage()?.selection.mode();
        Ok(if retry {
            Navigation::Retry
        } else if let Some(s) = self.after_scene {
            Navigation::Scene(s)
        } else if mode == Mode::Secret {
            Navigation::Home
        } else if next {
            Navigation::Reselect(mode)
        } else {
            Navigation::Selector(mode)
        })
    }
}
