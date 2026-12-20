use crate::{reply, Result};
use chara_minigames::{
    arcade::{ArcadeState, Balances, Difficulty, Game},
    dance::{
        Direction, Draw, EndReason, Event, Input, LemoYuniDance, NoteSource, Pad, Pulse,
        ResultEvent, Side,
    },
};
use godot::{classes::ClassDb, global, prelude::*};
use std::ops::RangeInclusive;

struct Notes(Gd<RefCounted>);

impl Notes {
    fn new(seed: i64) -> Result<Self> {
        // RandomNumberGenerator is not a generated class in the minimal bindings.
        let mut rng = ClassDb::singleton()
            .instantiate("RandomNumberGenerator")
            .try_to::<Gd<RefCounted>>()?;
        rng.try_call("set_seed", &[seed.to_variant()])?;
        Ok(Self(rng))
    }
}

impl NoteSource for Notes {
    fn draw(&mut self, _: Draw, range: RangeInclusive<u8>) -> u8 {
        self.0
            .call(
                "randi_range",
                &[range.start().to_variant(), range.end().to_variant()],
            )
            .to::<u8>()
    }
}

fn pad_view(pad: &Pad, n: usize) -> VarDictionary {
    let targets: PackedInt32Array = pad.targets[..n].iter().map(|&d| d as i32).collect();
    let marks: PackedInt32Array = pad.marks[..n].iter().map(|&m| m as i32).collect();
    vdict! { "targets" => &targets, "marks" => &marks, "cursor" => pad.cursor, "last" => pad.last.map_or(0, |d| d as u8) }
}

const PAY_FRAME: u8 = 37;
const STOP_FRAME: u8 = 44;

struct Run {
    game: LemoYuniDance,
    rng: Notes,
    seed: i64,
    tick: i64,
    cue_position: u8,
    result_frame: u8,
    paid: Option<ArcadeState>,
}

impl Run {
    fn snapshot(&self) -> Result<VarDictionary> {
        let b = self.game.snapshot();
        let state = match (b.ended, b.callback) {
            (Some(_), _) => "results",
            (_, Some(Pulse::ReadyFrame54)) => "preparing",
            (_, Some(Pulse::Demo)) => "demo",
            (_, Some(Pulse::Response)) => "response",
            (_, Some(Pulse::Interval)) => "interval",
            (None, None) => return Err("active dance has no callback".into()),
        };
        let reason = match b.ended {
            Some(EndReason::OutOfLives) => "out_of_lives".to_variant(),
            Some(EndReason::ConfirmedExit) => "confirmed_exit".to_variant(),
            None => Variant::nil(),
        };
        let difficulty = match b.preview.difficulty() {
            Difficulty::Easy => "easy",
            Difficulty::Hard => "hard",
        };
        let reward = b.preview.reward();
        let reward =
            vdict! { "bits" => i64::try_from(reward.bits)?, "gems" => i64::try_from(reward.gems)? };
        let n = usize::from(b.notes_per_side);
        Ok(vdict! {
            "difficulty" => difficulty, "seed" => self.seed, "tick" => self.tick, "state" => state,
            "score" => i64::try_from(b.preview.score())?, "lives" => b.lives, "round" => i64::try_from(b.round)?,
            "left" => &pad_view(&b.left, n), "right" => &pad_view(&b.right, n), "notes_per_side" => b.notes_per_side,
            "cue_position" => self.cue_position, "phase_left" => b.phase_left,
            "response_left" => b.response_left, "response_limit" => b.response_limit,
            "finished" => b.ended.is_some(), "end_reason" => &reason, "result_frame" => self.result_frame,
            "reward" => &reward, "settled" => self.paid.is_some(),
        })
    }

    fn board_reply(&self) -> Result<VarDictionary> {
        Ok(vdict! { "snapshot" => &self.snapshot()? })
    }

    fn observe(&mut self, events: Vec<Event>) {
        for e in events {
            match e {
                Event::Cue { position, .. } => self.cue_position = position,
                Event::Finished(_) => self.result_frame = 2,
                _ => (),
            }
        }
        if self.game.snapshot().callback != Some(Pulse::Demo) {
            self.cue_position = 0;
        }
    }

    fn step(&mut self) -> Result<VarDictionary> {
        if self.result_frame < STOP_FRAME {
            self.tick = self.tick.checked_add(1).ok_or("tick exceeds Godot int")?;
            if self.result_frame != 0 {
                self.result_frame += 1;
            } else if let Some(pulse) = self.game.snapshot().callback {
                // The notice starts at local frame 2; frame 54 opens the first demo.
                if pulse != Pulse::ReadyFrame54 || self.tick == 54 - 2 {
                    let events = self.game.pulse(pulse, &mut self.rng);
                    self.observe(events);
                }
            }
        }
        self.board_reply()
    }

