use super::*;
use crate::arcade::{Balances, Reward, SaveRequest};
use collision::Shape;
use std::collections::VecDeque;
use Difficulty::{Easy, Hard};
use Input::*;
use Pulse::*;
use Quality::{Low, Medium};
use Side::{Left, Right};
use Target::{Aim, Wall};

const Z: u64 = 0;
const M: u64 = 1 << 63;
const Q: u64 = 3 << 62;
const H: u64 = 2047 << 53;

#[derive(Default)]
struct Tape {
    words: VecDeque<u64>,
    draws: Vec<(Draw, u16, u16)>,
    expected: VecDeque<(u8, Target, Option<bool>)>,
    queries: Vec<Query>,
    synthetic: bool,
}

impl Tape {
    fn done(&self) {
        assert!(
            self.words.is_empty(),
            "unused samples: {}",
            self.words.len()
        );
        assert!(
            self.expected.is_empty(),
            "missing queries: {:?}",
            self.expected
        );
    }

    fn shot(&mut self, slots: impl IntoIterator<Item = u8>, hits: Option<&[u8]>) {
        self.expected.extend(
            slots
                .into_iter()
                .map(|n| (n, Aim, hits.map(|v| v.contains(&n)))),
        );
    }

    fn wall(&mut self, n: u8, side: Side, answer: Option<bool>) {
        self.expected.push_back((n, Wall(side), answer));
    }
}

impl Source for Tape {
    fn sample(&mut self, usage: Draw, range: RangeInclusive<u16>) -> u64 {
        self.draws.push((usage, *range.start(), *range.end()));
        self.words
            .pop_front()
            .unwrap_or_else(|| panic!("unexpected draw: {usage:?}"))
    }

    fn intersects(&mut self, q: Query) -> bool {
        self.queries.push(q);
        let (slot, target, answer) = self.expected.pop_front().expect("unexpected consultation");
        assert_eq!((q.slot, q.target), (slot, target));
        if let Some(answer) = answer {
            return answer;
        }
        if self.synthetic {
            let aim = Shape {
                local: [[0.0, 10.0]; 2],
                origin: [0.0; 2],
                child_offset: [0.0; 2],
                scale: [1.0; 2],
            };
            let runner = Shape {
                local: [[0.0, 2.0], [0.0, 6.0]],
                origin: [q.clip.x.pixels(), q.clip.y.pixels()],
                ..aim
            };
            q.quality
                .overlaps(q.clip.has_geometry.then_some(runner), Some(aim))
        } else {
            q.intersects()
        }
    }
}

type Session = UsagiVsNeko<Tape>;

fn entry(d: Difficulty, words: impl IntoIterator<Item = u64>) -> Session {
    let mut tape = Tape::default();
    tape.words.extend(words);
    UsagiVsNeko::with_source(d, Medium, tape)
}

fn checkpoint(d: Difficulty) -> Session {
    let mut g = entry(d, [Z; 40]);
    g.source.done();
    g.source.draws.clear();
    g.pulse(ReadyFrame54);
    g.board.camera_x = g.board.ground.pixels();
    for r in &mut g.board.runners {
        r.spawn_left = 450;
        r.world_x = 900;
        r.clip.x = Twips::from_pixels(900.0 + g.board.camera_x);
        r.clip.y = Twips(0);
        r.show(false);
    }
    g
}

fn ground(g: &mut Session, x: f64) {
    g.board.ground = Twips::from_pixels(x);
    g.board.camera_x = x;
    for r in &mut g.board.runners {
        r.clip.x = Twips::from_pixels(r.world_x as f64 + x);
    }
}

fn present(g: &mut Session, n: u8) -> &mut Runner {
    let r = &mut g.board.runners[usize::from(n - 1)];
    r.spawn_left = 1;
    r.still_left = 11;
    r.clip.y = Twips(5860);
    r.show(true);
    r
}

fn score(g: &mut Session, p: u64) {
    g.board.preview = Preview::at_score(Game::UsagiVsNeko, g.board.preview.difficulty(), p);
}

fn ticks(g: &mut Session, n: usize) {
    for _ in 0..n {
        g.pulse(Tick);
    }
}

fn exit(g: &mut Session) -> Vec<Event> {
    g.input(OpenExit);
    g.input(ConfirmExit)
}

fn profile(d: Difficulty, record: &str, balances: &str) -> ArcadeState {
    let mut tokens = [""; 475];
    (tokens[138], tokens[148]) = if d == Easy {
        (record, "77")
    } else {
        ("77", record)
    };
    ArcadeState::from_loaded_tokens(&tokens.join("|"), balances)
}

fn pay(g: &mut Session, a: &mut ArcadeState) -> SaveRequest {
    let before = a.balances();
    assert_eq!(g.results_frame(3, a), Some(ResultEvent::SoundRequested));
    assert_eq!(g.results_frame(36, a), None);
    assert_eq!(a.balances(), before);
    let Some(ResultEvent::Save(save)) = g.results_frame(37, a) else {
        panic!("missing save")
    };
    assert_eq!(g.results_frame(44, a), Some(ResultEvent::Stopped));
    assert_eq!(g.results_frame(37, a), None);
    assert_eq!(a.balances(), save.balances);
    save
}

