use super::*;
use crate::arcade::{Balances, Reward, SaveRequest};
use Difficulty::{Easy, Hard};
use Event::{Close, Open};
use Pulse::{Check, Clock, Loss, ReadyFrame54, StageInterval};

// Inject the permutations directly (§6). Only the published prefix of M16 is observed.
fn replay(bank: Option<u8>, prefix: &[u16], destinations: Vec<u8>) -> ReplayDeal {
    let d = if bank.is_some() { Hard } else { Easy };
    let mut faces = prefix.to_vec();
    faces.extend(
        face_bank(d, bank)
            .unwrap()
            .into_iter()
            .filter(|v| !prefix.contains(v)),
    );
    ReplayDeal {
        hard_bank: bank,
        faces,
        destinations,
        keys: None,
    }
}

fn a(d: Difficulty, n: u8) -> ReplayDeal {
    replay((d == Hard).then_some(7), &[], (1..=n).collect())
}

fn x() -> ReplayDeal {
    replay(None, &[252, 1, 2, 3], vec![3, 1, 4, 2, 5, 6, 7, 8])
}

fn entry(d: Difficulty, stage: u64, r: &ReplayDeal) -> MemoryMatch {
    let g = MemoryMatch::at_stage(d, NonZeroU64::new(stage).unwrap(), 472, Some(r)).unwrap();
    let b = g.snapshot();
    assert_eq!(
        (b.lives, b.preview.score(), b.stage, b.phase_left),
        (3, 0, stage, 60)
    );
    assert!(b.callbacks.ready && b.callbacks.preview && !b.preview_enabled && !b.pick_enabled);
    assert_eq!(b.marked, [false; SLOT_COUNT]);
    g
}

fn pulse(g: &mut MemoryMatch, p: Pulse) -> Vec<Event> {
    g.pulse(p, None).unwrap()
}

fn advance(g: &mut MemoryMatch, p: Pulse, count: u16) {
    for _ in 0..count {
        pulse(g, p);
    }
}

fn enable(g: &mut MemoryMatch) {
    if g.snapshot().callbacks.ready {
        pulse(g, ReadyFrame54);
    }
    advance(g, Pulse::Preview, 61);
    assert!(g.snapshot().pick_enabled && g.snapshot().callbacks.clock);
    assert_eq!(g.snapshot().time_left, g.snapshot().deal.time_limit);
}

fn play(d: Difficulty, stage: u64, n: u8) -> MemoryMatch {
    let mut g = entry(d, stage, &a(d, n));
    enable(&mut g);
    g
}

fn press(g: &mut MemoryMatch, n: u8) -> Vec<Event> {
    g.input(Input::Press(SlotId::try_from(i64::from(n)).unwrap()))
}

fn pick(g: &mut MemoryMatch, n: u8, key: u16) {
    assert_eq!(press(g, n), [Event::Picked { slot: n, key }]);
}

fn tick(g: &mut MemoryMatch) -> Vec<Event> {
    let mut events = pulse(g, Clock);
    events.extend(pulse(g, Check));
    events
}

fn pairs(g: &mut MemoryMatch, count: u8) {
    for i in 0..count {
        let slot = 2 * i + 1;
        let key = g.snapshot().deal.keys[usize::from(slot - 1)];
        pick(g, slot, key);
        pick(g, slot + 1, key);
        assert!(tick(g).is_empty());
        assert!(tick(g).contains(&Event::PairCredited));
    }
}

fn exit(g: &mut MemoryMatch) {
    g.input(Input::OpenExit);
    assert!(g.snapshot().exit_dialog);
    assert_eq!(
        g.input(Input::ConfirmExit),
        [Event::Finished(EndReason::ConfirmedExit)]
    );
    assert_eq!(g.snapshot().lives, 0);
    assert!(!g.snapshot().exit_dialog);
}

fn redeal(g: &mut MemoryMatch, p: Pulse, r: &ReplayDeal) {
    let n = g.snapshot().phase_left;
    advance(g, p, u16::from(n - 1));
    assert_eq!(g.snapshot().phase_left, 1);
    assert_eq!(g.pulse(p, Some(r)).unwrap(), [Event::Redealt]);
    assert_eq!(g.snapshot().phase_left, 60);
    assert!(g.snapshot().callbacks.preview && !g.snapshot().callbacks.ready);
}

