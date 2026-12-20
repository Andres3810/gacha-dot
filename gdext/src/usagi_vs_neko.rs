use crate::{arcade, reply, Result};
use chara_minigames::{
    arcade::{ArcadeState, Difficulty, Game, ResultEvent},
    usagi::{
        Clip, Draw, EndReason, Event, Input, LocalRng, Message, Popup, Pose, Pulse, Quality, Query,
        Side, Source, Target, Twips, UsagiVsNeko,
    },
};
use godot::prelude::*;
use std::{ops::RangeInclusive, vec::IntoIter};

struct Samples {
    rng: LocalRng,
    prefix: IntoIter<i64>,
}

impl Source for Samples {
    fn sample(&mut self, usage: Draw, range: RangeInclusive<u16>) -> u64 {
        let seeded = self.rng.sample(usage, range);
        self.prefix.next().map_or(seeded, |word| word as u64)
    }
}

fn side(s: Option<Side>) -> &'static str {
    match s {
        Some(Side::Left) => "left",
        Some(Side::Right) => "right",
        None => "none",
    }
}

fn nullable<T: ToGodot>(value: Option<T>) -> Variant {
    value.map_or_else(Variant::nil, |v| v.to_variant())
}

struct Run {
    game: UsagiVsNeko<Samples>,
    seed: i64,
    tick: i64,
    popup_frame: u8,
    result_frame: u8,
    settled: bool,
    last_shot: Option<(i64, Vec<u8>)>,
}

impl Run {
    fn observe(&mut self, events: Vec<Event>) {
        let mut shot = None;
        for event in events {
            match event {
                Event::Shot => shot = Some(Vec::new()),
                Event::Hit { slot, .. } => shot.as_mut().expect("Hit follows Shot").push(slot),
                Event::StartPopup => {
                    self.popup_frame = 3;
                    self.game.pulse(Pulse::PopupFrame3);
                }
                Event::Finished(_) if self.result_frame == 0 => self.result_frame = 2,
                _ => (),
            }
        }
        if let Some(hits) = shot {
            self.last_shot = Some((self.tick, hits));
        }
    }