#[test]
fn u01_entry_draw_order_and_closed_gate() {
    for (d, stride) in [(Easy, 50), (Hard, 20)] {
        let mut g = entry(d, [Z, Q, M, H].into_iter().flat_map(|v| [v; 10]));
        let mut expected = Vec::new();
        for n in 1..=10 {
            expected.push((Draw::ProvisionalX(n), 550, 1749));
        }
        for n in 1..=10 {
            let w = (50 * u16::from(n - 1)).max(1);
            expected.push((Draw::ProvisionalWait(n), w, w));
        }
        for n in 1..=10 {
            let w = (stride * u16::from(n - 1)).max(5);
            expected.push((Draw::LifeWait(n), w, w));
        }
        for n in 1..=10 {
            expected.push((Draw::LifeX(n), 550, 1749));
        }
        assert_eq!(g.source.draws, expected);
        assert!(g.board.runners.iter().all(|r| r.world_x == 1749));
        assert_eq!(g.board.runners[0].clip.x, Twips(24788));
        let initial = g.snapshot().clone();
        g.pulse(Tick);
        for input in [ZoneEnter(Left), Boost, Fire, Reload] {
            assert!(g.input(input).is_empty());
        }
        for input in [KeyDown(Left), KeyDown(Right), KeyUp(Left)] {
            g.input(input);
        }
        assert_eq!(g.snapshot(), &initial);
        assert_eq!(
            (initial.camera_x, initial.ammo, initial.chat_left),
            (900.0, 20, 100)
        );
        g.pulse(ReadyFrame54);
        g.pulse(Tick);
        assert_eq!(
            (g.board.camera_x, g.board.threat, g.board.chat_left),
            (-966.95, 0, 99)
        );
        assert_eq!(
            (g.board.runners[0].spawn_left, g.board.runners[1].spawn_left),
            (4, stride - 1)
        );
        assert!(g
            .board
            .runners
            .iter()
            .all(|r| !r.clip.visible && !r.marker_visible && r.clip.x == Twips(15641)));
        g.source.done();
    }
}

#[test]
fn u02_spawn_visibility_and_first_step() {
    for d in [Easy, Hard] {
        let mut g = entry(d, [Z; 40]);
        g.pulse(ReadyFrame54);
        g.source.words.extend([Q, Z, Z]);
        ticks(&mut g, 2);
        assert!(g.pulse(Tick).contains(&Event::Runner(1, Pose::Spawn)));
        let r = g.board.runners[0];
        assert_eq!(
            (r.spawn_left, r.heading, r.clip.y, r.still_left),
            (2, Some(Right), Twips(5860), 11)
        );
        assert!(!r.clip.visible);
        g.pulse(Tick);
        assert_eq!((g.board.runners[0].spawn_left, g.board.threat), (1, 1));
        assert!(!g.board.runners[0].clip.visible);
        g.pulse(Tick);
        assert!(g.board.runners[0].clip.visible && g.board.runners[0].marker_visible);
        assert_eq!(g.board.runners[0].still_left, 10);
        ticks(&mut g, 9);
        assert_eq!(
            (g.board.runners[0].still_left, g.board.runners[0].world_x),
            (1, 550)
        );
        g.source.wall(1, Left, Some(false));
        g.pulse(Tick);
        let r = g.board.runners[0];
        assert_eq!(
            (r.leg_left, r.heading, r.world_x, r.clip.x, g.board.threat),
            (48, Some(Left), 540, Twips(-8539), 12)
        );
        g.source.done();
    }
}

#[test]
fn u03_boost_parallax_and_overshoot() {
    let mut g = checkpoint(Easy);
    ground(&mut g, -1790.0);
    g.board.back = Twips(-8000);
    g.board.front = Twips(-32000);
    g.input(KeyDown(Right));
    g.input(Boost);
    let planes = |b: &Snapshot| [b.back, b.ground, b.front].map(Twips::pixels);
    g.pulse(Tick);
    assert_eq!(planes(&g.board), [-409.25, -1827.0, -1674.0]);
    assert_eq!(
        (
            g.board.boost_left,
            g.board.boost_bar,
            g.board.camera_marker_x
        ),
        (19, Some(1.0), Some(231.75))
    );
    g.input(Boost);
    g.pulse(Tick);
    assert_eq!(planes(&g.board), [-409.25, -1827.0, -1674.0]);
    assert_eq!(g.board.boost_left, 18);
    g.input(KeyDown(Left));
    g.pulse(Tick);
    assert_eq!(planes(&g.board), [-400.5, -1792.0, -1604.0]);
    assert_eq!(g.board.boost_left, 17);
    g.source.done();
    let mut g = checkpoint(Easy);
    ground(&mut g, -4.0);
    g.input(ZoneEnter(Left));
    for _ in 0..2 {
        g.pulse(Tick);
        assert_eq!(g.board.ground.pixels(), 14.0);
    }
    g.source.done();
}

#[test]
fn u04_wall_sees_new_ground_old_clip_and_current_mirror() {
    for native in [false, true] {
        let mut g = checkpoint(Easy);
        ground(&mut g, -100.0);
        let r = present(&mut g, 1);
        r.world_x = 480;
        r.clip.x = Twips(7600);
        r.still_left = 1;
        r.heading = Some(Left);
        r.leg_left = 8;
        let probe = |g: &Session| {
            g.board.runners[0]
                .query(1, Wall(Left), Medium, g.board.ground)
                .intersects()
        };
        assert!(probe(&g));
        g.input(KeyDown(Right));
        for (i, (side, hit, old, x, world, dir)) in [
            (Left, false, 380, 352, 470, Left),
            (Left, true, 352, 342, 460, Right),
            (Right, false, 342, 352, 470, Right),
        ]
        .into_iter()
        .enumerate()
        {
            if i == 1 {
                g.input(KeyUp(Right));
            }
            g.source.wall(1, side, (!native).then_some(hit));
            g.pulse(Tick);
            let q = g.source.queries[i];
            let r = g.board.runners[0];
            assert_eq!(
                (q.ground, q.clip.x, q.world_x, q.clip.mirrored),
                (Twips(-2360), Twips(old * 20), world, side == Right)
            );
            assert_eq!(
                (r.clip.x, r.heading, r.leg_left),
                (Twips(x * 20), Some(dir), 7 - i as u8)
            );
            if i == 0 {
                assert!(probe(&g));
            }
        }
        g.source.done();
    }
}