// Same economic assertions on every fixture (including ties, lower scores and zero).
fn settle(
    g: &mut MemoryMatch,
    score: u64,
    prior: i128,
    reward: (i128, i128),
    initial: (i128, i128),
) -> (ArcadeState, SaveRequest) {
    let preview = g.snapshot().preview;
    let (bits, gems) = reward;
    assert_eq!(
        (preview.score(), preview.reward()),
        (score, Reward { bits, gems })
    );
    let mode = preview.difficulty();
    let other = if mode == Hard { Easy } else { Hard };
    let token = Game::MemoryMatch.record_token(mode);
    let mut tokens = vec!["0".to_string(); 475];
    tokens[token] = prior.to_string();
    tokens[Game::MemoryMatch.record_token(other)] = "77".into();
    let mut state = ArcadeState::from_loaded_tokens(
        &tokens.join("|"),
        &format!("{}|31|47|{}", initial.1, initial.0),
    );
    let before = state.balances();
    assert_eq!(
        g.results_frame(3, &mut state),
        Some(ResultEvent::SoundRequested)
    );
    assert_eq!(g.results_frame(36, &mut state), None);
    assert_eq!(state.balances(), before);
    let Some(ResultEvent::Save(save)) = g.results_frame(37, &mut state) else {
        panic!("no save at 37")
    };
    let expected = Balances {
        arcade_bits: initial.0 + bits,
        gems: initial.1 + gems,
        gold: 31,
        gacha_tickets: 47,
    };
    assert_eq!(save.balances, expected);
    assert_eq!(
        save.new_record,
        (i128::from(score) > prior).then_some((token, score))
    );
    assert_eq!(g.snapshot().preview, preview);
    assert_eq!(g.results_frame(44, &mut state), Some(ResultEvent::Stopped));
    assert_eq!(g.results_frame(37, &mut state), None);
    assert_eq!(state.balances(), expected);
    assert_eq!(
        state.record(Game::MemoryMatch, mode),
        prior.max(score.into())
    );
    assert_eq!(state.record(Game::MemoryMatch, other), 77);
    (state, save)
}

fn exit_settle(g: &mut MemoryMatch, score: u64, prior: i128, reward: (i128, i128)) {
    exit(g);
    settle(g, score, prior, reward, (100, 7));
}

#[test]
fn m01_permutation_and_input_gates() {
    let mut g = entry(Easy, 1, &x());
    assert_eq!(g.snapshot().deal.requested, [252, 1, 252, 1, 2, 2, 3, 3]);
    assert!(press(&mut g, 1).is_empty());
    pulse(&mut g, Pulse::Preview);
    assert_eq!(g.snapshot().phase_left, 60);
    pulse(&mut g, ReadyFrame54);
    advance(&mut g, Pulse::Preview, 60);
    assert!(press(&mut g, 1).is_empty());
    assert_eq!(g.snapshot().first, None);
    pulse(&mut g, Pulse::Preview);
    pick(&mut g, 1, 252);
    assert!(press(&mut g, 1).is_empty());
    pick(&mut g, 3, 252);
    assert!(press(&mut g, 5).is_empty());
    assert_eq!(g.snapshot().last_accepted, Some(SlotId(3)));
    assert!(g.snapshot().marked[0] && g.snapshot().marked[2]);
    tick(&mut g);
    assert_eq!(g.snapshot().preview.score(), 0);
    assert_eq!(tick(&mut g), [Event::PairCredited]);
    assert!(press(&mut g, 3).is_empty());
    assert_eq!(
        (
            g.snapshot().credited_pairs,
            g.snapshot().time_left,
            g.snapshot().lives
        ),
        (1, 298, 3)
    );
    exit_settle(&mut g, 1, 0, (3, 0));
}

#[test]
fn m02_miss_resolves_only_on_check_13() {
    let mut g = play(Hard, 1, 12);
    pick(&mut g, 1, 217);
    pick(&mut g, 3, 218);
    assert!(press(&mut g, 2).is_empty());
    for _ in 1..=12 {
        assert!(tick(&mut g).is_empty());
    }
    assert_eq!(
        (g.snapshot().phase_left, g.snapshot().pick_enabled),
        (0, false)
    );
    assert!(press(&mut g, 1).is_empty());
    assert_eq!(tick(&mut g), [Close(1), Close(3)]);
    pairs(&mut g, 1);
    assert_eq!(
        (
            g.snapshot().credited_pairs,
            g.snapshot().time_left,
            g.snapshot().lives
        ),
        (1, 385, 3)
    );
    exit_settle(&mut g, 1, 1, (4, 0));
}

