use crate::{arcade, arcade::mode, reply, Result};
use chara_minigames::{
    arcade::{ArcadeState, Difficulty, Game, ResultEvent},
    memory::{
        face_bank, EndReason, Event, Input, MemoryMatch, Pulse, ReplayDeal, SlotId, SLOT_COUNT,
    },
};
use godot::prelude::*;
use std::num::NonZeroU64;

fn integers<T: TryFrom<i64>>(value: Variant) -> Result<Vec<T>> {
    let narrow = |n| T::try_from(n).map_err(|_| format!("replay integer out of range: {n}").into());
    if value.get_type() == VariantType::PACKED_INT32_ARRAY {
        value
            .try_to::<PackedInt32Array>()?
            .as_slice()
            .iter()
            .map(|&n| narrow(i64::from(n)))
            .collect()
    } else {
        value
            .try_to::<AnyArray>()?
            .iter_shared()
            .map(|v| narrow(v.try_to::<i64>()?))
            .collect()
    }
}

fn replay(dict: VarDictionary) -> Result<Option<ReplayDeal>> {
    if dict.is_empty() {
        return Ok(None);
    }
    for (key, _) in dict.iter_shared() {
        let name = if key.get_type() == VariantType::STRING_NAME {
            key.try_to::<StringName>()?.to_string()
        } else {
            key.try_to::<GString>()?.to_string()
        };
        if !matches!(
            name.as_str(),
            "hard_bank" | "faces" | "destinations" | "keys"
        ) {
            return Err(format!("unknown replay field: {key}").into());
        }
    }
    let faces = integers(dict.get("faces").ok_or("replay requires faces")?)?;
    let destinations = integers(
        dict.get("destinations")
            .ok_or("replay requires destinations")?,
    )?;
    let keys = dict
        .get("keys")
        .map(|v| -> Result<_> {
            integers(v)?
                .try_into()
                .map_err(|_| "replay requires 18 keys".into())
        })
        .transpose()?;
    Ok(Some(ReplayDeal {
        hard_bank: dict
            .get("hard_bank")
            .map(|v| v.try_to::<u8>())
            .transpose()?,
        faces,
        destinations,
        keys,
    }))
}

struct Run {
    game: MemoryMatch,
    seed: i64,
    revealed: [bool; SLOT_COUNT],
    displayed: [u16; SLOT_COUNT],
    result_frame: u8,
    settled: bool,
}

impl Run {
    fn reset_covers(&mut self) {
        self.revealed.fill(false);
        let requested = &self.game.snapshot().deal.requested;
        self.displayed[..requested.len()].copy_from_slice(requested);
    }