#[test]
fn u05_one_cartridge_three_hits_including_hidden_runner() {
    for (d, bits) in [(Easy, 21), (Hard, 35)] {
        for native in [false, true] {
            let mut g = checkpoint(d);
            score(&mut g, 4);
            g.board.threat = 32;
            g.board.ammo = 2;
            for n in [1, 2, 10] {
                present(&mut g, n);
            }
            g.board.runners[0].death_left = 5;
            g.board.runners[4].spawn_left = 9;
            g.board.runners[4].clip.y = Twips(5860);
            for i in [0, 1, 4, 9] {
                g.board.runners[i].clip.x = Twips(9000);
            }
            g.source.words.extend([Z; 6]);
            g.source.shot(2..=10, (!native).then_some(&[2, 5, 10][..]));
            let hits: Vec<_> = g
                .input(Fire)
                .into_iter()
                .filter_map(|e| match e {
                    Event::Hit {
                        slot,
                        threat,
                        score,
                    } => Some((slot, threat, score)),
                    _ => None,
                })
                .collect();
            assert_eq!(hits, [(2, 17, 5), (5, 2, 6), (10, 0, 7)]);
            for i in [1, 4, 9] {
                assert_eq!(
                    (g.board.runners[i].death_left, g.board.runners[i].heading),
                    (10, None)
                );
            }
            assert!(!g.board.runners[4].clip.visible);
            assert_eq!(g.board.runners[0].death_left, 5);
            assert!(g.input(Fire).is_empty());
            assert_eq!(
                (g.board.ammo, g.board.shot_wait, g.board.chat_left),
                (1, 7, 100)
            );
            assert_eq!(g.board.preview.reward(), Reward { bits, gems: 1 });
            g.source.done();
        }
    }
}

#[test]
fn u06_last_cartridge_and_37_active_reload_ticks() {
    let mut g = checkpoint(Easy);
    g.board.ammo = 2;
    g.source.shot(1..=10, Some(&[]));
    g.input(Fire);
    ticks(&mut g, 6);
    assert_eq!(g.board.shot_wait, 1);
    assert!(g.input(Fire).is_empty());
    g.pulse(Tick);
    g.source.shot(1..=10, Some(&[]));
    g.input(Fire);
    g.input(Reload);
    assert_eq!(
        (g.board.ammo, g.board.shot_wait, g.board.reload_left),
        (0, 7, 74)
    );
    assert!(g.board.reload_visible);
    for n in 1..=36 {
        g.pulse(Tick);
        assert_eq!(g.board.reload_left, 74 - 2 * n);
        assert_eq!(g.board.reload_scale, Some(f64::from(75 - 2 * n) / 74.0));
        assert!(g.board.reload_visible);
    }
    assert!(g.input(Fire).is_empty());
    g.pulse(Tick);
    assert!(!g.board.reload_visible);
    assert_eq!((g.board.ammo, g.board.reload_left), (20, 0));
    g.source.shot(1..=10, Some(&[]));
    g.input(Fire);
    assert_eq!(
        (
            g.board.ammo,
            g.board.shot_wait,
            g.board.lives,
            g.board.preview.score()
        ),
        (19, 7, 3, 0)
    );
    g.source.done();
}

#[test]
fn u07_ninth_death_visit_rearms_without_draining_threat() {
    for (d, wait) in [(Easy, 399), (Hard, 239)] {
        let mut g = checkpoint(d);
        present(&mut g, 3).leg_left = 8;
        g.board.threat = 10;
        g.source.words.extend([Z, Z, H, Z]);
        g.source.shot(1..=10, Some(&[3]));
        g.input(Fire);
        assert_eq!(
            (
                g.board.preview.score(),
                g.board.threat,
                g.board.runners[2].death_left
            ),
            (1, 0, 10)
        );
        for n in 1..=8 {
            g.pulse(Tick);
            assert_eq!((g.board.runners[2].death_left, g.board.threat), (10 - n, n));
        }
        g.pulse(Tick);
        let r = g.board.runners[2];
        assert_eq!(
            (
                r.spawn_left,
                r.world_x,
                r.clip.y,
                r.death_left,
                r.leg_left,
                g.board.threat
            ),
            (wait, 550, Twips(0), 0, 8, 8)
        );
        assert!(!r.clip.visible && !r.marker_visible);
        g.source.done();
    }
}