#[test]
fn m03_compares_readback_not_requests() {
    let mut r = x();
    let mut keys = [1; SLOT_COUNT];
    keys[..8].copy_from_slice(&[1, 252, 252, 1, 2, 2, 3, 3]);
    r.keys = Some(keys);
    let mut g = entry(Easy, 1, &r);
    assert_eq!(g.snapshot().deal.requested, [252, 1, 252, 1, 2, 2, 3, 3]);
    enable(&mut g);
    pick(&mut g, 1, 1);
    pick(&mut g, 3, 252);
    for _ in 1..=12 {
        assert!(tick(&mut g).is_empty());
    }
    assert_eq!(tick(&mut g), [Close(1), Close(3)]);
    pick(&mut g, 1, 1);
    pick(&mut g, 4, 1);
    tick(&mut g);
    tick(&mut g);
    assert_eq!(
        (
            g.snapshot().credited_pairs,
            g.snapshot().time_left,
            g.snapshot().lives
        ),
        (1, 285, 3)
    );
    exit_settle(&mut g, 1, 4, (3, 0));
}

#[test]
fn m04_fast_stage_redeals_only_at_i50() {
    let mut g = play(Easy, 1, 8);
    pairs(&mut g, 4);
    let b = g.snapshot();
    assert_eq!(
        (
            b.stage,
            b.credited_pairs,
            b.last_time_bonus,
            b.time_left,
            b.preview.score()
        ),
        (2, 0, 5, 292, 9)
    );
    advance(&mut g, StageInterval, 49);
    assert!(g.snapshot().marked[..8].iter().all(|&v| v));
    redeal(&mut g, StageInterval, &a(Easy, 8));
    let b = g.snapshot();
    assert_eq!(
        (b.time_left, b.lives, b.marked),
        (300, 3, [false; SLOT_COUNT])
    );
    exit_settle(&mut g, 9, 8, (27, 0));
}

#[test]
fn m05_tie_pays_once_before_home_cap() {
    let mut g = play(Hard, 1, 12);
    pairs(&mut g, 6);
    let b = g.snapshot();
    assert_eq!(
        (b.time_left, b.last_time_bonus, b.stage, b.lives),
        (388, 5, 2, 3)
    );
    redeal(&mut g, StageInterval, &a(Hard, 12));
    exit(&mut g);
    let (mut state, save) = settle(&mut g, 11, 11, (44, 2), (99_999_980, 99_999_999));
    state.enter_home();
    assert_eq!(
        (state.balances().arcade_bits, state.balances().gems),
        (99_999_999, 99_999_999)
    );
    assert_eq!(
        (save.balances.arcade_bits, save.balances.gems),
        (100_000_024, 100_000_001)
    );
}

#[test]
fn m06_timeout_cancels_marked_point_and_retries_same_stage() {
    let mut g = play(Hard, 1, 12);
    pairs(&mut g, 1);
    advance(&mut g, Clock, 397);
    pick(&mut g, 3, 218);
    pick(&mut g, 4, 218);
    tick(&mut g);
    let b = g.snapshot();
    assert!(b.marked[..4].iter().all(|&v| v));
    assert_eq!(
        (b.time_left, b.lives, b.credited_pairs, b.preview.score()),
        (0, 3, 1, 1)
    );
    assert_eq!(tick(&mut g), [Event::LifeLost]);
    assert!(!g.snapshot().callbacks.check);
    advance(&mut g, Loss, 19);
    assert_eq!(
        pulse(&mut g, Loss),
        [Close(3), Close(4), Close(1), Close(2), Close(3), Close(4)]
    );
    redeal(&mut g, Loss, &replay(Some(1), &[], (1..=12).collect()));
    let b = g.snapshot();
    assert_eq!(
        (
            b.deal.keys[0],
            b.time_left,
            b.stage,
            b.lives,
            b.credited_pairs,
            b.preview.score()
        ),
        (1, 400, 1, 2, 0, 1)
    );
    assert!(b.pending_match);
    exit(&mut g);
    let (mut state, _) = settle(&mut g, 1, 3, (4, 0), (100, 7));
    assert!(g.retry(Some(&a(Hard, 12))).unwrap());
    let b = g.snapshot();
    assert_eq!(
        (
            b.preview.difficulty(),
            b.deal.keys[0],
            b.time_left,
            b.phase_left,
            b.stage,
            b.lives,
            b.preview.score()
        ),
        (Hard, 217, 400, 60, 1, 3, 0)
    );
    assert_eq!(g.results_frame(37, &mut state), None);
    assert_eq!(
        (state.balances().arcade_bits, state.balances().gems),
        (104, 7)
    );
}

