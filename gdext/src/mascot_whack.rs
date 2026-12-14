use crate::{reply, Result};
use chara_minigames::{
    arcade::{ArcadeState, Balances, Difficulty, Game},
    whack::{Draw, EndReason, HoleId, Input, MascotWhack, Occupant, Phase, RunState, SpawnSource},
};
use godot::prelude::*;
use std::{ops::RangeInclusive, time::SystemTime};

struct SplitMix64(u64);

impl SpawnSource for SplitMix64 {
    fn draw(&mut self, _: Draw, range: RangeInclusive<u8>) -> u8 {
        let width = u64::from(range.end() - range.start()) + 1;
        let threshold = width.wrapping_neg() % width;
        loop {
            self.0 = self.0.wrapping_add(0x9e3779b97f4a7c15);
            let mut z = self.0;
            z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
            z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
            z ^= z >> 31;
            // Drop the short bucket so every integer has the same number of preimages.
            if z >= threshold {
                return range.start() + (z % width) as u8;
            }
        }
    }
}

struct Run {
    game: MascotWhack,
    rng: SplitMix64,
    seed: i64,
    tick: i64,
    paid: Option<ArcadeState>,
}

impl Run {
    fn snapshot(&self) -> Result<VarDictionary> {
        let board = self.game.snapshot();
        let (state, reason) = match board.state {
            RunState::Preparing => ("preparing", None),
            RunState::Playing => ("playing", None),
            RunState::Finished(EndReason::OutOfLives) => ("finished", Some("out_of_lives")),
            RunState::Finished(EndReason::ConfirmedExit) => ("finished", Some("confirmed_exit")),
        };
        let difficulty = match board.preview.difficulty() {
            Difficulty::Easy => "easy",
            Difficulty::Hard => "hard",
        };
        let mut holes = Array::<VarDictionary>::new();
        for (i, hole) in board.holes.iter().enumerate() {
            let kind = match (hole.phase, hole.occupant) {
                (Phase::Waiting, _) => "empty",
                (_, Occupant::MascotA) => "mascot_a",
                (_, Occupant::MascotB) => "mascot_b",
                (_, Occupant::Duck) => "duck",
            };
            holes.push(
                &vdict! { "id" => i as i64 + 1, "kind" => kind, "ticks_left" => hole.ticks_left },
            );
        }
        let reward = board.preview.reward();
        let reward =
            vdict! { "bits" => i64::try_from(reward.bits)?, "gems" => i64::try_from(reward.gems)? };
        Ok(vdict! {
            "difficulty" => difficulty, "seed" => self.seed, "tick" => self.tick, "state" => state,
            "score" => i64::try_from(board.preview.score())?, "lives" => board.lives, "pace" => board.pace,
            "holes" => &holes, "finished" => reason.is_some(), "end_reason" => &reason.map_or_else(Variant::nil, |s| s.to_variant()),
            "reward" => &reward, "settled" => self.paid.is_some(),
        })
    }

    fn advance(&mut self, hits: &[i32], confirm_exit: bool) -> Result<VarDictionary> {
        let mut inputs = Vec::with_capacity(hits.len() + 1);
        let state = self.game.snapshot().state;
        if state == RunState::Preparing {
            inputs.push(Input::EnablePlay);
        }
        for &hit in hits {
            inputs.push(Input::Press(HoleId::try_from(i64::from(hit))?));
        }
        if confirm_exit {
            inputs.push(Input::ConfirmExit);
        }
        if !matches!(state, RunState::Finished(_)) {
            self.tick = self.tick.checked_add(1).ok_or("tick exceeds Godot int")?;
            self.game.step(&inputs, &mut self.rng);
        }
        Ok(vdict! { "snapshot" => &self.snapshot()? })
    }

    fn settle(&mut self, best_score: i64, bits: i64, gems: i64) -> Result<VarDictionary> {
        let board = self.game.snapshot();
        if !matches!(board.state, RunState::Finished(_)) {
            return Err("run not finished".into());
        }
        if self.paid.is_some() {
            return Err("result already settled".into());
        }
        let difficulty = board.preview.difficulty();
        let reward = board.preview.reward();
        // Reject unrepresentable Godot results before consuming the single ticket.
        for (balance, award) in [(bits, reward.bits), (gems, reward.gems)] {
            i64::try_from(i128::from(balance) + award).map_err(|_| "balance exceeds Godot int")?;
        }
        let mut arcade = ArcadeState::with_record(
            Game::MascotWhack,
            difficulty,
            best_score.into(),
            Balances {
                arcade_bits: bits.into(),
                gems: gems.into(),
                ..Balances::default()
            },
        );
        let save = self
            .game
            .take_result()
            .ok_or("no pending result")?
            .settle(&mut arcade);
        let result = vdict! {
            "best_score" => i64::try_from(arcade.record(Game::MascotWhack, difficulty))?,
            "new_record" => save.new_record.is_some(),
            "bits" => i64::try_from(save.balances.arcade_bits)?, "gems" => i64::try_from(save.balances.gems)?,
        };
        self.paid = Some(arcade);
        Ok(result)
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted, init)]
struct MascotWhackSession {
    run: Option<Run>,
}

impl MascotWhackSession {
    fn active(&mut self) -> Result<&mut Run> {
        self.run.as_mut().ok_or_else(|| "run not started".into())
    }
}

#[godot_api]
impl MascotWhackSession {
    #[func]
    fn start(&mut self, difficulty: GString, seed: i64) -> VarDictionary {
        let difficulty = match difficulty.to_string().as_str() {
            "easy" => Difficulty::Easy,
            "hard" => Difficulty::Hard,
            _ => return reply(Err("difficulty must be easy or hard".into())),
        };
        let seed = if seed > 0 {
            seed
        } else {
            SystemTime::now()
                .duration_since(SystemTime::UNIX_EPOCH)
                .map_or(1, |d| ((d.as_nanos() & i64::MAX as u128) as i64).max(1))
        };
        let mut rng = SplitMix64(seed as u64);
        let run = self.run.insert(Run {
            game: MascotWhack::new(difficulty, &mut rng),
            rng,
            seed,
            tick: 0,
            paid: None,
        });
        reply(run.snapshot().map(|s| vdict! { "snapshot" => &s }))
    }

    #[func]
    fn step(&mut self, hits: PackedInt32Array) -> VarDictionary {
        reply(
            self.active()
                .and_then(|r| r.advance(hits.as_slice(), false)),
        )
    }

    #[func]
    fn step_confirm_exit(&mut self, hits: PackedInt32Array) -> VarDictionary {
        reply(self.active().and_then(|r| r.advance(hits.as_slice(), true)))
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
    fn enter_home(&mut self) -> VarDictionary {
        reply((|| {
            let arcade = self.active()?.paid.as_mut().ok_or("result not settled")?;
            arcade.enter_home();
            let b = arcade.balances();
            Ok(vdict! { "bits" => i64::try_from(b.arcade_bits)?, "gems" => i64::try_from(b.gems)? })
        })())
    }
}
