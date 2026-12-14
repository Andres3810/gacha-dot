use super::*;
use crate::arcade::{Balances, Reward, SaveRequest};
use std::collections::VecDeque;
use Difficulty::{Easy, Hard};
use Direction::{Down, Left, Right, Up};
use EndReason::{ConfirmedExit, OutOfLives};
use Event::{Finished, RoundComplete, TimedOut};
use Pulse::{Demo, Interval, ReadyFrame54, Response};
use Side::{Left as L, Right as R};

const B: [[Direction; 5]; 2] = [[Up, Up, Right, Down, Left], [Down, Left, Right, Up, Up]];
type Length = (u8, u8, u8); // low, high, scripted value

#[derive(Default)]
struct Tape {
    draws: VecDeque<(Draw, RangeInclusive<u8>, u8)>,
    used: usize,
}

impl Tape {
    fn provisional(&mut self) {
        for (side, n) in [(L, 4), (R, 2)] {
            for pos in 1..=5 {
                self.draws
                    .push_back((Draw::Provisional(side, pos), 1..=4, n));
            }
        }
    }

    fn round(&mut self, length: Option<Length>) {
        for (side, notes) in [(L, B[0]), (R, B[1])] {
            for (pos, dir) in (1..=5).zip(notes) {
                self.draws
                    .push_back((Draw::Target(side, pos), 1..=4, dir as u8));
            }
        }
        if let Some((lo, hi, n)) = length {
            self.draws.push_back((Draw::Length, lo..=hi, n));
        }
    }
}

impl NoteSource for Tape {
    fn draw(&mut self, usage: Draw, range: RangeInclusive<u8>) -> u8 {
        let (expected, bounds, n) = self.draws.pop_front().expect("unexpected extra draw");
        assert_eq!((usage, range), (expected, bounds));
        self.used += 1;
        n
    }
}

struct Run {
    game: LemoYuniDance,
    tape: Tape,
}

impl Run {
    fn new(d: Difficulty) -> Self {
        let mut tape = Tape::default();
        tape.provisional();
        let game = LemoYuniDance::new(d, &mut tape);
        let b = game.snapshot();
        assert_eq!(
            (b.ended, b.callback, b.play_enabled, b.answer_enabled),
            (None, Some(ReadyFrame54), false, false)
        );
        assert_eq!(
            (b.round, b.phase_left, b.response_limit, b.response_left),
            (1, 40, 120, 120)
        );
        assert_eq!(
            (b.lives, b.preview.score(), b.preview.reward()),
            (5, 0, Reward::default())
        );
        assert_eq!((b.left.targets, b.right.targets), ([Left; 5], [Right; 5]));
        assert_eq!(
            (b.left.marks, b.right.marks),
            ([Mark::Initial; 5], [Mark::Initial; 5])
        );
        assert_eq!((b.left.last, b.right.last), (None, None));
        assert!(tape.draws.is_empty());
        Self { game, tape }
    }

    fn board(&self) -> &Snapshot {
        self.game.snapshot()
    }
    fn pulse(&mut self, p: Pulse) -> Vec<Event> {
        self.game.pulse(p, &mut self.tape)
    }
    fn press(&mut self, side: Side, dir: Direction) -> Vec<Event> {
        self.game.input(Input::Press(side, dir))
    }
    fn ready(&mut self, length: Option<Length>) {
        self.tape.round(length);
        assert!(self.pulse(ReadyFrame54).is_empty());
        assert!(self.tape.draws.is_empty());
    }
    fn exit(&mut self) {
        assert!(self.game.input(Input::OpenExit).is_empty());
        assert!(self.board().exit_dialog);
        assert_eq!(
            self.game.input(Input::ConfirmExit),
            [Finished(ConfirmedExit), Event::RestartDancers]
        );
        assert!(!self.board().exit_dialog);
    }