#[test]
fn m07_three_zero_entry_timeouts_no_fourth_board() {
    let mut g = play(Easy, 1, 8);
    for lives in (1..=3).rev() {
        let b = g.snapshot();
        assert_eq!((b.time_left, b.stage, b.deal.requested.len()), (300, 1, 8));
        advance(&mut g, Clock, 300);
        assert_eq!((g.snapshot().time_left, g.snapshot().lives), (0, lives));
        let events = tick(&mut g);
        assert_eq!(g.snapshot().lives, lives - 1);
        if lives > 1 {
            assert_eq!(events, [Event::LifeLost]);
            redeal(&mut g, Loss, &a(Easy, 8));
            enable(&mut g);
        } else {
            assert_eq!(
                events,
                [Event::LifeLost, Event::Finished(EndReason::OutOfLives)]
            );
            assert_eq!(g.snapshot().callbacks, Callbacks::default());
            assert!(g.snapshot().preview_enabled);
            advance(&mut g, Loss, 40);
            assert_eq!(g.snapshot().phase_left, 40);
        }
    }
    settle(&mut g, 0, 0, (0, 0), (100, 7));
}

#[test]
fn m08_larger_layout_first_gem() {
    let mut g = play(Easy, 3, 8);
    pairs(&mut g, 4);
    assert_eq!((g.snapshot().stage, g.snapshot().preview.score()), (4, 9));
    redeal(&mut g, StageInterval, &a(Easy, 10));
    assert_eq!(g.snapshot().deal.requested, [1, 1, 2, 2, 3, 3, 4, 4, 5, 5]);
    enable(&mut g);
    pairs(&mut g, 1);
    assert_eq!(
        (
            g.snapshot().time_left,
            g.snapshot().credited_pairs,
            g.snapshot().lives
        ),
        (298, 1, 3)
    );
    exit_settle(&mut g, 10, 9, (30, 1));
}

fn last_pair_at(j: u16) -> MemoryMatch {
    let mut g = play(Easy, 1, 8);
    pairs(&mut g, 3);
    advance(&mut g, Clock, j - 7);
    pick(&mut g, 7, 4);
    pick(&mut g, 8, 4);
    tick(&mut g);
    assert!(g.snapshot().pending_match);
    g
}

#[test]
fn m09_credit_at_zero_before_timeout() {
    let mut g = last_pair_at(299);
    assert_eq!(g.snapshot().time_left, 1);
    assert_eq!(
        tick(&mut g),
        [Event::PairCredited, Event::StageComplete { bonus: 1 }]
    );
    assert!(!g.snapshot().callbacks.clock);
    assert_eq!(
        (
            g.snapshot().stage,
            g.snapshot().time_left,
            g.snapshot().lives
        ),
        (2, 0, 3)
    );
    exit_settle(&mut g, 5, 5, (15, 0));
}

#[test]
fn m10_clock_before_check_and_reverse_delivery_control() {
    let mut g = last_pair_at(300);
    assert!(g.snapshot().marked[..8].iter().all(|&v| v));
    assert_eq!(tick(&mut g), [Event::LifeLost]);
    assert_eq!(
        (
            g.snapshot().stage,
            g.snapshot().time_left,
            g.snapshot().lives,
            g.snapshot().credited_pairs
        ),
        (1, 0, 2, 3)
    );
    exit_settle(&mut g, 3, 4, (9, 0));
    let mut g = last_pair_at(300);
    assert_eq!(
        pulse(&mut g, Check),
        [Event::PairCredited, Event::StageComplete { bonus: 1 }]
    );
    assert!(pulse(&mut g, Clock).is_empty());
    assert_eq!((g.snapshot().stage, g.snapshot().lives), (2, 3));
    exit_settle(&mut g, 5, 4, (15, 0));
}

