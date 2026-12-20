use super::*;
use crate::arcade::{ArcadeState, Balances, Reward};
use std::collections::{BTreeMap, VecDeque};
use Difficulty::{Easy, Hard};
use EndReason::{ConfirmedExit, OutOfLives};
use Occupant::{Duck, MascotA, MascotB};
use Outcome::{Captured, DuckExpired, DuckPressed, MascotExpired};

fn hole(n: u8) -> HoleId {
    HoleId::try_from(i64::from(n)).unwrap()
}

#[derive(Default)]
struct Tape(VecDeque<(Draw, u8, u8, u8)>);

impl Tape {
    fn initial(waits: [u8; 14]) -> Self {
        let mut tape = Self::default();
        tape.expect(Draw::Provisional, 1, 6, 1);
        for (i, wait) in waits.into_iter().enumerate() {
            tape.expect(Draw::InitialWait(hole(i as u8 + 1)), 1, 200, wait);
        }
        tape
    }

    fn expect(&mut self, usage: Draw, low: u8, high: u8, value: u8) {
        self.0.push_back((usage, low, high, value));
    }
}

impl SpawnSource for Tape {
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u8>) -> u8 {
        let (expected, low, high, value) =
            self.0.pop_front().expect("unexpected draw: tape exhausted");
        assert_eq!(usage, expected);
        assert_eq!(range, low..=high, "{usage:?}");
        assert!(range.contains(&value));
        value
    }
}

/// Expected inputs, board events and draws are scripted, never generated from
/// the simulation's state. Every unlisted tick must produce no events.
struct Scenario {
    inputs: BTreeMap<u8, Vec<Input>>,
    events: BTreeMap<u8, Vec<Event>>,
    tape: Tape,
    species_max: u8,
}

impl Scenario {
    fn new(waits: [u8; 14], d: Difficulty) -> Self {
        Self {
            inputs: BTreeMap::from([(1, vec![Input::EnablePlay])]),
            events: BTreeMap::new(),
            tape: Tape::initial(waits),
            species_max: if d == Easy { 8 } else { 7 },
        }
    }

    fn input(&mut self, t: u8, input: Input) {
        self.inputs.entry(t).or_default().push(input);
    }
    fn event(&mut self, t: u8, event: Event) {
        self.events.entry(t).or_default().push(event);
    }
    fn press(&mut self, t: u8, n: u8) {
        self.input(t, Input::Press(hole(n)));
    }
    fn confirm(&mut self, t: u8) {
        self.input(t, Input::ConfirmExit);
        self.event(t, Event::RestBoard);
    }
    fn exit(&mut self, t: u8) {
        self.input(t, Input::OpenExit);
        self.confirm(t);
    }

    fn spawn(&mut self, t: u8, n: u8, who: Occupant) {
        self.tape.expect(
            Draw::Occupant(hole(n)),
            1,
            self.species_max,
            if who == Duck { 1 } else { 2 },
        );
        self.event(t, Event::Appeared(hole(n), who));
    }