#[test]
fn u08_spawn_wait_has_priority_over_death() {
    for wait in [3, 2] {
        let mut g = checkpoint(Easy);
        g.board.runners[0].spawn_left = wait;
        g.board.runners[0].clip.y = Twips(5860);
        g.source.words.extend([Z, Z]);
        if wait == 3 {
            g.source.words.push_back(Q);
        }
        g.source.shot(1..=10, Some(&[1]));
        g.input(Fire);
        let events = g.pulse(Tick);
        let r = g.board.runners[0];
        if wait == 3 {
            assert!(events.contains(&Event::Runner(1, Pose::Spawn)));
            assert_eq!(
                (r.spawn_left, r.death_left, r.heading, r.still_left),
                (2, 0, Some(Right), 11)
            );
        } else {
            assert_eq!((r.spawn_left, r.death_left, g.board.threat), (1, 10, 1));
        }
        g.pulse(Tick);
        let r = g.board.runners[0];
        assert_eq!(r.spawn_left, 1);
        assert!(!r.clip.visible);
        assert_eq!(
            (r.death_left, g.board.threat),
            if wait == 3 { (0, 1) } else { (9, 2) }
        );
        assert_eq!(g.board.preview.score(), 1);
        g.source.done();
    }
}

#[test]
fn u09_order_relative_to_fatal_threshold() {
    for shoot_first in [true, false] {
        let mut g = checkpoint(Hard);
        present(&mut g, 1);
        score(&mut g, 4);
        g.board.lives = 1;
        g.board.threat = 130;
        if shoot_first {
            g.source.shot(1..=10, Some(&[1]));
            g.source.words.extend([Z; 2]);
            g.input(Fire);
            assert_eq!(g.board.threat, 115);
            g.pulse(Tick);
            assert_eq!(
                (
                    g.board.threat,
                    g.board.runners[0].death_left,
                    g.board.popup,
                    g.board.lives
                ),
                (116, 9, Popup::Idle, 1)
            );
            exit(&mut g);
        } else {
            assert!(g.pulse(Tick).contains(&Event::StartPopup));
            assert!(g.input(Fire).is_empty());
            assert_eq!(
                (
                    g.board.threat,
                    g.board.threat_scale,
                    g.board.ammo,
                    g.board.lives
                ),
                (131, 131.0 / 130.0, 20, 1)
            );
            assert!(g.pulse(PopupFrame37).contains(&Event::LifeLost(0)));
            g.pulse(PopupFrame51);
            assert!(!g.board.play_enabled && !g.board.tick_registered);
        }
        let mut a = profile(Hard, "0", "7|0|0|100");
        let save = pay(&mut g, &mut a);
        assert_eq!(
            (save.balances.arcade_bits, save.balances.gems),
            if shoot_first { (125, 8) } else { (120, 7) }
        );
        g.source.done();
    }
}

#[test]
fn u10_three_lives_402_ticks_and_exact_local_draw_counts() {
    for (d, counts, stride) in [(Easy, [76, 116, 116], 50), (Hard, [94, 134, 134], 20)] {
        let mut g = entry(d, [Z; 40]);
        g.pulse(ReadyFrame54);
        let mut total = 0;
        for (life, count) in counts.into_iter().enumerate() {
            let start = if life == 0 { 0 } else { g.source.draws.len() };
            g.source
                .words
                .extend(vec![Z; count - if life == 0 { 40 } else { 0 }]);
            if life != 0 {
                assert!(g.pulse(PopupFrame51).contains(&Event::LifePrepared));
            }
            for t in 1..=134 {
                for n in 1..=10 {
                    if t >= 10 + (stride * (usize::from(n) - 1)).max(5) {
                        g.source.wall(n, Left, Some(false));
                    }
                }
                let events = g.pulse(Tick);
                total += 1;
                assert_eq!(g.board.threat, t.saturating_sub(3) as u8);
                if t == 3 {
                    assert!(events.contains(&Event::Runner(1, Pose::Spawn)));
                }
                assert_eq!(events.contains(&Event::StartPopup), t == 134);
            }
            assert_eq!(g.source.draws.len() - start, count);
            g.source.done();
            assert_eq!(g.pulse(PopupFrame3), [Event::RivalPortrait(2)]);
            let events = g.pulse(PopupFrame37);
            assert!(events.contains(&Event::LifeLost(2 - life as i8)));
            assert!(g.pulse(PopupFrame37).is_empty());
        }
        assert_eq!(total, 402);
        assert!(g.pulse(PopupFrame51).is_empty());
        assert_eq!(
            (g.board.lives, g.board.ended),
            (0, Some(EndReason::OutOfLives))
        );
        let mut a = profile(d, "0", "7|0|0|100");
        let before = a.balances();
        let save = pay(&mut g, &mut a);
        assert_eq!((save.new_record, save.balances), (None, before));
        g.source.done();
    }
}

