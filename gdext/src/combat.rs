mod input;
mod view;

use crate::{reply, Result};
use chara_combat::*;
use godot::prelude::*;
use input::Samples;
use view::optional;

#[derive(Clone)]
struct Run {
    campaign: Campaign,
    compat: CompatMode,
    foreign: VarDictionary,
    catalog: Catalog,
    data: ModeCatalog,
    formation: Formation,
    battle: Option<Battle>,
    ram: PrepRam,
    prepared: Option<Prepared>,
    rng: SeededDraws,
    seed: i64,
    draws: usize,
    events: Vec<Request>,
    next_wave: bool,
    end: Option<Outcome>,
    abandoned: bool,
    home: bool,
}

impl Run {
    fn selectable(&self) -> Result<()> {
        if self.campaign.phase() == Phase::Fighting && !self.home {
            return Err("finish and settle the current attempt first".into());
        }
        Ok(())
    }

    fn card(&self) -> Result<()> {
        if self.home || self.campaign.phase() != Phase::Card {
            return Err("no selected card".into());
        }
        Ok(())
    }

    fn reset_attempt(&mut self) {
        self.battle = None;
        self.prepared = None;
        self.end = None;
        self.abandoned = false;
        self.events.clear();
        self.next_wave = false;
        self.draws = 0;
    }

    fn snapshot(&self) -> VarDictionary {
        let phase = if self.home {
            Phase::Menu
        } else {
            self.campaign.phase()
        };
        vdict! { "phase" => match phase { Phase::Menu => "menu", Phase::Card => "card", Phase::Fighting => "fighting", Phase::Results => "results", Phase::Fault(_) => "fault" },
        "compat" => if self.compat == CompatMode::Legacy { "legacy" } else { "strict" }, "seed" => self.seed,
        "fault_code" => &optional(if let Phase::Fault(code) = phase { Some(code) } else { None }),
        "profile" => &view::profile(&self.campaign.profile), "shadow_card" => &optional(self.campaign.shadow_card().map(|c| view::card(c,&self.campaign.profile))),
        "stage" => &optional(self.campaign.stage().ok().filter(|_| !self.home).map(view::stage)),
        "live_xp" => if self.home { 0 } else { self.campaign.live_xp() }, "found" => &view::found(self.found()),
        "repeat_left" => &optional(self.campaign.repeat_left().filter(|_| phase == Phase::Results)),
        "settled" => phase == Phase::Results, "outcome" => &optional(self.end.map(view::outcome)),
        "end_reason" => &optional(self.end.map(|o| if self.abandoned { "abandoned" } else { view::outcome(o) })),
        "next_wave" => self.next_wave, "events" => &view::events(&self.events), "draws" => self.draws as i64,
        "ram" => &view::ram(&self.ram), "prepared" => &optional(self.prepared.as_ref().map(view::prepared)),
        "battle" => &optional(self.battle.as_ref().map(|b| view::battle(b.snapshot()))) }
    }

    fn found(&self) -> Found {
        if self.battle.is_some() {
            self.campaign.found()
        } else {
            Found::default()
        }
    }

    fn response(&self) -> VarDictionary {
        vdict! { "snapshot" => &self.snapshot() }
    }

    fn save(&self, s: SaveData) -> VarDictionary {
        view::image(s, &self.foreign)
    }

    fn begin(&mut self, mut campaign: Campaign, retry: bool) -> Result<VarDictionary> {
        let save = if retry {
            campaign.manual_retry()?
        } else {
            campaign.start()?
        };
        self.install_attempt(campaign)?;
        Ok(self.with_save(save))
    }

    fn install_attempt(&mut self, c: Campaign) -> Result<()> {
        let b = c.new_battle(self.formation.clone(), &self.catalog)?;
        self.reset_attempt();
        self.battle = Some(b);
        self.campaign = c;
        Ok(())
    }

    fn with_save(&self, save: Option<SaveData>) -> VarDictionary {
        let mut d = self.response();
        d.set("save", &optional(save.map(|s| self.save(s))));
        d
    }