#[test]
fn m11_strict_bonus_cutoffs_both_modes() {
    for (d, n, times, rewards) in [
        (
            Easy,
            8,
            [60, 61, 120, 121, 180, 181, 240, 241],
            [(15, 0), (18, 0), (21, 0), (24, 0), (27, 0)],
        ),
        (
            Hard,
            12,
            [80, 81, 160, 161, 240, 241, 320, 321],
            [(28, 1), (32, 1), (36, 1), (40, 2), (44, 2)],
        ),
    ] {
        for (r, bonus) in times.into_iter().zip([1, 2, 2, 3, 3, 4, 4, 5]) {
            let mut g = play(d, 1, n);
            pairs(&mut g, n / 2 - 1);
            let wait = g.snapshot().time_left - r - 2;
            advance(&mut g, Clock, wait);
            press(&mut g, n - 1);
            press(&mut g, n);
            tick(&mut g);
            tick(&mut g);
            let b = g.snapshot();
            assert_eq!(
                (b.last_time_bonus, b.time_left, b.stage, b.lives),
                (bonus, r, 2, 3)
            );
            exit_settle(
                &mut g,
                u64::from(n / 2 + bonus),
                0,
                rewards[usize::from(bonus - 1)],
            );
        }
    }
}

#[test]
fn m12_repeated_sweeps_and_interval_after_confirmation() {
    let mut g = entry(Hard, 7, &a(Hard, 16));
    let keys = g.snapshot().deal.keys;
    pulse(&mut g, ReadyFrame54);
    for v in 1..=61 {
        let events = pulse(&mut g, Pulse::Preview);
        match v {
            5 => assert_eq!(events, [Open(4), Open(9), Open(13)]),
            7 => assert_eq!(events, [Open(4), Open(8), Open(12)]),
            51 => assert_eq!(events, [Close(4), Close(9), Close(13)]),
            53 => assert_eq!(events, [Close(4), Close(8), Close(12)]),
            _ => {}
        }
        assert_eq!(g.snapshot().deal.keys, keys);
    }
    pairs(&mut g, 8);
    assert_eq!(
        (
            g.snapshot().time_left,
            g.snapshot().stage,
            g.snapshot().last_time_bonus
        ),
        (384, 8, 5)
    );
    exit(&mut g);
    for i in 1..=49 {
        let events = pulse(&mut g, StageInterval);
        match i {
            21 => assert_eq!(events, [Close(4), Close(9), Close(13)]),
            23 => assert_eq!(events, [Close(4), Close(8), Close(12)]),
            _ => {}
        }
        assert_eq!(g.snapshot().deal.keys, keys);
    }
    redeal(&mut g, StageInterval, &a(Hard, 16));
    pulse(&mut g, Pulse::Preview);
    let b = g.snapshot();
    assert_eq!(
        (
            b.phase_left,
            b.time_left,
            b.lives,
            b.pick_enabled,
            b.preview_enabled
        ),
        (60, 400, 0, false, false)
    );
    settle(&mut g, 13, 12, (52, 2), (100, 7));
}

#[test]
fn m13_hard_late_stage_repeats_maximum_layout() {
    let mut g = play(Hard, 30, 18);
    assert_eq!(
        g.snapshot().deal.requested,
        [
            217, 217, 218, 218, 219, 219, 220, 220, 221, 221, 222, 222, 223, 223, 224, 224, 225,
            225
        ]
    );
    pairs(&mut g, 9);
    assert_eq!(
        (
            g.snapshot().time_left,
            g.snapshot().last_time_bonus,
            g.snapshot().lives
        ),
        (182, 5, 3)
    );
    redeal(&mut g, StageInterval, &a(Hard, 18));
    let b = g.snapshot();
    assert_eq!(
        (b.stage, b.deal.layout, b.time_left, b.marked),
        (31, 6, 200, [false; SLOT_COUNT])
    );
    exit_settle(&mut g, 14, 8, (56, 2));
}

#[test]
fn m14_late_pick_changes_unpaid_preview_only_when_delivered() {
    for late in [true, false] {
        let mut g = play(Easy, 1, 8);
        g.input(Input::OpenExit);
        pick(&mut g, 1, 1);
        tick(&mut g);
        g.input(Input::ConfirmExit);
        let b = g.snapshot();
        assert_eq!(
            (b.first, b.pick_enabled, b.lives, b.time_left),
            (Some(SlotId(1)), true, 0, 299)
        );
        assert_eq!(b.callbacks, Callbacks::default());
        if late {
            pick(&mut g, 2, 1);
        }
        advance(&mut g, Check, 2);
        assert_eq!(g.snapshot().time_left, 299);
        settle(
            &mut g,
            u64::from(late),
            0,
            (if late { 3 } else { 0 }, 0),
            (100, 7),
        );
    }
}