#[test]
fn u11_only_life_preparation_state_is_reset_at_51() {
    let mut g = checkpoint(Hard);
    ground(&mut g, -1000.0);
    present(&mut g, 1).still_left = 9;
    score(&mut g, 7);
    g.board.lives = 2;
    g.board.threat = 130;
    g.board.ammo = 9;
    g.board.shot_wait = 4;
    g.board.boost_left = 3;
    g.board.chat_left = 8;
    g.input(Reload);
    g.input(KeyDown(Right));
    g.pulse(Tick);
    let counters = |b: &Snapshot| (b.reload_left, b.shot_wait, b.boost_left, b.chat_left);
    assert_eq!(counters(&g.board), (72, 3, 2, 7));
    assert_eq!(g.board.camera_x, -1020.0);
    let clip = g.board.runners[0].clip;
    assert!(clip.visible);
    assert_eq!(g.board.runners[0].still_left, 8);
    g.pulse(PopupFrame37);
    assert_eq!(g.board.lives, 1);
    g.input(KeyDown(Left));
    let frozen = g.snapshot().clone();
    g.pulse(Tick);
    assert_eq!(g.snapshot(), &frozen);
    g.source.words.extend([M; 20]);
    g.pulse(PopupFrame51);
    assert!(g
        .board
        .runners
        .iter()
        .all(|r| r.world_x == 1150 && r.heading.is_none() && r.leg_left == 0 && r.death_left == 0));
    assert_eq!(
        g.board.runners.map(|r| r.spawn_left),
        [5, 20, 40, 60, 80, 100, 120, 140, 160, 180]
    );
    assert_eq!(
        (g.board.runners[0].clip, g.board.runners[0].still_left),
        (clip, 8)
    );
    assert_eq!(counters(&g.board), (72, 3, 2, 7));
    assert_eq!(g.board.preview.reward(), Reward { bits: 35, gems: 1 });
    assert_eq!(
        (g.board.ammo, g.board.threat, g.board.camera_x, g.board.pan),
        (9, 0, -1020.0, Some(Left))
    );
    g.pulse(Tick);
    assert_eq!(counters(&g.board), (70, 2, 1, 6));
    assert_eq!(g.board.camera_x, -1001.0);
    assert_eq!(g.board.runners[0].spawn_left, 4);
    assert!(!g.board.runners[0].clip.visible);
    g.source.done();
}

#[test]
fn u12_periodic_chat_then_four_distinct_slot_branches() {
    let mut g = checkpoint(Hard);
    g.board.chat_left = 1;
    g.board.runners[0].spawn_left = 3;
    present(&mut g, 2).still_left = 1;
    for n in [3, 4] {
        present(&mut g, n).death_left = 2;
    }
    g.source.words.extend([M, Q, H, Q, H, Z, Z, H, H, Z]);
    g.source.wall(2, Left, Some(false));
    g.pulse(Tick);
    use Draw::*;
    assert_eq!(
        g.source.draws,
        [
            (Message, 1, 100),
            (Icon, 3, 70),
            (ChatDelay, 5, 34),
            (SpawnHeading(1), 1, 2),
            (LegLength(2), 48, 247),
            (LegHeading(2), 1, 2),
            (RespawnWait(3), 120, 239),
            (RespawnX(3), 550, 1749),
            (RespawnWait(4), 120, 239),
            (RespawnX(4), 550, 1749)
        ]
    );
    assert_eq!(
        (g.board.message_roll, g.board.icon_pick, g.board.chat_left),
        (51, 54, 34)
    );
    assert_eq!(
        g.board.chat[0],
        ChatRow {
            message: super::Message::Roll(51),
            icon: 54
        }
    );
    assert_eq!(g.board.chat[1].message, super::Message::Intro(1));
    let [a, b, c, d, ..] = g.board.runners;
    assert_eq!(
        (a.spawn_left, a.heading, b.leg_left, b.heading, b.world_x),
        (2, Some(Right), 247, Some(Left), 890)
    );
    assert_eq!(
        (
            c.spawn_left,
            c.world_x,
            d.spawn_left,
            d.world_x,
            g.board.threat
        ),
        (120, 1749, 239, 550, 1)
    );
    g.source.done();
}

#[test]
fn u13_dialog_does_not_pause_or_pay() {
    let mut g = checkpoint(Easy);
    present(&mut g, 1);
    score(&mut g, 4);
    g.board.threat = 119;
    let mut a = profile(Easy, "0", "7|0|0|100");
    let before = a.balances();
    g.input(OpenExit);
    g.pulse(Tick);
    assert_eq!(g.board.threat, 120);
    assert!(g.board.exit_dialog);
    g.source.shot(1..=10, Some(&[1]));
    g.source.words.extend([Z; 2]);
    g.input(Fire);
    assert_eq!((g.board.threat, g.board.threat_scale), (105, 120.0 / 130.0));
    g.input(DismissExit);
    assert!(!g.board.exit_dialog);
    g.pulse(Tick);
    assert_eq!(g.board.threat, 106);
    assert!(exit(&mut g).contains(&Event::Runner(1, Pose::Respawn)));
    assert_eq!(g.board.lives, 0);
    assert!(!g.board.tick_registered && !g.board.play_enabled);
    assert_eq!(
        (a.record(Game::UsagiVsNeko, Easy), a.balances()),
        (0, before)
    );
    let save = pay(&mut g, &mut a);
    assert_eq!(save.new_record, Some((138, 5)));
    assert_eq!((save.balances.arcade_bits, save.balances.gems), (115, 8));
    g.source.done();
}

#[test]
fn u14_residual_ready_or_popup_does_not_rearm_tick_or_payment() {
    for fire in [true, false] {
        let mut g = entry(Easy, [Z; 40]);
        exit(&mut g);
        g.pulse(ReadyFrame54);
        assert!(g.board.play_enabled && !g.board.tick_registered);
        if fire {
            g.source.words.extend([Z; 2]);
            g.source.shot(1..=10, Some(&[2]));
            g.input(Fire);
        }
        let before = g.snapshot().clone();
        g.pulse(Tick);
        assert_eq!(g.snapshot(), &before);
        assert_eq!(
            (g.board.lives, g.board.ammo, g.board.shot_wait),
            if fire { (0, 19, 7) } else { (0, 20, 0) }
        );
        let mut a = profile(Easy, "0", "7|0|0|100");
        let save = pay(&mut g, &mut a);
        assert_eq!(
            (save.balances.arcade_bits, save.balances.gems),
            if fire { (103, 7) } else { (100, 7) }
        );
        g.source.done();
    }
    let mut g = checkpoint(Easy);
    present(&mut g, 1);
    g.board.threat = 130;
    g.pulse(Tick);
    exit(&mut g);
    let e = g.pulse(PopupFrame37);
    assert!(
        e.contains(&Event::LifeLost(-1)) && e.contains(&Event::Finished(EndReason::OutOfLives))
    );
    assert!(g.pulse(PopupFrame51).is_empty());
    assert_eq!(g.board.lives, 0);
    assert!(!g.board.tick_registered);
    let mut a = profile(Easy, "0", "7|0|0|100");
    let before = a.balances();
    assert_eq!(pay(&mut g, &mut a).balances, before);
    g.source.done();
}