    fn demo(&mut self, n: u8, spacing: u8, limit: i16, mut before: impl FnMut(&mut Run, u8)) {
        let b = self.board();
        assert_eq!(
            (b.callback, b.ended, b.play_enabled, b.answer_enabled),
            (Some(Demo), None, true, false)
        );
        assert_eq!(
            (
                b.notes_per_side,
                b.phase_left,
                b.response_limit,
                b.response_left
            ),
            (n, n * spacing, limit, limit)
        );
        assert_eq!([b.left.targets, b.right.targets], B);
        for pad in [b.left, b.right] {
            assert_eq!((pad.cursor, pad.marks), (1, [Mark::Untried; 5]));
        }
        for j in 1..=n * spacing {
            before(self, j);
            let mut expected = Vec::new();
            if (j - 1) % spacing == 0 {
                let i = (j - 1) / spacing;
                expected.push(Event::Cue {
                    position: i + 1,
                    left: B[0][usize::from(i)],
                    right: B[1][usize::from(i)],
                });
            }
            if j == n * spacing - 5 {
                expected.push(Event::ControlsEntering);
            }
            if j == n * spacing {
                expected.push(Event::ResponseOpened);
            }
            assert_eq!(self.pulse(Demo), expected, "demo tick {j}");
            assert_eq!(self.board().answer_enabled, j == n * spacing);
            assert_eq!(self.board().response_left, limit);
        }
        assert_eq!(self.board().callback, Some(Response));
    }

    fn wait_response(&mut self, count: i16) {
        let limit = self.board().response_limit;
        for j in 1..=count {
            assert!(self.pulse(Response).is_empty(), "response tick {j}");
            assert_eq!(self.board().response_left, limit - j);
            assert_eq!(
                self.board().bar_scale,
                Some(f64::from(limit - j) / f64::from(limit))
            );
        }
    }

    fn interval(&mut self, next: Option<Length>) {
        let round = self.board().round;
        assert_eq!(
            (self.board().callback, self.board().phase_left),
            (Some(Interval), 30)
        );
        assert!(!self.board().answer_enabled);
        for j in 1..30 {
            let events = self.pulse(Interval);
            if j == 20 {
                assert_eq!(events, [Event::IntervalClosing]);
                assert_eq!(self.board().bar_scale, Some(1.0));
            } else {
                assert!(events.is_empty());
            }
            assert_eq!(
                (self.board().phase_left, self.board().round),
                (30 - j, round)
            );
        }
        if self.board().ended.is_none() {
            self.tape.round(next);
        }
        assert!(self.pulse(Interval).is_empty());
        assert!(self.tape.draws.is_empty());
        assert_eq!(self.board().round, round + 1);
    }

    fn status(&self, score: u64, lives: i64, left: u8, right: u8, clock: i16) {
        let b = self.board();
        assert_eq!(
            (
                b.preview.score(),
                b.lives,
                b.left.cursor,
                b.right.cursor,
                b.response_left
            ),
            (score, lives, left, right, clock)
        );
    }
    fn all(&mut self, n: usize) {
        for (side, notes) in [(L, B[0]), (R, B[1])] {
            for (i, &direction) in notes[..n].iter().enumerate() {
                assert_eq!(
                    self.press(side, direction),
                    [Event::Pressed {
                        side,
                        position: i as u8 + 1,
                        direction,
                        hit: true
                    }]
                );
            }
        }
    }
}