#[test]
fn m15_delivered_inactive_handlers_compare_saved_keys() {
    let mut g = play(Easy, 1, 8);
    assert_eq!(g.snapshot().deal.requested.len(), 8);
    assert_eq!(&g.snapshot().deal.keys[8..], &[1; 10]);
    pick(&mut g, 9, 1);
    pick(&mut g, 10, 1);
    tick(&mut g);
    tick(&mut g);
    let b = g.snapshot();
    assert_eq!(b.marked[..8], [false; 8]);
    assert_eq!(b.marked[8..10], [true; 2]);
    assert_eq!((b.credited_pairs, b.time_left, b.lives), (1, 298, 3));
    exit_settle(&mut g, 1, 1, (3, 0));
}

#[test]
fn m16_observed_avm2_permutations_not_an_emulated_sort() {
    let mut g = entry(
        Easy,
        1,
        &replay(None, &[232, 2, 156, 195], vec![7, 2, 1, 6, 3, 8, 4, 5]),
    );
    let q = [2, 232, 156, 195, 195, 2, 232, 156];
    assert_eq!(g.snapshot().deal.requested, q);
    assert_eq!(g.snapshot().deal.keys[..8], q);
    enable(&mut g);
    pick(&mut g, 2, 232);
    pick(&mut g, 7, 232);
    tick(&mut g);
    tick(&mut g);
    assert_eq!(
        (
            g.snapshot().credited_pairs,
            g.snapshot().time_left,
            g.snapshot().lives
        ),
        (1, 298, 3)
    );
    assert_eq!(g.dealer.0, 472);
    exit_settle(&mut g, 1, 0, (3, 0));
}

#[test]
fn m17_hard_16_consecutive_seeded_deals() {
    let mut g = MemoryMatch::at_stage(Hard, NonZeroU64::new(7).unwrap(), 472, None).unwrap();
    let b = &g.snapshot().deal;
    assert_eq!(b.hard_bank, Some(1));
    assert_eq!(
        b.destinations,
        [15, 11, 7, 2, 4, 9, 5, 1, 12, 6, 16, 3, 14, 8, 13, 10]
    );
    assert_eq!(
        b.keys[..16],
        [17, 18, 23, 31, 17, 12, 18, 2, 31, 25, 8, 12, 25, 2, 8, 23]
    );
    assert_eq!(b.requested, b.keys[..16]);
    assert_eq!(
        b.destinations
            .iter()
            .step_by(2)
            .map(|&slot| b.keys[usize::from(slot - 1)])
            .collect::<Vec<_>>(),
        [8, 18, 31, 17, 12, 23, 2, 25]
    );
    let state_after =
        |words: u64| 472u64.wrapping_add(0x9E37_79B9_7F4A_7C15u64.wrapping_mul(words));
    assert_eq!(g.dealer.0, state_after(47));
    enable(&mut g);
    pick(&mut g, 4, 31);
    pick(&mut g, 9, 31);
    tick(&mut g);
    tick(&mut g);
    advance(&mut g, Clock, 399);
    assert_eq!(g.snapshot().lives, 2);
    advance(&mut g, Loss, 40);
    let b = g.snapshot();
    assert_eq!(b.deal.hard_bank, Some(4));
    assert_eq!(
        b.deal.keys[..16],
        [123, 130, 124, 131, 133, 117, 117, 131, 130, 126, 140, 124, 133, 140, 123, 126]
    );
    assert_eq!(g.dealer.0, state_after(47 + 44));
    assert_eq!(
        (
            b.stage,
            b.time_left,
            b.credited_pairs,
            b.phase_left,
            b.preview.score()
        ),
        (7, 400, 0, 60, 1)
    );
    exit_settle(&mut g, 1, 0, (4, 0));
}

#[test]
fn observed_hard16_readback_survives_repeated_turns() {
    let mut g = play(Hard, 7, 16);
    pick(&mut g, 4, 218);
    pick(&mut g, 8, 220);
    for _ in 1..=12 {
        tick(&mut g);
    }
    assert_eq!(tick(&mut g), [Close(4), Close(8)]);
    for (right, face) in [(4, 218), (8, 220), (12, 222)] {
        pick(&mut g, right - 1, face);
        pick(&mut g, right, face);
        tick(&mut g);
        assert_eq!(tick(&mut g), [Event::PairCredited]);
    }
    assert_eq!(g.snapshot().credited_pairs, 3);
}