#[test]
fn u15_tie_over_cap_retry_and_home() {
    let mut g = checkpoint(Hard);
    score(&mut g, 4);
    present(&mut g, 1);
    let mut a = profile(Hard, "5", "99999999|100000002|-2|99999990");
    let before = a.balances();
    g.source.words.extend([Z; 2]);
    g.source.shot(1..=10, Some(&[1]));
    g.input(Fire);
    exit(&mut g);
    assert_eq!(g.snapshot().preview.reward(), Reward { bits: 25, gems: 1 });
    assert_eq!(a.balances(), before);
    let save = pay(&mut g, &mut a);
    let over = Balances {
        arcade_bits: 100000015,
        gems: 100000000,
        ..before
    };
    assert_eq!((save.new_record, save.balances), (None, over));
    g.source.words.extend([Z; 40]);
    assert!(g.retry());
    let b = g.snapshot();
    assert_eq!(
        (
            b.lives,
            b.ammo,
            b.threat,
            b.preview.score(),
            b.preview.reward()
        ),
        (3, 20, 0, 0, Reward::default())
    );
    assert_eq!(b.preview.difficulty(), Hard);
    assert!(!b.play_enabled && b.ready_pending && b.tick_registered);
    assert_eq!(a.balances(), over);
    assert_eq!(g.results_frame(37, &mut a), None);
    exit(&mut g);
    let second = pay(&mut g, &mut a);
    assert_eq!((second.balances, second.new_record), (over, None));
    a.enter_home();
    assert_eq!(
        a.balances(),
        Balances {
            arcade_bits: 99999999,
            gems: 99999999,
            gold: 99999999,
            gacha_tickets: 0
        }
    );
    assert_eq!(
        (
            a.record(Game::UsagiVsNeko, Easy),
            a.record(Game::UsagiVsNeko, Hard)
        ),
        (77, 5)
    );
    let mut main = std::array::from_fn(|_| "unchanged".to_owned());
    let mut other = std::array::from_fn(|_| "untouched".to_owned());
    save.write_tokens(&mut main, &mut other);
    assert!(main.iter().all(|v| v == "unchanged"));
    assert_eq!(
        other[..4],
        ["100000000", "untouched", "untouched", "100000015"]
    );
    g.source.done();
}

#[test]
fn u16_two_pans_fixed_aim_and_exclusion_of_dying_slots() {
    for native in [false, true] {
        let mut g = checkpoint(Easy);
        for (n, world, mirrored) in [(1, 1400, false), (2, 1600, true), (3, 1450, true)] {
            let r = present(&mut g, n);
            r.world_x = world;
            r.clip.mirrored = mirrored;
        }
        ground(&mut g, -966.95);
        g.source.words.extend([Z; 6]);
        assert_eq!(
            g.board.runners[..3]
                .iter()
                .map(|r| r.clip.x.pixels())
                .collect::<Vec<_>>(),
            [433.05, 633.05, 483.05]
        );
        g.source.shot(1..=10, (!native).then_some(&[1, 3][..]));
        g.input(Fire);
        assert_eq!(g.board.preview.score(), 2);
        g.input(KeyDown(Right));
        ticks(&mut g, 8);
        assert_eq!(
            (
                g.board.threat,
                g.board.ground.pixels(),
                g.board.runners[1].clip.x.pixels()
            ),
            (8, -1110.95, 489.05)
        );
        assert_eq!(
            (g.board.runners[0].death_left, g.board.runners[2].death_left),
            (2, 2)
        );
        g.source
            .shot([2, 4, 5, 6, 7, 8, 9, 10], (!native).then_some(&[2][..]));
        g.input(Fire);
        assert_eq!(
            (g.board.threat, g.board.ammo, g.board.preview.reward()),
            (0, 18, Reward { bits: 9, gems: 0 })
        );
        g.source.done();
    }
}

#[test]
fn u17_synthetic_edge_decides_real_scoring_path() {
    for (x, hit) in [
        (9.95, true),
        (10.0, true),
        (10.05, true),
        (10.70, true),
        (10.75, false),
    ] {
        let mut g = checkpoint(Easy);
        g.board.threat = 15;
        let r = present(&mut g, 1);
        r.clip.x = Twips::from_pixels(x);
        r.clip.y = Twips(40);
        g.source.synthetic = true;
        g.source.shot(1..=10, None);
        if hit {
            g.source.words.extend([Z; 2]);
        }
        g.input(Fire);
        assert_eq!(
            (
                g.board.preview.score(),
                g.board.runners[0].death_left,
                g.board.threat
            ),
            if hit { (1, 10, 0) } else { (0, 0, 15) }
        );
        assert_eq!((g.board.ammo, g.board.shot_wait), (19, 7));
        g.source.done();
    }
}