// Exercise the actual stored preview, economy and token overlay in every fixture.
impl Run {
    fn settle(
        &mut self,
        end: (EndReason, u64, i64),
        reward: (i128, i128),
        record: (i128, i128, bool),
        initial: (i128, i128),
    ) -> (ArcadeState, SaveRequest) {
        let (reason, score, lives) = end;
        let (before, after, new_record) = record;
        let (bits, gems) = initial;
        let b = self.board();
        assert!(self.tape.draws.is_empty());
        assert_eq!(
            (
                b.ended,
                b.play_enabled,
                b.preview.score(),
                b.lives,
                b.life_frame()
            ),
            (Some(reason), false, score, lives, 6)
        );
        assert_eq!(
            b.preview.reward(),
            Reward {
                bits: reward.0,
                gems: reward.1
            }
        );
        let d = b.preview.difficulty();
        let (slot, other_slot, other) = if d == Easy {
            (136, 146, Hard)
        } else {
            (146, 136, Easy)
        };
        let mut main: [String; 475] = std::array::from_fn(|i| format!("{i:04}"));
        let mut o: [String; 50] = std::array::from_fn(|i| format!("{:04}", 500 + i));
        main[slot] = format!("{before:04}");
        main[other_slot] = "0077".into();
        o[0] = gems.to_string();
        o[3] = bits.to_string();
        let mut state = ArcadeState::from_loaded_tokens(&main.join("|"), &o.join("|"));
        let mut expected_main = main.clone();
        let mut expected_o = o.clone();
        let initial = Balances {
            arcade_bits: bits,
            gems,
            gold: 501,
            gacha_tickets: 502,
        };
        let paid = Balances {
            arcade_bits: bits + reward.0,
            gems: gems + reward.1,
            ..initial
        };
        assert_eq!(self.game.results_frame(2, &mut state), None);
        assert_eq!(
            self.game.results_frame(3, &mut state),
            Some(ResultEvent::SoundRequested)
        );
        assert_eq!(self.game.results_frame(36, &mut state), None);
        assert_eq!(state.balances(), initial);
        assert_eq!(state.record(Game::LemoYuniDance, d), before);
        let Some(ResultEvent::Save(save)) = self.game.results_frame(37, &mut state) else {
            panic!("missing save")
        };
        assert_eq!(save.new_record, new_record.then_some((slot, score)));
        assert_eq!(save.balances, paid);
        assert_eq!(self.game.results_frame(37, &mut state), None);
        assert_eq!(
            self.game.results_frame(44, &mut state),
            Some(ResultEvent::Stopped)
        );
        assert_eq!(state.balances(), paid);
        assert_eq!(state.record(Game::LemoYuniDance, d), after);
        assert_eq!(state.record(Game::LemoYuniDance, other), 77);
        if new_record {
            expected_main[slot] = after.to_string();
        }
        expected_o[0] = paid.gems.to_string();
        expected_o[3] = paid.arcade_bits.to_string();
        save.write_tokens(&mut main, &mut o);
        assert_eq!(main, expected_main);
        assert_eq!(o, expected_o);
        (state, save)
    }
}

const ORDINARY: (i128, i128) = (100, 7);
const LOW_HARD: Option<Length> = Some((2, 3, 2));
const HIGH_HARD: Option<Length> = Some((2, 3, 3));

#[test]
fn d01_demo_gates_input_but_remembers_last_direction() {
    let mut r = Run::new(Easy);
    assert!(r.press(L, Left).is_empty());
    r.ready(None);
    assert_eq!(r.board().left.last, Some(Left));
    r.demo(1, 20, 198, |r, j| match j {
        15 => assert!(r.press(R, Left).is_empty()),
        20 => assert!(r.press(L, Left).is_empty()),
        _ => {}
    });
    r.status(0, 5, 1, 1, 198);
    r.all(1);
    r.status(2, 5, 2, 2, 198);
    assert_eq!(r.pulse(Response), [RoundComplete]);
    r.status(2, 5, 2, 2, 197);
    r.exit();
    assert_eq!(r.board().callback, None);
    r.settle((ConfirmedExit, 2, 0), (6, 0), (1, 2, true), ORDINARY);
}

#[test]
fn d02_repeated_and_excess_presses_before_one_pulse() {
    let mut r = Run::new(Hard);
    r.ready(HIGH_HARD);
    r.demo(3, 18, 98, |_, _| {});
    for dir in [Up, Up, Up] {
        r.press(L, dir);
    }
    assert!(r.press(L, Right).is_empty());
    for dir in [Left, Left, Right] {
        r.press(R, dir);
    }
    use Mark::{Hit, Miss, Untried};
    assert_eq!(r.board().left.marks, [Hit, Hit, Miss, Untried, Untried]);
    assert_eq!(r.board().right.marks, [Miss, Hit, Hit, Untried, Untried]);
    assert_eq!(r.board().left.last, Some(Right));
    assert_eq!(r.pulse(Response), [RoundComplete]);
    r.status(4, 3, 4, 4, 97);
    r.exit();
    r.settle((ConfirmedExit, 4, 0), (16, 0), (4, 4, false), ORDINARY);
}

#[test]
fn d03_untouched_rounds_and_residual_interval() {
    let mut r = Run::new(Easy);
    r.ready(None);
    for (round, n, spacing, limit, lives) in [
        (1, 1, 20, 198, 5),
        (2, 1, 20, 196, 5),
        (3, 2, 18, 194, 3),
        (4, 2, 18, 192, 1),
        (5, 2, 18, 190, -1),
    ] {
        assert_eq!(r.board().round, round);
        r.demo(n, spacing, limit, |_, _| {});
        r.wait_response(limit - 1);
        let events = r.pulse(Response);
        if round == 5 {
            assert_eq!(events, [TimedOut, Finished(OutOfLives)]);
        } else {
            assert_eq!(events, [TimedOut]);
        }
        r.status(0, lives, 1, 1, 0);
        r.interval((round >= 2).then_some((1, 2, 2)));
    }
    assert_eq!(
        (
            r.board().round,
            r.board().callback,
            r.board().phase_left,
            r.tape.used
        ),
        (6, None, 40, 63)
    );
    r.settle((OutOfLives, 0, -1), (0, 0), (0, 0, false), ORDINARY);
}