    fn prepare(&mut self, samples: &mut Samples) -> Result<()> {
        let mut c = self.campaign.clone();
        let b = self.battle.as_ref().ok_or("no battle")?;
        if b.snapshot().wave == b.snapshot().prepared_wave {
            return Err("wave already prepared".into());
        }
        let mut b = b.clone();
        let mut ram = self.ram.clone();
        let party = c.profile.party(&self.catalog)?;
        match c.setup_wave(&mut b, &party, &self.data, samples, &mut ram) {
            Ok(prepared) => {
                samples.finish()?;
                self.prepared = Some(prepared);
                self.formation = b.snapshot().formation.clone();
                self.battle = Some(b);
            }
            Err(e @ Error::Preparation { .. }) if matches!(c.phase(), Phase::Fault(_)) => {
                // Only these measured Legacy faults commit partial RAM and the draws already made.
                samples.finish()?;
                self.ram = ram;
                self.campaign = c;
                self.prepared = None;
                self.rng = samples.rng.clone();
                self.draws = samples.count;
                self.events.clear();
                return Err(e.into());
            }
            Err(e) => return Err(e.into()),
        }
        self.ram = ram;
        self.campaign = c;
        self.events.clear();
        Ok(())
    }

    fn step(&mut self, name: &str, arg: &Variant, tape: &Variant) -> Result<VarDictionary> {
        if self.campaign.phase() != Phase::Fighting || self.home {
            return Err("no active attempt".into());
        }
        if self.end.is_some() && name != "complete" {
            return Err("battle ended".into());
        }
        let mut samples = Samples::new(&self.rng, tape)?;
        if name == "prepare" {
            if !arg.is_nil() {
                return Err("unexpected prepare argument".into());
            }
            self.prepare(&mut samples)?;
        } else {
            let event = input::event(name, arg)?;
            let mut b = self.battle.as_ref().ok_or("no battle")?.clone();
            let old = b.snapshot();
            if old.wave != old.prepared_wave {
                return Err("prepare the current wave first".into());
            }
            match event {
                Event::CloseWave | Event::AdvanceWave if !self.next_wave => {
                    return Err("no next wave requested".into())
                }
                Event::Complete if self.end.is_none() => return Err("no final outcome".into()),
                _ => (),
            }
            let events = b.deliver(event, &mut samples)?;
            samples.finish()?;
            self.campaign.collect(&events)?;
            let state = b.snapshot();
            self.campaign.profile.settings = state.settings;
            self.ram.lives = state.enemies.map(|e| e.life);
            if matches!(event, Event::AdvanceWave) {
                self.next_wave = false;
                self.prepared = None;
            }
            self.next_wave |= events.contains(&Request::NextWave);
            self.end = self.end.or(state.outcome);
            self.events = events;
            self.battle = Some(b);
        }
        self.rng = samples.rng;
        self.draws = samples.count;
        Ok(self.response())
    }

    fn results(&self, c: &mut Campaign) -> Result<Results> {
        if self.home || c.phase() != Phase::Fighting {
            return Err("result unavailable or already settled".into());
        }
        let outcome = self.end.ok_or("battle has not ended")?;
        let hp = self.battle.as_ref().ok_or("no battle")?.snapshot().enemies[0]
            .life
            .hp;
        Ok(c.results(outcome, hp, &self.catalog, &self.formation)?)
    }

    fn start(&mut self) -> Result<VarDictionary> {
        self.card()?;
        self.begin(self.campaign.clone(), false)
    }

    fn retry(&mut self) -> Result<VarDictionary> {
        if self.home {
            return Err("retry outside results".into());
        }
        self.begin(self.campaign.clone(), true)
    }

    fn repeat_tick(&mut self) -> Result<VarDictionary> {
        if self.home || self.campaign.phase() != Phase::Results {
            return Err("repeat tick outside results".into());
        }
        let mut c = self.campaign.clone();
        let tick = c.repeat_tick()?;
        if tick.retry {
            self.install_attempt(c)?;
        } else {
            self.campaign = c;
        }
        let mut d = self.with_save(tick.save);
        d.set("retry", tick.retry);
        Ok(d)
    }