#[test]
fn rejects_nonexistent_handlers_but_not_inactive_positions() {
    for n in [i64::MIN, -1, 0, 19, 256, i64::MAX] {
        assert_eq!(SlotId::try_from(n), Err(InvalidSlot(n)));
    }
    let mut g = play(Easy, 1, 8);
    pick(&mut g, 18, 1);
    let before = g.snapshot().clone();
    assert!(press(&mut g, 18).is_empty());
    assert_eq!(g.snapshot(), &before);
    pick(&mut g, 17, 1);
    tick(&mut g);
    tick(&mut g);
    let before = g.snapshot().clone();
    assert!(press(&mut g, 17).is_empty());
    assert_eq!(g.snapshot(), &before);
}

#[test]
fn confirmation_removes_preview_even_if_late_notice_reopens_gate() {
    let mut g = MemoryMatch::new(Easy, 472);
    let original = g.snapshot().deal.clone();
    exit(&mut g);
    assert!(g.snapshot().callbacks.ready && !g.snapshot().callbacks.preview);
    pulse(&mut g, ReadyFrame54);
    advance(&mut g, Pulse::Preview, 61);
    let b = g.snapshot();
    assert!(b.preview_enabled && !b.pick_enabled);
    assert_eq!(
        (b.phase_left, b.callbacks, &b.deal),
        (60, Callbacks::default(), &original)
    );
}

#[test]
fn unrepresentable_next_stage_does_not_consume_the_last_pair() {
    let mut g = play(Easy, u64::MAX, 14);
    pairs(&mut g, 6);
    press(&mut g, 13);
    press(&mut g, 14);
    pulse(&mut g, Check);
    let before = g.snapshot().clone();
    assert_eq!(g.pulse(Check, None), Err(DealError::StageOverflow));
    assert_eq!(g.snapshot(), &before);
    exit(&mut g);
}

#[test]
fn dialog_dismissal_keeps_clock_and_confirmation_cancels_uncredited_match() {
    let mut g = play(Easy, 1, 8);
    g.input(Input::OpenExit);
    pick(&mut g, 1, 1);
    tick(&mut g);
    g.input(Input::DismissExit);
    pick(&mut g, 2, 1);
    tick(&mut g);
    exit(&mut g);
    assert!(press(&mut g, 3).is_empty());
    advance(&mut g, Check, 2);
    let b = g.snapshot();
    assert_eq!(
        (
            b.time_left,
            b.pick_enabled,
            b.pending_match,
            b.credited_pairs
        ),
        (298, false, true, 0)
    );
    assert!(b.marked[0] && b.marked[1]);
    settle(&mut g, 0, 0, (0, 0), (100, 7));
}

#[test]
fn residual_point_after_payment_cannot_mint_another_save_or_cap_on_retry() {
    let mut g = play(Easy, 1, 8);
    pairs(&mut g, 1);
    pick(&mut g, 3, 2);
    exit(&mut g);
    let (mut state, save) = settle(&mut g, 1, 1, (3, 0), (99_999_999, 100_000_000));
    pick(&mut g, 4, 2);
    advance(&mut g, Check, 2);
    assert_eq!(g.snapshot().preview.score(), 2);
    assert_eq!(g.results_frame(37, &mut state), None);
    assert!(g.retry(None).unwrap());
    assert_eq!(state.balances(), save.balances);
    assert_eq!(
        (state.balances().arcade_bits, state.balances().gems),
        (100_000_002, 100_000_000)
    );
}