fn hard_deadline() -> Run {
    let mut r = Run::new(Hard);
    r.ready(LOW_HARD);
    r.demo(2, 18, 98, |_, _| {});
    r.wait_response(97);
    for (side, dir) in [(L, Up), (L, Up), (R, Down)] {
        r.press(side, dir);
    }
    r
}

#[test]
fn d04_final_press_before_timeout_runs_both_closures() {
    let mut r = hard_deadline();
    r.press(R, Left);
    assert_eq!(r.pulse(Response), [RoundComplete, TimedOut]);
    r.status(4, 7, 3, 3, 0);
    assert_eq!(
        (
            r.board().callback,
            r.board().phase_left,
            r.board().life_frame()
        ),
        (Some(Interval), 30, 7)
    );
    r.exit();
    r.settle((ConfirmedExit, 4, 0), (16, 0), (5, 5, false), ORDINARY);
}

#[test]
fn d05_final_press_after_timeout_only_changes_last() {
    let mut r = hard_deadline();
    assert_eq!(r.pulse(Response), [TimedOut]);
    r.status(3, 6, 3, 2, 0);
    assert_eq!(r.board().life_frame(), 6);
    let mut expected = *r.board();
    expected.right.last = Some(Left);
    assert!(r.press(R, Left).is_empty());
    assert_eq!(*r.board(), expected);
    assert_eq!(r.board().right.marks[1], Mark::Untried);
    r.exit();
    r.settle((ConfirmedExit, 3, 0), (12, 0), (0, 3, true), ORDINARY);
}

fn hard_last_life() -> Run {
    let mut r = Run::new(Hard);
    r.ready(HIGH_HARD);
    r.demo(3, 18, 98, |_, _| {});
    r.wait_response(97);
    assert_eq!(r.pulse(Response), [TimedOut]);
    r.status(0, 1, 1, 1, 0);
    r.interval(LOW_HARD);
    r.demo(2, 18, 96, |_, _| {});
    r
}

#[test]
fn d06_fatal_miss_precedes_right_press() {
    let mut r = hard_last_life();
    assert_eq!(
        r.press(L, Left),
        [
            Event::Pressed {
                side: L,
                position: 1,
                direction: Left,
                hit: false
            },
            Finished(OutOfLives)
        ]
    );
    assert!(r.press(R, Down).is_empty());
    assert!(r.pulse(Response).is_empty());
    r.status(0, 0, 2, 1, 96);
    assert!(r.board().answer_enabled && !r.board().play_enabled);
    assert_eq!(
        (r.board().callback, r.board().right.last),
        (None, Some(Down))
    );
    r.settle((OutOfLives, 0, 0), (0, 0), (0, 0, false), ORDINARY);
}

#[test]
fn d07_right_press_precedes_fatal_miss() {
    let mut r = hard_last_life();
    r.press(R, Down);
    r.press(L, Left);
    assert!(r.pulse(Response).is_empty());
    r.status(1, 0, 2, 2, 96);
    assert_eq!(r.board().callback, None);
    r.settle((OutOfLives, 1, 0), (4, 0), (0, 1, true), ORDINARY);
}

fn easy_fourth_round() -> Run {
    let mut r = Run::new(Easy);
    r.ready(None);
    for (n, spacing, limit, score, next) in [
        (1, 20, 198, 2, None),
        (1, 20, 196, 4, Some((1, 2, 2))),
        (2, 18, 194, 8, Some((1, 2, 1))),
    ] {
        r.demo(n, spacing, limit, |_, _| {});
        r.all(usize::from(n));
        assert_eq!(r.pulse(Response), [RoundComplete]);
        r.status(score, 5, n + 1, n + 1, limit - 1);
        r.interval(next);
    }
    r.demo(1, 18, 192, |_, _| {});
    r
}