    fn observe(&mut self, events: Vec<Event>) {
        for event in events {
            match event {
                Event::Redealt => self.reset_covers(),
                Event::Open(n) => self.revealed[usize::from(n - 1)] = true,
                Event::Close(n) => self.revealed[usize::from(n - 1)] = false,
                Event::Picked { slot, key } => {
                    let i = usize::from(slot - 1);
                    self.revealed[i] = true;
                    self.displayed[i] = key;
                }
                Event::Finished(_) if self.result_frame == 0 => self.result_frame = 2,
                _ => (),
            }
        }
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct MemoryMatchSession {
    run: Option<Run>,
    arcade: ArcadeState,
}

impl MemoryMatchSession {
    fn active(&mut self) -> Result<&mut Run> {
        self.run.as_mut().ok_or_else(|| "run not started".into())
    }

    fn wallet_view(&self) -> Result<VarDictionary> {
        arcade::wallet(&self.arcade, Game::MemoryMatch)
    }

    fn view(&self) -> Result<VarDictionary> {
        let run = self.run.as_ref().ok_or("run not started")?;
        let b = run.game.snapshot();
        let cb = b.callbacks;
        let callbacks = vdict! { "ready" => cb.ready, "preview" => cb.preview, "clock" => cb.clock,
        "check" => cb.check, "stage_interval" => cb.stage_interval, "loss" => cb.loss };
        let mut cards = Array::<VarDictionary>::new();
        for (i, &requested) in b.deal.requested.iter().enumerate() {
            cards.push(&vdict! { "index" => i as i64, "face_id" => b.deal.keys[i], "requested_id" => requested,
                "display_id" => run.displayed[i], "revealed" => run.revealed[i], "matched" => b.marked[i] });
        }
        let index = |slot: Option<SlotId>| slot.map_or(-1, |s| i64::from(s.number()) - 1);
        let reason = b.ended.map(|e| match e {
            EndReason::OutOfLives => "out_of_lives",
            EndReason::ConfirmedExit => "confirmed_exit",
        });
        let reward = b.preview.reward();
        let reward =
            vdict! { "bits" => i64::try_from(reward.bits)?, "gems" => i64::try_from(reward.gems)? };
        Ok(vdict! {
            "difficulty" => if b.preview.difficulty() == Difficulty::Easy { "easy" } else { "hard" }, "seed" => run.seed,
            "stage" => i64::try_from(b.stage)?, "layout" => b.deal.layout, "hard_bank" => &b.deal.hard_bank.map_or_else(Variant::nil, |v| v.to_variant()),
            "card_count" => cards.len() as i64, "cards" => &cards,
            "callbacks" => &callbacks, "exit_dialog" => b.exit_dialog,
            "preview_enabled" => b.preview_enabled, "pick_enabled" => b.pick_enabled, "first" => index(b.first), "second" => index(b.second),
            "last_accepted" => index(b.last_accepted), "pending_match" => b.pending_match, "credited_pairs" => b.credited_pairs,
            "lives" => b.lives, "score" => i64::try_from(b.preview.score())?, "time_left" => b.time_left, "time_limit" => b.deal.time_limit,
            "phase_left" => b.phase_left, "last_time_bonus" => b.last_time_bonus, "bar_scale" => &b.bar_scale.map_or_else(Variant::nil, |v| v.to_variant()),
            "finished" => b.ended.is_some(), "end_reason" => &reason.map_or_else(Variant::nil, |s| s.to_variant()),
            "result_frame" => run.result_frame, "settled" => run.settled, "reward" => &reward, "wallet" => &self.wallet_view()?,
        })
    }

    fn board_reply(&self) -> Result<VarDictionary> {
        Ok(vdict! { "snapshot" => &self.view()? })
    }

    fn input(&mut self, input: Input) -> Result<VarDictionary> {
        let run = self.active()?;
        let events = run.game.input(input);
        run.observe(events);
        self.board_reply()
    }
}

#[godot_api]
impl MemoryMatchSession {
    #[func]
    fn start(
        &mut self,
        difficulty: GString,
        #[opt(default = 472)] seed: i64,
        #[opt(default = 1)] stage: i64,
    ) -> VarDictionary {
        self.start_with_deal(difficulty, seed, stage, VarDictionary::new())
    }

    #[func]
    fn start_with_deal(
        &mut self,
        difficulty: GString,
        seed: i64,
        stage: i64,
        deal: VarDictionary,
    ) -> VarDictionary {
        reply((|| {
            let stage = NonZeroU64::new(u64::try_from(stage)?).ok_or("stage must be positive")?;
            let game = MemoryMatch::at_stage(
                mode(&difficulty)?,
                stage,
                seed as u64,
                replay(deal)?.as_ref(),
            )?;
            self.run
                .insert(Run {
                    game,
                    seed,
                    revealed: [false; SLOT_COUNT],
                    displayed: [0; SLOT_COUNT],
                    result_frame: 0,
                    settled: false,
                })
                .reset_covers();
            self.board_reply()
        })())
    }

    #[func]
    fn bank_faces(&self, difficulty: GString, #[opt(default = 0)] bank: i64) -> VarDictionary {
        reply((|| {
            let faces = face_bank(
                mode(&difficulty)?,
                (bank != 0).then(|| u8::try_from(bank)).transpose()?,
            )?;
            let faces: PackedInt32Array = faces.into_iter().map(i32::from).collect();
            Ok(vdict! { "faces" => &faces })
        })())
    }

    #[func]
    fn press(&mut self, index: i64) -> VarDictionary {
        reply((|| {
            if !(0..self.active()?.game.snapshot().deal.requested.len() as i64).contains(&index) {
                return Err("card index outside active board".into());
            }
            self.input(Input::Press(SlotId::try_from(index + 1)?))
        })())
    }

    #[func]
    fn open_exit(&mut self) -> VarDictionary {
        reply(self.input(Input::OpenExit))
    }
    #[func]
    fn dismiss_exit(&mut self) -> VarDictionary {
        reply(self.input(Input::DismissExit))
    }
    #[func]
    fn confirm_exit(&mut self) -> VarDictionary {
        reply(self.input(Input::ConfirmExit))
    }

    #[func]
    fn pulse(&mut self, name: GString) -> VarDictionary {
        self.pulse_with_deal(name, VarDictionary::new())
    }

    #[func]
    fn pulse_with_deal(&mut self, name: GString, deal: VarDictionary) -> VarDictionary {
        reply((|| {
            let pulse = match name.to_string().as_str() {
                "ready" => Pulse::ReadyFrame54,
                "preview" => Pulse::Preview,
                "clock" => Pulse::Clock,
                "check" => Pulse::Check,
                "stage_interval" => Pulse::StageInterval,
                "loss" => Pulse::Loss,
                _ => return Err(format!("unknown pulse: {name}").into()),
            };
            let run = self.active()?;
            i64::try_from(run.game.snapshot().stage_after(pulse)?)
                .map_err(|_| "next stage exceeds Godot int")?;
            let events = run.game.pulse(pulse, replay(deal)?.as_ref())?;
            run.observe(events);
            self.board_reply()
        })())
    }

    #[func]
    fn snapshot(&self) -> VarDictionary {
        self.view().unwrap_or_else(|e| reply(Err(e)))
    }

    #[func]
    fn wallet(&self) -> VarDictionary {
        reply(self.wallet_view())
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
            let b = self.arcade.balances();
            let reward = run.game.snapshot().preview.reward();
            for total in [b.arcade_bits + reward.bits, b.gems + reward.gems] {
                i64::try_from(total).map_err(|_| "balance exceeds Godot int")?;
            }
            let Some(ResultEvent::Save(save)) = run.game.results_frame(37, &mut self.arcade) else {
                return Err("no pending result".into());
            };
            run.settled = true;
            Ok(vdict! { "new_record" => save.new_record.is_some(), "snapshot" => &self.view()? })
        })())
    }

    #[func]
    fn retry(&mut self) -> VarDictionary {
        self.retry_with_deal(VarDictionary::new())
    }

    #[func]
    fn retry_with_deal(&mut self, deal: VarDictionary) -> VarDictionary {
        reply((|| {
            let run = self.active()?;
            if !run.settled || !run.game.retry(replay(deal)?.as_ref())? {
                return Err("retry requires a settled run".into());
            }
            run.reset_covers();
            run.settled = false;
            run.result_frame = 0;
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
            self.wallet_view()
        })())
    }
}