    fn resolve(
        &mut self,
        t: u8,
        n: u8,
        who: Occupant,
        outcome: Outcome,
        wait: (u8, u8),
        value: u8,
    ) {
        if outcome == DuckPressed {
            self.tape.expect(Draw::DuckSound(hole(n)), 1, 2, 1);
        }
        self.tape
            .expect(Draw::NextWait(hole(n)), wait.0, wait.1, value);
        self.event(t, Event::Resolved(hole(n), who, outcome));
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Case {
    W01,
    W02,
    W03,
    W04,
    W05,
    W06,
    W07,
    W08,
    W09,
}
use Case::*;

struct Expected {
    score: u64,
    previous: i32,
    new_record: bool,
    reward: Reward,
}

fn play(case: Case, d: Difficulty) -> (MascotWhack, Expected) {
    let (w, wait, later, t) = if d == Easy {
        (60, (45, 163), (44, 161), 47)
    } else {
        (50, (36, 145), (34, 141), 38)
    };
    let mut waits = [200; 14];
    match case {
        W01 => {}
        W02 => waits[6..8].fill(2),
        W03 => {
            waits[0] = 1;
            waits[7] = 2;
        }
        W04 => waits[..6].fill(1),
        W05 | W06 => {
            waits[..5].fill(1);
            waits[13] = 1;
        }
        W07 | W08 => waits.fill(1),
        W09 => {
            waits[0] = 1;
            waits[13] = 1;
        }
    }
    let mut s = Scenario::new(waits, d);
    let (end_tick, score, lives, reason, previous, new_record, easy_bits, hard_bits, gems) =
        match case {
            W01 => {
                s.exit(1);
                (1, 0, 0, ConfirmedExit, 0, false, 0, 0, 0)
            }
            W02 => {
                s.press(1, 7);
                for (n, who) in [(7, MascotA), (8, MascotB)] {
                    s.press(2, n);
                    s.spawn(2, n, who);
                    s.press(3, n);
                    if n == 7 {
                        s.press(3, n);
                    }
                }
                s.resolve(3, 7, MascotA, Captured, wait, wait.1);
                s.resolve(3, 8, MascotB, Captured, wait, wait.1);
                s.exit(4);
                (4, 2, 0, ConfirmedExit, 1, true, 2, 4, 0)
            }
            W03 => {
                s.spawn(1, 1, Duck);
                s.press(2, 1);
                s.resolve(2, 1, Duck, DuckPressed, wait, wait.1);
                s.spawn(2, 8, Duck);
                s.resolve(2 + w, 8, Duck, DuckExpired, wait, wait.1);
                s.exit(3 + w);
                (3 + w, 1, 0, ConfirmedExit, 1, false, 1, 2, 0)
            }
            W04 | W05 | W06 => {
                let last = if case == W04 { 6 } else { 14 };
                let who = if last == 6 { MascotA } else { MascotB };
                for n in 1..=5 {
                    s.spawn(1, n, MascotA);
                }
                s.spawn(1, last, who);
                for n in 1..=5 {
                    s.resolve(1 + w, n, MascotA, MascotExpired, wait, wait.1);
                }
                if case == W05 {
                    s.press(1 + w, 14);
                    s.resolve(1 + w, 14, who, Captured, wait, wait.1);
                    (1 + w, 1, 0, OutOfLives, 0, true, 1, 2, 0)
                } else {
                    s.resolve(1 + w, last, who, MascotExpired, wait, wait.1);
                    if case == W06 {
                        s.press(2 + w, 14);
                    }
                    (
                        1 + w,
                        0,
                        -1,
                        OutOfLives,
                        if case == W04 { 9 } else { 0 },
                        false,
                        0,
                        0,
                        0,
                    )
                }
            }
            W07 | W08 => {
                for n in 1..=14 {
                    s.spawn(1, n, if n <= 7 { MascotA } else { MascotB });
                }
                for n in (1..=14).rev() {
                    s.press(2, n);
                }
                for n in 1..=14 {
                    s.resolve(
                        2,
                        n,
                        if n <= 7 { MascotA } else { MascotB },
                        Captured,
                        wait,
                        if n <= 6 { wait.0 } else { wait.1 },
                    );
                }
                for n in 1..=6 {
                    s.spawn(t, n, MascotA);
                }
                for n in 1..=if case == W07 { 5 } else { 6 } {
                    s.press(t + 1, n);
                    s.resolve(t + 1, n, MascotA, Captured, later, later.1);
                }
                s.exit(t + 2);
                if case == W07 {
                    (t + 2, 19, 0, ConfirmedExit, 20, false, 19, 38, 0)
                } else {
                    (t + 2, 20, 0, ConfirmedExit, 19, true, 20, 40, 1)
                }
            }
            W09 => {
                s.spawn(1, 1, Duck);
                s.spawn(1, 14, MascotB);
                s.input(2, Input::OpenExit);
                s.confirm(1 + w);
                s.resolve(1 + w, 1, Duck, DuckExpired, wait, wait.1);
                s.resolve(1 + w, 14, MascotB, MascotExpired, wait, wait.1);
                (1 + w, 1, -1, ConfirmedExit, 7, false, 1, 2, 0)
            }
        };
    s.event(end_tick, Event::Finished(reason));
    let mut game = MascotWhack::new(d, &mut s.tape);
    let board = game.snapshot();
    assert_eq!(
        (board.state, board.pace, board.lives, board.preview.score()),
        (RunState::Preparing, 1, 5, 0)
    );
    assert_eq!(board.preview.reward(), Reward::default());
    assert!(!board.exit_dialog);
    for (slot, ticks_left) in board.holes.iter().zip(waits) {
        assert_eq!(
            *slot,
            Hole {
                phase: Phase::Waiting,
                occupant: MascotA,
                ticks_left,
                pressed: false
            }
        );
    }
    for tick in 1..=end_tick {
        assert!(game.take_result().is_none());
        let events = game.step(&s.inputs.remove(&tick).unwrap_or_default(), &mut s.tape);
        assert_eq!(
            events,
            s.events.remove(&tick).unwrap_or_default(),
            "tick {tick}"
        );
        let board = game.snapshot();
        if tick < end_tick {
            assert_eq!(board.state, RunState::Playing);
        }
        for event in events {
            if let Event::Appeared(id, _) = event {
                assert_eq!(board.holes[id.index()].ticks_left, w);
                assert!(!board.holes[id.index()].pressed);
            }
        }
        match (case, tick) {
            (W02, 3) => assert_eq!((board.preview.score(), board.lives), (2, 5)),
            (W03, 2) => assert_eq!((board.preview.score(), board.lives), (0, 4)),
            (W07 | W08, 2) => assert_eq!((board.preview.score(), board.lives), (14, 5)),
            (W07, _) if tick == end_tick => assert_eq!(board.holes[5].phase, Phase::Exposed),
            (W09, 2) => assert!(board.exit_dialog),
            _ => {}
        }
    }
    let board = *game.snapshot();
    let reward = Reward {
        bits: if d == Easy { easy_bits } else { hard_bits },
        gems,
    };
    assert_eq!(
        (
            board.state,
            board.preview.score(),
            board.preview.reward(),
            board.lives
        ),
        (RunState::Finished(reason), score, reward, lives)
    );
    assert!(game
        .step(
            &s.inputs.remove(&(end_tick + 1)).unwrap_or_default(),
            &mut s.tape
        )
        .is_empty());
    assert_eq!(*game.snapshot(), board);
    assert!(s.inputs.is_empty() && s.events.is_empty() && s.tape.0.is_empty());
    (
        game,
        Expected {
            score,
            previous,
            new_record,
            reward,
        },
    )
}

fn check_payout(case: Case, d: Difficulty, bits: i32, gems: i32) -> (Balances, ArcadeState) {
    let (mut game, expected) = play(case, d);
    let (token, other) = if d == Easy { (137, 147) } else { (147, 137) };
    let mut main: [String; 475] = std::array::from_fn(|i| format!("{i:04}"));
    let mut o: [String; 50] = std::array::from_fn(|i| format!("{:04}", 500 + i));
    main[token] = format!("{:04}", expected.previous);
    main[other] = "0077".into();
    o[0] = gems.to_string();
    o[3] = bits.to_string();
    let mut expected_main = main.clone();
    let mut expected_o = o.clone();
    let mut state = ArcadeState::from_loaded_tokens(&main.join("|"), &o.join("|"));
    let ticket = game.take_result().unwrap();
    assert_eq!(ticket.preview(), game.snapshot().preview);
    let save = ticket.settle(&mut state);
    assert_eq!(
        save.new_record,
        expected.new_record.then_some((token, expected.score))
    );
    let record = if expected.new_record {
        i128::from(expected.score)
    } else {
        i128::from(expected.previous)
    };
    assert_eq!(state.record(Game::MascotWhack, d), record);
    assert_eq!(
        state.record(Game::MascotWhack, if d == Easy { Hard } else { Easy }),
        77
    );
    let balances = Balances {
        arcade_bits: i128::from(bits) + expected.reward.bits,
        gems: i128::from(gems) + expected.reward.gems,
        gold: 501,
        gacha_tickets: 502,
    };
    assert_eq!(state.balances(), balances);
    assert!(game.take_result().is_none());
    let mut retry_tape = Tape::initial([200; 14]);
    let mut retry = MascotWhack::new(d, &mut retry_tape);
    assert!(retry.take_result().is_none());
    assert_eq!(retry.snapshot().preview.reward(), Reward::default());
    assert_eq!(state.balances(), balances);

    if expected.new_record {
        expected_main[token] = record.to_string();
    }
    expected_o[0] = balances.gems.to_string();
    expected_o[3] = balances.arcade_bits.to_string();
    save.write_tokens(&mut main, &mut o);
    assert_eq!(main, expected_main);
    assert_eq!(o, expected_o);
    let encoded_main = main.join("|");
    let encoded_o = o.join("|");
    state.enter_home();
    let loaded = ArcadeState::from_loaded_tokens(&encoded_main, &encoded_o);
    assert_eq!(loaded.balances(), balances);
    assert_eq!(loaded.record(Game::MascotWhack, d), record);
    (loaded.balances(), state)
}

macro_rules! fixtures {
    ($(($easy:ident, $hard:ident, $case:ident)),+) => { $(
        #[test] fn $easy() { check_payout($case, Easy, 100, 7); }
        #[test] fn $hard() { check_payout($case, Hard, 100, 7); }
    )+ };
}

fixtures!(
    (w01_easy, w01_hard, W01),
    (w02_easy, w02_hard, W02),
    (w03_easy, w03_hard, W03),
    (w04_easy, w04_hard, W04),
    (w05_easy, w05_hard, W05),
    (w06_easy, w06_hard, W06),
    (w07_easy, w07_hard, W07),
    (w08_easy, w08_hard, W08),
    (w09_easy, w09_hard, W09)
);

#[test]
fn w08_home_does_not_retroactively_cap_the_emitted_save() {
    for (d, bits) in [(Easy, 100_000_010), (Hard, 100_000_030)] {
        let (saved, home) = check_payout(W08, d, 99_999_990, 99_999_999);
        assert_eq!((saved.arcade_bits, saved.gems), (bits, 100_000_000));
        assert_eq!(
            (home.balances().arcade_bits, home.balances().gems),
            (99_999_999, 99_999_999)
        );
    }
}

#[test]
fn invalid_indices_cannot_be_pressed_or_alias_real_holes() {
    for bad in [i64::MIN, -1, 0, 15, 257, i64::MAX] {
        assert_eq!(HoleId::try_from(bad), Err(InvalidHole(bad)));
    }
    assert_eq!(hole(1).index(), 0);
    assert_eq!(hole(14).index(), 13);
}

#[test]
fn preparation_keeps_marks_and_confirmation_waits_for_enable() {
    let mut tape = Tape::initial([1; 14]);
    let mut game = MascotWhack::new(Hard, &mut tape);
    assert!(game
        .step(
            &[Input::Press(hole(14)), Input::OpenExit, Input::CancelExit],
            &mut tape
        )
        .is_empty());
    assert!(!game.snapshot().exit_dialog);
    assert_eq!(
        game.step(&[Input::OpenExit, Input::ConfirmExit], &mut tape),
        [Event::RestBoard]
    );
    assert_eq!(game.snapshot().lives, 0);
    assert!(game.snapshot().holes[13].pressed);
    assert!(game
        .snapshot()
        .holes
        .iter()
        .all(|h| h.phase == Phase::Waiting && h.ticks_left == 1));
    assert!(game.take_result().is_none());
    for n in 1..=14 {
        tape.expect(Draw::Occupant(hole(n)), 1, 7, 7);
    }
    let events = game.step(&[Input::EnablePlay], &mut tape);
    assert_eq!(events.len(), 15);
    assert_eq!(events.last(), Some(&Event::Finished(ConfirmedExit)));
    assert_eq!(game.snapshot().preview.score(), 0);
    assert!(!game.snapshot().holes[13].pressed);
}

#[test]
fn occupant_roll_extremes_in_both_halves() {
    for (d, max) in [(Easy, 8), (Hard, 7)] {
        let mut tape = Tape::initial([1; 14]);
        let mut game = MascotWhack::new(d, &mut tape);
        for n in 1..=14 {
            tape.expect(
                Draw::Occupant(hole(n)),
                1,
                max,
                if n % 2 == 1 { 1 } else { max },
            );
        }
        let events = game.step(&[Input::EnablePlay], &mut tape);
        for (i, event) in events.iter().enumerate() {
            let n = i as u8 + 1;
            let who = if n % 2 == 1 {
                Duck
            } else if n <= 7 {
                MascotA
            } else {
                MascotB
            };
            assert_eq!(event, &Event::Appeared(hole(n), who));
        }
        assert_eq!(events.len(), 14);
        assert!(tape.0.is_empty());
    }
}

#[test]
fn wait_extremes_and_hard_curve_at_score_boundaries() {
    for (score, easy, hard) in [
        (0, (45, 163), (36, 145)),
        (10, (45, 163), (36, 145)),
        (11, (44, 161), (34, 141)),
        (91, (36, 145), (18, 109)),
        (100, (36, 145), (18, 109)),
        (101, (35, 143), (17, 107)),
        (200, (26, 125), (8, 89)),
        (201, (25, 123), (7, 87)),
        (202, (25, 123), (7, 87)),
    ] {
        assert_eq!(next_wait(pace(Easy, score)), easy);
        assert_eq!(next_wait(pace(Hard, score)), hard);
    }
}