    fn reset_series(&mut self) -> Result<VarDictionary> {
        self.card()?;
        let save = self.campaign.reset_series(&self.data)?;
        Ok(self.with_save(save))
    }

    fn settle_into(&mut self) -> Result<VarDictionary> {
        let mut c = self.campaign.clone();
        let result = self.results(&mut c)?;
        let mut d = view::reward(&result);
        d.set("save", &self.save(result.save));
        self.formation = result.formation;
        self.campaign = c;
        d.set("snapshot", &self.snapshot());
        Ok(d)
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct CombatSession {
    run: Option<Run>,
}

impl CombatSession {
    fn run(&self) -> Result<&Run> {
        self.run
            .as_ref()
            .ok_or_else(|| "session not initialized".into())
    }
    fn change(&mut self, f: impl FnOnce(&mut Run) -> Result<VarDictionary>) -> VarDictionary {
        let res = self
            .run
            .as_mut()
            .ok_or_else(|| "session not initialized".into())
            .and_then(f);
        Self::command_reply(res)
    }
    fn command_reply(res: Result<VarDictionary>) -> VarDictionary {
        if let Err(e) = &res {
            if let Some(Error::Preparation { code, phase }) = e.downcast_ref::<Error>() {
                return vdict! { "ok" => false, "error" => e.to_string(), "code" => *code, "at" => *phase };
            }
        }
        reply(res)
    }
}

#[godot_api]
impl CombatSession {
    #[func]
    fn initialize(
        &mut self,
        compat: Variant,
        image: Variant,
        units: Variant,
        seed: Variant,
        initial: Variant,
    ) -> VarDictionary {
        reply((|| {
            let compat = input::text(&compat)?.parse()?;
            let (profile, foreign) = input::profile(&image, &initial, compat)?;
            let catalog = input::catalog(&units)?;
            profile.party(&catalog)?;
            let seed = seed.try_to::<i64>()?;
            let r = Run {
                campaign: Campaign::new(profile, compat),
                compat,
                foreign,
                catalog,
                data: ModeCatalog::default(),
                formation: Formation::default(),
                battle: None,
                ram: PrepRam::default(),
                prepared: None,
                rng: SeededDraws::new(seed as u64),
                seed,
                draws: 0,
                events: vec![],
                next_wave: false,
                end: None,
                abandoned: false,
                home: true,
            };
            let d = r.response();
            self.run = Some(r);
            Ok(d)
        })())
    }

    #[func]
    fn snapshot(&self) -> VarDictionary {
        self.run()
            .map(Run::snapshot)
            .unwrap_or_else(|e| reply(Err(e)))
    }

    #[func]
    fn emit_save(&self) -> VarDictionary {
        reply(
            self.run()
                .map(|r| vdict! { "save" => &r.save(r.campaign.profile.emit()) }),
        )
    }

    #[func]
    fn load_units(&mut self, state: Variant, wallet: Variant) -> VarDictionary {
        self.change(|r| {
            if r.campaign.phase() == Phase::Fighting {
                return Err("cannot load units during an attempt".into());
            }
            let c = crate::units::live_state(&state)?;
            let w = crate::units::wallet(&wallet)?;
            r.campaign.profile.load_units(&c, w)?;
            Ok(r.response())
        })
    }

    #[func]
    fn preview_command(&self, name: Variant) -> VarDictionary {
        Self::command_reply((|| {
            let cmd = match crate::units::text(&name)?.as_str() {
                "settle_into" => Run::settle_into,
                "start" => Run::start,
                "retry" => Run::retry,
                "repeat_tick" => Run::repeat_tick,
                "reset_series" => Run::reset_series,
                _ => return Err("unsupported preview command".into()),
            };
            cmd(&mut self.run()?.clone())
        })())
    }

    #[func]
    fn select_stage(&mut self, kind: Variant, id: Variant, row: Variant) -> VarDictionary {
        self.change(|r| {
            r.selectable()?;
            let (sel, data) = input::selection(&kind, &id, &row)?;
            let mut c = r.campaign.clone();
            c.select(sel, &data)?;
            r.reset_attempt();
            r.campaign = c;
            r.data = data;
            r.home = false;
            Ok(r.response())
        })
    }

    #[func]
    fn illustration(&mut self, id: Variant, fight: Variant) -> VarDictionary {
        self.change(|r| {
            r.selectable()?;
            let entered = r.campaign.illustration(
                UnitId::try_from(id.try_to::<i64>()?)?,
                fight.try_to::<bool>()?,
            )?;
            if entered {
                r.reset_attempt();
                r.home = false;
            }
            let mut d = r.response();
            d.set("entered", entered);
            Ok(d)
        })
    }

    #[func]
    fn toggle_difficulty(&mut self) -> VarDictionary {
        self.change(|r| {
            r.card()?;
            r.campaign.toggle_difficulty(&r.data)?;
            Ok(r.response())
        })
    }

    #[func]
    fn reset_series(&mut self) -> VarDictionary {
        self.change(Run::reset_series)
    }

    #[func]
    fn rebuild_formation(&mut self) -> VarDictionary {
        self.change(|r| {
            r.selectable()?;
            r.formation.rebuild(&r.campaign.profile.party(&r.catalog)?);
            Ok(r.response())
        })
    }

    #[func]
    fn start(&mut self) -> VarDictionary {
        self.change(Run::start)
    }

    #[func]
    fn step(&mut self, event: Variant, arg: Variant, tape: Variant) -> VarDictionary {
        self.change(|r| r.step(&input::text(&event)?, &arg, &tape))
    }

    #[func]
    fn confirm_exit(&mut self, yes: Variant) -> VarDictionary {
        self.change(|r| {
            let b = r.battle.as_ref().ok_or("no battle")?;
            if r.end.is_some() || b.snapshot().prepared_wave == 0 {
                return Err("no prepared, unfinished battle".into());
            }
            if let Some(o) = r.campaign.confirm_exit(yes.try_to()?)? {
                r.end = Some(o);
                r.abandoned = true;
                r.events = vec![Request::End(o)];
                r.draws = 0;
            }
            Ok(r.response())
        })
    }

    #[func]
    fn preview(&self) -> VarDictionary {
        reply((|| {
            let r = self.run()?;
            let s = r
                .campaign
                .stage()
                .ok()
                .filter(|_| !r.home)
                .ok_or("no selected stage")?;
            let reward = if r.end.is_some() && r.campaign.phase() == Phase::Fighting {
                Some(view::reward(&r.results(&mut r.campaign.clone())?))
            } else {
                None
            };
            Ok(
                vdict! { "stage" => &view::stage(s), "live_xp" => r.campaign.live_xp(), "found" => &view::found(r.found()), "reward" => &optional(reward) },
            )
        })())
    }

    #[func]
    fn settle_into(&mut self) -> VarDictionary {
        self.change(Run::settle_into)
    }

    #[func]
    fn retry(&mut self) -> VarDictionary {
        self.change(Run::retry)
    }

    #[func]
    fn repeat_tick(&mut self) -> VarDictionary {
        self.change(Run::repeat_tick)
    }

    #[func]
    fn cancel_repeat(&mut self) -> VarDictionary {
        self.change(|r| {
            if r.home || r.campaign.phase() != Phase::Results {
                return Err("cancel outside results".into());
            }
            r.campaign.cancel_repeat();
            Ok(r.response())
        })
    }

    #[func]
    fn enter_home(&mut self) -> VarDictionary {
        self.change(|r| {
            r.selectable()?;
            r.campaign.profile.enter_home();
            r.reset_attempt();
            r.home = true;
            Ok(r.response())
        })
    }
}