    fn input(&mut self, input: Input) -> Result<VarDictionary> {
        let events = self.game.input(input);
        self.observe(events);
        self.board_reply()
    }

    fn settle(&mut self, best_score: i64, bits: i64, gems: i64) -> Result<VarDictionary> {
        if self.paid.is_some() {
            return Err("result already settled".into());
        }
        if self.result_frame != PAY_FRAME {
            return Err("settlement requires local results frame 37".into());
        }
        let preview = self.game.snapshot().preview;
        let reward = preview.reward();
        // Check the boundary before consuming the core's only pending result.
        for (balance, award) in [(bits, reward.bits), (gems, reward.gems)] {
            i64::try_from(i128::from(balance) + award).map_err(|_| "balance exceeds Godot int")?;
        }
        let difficulty = preview.difficulty();
        let mut arcade = ArcadeState::with_record(
            Game::LemoYuniDance,
            difficulty,
            best_score.into(),
            Balances {
                arcade_bits: bits.into(),
                gems: gems.into(),
                ..Balances::default()
            },
        );
        let Some(ResultEvent::Save(save)) = self.game.results_frame(self.result_frame, &mut arcade)
        else {
            return Err("no pending result".into());
        };
        let result = vdict! {
            "best_score" => i64::try_from(arcade.record(Game::LemoYuniDance, difficulty))?, "new_record" => save.new_record.is_some(),
            "bits" => i64::try_from(save.balances.arcade_bits)?, "gems" => i64::try_from(save.balances.gems)?,
        };
        self.paid = Some(arcade);
        Ok(result)
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct LemoYuniDanceSession {
    run: Option<Run>,
}

impl LemoYuniDanceSession {
    fn active(&mut self) -> Result<&mut Run> {
        self.run.as_mut().ok_or_else(|| "run not started".into())
    }
}

#[godot_api]
impl LemoYuniDanceSession {
    #[func]
    fn start(&mut self, difficulty: GString, seed: i64) -> VarDictionary {
        let difficulty = match difficulty.to_string().as_str() {
            "easy" => Difficulty::Easy,
            "hard" => Difficulty::Hard,
            _ => return reply(Err("difficulty must be easy or hard".into())),
        };
        let seed = if seed > 0 { seed } else { global::randi() + 1 };
        let mut rng = match Notes::new(seed) {
            Ok(rng) => rng,
            Err(error) => return reply(Err(error)),
        };
        let run = self.run.insert(Run {
            game: LemoYuniDance::new(difficulty, &mut rng),
            rng,
            seed,
            tick: 0,
            cue_position: 0,
            result_frame: 0,
            paid: None,
        });
        reply(run.board_reply())
    }

    #[func]
    fn press(&mut self, side: GString, direction: i64) -> VarDictionary {
        reply((|| {
            let side = match side.to_string().as_str() {
                "left" => Side::Left,
                "right" => Side::Right,
                _ => return Err("side must be left or right".into()),
            };
            self.active()?
                .input(Input::Press(side, Direction::try_from(direction)?))
        })())
    }

    #[func]
    fn confirm_exit(&mut self) -> VarDictionary {
        reply(self.active().and_then(|r| r.input(Input::ConfirmExit)))
    }

    #[func]
    fn step(&mut self) -> VarDictionary {
        reply(self.active().and_then(Run::step))
    }

    #[func]
    fn snapshot(&self) -> VarDictionary {
        match &self.run {
            Some(run) => run.snapshot().unwrap_or_else(|e| reply(Err(e))),
            None => reply(Err("run not started".into())),
        }
    }

    #[func]
    fn settle_into(&mut self, best_score: i64, bits: i64, gems: i64) -> VarDictionary {
        reply(self.active().and_then(|r| r.settle(best_score, bits, gems)))
    }

    #[func]
    fn retry(&mut self) -> VarDictionary {
        reply(self.active().and_then(|r| {
            if r.paid.is_none() || !r.game.retry(&mut r.rng) {
                return Err("retry requires a settled run".into());
            }
            r.paid = None;
            r.tick = 0;
            r.result_frame = 0;
            r.cue_position = 0;
            r.board_reply()
        }))
    }

    #[func]
    fn enter_home(&mut self) -> VarDictionary {
        reply((|| {
            let arcade = self.active()?.paid.as_mut().ok_or("result not settled")?;
            arcade.enter_home();
            let b = arcade.balances();
            Ok(vdict! { "bits" => i64::try_from(b.arcade_bits)?, "gems" => i64::try_from(b.gems)? })
        })())
    }
}