#[test]
fn d08_tie_pays_and_only_home_caps_on_the_way_to_games() {
    let mut r = easy_fourth_round();
    r.all(1);
    assert_eq!(r.pulse(Response), [RoundComplete]);
    r.status(10, 5, 2, 2, 191);
    r.exit();
    assert_eq!(r.tape.used, 52);
    let (mut state, save) = r.settle(
        (ConfirmedExit, 10, 0),
        (30, 1),
        (10, 10, false),
        (99_999_980, 99_999_999),
    );
    state.enter_home();
    assert_eq!(
        (state.balances().arcade_bits, state.balances().gems),
        (99_999_999, 99_999_999)
    );
    assert_eq!(
        (save.balances.arcade_bits, save.balances.gems),
        (100_000_010, 100_000_000)
    );
    assert_eq!(state.record(Game::LemoYuniDance, Easy), 10);
}

#[test]
fn d09_first_gem_and_retry_resets_board_not_economy() {
    let mut r = Run::new(Hard);
    r.ready(HIGH_HARD);
    r.demo(3, 18, 98, |_, _| {});
    for (s, d) in [(L, Up), (L, Up), (L, Right), (R, Down), (R, Left), (R, Up)] {
        r.press(s, d);
    }
    assert_eq!(r.pulse(Response), [RoundComplete]);
    r.status(5, 4, 4, 4, 97);
    r.exit();
    let (mut state, _) = r.settle((ConfirmedExit, 5, 0), (20, 1), (4, 5, true), ORDINARY);
    assert_eq!(r.tape.used, 21);
    r.tape.provisional();
    assert!(r.game.retry(&mut r.tape));
    assert_eq!(
        (
            r.board().phase_left,
            r.board().left.last,
            r.board().right.last
        ),
        (30, None, None)
    );
    r.ready(LOW_HARD);
    r.status(0, 5, 1, 1, 98);
    assert_eq!(
        (
            r.board().round,
            r.board().preview.difficulty(),
            r.board().preview.reward()
        ),
        (1, Hard, Reward::default())
    );
    assert_eq!(
        (
            r.board().callback,
            r.board().phase_left,
            r.board().notes_per_side,
            r.tape.used
        ),
        (Some(Demo), 36, 2, 42)
    );
    assert_eq!(r.game.results_frame(37, &mut state), None);
    assert_eq!(
        (
            state.balances().arcade_bits,
            state.balances().gems,
            state.record(Game::LemoYuniDance, Hard)
        ),
        (120, 8, 5)
    );
}

fn checkpoint(d: Difficulty, round: u64, length: Option<Length>) -> Run {
    let mut game = LemoYuniDance::at_entry(d, 40, [[Left; 5]; 2]);
    game.board.round = round;
    game.board.play_enabled = true;
    let mut tape = Tape::default();
    tape.round(length);
    let mut events = Vec::new();
    game.prepare(&mut tape, &mut events);
    assert!(events.is_empty() && tape.draws.is_empty());
    Run { game, tape }
}

#[test]
fn d10_zero_limit_requests_negative_infinity_in_both_modes() {
    for (d, round) in [(Easy, 100), (Hard, 50)] {
        let mut r = checkpoint(d, round, None);
        r.demo(4, 8, 0, |_, _| {});
        assert_eq!(r.pulse(Response), [TimedOut, Finished(OutOfLives)]);
        r.status(0, -1, 1, 1, -1);
        assert_eq!(
            (r.board().bar_scale, r.board().callback, r.tape.used),
            (Some(f64::NEG_INFINITY), Some(Interval), 10)
        );
        r.settle((OutOfLives, 0, -1), (0, 0), (1, 1, false), ORDINARY);
    }
}

#[test]
fn d11_dialog_does_not_pause_and_yes_finishes_in_its_event() {
    let mut r = Run::new(Easy);
    r.ready(None);
    r.demo(1, 20, 198, |r, j| {
        if j == 15 {
            r.game.input(Input::OpenExit);
        }
        if j == 18 {
            r.game.input(Input::DismissExit);
        }
        assert_eq!(r.board().exit_dialog, (15..18).contains(&j));
    });
    r.game.input(Input::OpenExit);
    assert!(r.pulse(Response).is_empty());
    r.game.input(Input::DismissExit);
    assert!(r.pulse(Response).is_empty());
    r.status(0, 5, 1, 1, 196);
    r.press(L, Up);
    r.exit();
    assert!(r.press(R, Down).is_empty());
    assert!(r.pulse(Response).is_empty());
    r.status(1, 0, 2, 1, 196);
    r.settle((ConfirmedExit, 1, 0), (3, 0), (1, 1, false), ORDINARY);
}

