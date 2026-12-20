use crate::Result;
use chara_minigames::arcade::{ArcadeState, Difficulty, Game};
use godot::prelude::*;

pub fn mode(name: &GString) -> Result<Difficulty> {
    match name.to_string().as_str() {
        "easy" => Ok(Difficulty::Easy),
        "hard" => Ok(Difficulty::Hard),
        _ => Err("difficulty must be easy or hard".into()),
    }
}

pub fn wallet(arcade: &ArcadeState, game: Game) -> Result<VarDictionary> {
    let b = arcade.balances();
    let record = |d| i64::try_from(arcade.record(game, d));
    let records =
        vdict! { "easy" => record(Difficulty::Easy)?, "hard" => record(Difficulty::Hard)? };
    Ok(
        vdict! { "records" => &records, "bits" => i64::try_from(b.arcade_bits)?, "gems" => i64::try_from(b.gems)?,
        "gold" => i64::try_from(b.gold)?, "tickets" => i64::try_from(b.gacha_tickets)? },
    )
}
