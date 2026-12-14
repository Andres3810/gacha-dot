use super::*;

#[test]
fn eight_tariffs_and_independent_record_addresses() {
    use Difficulty::*;
    use Game::*;
    let fifths = [0, 0, 1, 1, 2, 3, 4];
    let tenths = [0, 0, 0, 0, 1, 1, 2];
    let twentieths = [0, 0, 0, 0, 0, 0, 1];
    for (game, d, token, multiplier, gems) in [
        (LemoYuniDance, Easy, 136, 3, tenths),
        (LemoYuniDance, Hard, 146, 4, fifths),
        (MascotWhack, Easy, 137, 1, twentieths),
        (MascotWhack, Hard, 147, 2, twentieths),
        (UsagiVsNeko, Easy, 138, 3, fifths),
        (UsagiVsNeko, Hard, 148, 5, fifths),
        (MemoryMatch, Easy, 139, 3, tenths),
        (MemoryMatch, Hard, 149, 4, fifths),
    ] {
        for (score, gems) in [0, 4, 5, 9, 10, 19, 20].into_iter().zip(gems) {
            let preview = Preview::at_score(game, d, score);
            let bits = i128::from(score) * multiplier;
            assert_eq!(preview.reward(), Reward { bits, gems });
            let mut state = ArcadeState::default();
            let save = PendingResult::from_final_preview(preview).settle(&mut state);
            assert_eq!(save.new_record, (score > 0).then_some((token, score)));
            assert_eq!(
                (state.balances().arcade_bits, state.balances().gems),
                (bits, gems)
            );
        }
    }
}

#[test]
fn settlement_does_not_narrow_to_load_width_or_overflow_the_tariff() {
    let mut state = ArcadeState::from_loaded_tokens("", "2147483647|0|0|2147483647");
    let preview = Preview::at_score(Game::UsagiVsNeko, Difficulty::Hard, u64::MAX);
    let save = PendingResult::from_final_preview(preview).settle(&mut state);
    assert_eq!(save.new_record, Some((148, u64::MAX)));
    assert_eq!(
        save.balances.arcade_bits,
        i128::from(i32::MAX) + 5 * i128::from(u64::MAX)
    );
    assert_eq!(
        state.record(Game::UsagiVsNeko, Difficulty::Hard),
        i128::from(u64::MAX)
    );
}

#[test]
fn only_home_clamps_all_four_signed_balances_individually() {
    let mut state = ArcadeState::from_loaded_tokens(&["-2"; 475].join("|"), "-1|105000000|-50|234");
    let save = PendingResult::from_final_preview(Preview::at_score(
        Game::MemoryMatch,
        Difficulty::Easy,
        0,
    ))
    .settle(&mut state);
    assert_eq!(save.new_record, Some((139, 0)));
    state.enter_home();
    assert_eq!(
        state.balances(),
        Balances {
            gems: 0,
            gold: 99_999_999,
            gacha_tickets: 0,
            arcade_bits: 234
        }
    );
    assert_eq!(
        save.balances,
        Balances {
            gems: -1,
            gold: 105_000_000,
            gacha_tickets: -50,
            arcade_bits: 234
        }
    );
    assert_eq!(state.record(Game::MemoryMatch, Difficulty::Hard), -2);
}

#[test]
fn load_converts_only_arcade_tokens_to_signed_int32() {
    let mut main = ["opaque"; 148];
    main[137] = "4294967297";
    main[147] = "0xFFFFFFFF";
    let state = ArcadeState::from_loaded_tokens(&main.join("|"), "-7.9||broken|2147483648");
    assert_eq!(
        state.balances(),
        Balances {
            gems: -7,
            gold: 0,
            gacha_tickets: 0,
            arcade_bits: -2147483648
        }
    );
    assert_eq!(state.record(Game::MascotWhack, Difficulty::Easy), 1);
    assert_eq!(state.record(Game::MascotWhack, Difficulty::Hard), -1);
    assert_eq!(state.record(Game::MemoryMatch, Difficulty::Hard), 0);
}