fn query(quality: Quality, target: Target, x: i64, y: i64, mirrored: bool) -> Query {
    Query {
        slot: 1,
        target,
        quality,
        ground: Twips(-19339),
        world_x: 900,
        clip: Clip {
            x: Twips(x),
            y: Twips(y),
            mirrored,
            visible: true,
            has_geometry: true,
        },
    }
}

#[test]
fn u18_opposite_quality_decisions_at_two_real_corners() {
    for (x, y, low, medium) in [(7806, 2975, false, true), (7830, 2971, true, false)] {
        for (quality, expected) in [(Low, low), (Medium, medium)] {
            let mut q = query(quality, Aim, x, y, false);
            for visible in [true, false] {
                q.clip.visible = visible;
                assert_eq!(q.intersects(), expected);
            }
        }
    }
}

#[test]
fn u19_right_wall_one_twip_in_both_qualities() {
    for (quality, at_second) in [(Low, false), (Medium, true)] {
        assert!(!query(quality, Wall(Right), 25145, 5860, false).intersects());
        assert_eq!(
            query(quality, Wall(Right), 25146, 5860, false).intersects(),
            at_second
        );
    }
}

#[test]
fn u20_rearm_before_publication_and_empty_shape_control() {
    for (pose, y, before) in [(Pose::Respawn, 5860, true), (Pose::Death, 0, false)] {
        let mut g = checkpoint(Easy);
        ground(&mut g, -967.0);
        let r = &mut g.board.runners[0];
        r.pose = pose;
        r.clip.y = Twips(y);
        r.clip.x = Twips(9000);
        r.world_x = 997;
        let hit = |b: &Snapshot| b.runners[0].query(1, Aim, b.quality, b.ground).intersects();
        assert!(!g.board.runners[0].clip.visible);
        assert_eq!(hit(&g.board), before);
        g.pulse(Tick);
        assert_eq!(g.board.runners[0].clip.x, Twips(600));
        assert!(!hit(&g.board));
        assert!(!g.board.runners[0].clip.visible);
        g.source.done();
    }
    let mut q = query(Medium, Aim, 9000, 5860, false);
    q.clip.visible = false;
    for has_geometry in [true, false, true] {
        q.clip.has_geometry = has_geometry;
        assert_eq!(q.intersects(), has_geometry);
    }
}

#[test]
fn all_published_cut_endpoints_and_outside_neighbors() {
    for (quality, mirrored, bands) in [
        (
            Low,
            false,
            [(7830, 10130), (2971, 7709), (-12370, -9670), (25150, 27850)],
        ),
        (
            Low,
            true,
            [(7830, 10130), (2971, 7709), (-12370, -9670), (25150, 27850)],
        ),
        (
            Medium,
            false,
            [(7806, 10125), (2975, 7734), (-12385, -9686), (25146, 27845)],
        ),
        (
            Medium,
            true,
            [(7826, 10145), (2975, 7734), (-12365, -9666), (25166, 27865)],
        ),
    ] {
        for (i, (lo, hi)) in bands.into_iter().enumerate() {
            for (t, hit) in [(lo - 1, false), (lo, true), (hi, true), (hi + 1, false)] {
                let target = [Aim, Aim, Wall(Left), Wall(Right)][i];
                let (x, y) = if i == 1 { (9000, t) } else { (t, 5860) };
                assert_eq!(
                    query(quality, target, x, y, mirrored).intersects(),
                    hit,
                    "{quality:?} {target:?} {mirrored} ({x},{y})"
                );
            }
        }
    }
}

#[test]
fn fractional_setters_and_stage_grid_not_a_fixed_margin() {
    for sign in [-1.0, 1.0] {
        for (x, t) in [(0.049, 0), (0.051, 1), (1.075, 21)] {
            assert_eq!(Twips::from_pixels(sign * x), Twips(sign as i64 * t));
        }
    }
    let rect = Shape {
        local: [[0.0, 10.0]; 2],
        origin: [0.0; 2],
        child_offset: [0.0; 2],
        scale: [1.0; 2],
    };
    for (q, yes, no) in [(Low, 0.50, 0.55), (Medium, 0.70, 0.75)] {
        for axis in 0..2 {
            for (gap, hit) in [(yes, true), (no, false)] {
                let mut b = rect;
                b.origin[axis] = 10.0 + gap;
                assert_eq!(q.overlaps(Some(rect), Some(b)), hit);
                assert_eq!(q.overlaps(Some(b), Some(rect)), hit);
            }
        }
    }
    for (axis, negative) in [(0, true), (0, false), (1, true), (1, false)] {
        for (gap, hit) in [(0.70, true), (0.75, false)] {
            let mut b = Shape {
                local: [[0.0, 2.0], [0.0, 6.0]],
                origin: [2.0; 2],
                ..rect
            };
            b.origin[axis] = if negative {
                -b.local[axis][1] - gap
            } else {
                10.0 + gap
            };
            assert_eq!(Medium.overlaps(Some(rect), Some(b)), hit);
        }
    }
    for dx in [-0.05, 0.0, 0.05] {
        for dy in [-0.05, 0.0, 0.05] {
            let b = Shape {
                origin: [10.0 + dx, 10.0 + dy],
                ..rect
            };
            assert!(Medium.overlaps(Some(rect), Some(b)));
        }
    }
}