#[test]
fn malformed_replay_is_atomic_and_valid_replay_spends_no_rng() {
    let mut g = play(Hard, 7, 16);
    let r = a(Hard, 16);
    assert_eq!(
        g.pulse(ReadyFrame54, Some(&r)),
        Err(DealError::UnexpectedReplay)
    );
    advance(&mut g, Clock, 401);
    advance(&mut g, Loss, 39);
    let before = g.snapshot().clone();
    for (error, mutate) in [
        (
            DealError::InvalidBank,
            (|v: &mut ReplayDeal| v.hard_bank = None) as fn(&mut ReplayDeal),
        ),
        (DealError::InvalidBank, |v| v.hard_bank = Some(8)),
        (DealError::InvalidFaces, |v| {
            v.faces.pop();
        }),
        (DealError::InvalidFaces, |v| v.faces[0] = 20),
        (DealError::InvalidFaces, |v| {
            let n = v.faces.len();
            v.faces[n - 1] = v.faces[n - 2];
        }),
        (DealError::InvalidDestinations, |v| {
            v.destinations.push(17);
        }),
        (DealError::InvalidDestinations, |v| v.destinations[0] = 0),
        (DealError::InvalidDestinations, |v| v.destinations[0] = 17),
        (DealError::InvalidDestinations, |v| v.destinations[0] = 2),
    ] {
        let mut bad = r.clone();
        mutate(&mut bad);
        assert_eq!(g.pulse(Loss, Some(&bad)), Err(error));
        assert_eq!(g.snapshot(), &before);
        assert_eq!(g.dealer.0, 472);
    }
    g.pulse(Loss, Some(&r)).unwrap();
    enable(&mut g);
    advance(&mut g, Clock, 401);
    advance(&mut g, Loss, 40);
    let control = MemoryMatch::at_stage(Hard, NonZeroU64::new(7).unwrap(), 472, None).unwrap();
    assert_eq!(g.snapshot().deal, control.snapshot().deal);
    assert_eq!(g.dealer.0, control.dealer.0);
    assert!(MemoryMatch::at_stage(Easy, NonZeroU64::MIN, 0, Some(&r)).is_err());
}

#[test]
fn every_layout_and_time_band_deals_whole_pairs_to_distinct_slots() {
    use std::collections::BTreeSet;
    const EASY_TIMES: &[(u64, u16)] = &[(1, 300), (16, 260), (21, 220), (26, 180), (31, 150)];
    const HARD_TIMES: &[(u64, u16)] = &[
        (1, 400),
        (13, 360),
        (16, 320),
        (19, 280),
        (22, 250),
        (25, 220),
        (30, 200),
    ];
    for (d, sizes, bands) in [
        (Easy, [8, 10, 12, 14], EASY_TIMES),
        (Hard, [12, 14, 16, 18], HARD_TIMES),
    ] {
        let mut visited = BTreeSet::new();
        for stage in 1..=35 {
            let n: u8 = sizes[((stage - 1) / 3).min(3) as usize];
            let t = bands
                .iter()
                .rev()
                .find(|&&(start, _)| stage >= start)
                .unwrap()
                .1;
            for seed in [0, 1, 2, 472, stage, u64::MAX] {
                let g =
                    MemoryMatch::at_stage(d, NonZeroU64::new(stage).unwrap(), seed, None).unwrap();
                let b = g.snapshot();
                assert_eq!(
                    (b.deal.time_limit, b.time_left, b.deal.pairs_needed()),
                    (t, t, n / 2)
                );
                let ordered: BTreeSet<_> = b.deal.destinations.iter().copied().collect();
                assert_eq!(ordered, (1..=n).collect());
                assert_eq!(b.deal.destinations.len(), usize::from(n));
                let mut faces = b.deal.requested.clone();
                assert_eq!(faces.len(), usize::from(n));
                assert_eq!(faces, b.deal.keys[..usize::from(n)]);
                assert!(b.deal.keys[usize::from(n)..].iter().all(|&v| v == 1));
                faces.sort_unstable();
                let distinct: BTreeSet<_> = faces.iter().collect();
                assert_eq!(distinct.len(), usize::from(n / 2));
                assert!(faces.as_chunks::<2>().0.iter().all(|[a, b]| a == b));
                let bank = face_bank(d, b.deal.hard_bank).unwrap();
                assert!(faces.iter().all(|f| bank.contains(f)));
                let words = u64::from(d == Hard) + (bank.len() - 1) as u64 + u64::from(n - 1);
                assert_eq!(
                    g.dealer.0,
                    seed.wrapping_add(words.wrapping_mul(0x9E37_79B9_7F4A_7C15))
                );
                visited.insert(b.deal.hard_bank);
            }
        }
        assert_eq!(
            visited,
            if d == Hard {
                (1..=7).map(Some).collect()
            } else {
                [None].into()
            }
        );
    }
    let easy = face_bank(Easy, None).unwrap();
    assert_eq!(easy.len(), 206);
    assert!(!easy.contains(&20));
    for (b, length) in (1..=7).zip([32, 30, 27, 29, 29, 31, 29]) {
        let hard = face_bank(Hard, Some(b)).unwrap();
        assert_eq!(hard.len(), length);
        assert_eq!(hard.contains(&20), b == 1);
        assert!(hard.iter().all(|id| *id == 20 || easy.contains(id)));
    }
}