#[test]
fn d12_exit_before_ready_with_and_without_late_notice() {
    for late_notice in [false, true] {
        let mut r = Run::new(Easy);
        r.exit();
        r.status(0, 0, 1, 1, 120);
        assert_eq!((r.tape.used, r.board().callback), (10, Some(ReadyFrame54)));
        if late_notice {
            r.tape.round(None);
            assert_eq!(r.pulse(ReadyFrame54), [Finished(ConfirmedExit)]);
            assert_eq!(
                (r.board().callback, r.board().phase_left, r.tape.used),
                (Some(Demo), 20, 20)
            );
            r.status(0, 0, 1, 1, 198);
        }
        r.settle((ConfirmedExit, 0, 0), (0, 0), (2, 2, false), ORDINARY);
    }
}

#[test]
fn d13_nine_points_below_gem_threshold() {
    let mut r = easy_fourth_round();
    r.press(L, Up);
    assert!(r.pulse(Response).is_empty());
    r.status(9, 5, 2, 1, 191);
    r.exit();
    r.settle((ConfirmedExit, 9, 0), (27, 0), (11, 11, false), ORDINARY);
}

#[test]
fn invalid_directions_and_unregistered_callbacks_cannot_advance_or_queue_input() {
    let mut r = Run::new(Easy);
    let before = *r.board();
    for bad in [i64::MIN, -1, 0, 5, 257, i64::MAX] {
        assert_eq!(Direction::try_from(bad), Err(InvalidDirection(bad)));
    }
    assert!(!r.game.retry(&mut r.tape));
    assert_eq!(r.game.results_frame(37, &mut ArcadeState::default()), None);
    for stale in [Demo, Response, Interval] {
        assert!(r.pulse(stale).is_empty());
    }
    assert_eq!(*r.board(), before);
    r.ready(None);
    let before = *r.board();
    for stale in [ReadyFrame54, Response, Interval] {
        assert!(r.pulse(stale).is_empty());
    }
    assert_eq!(*r.board(), before);
    r.demo(1, 20, 198, |_, _| {});
    r.game.input(Input::OpenExit);
    r.all(1);
    r.status(2, 5, 2, 2, 198);
    assert_eq!(r.pulse(Response), [RoundComplete]);
    r.interval(None);
    assert!(r.board().exit_dialog);
    assert_eq!(
        (r.board().left.last, r.board().right.last),
        (Some(Up), Some(Down))
    );
    assert_eq!(
        (r.board().left.marks, r.board().right.marks),
        ([Mark::Untried; 5], [Mark::Untried; 5])
    );
}

#[test]
fn late_notice_after_payment_delivers_demo_but_cannot_reissue_ticket() {
    let mut r = Run::new(Easy);
    r.exit();
    let (mut state, save) = r.settle((ConfirmedExit, 0, 0), (0, 0), (2, 2, false), ORDINARY);
    r.tape.round(None);
    assert_eq!(r.pulse(ReadyFrame54), [Finished(ConfirmedExit)]);
    assert_eq!(
        r.pulse(Demo),
        [Event::Cue {
            position: 1,
            left: Up,
            right: Down
        }]
    );
    for _ in 2..=20 {
        r.pulse(Demo);
    }
    assert!(r.board().answer_enabled && !r.board().play_enabled);
    assert!(r.press(L, Up).is_empty());
    r.status(0, 0, 1, 1, 198);
    assert_eq!(r.game.results_frame(37, &mut state), None);
    assert_eq!(state.balances(), save.balances);
    assert!(r.tape.draws.is_empty());
}

#[test]
fn retry_skips_home_even_with_balances_above_the_cap() {
    let mut r = Run::new(Easy);
    r.ready(None);
    r.demo(1, 20, 198, |_, _| {});
    r.all(1);
    r.exit();
    let (mut state, save) = r.settle(
        (ConfirmedExit, 2, 0),
        (6, 0),
        (2, 2, false),
        (99_999_998, 100_000_001),
    );
    r.tape.provisional();
    assert!(r.game.retry(&mut r.tape));
    r.ready(None);
    assert_eq!(r.game.results_frame(37, &mut state), None);
    assert_eq!(
        (state.balances().arcade_bits, state.balances().gems),
        (100_000_004, 100_000_001)
    );
    assert_eq!(save.balances, state.balances());
}