#[test]
fn boosted_pan_reverses_the_left_wall_decision_twice() {
    let mut g = checkpoint(Easy);
    ground(&mut g, -100.0);
    let r = present(&mut g, 1);
    r.world_x = 494;
    r.clip.x = Twips(7880);
    r.still_left = 1;
    r.heading = Some(Left);
    r.leg_left = 8;
    let wall = |b: &Snapshot| {
        b.runners[0]
            .query(1, Wall(Left), Medium, b.ground)
            .intersects()
    };
    assert!(!wall(&g.board));
    g.input(ZoneEnter(Left));
    g.input(Boost);
    g.source.wall(1, Left, None);
    g.pulse(Tick);
    let q = g.source.queries[0];
    assert_eq!(
        (q.ground, q.clip.x, q.world_x),
        (Twips(-1260), Twips(7880), 484)
    );
    assert!(q.intersects());
    assert!(!wall(&g.board));
    assert_eq!(g.board.runners[0].heading, Some(Right));
    assert_eq!(g.board.runners[0].marker_x, Some(-343.0 + 484.0 / 3.95));
    g.source.done();
}

#[test]
fn last_round_scores_all_ten_while_starting_reload() {
    let mut g = checkpoint(Hard);
    g.board.ammo = 1;
    for r in &mut g.board.runners {
        r.clip.x = Twips(9000);
        r.clip.y = Twips(5860);
    }
    g.source.shot(1..=10, None);
    g.source.words.extend([Z; 20]);
    g.input(Fire);
    assert_eq!(
        (g.board.ammo, g.board.reload_left, g.board.preview.score()),
        (0, 74, 10)
    );
    assert_eq!(g.board.preview.reward(), Reward { bits: 50, gems: 2 });
    assert!(g
        .board
        .runners
        .iter()
        .all(|r| !r.clip.visible && r.death_left == 10));
    assert!(g
        .board
        .chat
        .iter()
        .all(|r| r.message == Message::Roll(1) && r.icon == 3));
    g.source.done();
}

#[test]
fn seeded_session_and_retry_continue_one_reproducible_stream() {
    let mut a = UsagiVsNeko::new(Hard, Low, 472);
    let mut b = UsagiVsNeko::new(Hard, Low, 472);
    let first = a.board.runners.map(|r| r.world_x);
    assert_ne!(
        first,
        UsagiVsNeko::new(Hard, Low, 473)
            .board
            .runners
            .map(|r| r.world_x)
    );
    assert!(!a.retry());
    for p in std::iter::once(ReadyFrame54).chain([Tick; 130]) {
        assert_eq!(a.pulse(p), b.pulse(p));
        assert_eq!(a.snapshot(), b.snapshot());
    }
    for g in [&mut a, &mut b] {
        g.input(ConfirmExit);
        assert!(g.retry());
    }
    assert_eq!(a.snapshot(), b.snapshot());
    assert_ne!(a.board.runners.map(|r| r.world_x), first);
}

// Independent rational reference in q-units. Use Euclidean division to
// resolve negative ties and signed integer division only at the final step.
fn nearest_even(n: i64, d: i64) -> i64 {
    let base = n.div_euclid(d);
    let twice = 2 * n.rem_euclid(d);
    base + i64::from(twice > d || (twice == d && base % 2 != 0))
}

fn rational_band(center: i64, scale_num: i64, scale_den: i64, q: i64) -> [i64; 2] {
    [-18, 18].map(|edge| nearest_even(center * scale_den + edge * scale_num * q, scale_den) / q)
}

#[test]
fn both_neighbors_of_192_cuts_against_integer_reference() {
    const U: i64 = 65536;
    let mut cuts = 0;
    for (quality, q) in [(Low, 1), (Medium, 2)] {
        for mirrored in [false, true] {
            let sign = if mirrored { -1 } else { 1 };
            let mut check = |target: Target, vertical: bool, ground: i64, band: [i64; 2]| {
                let offset = if vertical { -219 } else { sign * 10 };
                let width = if vertical { 244782 } else { 120512 };
                let mut hits = (20 * (band[0] - 100)..=20 * (band[1] + 100)).filter(|&t| {
                    let center = nearest_even(q * t, 20) + nearest_even(q * offset, 20);
                    let [lo, hi] = rational_band(center, width, U, q);
                    lo <= band[1] && hi >= band[0]
                });
                let lo = hits.next().expect("nonempty reference interval");
                let hi = hits.next_back().unwrap();
                for (t, expected) in [(lo - 1, false), (lo, true), (hi, true), (hi + 1, false)] {
                    let (x, y) = if vertical { (9000, t) } else { (t, 5860) };
                    let mut query = query(quality, target, x, y, mirrored);
                    query.ground = Twips(ground);
                    assert_eq!(query.intersects(), expected, "{query:?}");
                }
                cuts += 2;
            };
            for (vertical, center, scale) in [(false, 8978, 88762), (true, 5130, 187412)] {
                check(
                    Aim,
                    vertical,
                    0,
                    rational_band(nearest_even(q * center, 20), scale, U, q),
                );
            }
            for ground in [
                0, -2000, -7739, -7759, -8319, -8339, -8919, -8939, -19339, -35999, 281,
            ] {
                for (side, anchor, offset) in [(Left, 8281, 2), (Right, 45874, -2)] {
                    let center = nearest_even(q * (ground + anchor), 20)
                        + nearest_even(q * offset * 67348, U);
                    check(
                        Wall(side),
                        false,
                        ground,
                        rational_band(center, 67348 * 120512, U * U, q),
                    );
                }
            }
        }
    }
    assert_eq!(cuts, 192);
}