    fn pulse(&mut self, name: &str) -> Result<()> {
        let b = self.game.snapshot();
        let pulse = match name {
            "ready" => Pulse::ReadyFrame54,
            "tick" => {
                if b.tick_registered && b.play_enabled {
                    self.tick = self.tick.checked_add(1).ok_or("tick exceeds Godot int")?;
                }
                Pulse::Tick
            }
            "popup" if b.popup == Popup::Idle => return Ok(()),
            "popup" => {
                self.popup_frame += 1;
                match self.popup_frame {
                    37 => Pulse::PopupFrame37,
                    51 => {
                        self.popup_frame = 2;
                        Pulse::PopupFrame51
                    }
                    _ => return Ok(()),
                }
            }
            _ => return Err(format!("unknown pulse: {name}").into()),
        };
        let events = self.game.pulse(pulse);
        self.observe(events);
        Ok(())
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct UsagiVsNekoSession {
    run: Option<Run>,
    arcade: ArcadeState,
}

impl UsagiVsNekoSession {
    fn active(&mut self) -> Result<&mut Run> {
        self.run.as_mut().ok_or_else(|| "run not started".into())
    }

    fn view(&self) -> Result<VarDictionary> {
        let r = self.run.as_ref().ok_or("run not started")?;
        let b = r.game.snapshot();
        let mut runners = Array::<VarDictionary>::new();
        for (i, runner) in b.runners.iter().enumerate() {
            let pose = match runner.pose {
                Pose::Run => "run",
                Pose::Death => "death",
                Pose::Respawn => "respawn",
                Pose::Spawn => "spawn",
            };
            let c = runner.clip;
            runners.push(&vdict! { "slot" => i as i64 + 1, "world_x" => runner.world_x,
                "x" => c.x.pixels(), "y" => c.y.pixels(), "visible" => c.visible, "mirrored" => c.mirrored,
                "has_geometry" => c.has_geometry, "pose" => pose, "heading" => side(runner.heading),
                "spawn_left" => runner.spawn_left, "leg_left" => runner.leg_left, "death_left" => runner.death_left,
                "still_left" => runner.still_left, "marker_visible" => runner.marker_visible, "marker_x" => &nullable(runner.marker_x) });
        }
        let mut chat = Array::<VarDictionary>::new();
        for row in b.chat {
            let (kind, id) = match row.message {
                Message::Intro(n) => ("intro", n),
                Message::Roll(n) => ("roll", n),
            };
            chat.push(&vdict! { "kind" => kind, "id" => id, "icon" => row.icon });
        }
        let shot = r.last_shot.as_ref().map(|(tick, hits)| {
            let slots: PackedInt32Array = hits.iter().copied().map(i32::from).collect();
            vdict! { "tick" => *tick, "hits" => &slots }
        });
        let reason = b.ended.map(|e| match e {
            EndReason::OutOfLives => "out_of_lives",
            EndReason::ConfirmedExit => "confirmed_exit",
        });
        let reward = b.preview.reward();
        let reward =
            vdict! { "bits" => i64::try_from(reward.bits)?, "gems" => i64::try_from(reward.gems)? };
        Ok(vdict! {
            "difficulty" => if b.preview.difficulty() == Difficulty::Easy { "easy" } else { "hard" },
            "quality" => if b.quality == Quality::Low { "LOW" } else { "MEDIUM" }, "seed" => r.seed, "tick" => r.tick,
            "ready_pending" => b.ready_pending, "play_enabled" => b.play_enabled, "tick_registered" => b.tick_registered,
            "lives" => b.lives, "score" => i64::try_from(b.preview.score())?, "ammo" => b.ammo, "shot_wait" => b.shot_wait,
            "last_shot" => &nullable(shot), "reload_left" => b.reload_left, "reload_visible" => b.reload_visible, "reload_scale" => &nullable(b.reload_scale),
            "boost_left" => b.boost_left, "boost_bar" => &nullable(b.boost_bar), "pan" => side(b.pan), "back_x" => b.back.pixels(),
            "ground_x" => b.ground.pixels(), "front_x" => b.front.pixels(), "camera_x" => b.camera_x, "camera_marker_x" => &nullable(b.camera_marker_x),
            "runners" => &runners, "chat" => &chat, "chat_left" => b.chat_left, "threat" => b.threat, "threat_scale" => b.threat_scale,
            "popup_frame" => r.popup_frame, "exit_dialog" => b.exit_dialog, "finished" => b.ended.is_some(), "end_reason" => &nullable(reason),
            "result_frame" => r.result_frame, "settled" => r.settled, "reward" => &reward, "wallet" => &arcade::wallet(&self.arcade, Game::UsagiVsNeko)?,
        })
    }

    fn board_reply(&self) -> Result<VarDictionary> {
        Ok(vdict! { "snapshot" => &self.view()? })
    }
}

#[godot_api]
impl UsagiVsNekoSession {
    #[func]
    fn start(
        &mut self,
        difficulty: GString,
        quality: GString,
        #[opt(default = 472)] seed: i64,
    ) -> VarDictionary {
        self.start_with_tape(difficulty, quality, seed, PackedInt64Array::new())
    }

    #[func]
    fn start_with_tape(
        &mut self,
        difficulty: GString,
        quality: GString,
        seed: i64,
        words: PackedInt64Array,
    ) -> VarDictionary {
        reply((|| {
            let difficulty = arcade::mode(&difficulty)?;
            let quality = match quality.to_string().as_str() {
                "LOW" => Quality::Low,
                "MEDIUM" => Quality::Medium,
                _ => return Err("quality must be LOW or MEDIUM".into()),
            };
            let source = Samples {
                rng: LocalRng::new(seed as u64),
                prefix: words.as_slice().to_vec().into_iter(),
            };
            self.run = Some(Run {
                game: UsagiVsNeko::with_source(difficulty, quality, source),
                seed,
                tick: 0,
                popup_frame: 2,
                result_frame: 0,
                settled: false,
                last_shot: None,
            });
            self.board_reply()
        })())
    }

    #[func]
    fn input(&mut self, action: GString) -> VarDictionary {
        reply((|| {
            let event = match action.to_string().as_str() {
                "key_left" => Input::KeyDown(Side::Left),
                "key_right" => Input::KeyDown(Side::Right),
                "release_left" => Input::KeyUp(Side::Left),
                "release_right" => Input::KeyUp(Side::Right),
                "zone_left" => Input::ZoneEnter(Side::Left),
                "zone_right" => Input::ZoneEnter(Side::Right),
                "release_zone" => Input::ZoneLeaveOrRelease,
                "boost" => Input::Boost,
                "fire" => Input::Fire,
                "reload" => Input::Reload,
                "open_exit" => Input::OpenExit,
                "dismiss_exit" => Input::DismissExit,
                "confirm_exit" => Input::ConfirmExit,
                _ => return Err(format!("unknown input: {action}").into()),
            };
            let run = self.active()?;
            let events = run.game.input(event);
            run.observe(events);
            self.board_reply()
        })())
    }

    #[func]
    fn pulse(&mut self, name: GString) -> VarDictionary {
        reply((|| {
            self.active()?.pulse(&name.to_string())?;
            self.board_reply()
        })())
    }

    #[func]
    fn snapshot(&self) -> VarDictionary {
        self.view().unwrap_or_else(|e| reply(Err(e)))
    }

    #[func]
    fn probe_aim(
        &self,
        x_twips: i64,
        y_twips: i64,
        mirrored: bool,
        visible: bool,
        has_geometry: bool,
    ) -> VarDictionary {
        reply((|| {
            let b = self.run.as_ref().ok_or("run not started")?.game.snapshot();
            let query = Query {
                slot: 1,
                target: Target::Aim,
                quality: b.quality,
                ground: b.ground,
                world_x: 0,
                clip: Clip {
                    x: Twips(x_twips),
                    y: Twips(y_twips),
                    mirrored,
                    visible,
                    has_geometry,
                },
            };
            Ok(vdict! { "hit" => query.intersects() })
        })())
    }

    #[func]
    fn wallet(&self) -> VarDictionary {
        reply(arcade::wallet(&self.arcade, Game::UsagiVsNeko))
    }

    #[func]
    fn load_arcade(&mut self, mainstring: GString, ostring: GString) -> VarDictionary {
        if self.run.is_some() {
            return reply(Err("load arcade before starting a run".into()));
        }
        self.arcade =
            ArcadeState::from_loaded_tokens(&mainstring.to_string(), &ostring.to_string());
        self.wallet()
    }

    #[func]
    fn advance_results(&mut self) -> VarDictionary {
        reply((|| {
            let run = self.active()?;
            if run.result_frame == 0 {
                return Err("run not finished".into());
            }
            run.result_frame = (run.result_frame + 1).min(44);
            self.board_reply()
        })())
    }

    #[func]
    fn settle_into(&mut self) -> VarDictionary {
        reply((|| {
            let run = self.run.as_mut().ok_or("run not started")?;
            if run.result_frame != 37 || run.settled {
                return Err("settlement requires unpaid results frame 37".into());
            }
            let balances = self.arcade.balances();
            let reward = run.game.snapshot().preview.reward();
            for n in [
                balances.arcade_bits + reward.bits,
                balances.gems + reward.gems,
            ] {
                i64::try_from(n).map_err(|_| "balance exceeds Godot int")?;
            }
            let Some(ResultEvent::Save(save)) = run.game.results_frame(37, &mut self.arcade) else {
                return Err("no pending result".into());
            };
            run.settled = true;
            Ok(vdict! { "snapshot" => &self.view()?, "new_record" => save.new_record.is_some() })
        })())
    }

    #[func]
    fn retry(&mut self) -> VarDictionary {
        reply((|| {
            let r = self.active()?;
            if !r.settled || !r.game.retry() {
                return Err("retry requires a settled run".into());
            }
            r.tick = 0;
            r.popup_frame = 2;
            r.result_frame = 0;
            r.settled = false;
            r.last_shot = None;
            self.board_reply()
        })())
    }

    #[func]
    fn enter_home(&mut self) -> VarDictionary {
        reply((|| {
            if !self.active()?.settled {
                return Err("result not settled".into());
            }
            self.arcade.enter_home();
            self.run = None;
            arcade::wallet(&self.arcade, Game::UsagiVsNeko)
        })())
    }
}