#[test]
fn zero_limit_allows_input_before_first_pulse() {
    for (d, round) in [(Easy, 100), (Hard, 50)] {
        let mut r = checkpoint(d, round, None);
        r.demo(4, 8, 0, |_, _| {});
        r.all(4);
        r.status(8, 5, 5, 5, 0);
        assert_eq!(r.pulse(Response), [RoundComplete, TimedOut]);
        r.status(8, 7, 5, 5, -1);
        assert_eq!(r.board().bar_scale, Some(f64::NEG_INFINITY));
        assert_eq!(
            (r.board().ended, r.board().callback, r.board().phase_left),
            (None, Some(Interval), 30)
        );
    }
}

#[test]
fn timeout_does_not_count_a_miss_as_pending() {
    let mut r = Run::new(Hard);
    r.ready(LOW_HARD);
    r.demo(2, 18, 98, |_, _| {});
    r.wait_response(97);
    r.press(L, Down);
    r.press(R, Down);
    r.status(1, 4, 2, 2, 1);
    assert_eq!(r.pulse(Response), [TimedOut]);
    r.status(1, 4, 2, 2, 0);
}

#[test]
fn both_ends_of_every_demo_band_and_length_range() {
    for (d, first, last, tier, spacing, lo, hi) in [
        (Easy, 1, 2, 1, 20, 1, 1),
        (Easy, 3, 10, 2, 18, 1, 2),
        (Easy, 11, 20, 3, 16, 2, 3),
        (Easy, 21, 30, 4, 14, 2, 3),
        (Easy, 31, 40, 5, 12, 3, 3),
        (Easy, 41, 50, 6, 10, 3, 4),
        (Easy, 51, u64::MAX, 7, 8, 4, 4),
        (Hard, 1, 5, 2, 18, 2, 3),
        (Hard, 6, 10, 3, 16, 3, 3),
        (Hard, 11, 15, 4, 14, 3, 4),
        (Hard, 16, 20, 5, 12, 3, 4),
        (Hard, 21, 25, 6, 10, 4, 4),
        (Hard, 26, u64::MAX, 7, 8, 4, 4),
    ] {
        for (round, n) in [(first, lo), (last, hi)] {
            let r = checkpoint(d, round, (lo != hi).then_some((lo, hi, n)));
            assert_eq!(
                (
                    r.board().tier,
                    r.board().notes_per_side,
                    r.board().phase_left
                ),
                (tier, n, n * spacing)
            );
            let cues: Vec<_> = (1..=n)
                .rev()
                .map(|i| i * spacing)
                .chain(std::iter::repeat(0))
                .take(5)
                .collect();
            assert_eq!(r.board().cues.as_slice(), cues);
        }
    }
}

#[test]
fn prepared_deadlines_at_discontinuities_and_all_late_plateaus() {
    for (d, round, length, limit) in [
        (Easy, 50, Some((3, 4, 3)), 100),
        (Easy, 51, None, 49),
        (Easy, 99, None, 1),
        (Easy, 100, None, 0),
        (Hard, 25, None, 50),
        (Hard, 26, None, 24),
        (Hard, 49, None, 1),
        (Hard, 50, None, 0),
    ] {
        let r = checkpoint(d, round, length);
        assert_eq!(
            (r.board().response_limit, r.board().response_left),
            (limit, limit)
        );
    }
    for (d, start, width, limits) in [
        (
            Easy,
            101,
            10,
            &[50, 45, 40, 35, 30, 25, 22, 20, 18, 16, 14, 12, 10, 8, 6][..],
        ),
        (Hard, 51, 5, &[25, 23, 21, 19, 17, 15, 13, 11, 9, 7, 5][..]),
    ] {
        for (i, &limit) in limits.iter().enumerate() {
            let first = start + i as u64 * width;
            for round in [first, first + width - 1] {
                let r = checkpoint(d, round, None);
                assert_eq!(
                    (r.board().response_limit, r.board().response_left),
                    (limit, limit),
                    "{d:?} {round}"
                );
            }
        }
    }
}
