use chara_combat::*;
use CompatMode::{Legacy, Strict};
use Outcome::{Defeat, Victory};

#[test]
fn setup_wave_orders_all_draws_and_preserves_live_core_on_fault() {
    for mode in [Legacy, Strict] {
        let mut c = session(mode);
        c.profile.settings.repeat = true;
        c.profile.training[0] = 3;
        select_start(&mut c, Training(3));
        let p = c.profile.party(&units()).unwrap();
        let mut b = c.new_battle(Formation::default(), &units()).unwrap();
        let mut ram = PrepRam::default();
        let d = data();
        for n in 1..=2 {
            let mut tags = vec![];
            c.setup_wave(
                &mut b,
                &p,
                &d,
                &mut |tag, r| {
                    tags.push(tag);
                    bounded_draw(0.25, r)
                },
                &mut ram,
            )
            .unwrap();
            assert_eq!(tags.len(), 21);
            assert_eq!(tags[20], Draw::InitialAlly);
            assert_eq!(b.snapshot().prepared_wave, n);
            assert!(c.profile.settings.auto && c.profile.settings.fast);
            b.step(Event::CloseWave, &[]).unwrap();
            b.step(Event::AdvanceWave, &[]).unwrap();
        }
        let core = b.clone();
        let old = ram.clone();
        let mut count = 0;
        assert!(matches!(
            c.setup_wave(
                &mut b,
                &p,
                &d,
                &mut |_, r| {
                    count += 1;
                    bounded_draw(0.25, r)
                },
                &mut ram
            ),
            Err(Error::Preparation { code: 1065, .. })
        ));
        assert_eq!(core, b);
        assert_eq!(ram.lives, old.lives);
        assert_eq!(ram.body_frames, old.body_frames);
        assert_eq!(count, if mode == Legacy { 20 } else { 0 });
        if mode == Strict {
            assert_eq!(old, ram);
        } else {
            assert_eq!(&ram.ids[..4], &[43; 4]);
            assert_eq!(ram.ids[4], old.ids[4]);
        }
    }
}
use Selection::*;

#[test]
fn seeded_generator_and_replay_have_the_same_wave_and_next_draw() {
    let mut c = session(Strict);
    select_start(&mut c, Training(1));
    let mut rng = SeededDraws::new(123);
    let mut log = vec![];
    let w1 = c
        .prepare(
            1,
            &data(),
            &mut |d, r: std::ops::RangeInclusive<u16>| {
                let n = rng.draw(d, r.clone())?;
                log.push((d, r, n));
                Ok(n)
            },
            &mut PrepRam::default(),
        )
        .unwrap();
    let mut next = SeededDraws::new(123);
    let mut tape = log.iter();
    let w2 = c
        .prepare(
            1,
            &data(),
            &mut |d, r: std::ops::RangeInclusive<u16>| {
                let (tag, range, n) = tape.next().unwrap();
                assert_eq!((d, &r), (*tag, range));
                assert_eq!(next.draw(d, r)?, *n);
                Ok(*n)
            },
            &mut PrepRam::default(),
        )
        .unwrap();
    assert_eq!(tape.len(), 0);
    assert_eq!(log.len(), 20);
    assert_eq!(w1, w2);
    assert_eq!(
        rng.draw(Draw::InitialAlly, 1..=7),
        next.draw(Draw::InitialAlly, 1..=7)
    );
}

#[test]
fn preview_stale_is_not_payment_and_next_is_a_selector_request() {
    for m in [Legacy, Strict] {
        let mut c = session(m);
        c.profile.training = [4; 3];
        c.select(Training(8), &data()).unwrap();
        let s = c.select(Training(7), &data()).unwrap();
        assert_eq!(s.preview_first, if m == Legacy { 2 } else { 1 });
        c.start().unwrap();
        let r = settle(&mut c, Victory, 0);
        assert_eq!(r.clear_bonus, 0);
        assert_eq!(
            c.navigation(false, true).unwrap(),
            Navigation::Reselect(Mode::Training)
        );
        assert_eq!(training_default(&c.profile), Training(4));
    }
}

#[test]
fn strict_retry_no_balance_rejected_without_changes() {
    let mut c = shadow_session(Strict);
    c.profile.settings.repeat = true;
    select_start(&mut c, Shadow(2));
    settle(&mut c, Defeat, 3456);
    c.profile.bosses[0][1].tries = 0;
    let before = c.profile.emit();
    assert!(c.manual_retry().is_err());
    for _ in 0..74 {
        assert!(!c.repeat_tick().unwrap().retry);
    }
    assert!(c.repeat_tick().is_err());
    assert_eq!(c.profile.emit(), before);
    assert_eq!(c.phase(), Phase::Results);
    c.cancel_repeat();
    no_repeat(&mut c);
}

#[test]
fn gate_controls_and_nine_shadow_pattern_sources() {
    let mut c = shadow_session(Strict);
    let mut d = data();
    assert!(tower_choices(&c.profile, 2).is_empty());
    c.profile.gate = 3;
    c.profile.towers = [21; 6];
    assert_eq!(tower_choices(&c.profile, 2), [Gate(2)]);
    assert_eq!(tower_default(&c.profile), Gate(2));
    for set in [1, 2] {
        select_start(&mut c, Gate(set));
        let w = prep(&mut c, 1);
        let b = w.wave.boss.unwrap();
        assert_eq!(
            b.actions,
            [
                Pattern::Area,
                Pattern::Double,
                Pattern::Area,
                Pattern::Basic
            ]
        );
        let to_array = |m: Modifiers| [m.atk_pct, m.def, m.crit_rate, m.crit_factor];
        assert_eq!(
            (to_array(b.increase), to_array(b.decrease)),
            if set == 1 {
                ([5., 0., 5., 0.2], [0., 3., 3., 0.1])
            } else {
                ([0., 5., 2., 0.2], [5., 0., 0., 0.2])
            }
        );
    }
    for j in SHADOW_IDS {
        d.shadows.get_mut(&j).unwrap().pattern.increase.atk_pct = f64::from(j);
        c.select(Shadow(j), &d).unwrap();
        c.start().unwrap();
        let w = c
            .prepare(
                1,
                &d,
                &mut |d, _| Err(Error::MissingDraw(d)),
                &mut PrepRam::default(),
            )
            .unwrap();
        assert_eq!(w.wave.enemies[0].unwrap().id, 80 + u16::from(j));
        assert_eq!(w.wave.boss.unwrap(), d.shadows[&j].pattern);
    }
    for j in [0, 4, 24, 25, 28, 30] {
        assert!(c.select(Shadow(j), &d).is_err());
    }
}

#[test]
fn mc17_secret_illustration_gate() {
    let mut c = session(Legacy);
    c.profile.account_xp = 649949;
    assert!(!c.illustration(uid(147), true).unwrap());
    c.profile.account_xp += 1;
    assert!(secret_prompt(&c.profile, uid(147)));
    assert!(!c.illustration(uid(147), false).unwrap());
    assert!(!c.illustration(uid(146), true).unwrap());
    assert_eq!(c.phase(), Phase::Menu);
    secret(&mut c);
    let s = c.stage().unwrap();
    assert_eq!(
        (s.selection, s.pick, s.level, s.waves, s.xp),
        (Secret, 1, 666, 1, 0)
    );
    let mut ram = PrepRam::default();
    assert!(c
        .prepare(1, &data(), &mut |d, _| Err(Error::MissingDraw(d)), &mut ram)
        .is_err());
    assert_eq!(
        (ram.ids[0], ram.lives[0]),
        (
            101,
            Life {
                hp: 0,
                max: 0,
                alive: true
            }
        )
    );
}
fn warm(m: CompatMode, j: u8, hp: i64) -> Campaign {
    let mut c = shadow_session(m);
    c.profile.gate = 3;
    c.profile.account_xp = 649950;
    c.profile.copies[featured(j).unwrap().index()] = 0;
    c.profile.bosses[1][8] = Series {
        hp: 765432,
        tries: 2,
    };
    c.select(Shadow(j), &data()).unwrap();
    let hard = j == 9;
    if hard {
        c.toggle_difficulty(&data()).unwrap();
    }
    c.profile.bosses[usize::from(hard)][0] = Series { hp, tries: 2 };
    c
}
#[test]
fn mc18_warm_secret_uses_two_independent_keys() {
    let mut c = warm(Legacy, 9, 54321);
    let saved = c.profile.emit();
    secret(&mut c);
    let w = prep(&mut c, 1);
    let e = w.wave.enemies[0].unwrap();
    assert_eq!(
        (e.id, w.portrait, e.element.get(), e.atk, e.hp, e.max_hp),
        (101, Some(71), 2, 1250, 54321, 54321)
    );
    assert_eq!(
        (w.name.as_deref(), w.body_children, w.music, w.background),
        (Some("Test 9"), Some(0), Some(6), Some(22))
    );
    assert_eq!(c.profile.emit(), saved);
}
#[test]
fn mc19_secret_result_only_when_delivered() {
    let mut c = warm(Legacy, 1, 12345);
    let p = c.profile.clone();
    secret(&mut c);
    drop_one(&mut c, &[66, 66, 99, 67, 1, 66]);
    assert_eq!(c.profile, p);
    let r = settle(&mut c, Victory, 0);
    assert!(r.secret00);
    assert_eq!(
        (r.earned_xp, r.clear_bonus, r.gems, r.gold),
        (0, 0, 1, 66765)
    );
    assert_eq!(c.navigation(false, false).unwrap(), Navigation::Home);
    assert_eq!(c.navigation(true, true).unwrap(), Navigation::Retry);
    assert_eq!(c.profile.materials[6..], [0, 1, 1]);
    assert_eq!(c.profile.copies[275], -1);
    assert_eq!(c.profile.bosses, p.bosses);
    assert_eq!(
        (
            c.profile.account_xp,
            c.profile.story,
            c.profile.shadow_token
        ),
        (649950, p.story, p.shadow_token)
    );
}
#[test]
fn mc20_cold_secret_before_body_both_hp_controls() {
    for hp in [0, 54321] {
        for mode in [Legacy, Strict] {
            let mut c = session(mode);
            c.profile.account_xp = 649950;
            c.profile.bosses[0][0].hp = hp;
            if mode == Strict {
                let p = c.profile.clone();
                assert!(c.illustration(uid(147), true).unwrap());
                assert!(matches!(
                    c.start(),
                    Err(Error::Preparation { code: 2109, .. })
                ));
                assert_eq!(c.phase(), Phase::Card);
                assert_eq!(c.profile, p);
                assert!(c
                    .results(Defeat, 0, &units(), &Formation::default())
                    .is_err());
                continue;
            }
            secret(&mut c);
            let p = c.profile.clone();
            let mut ram = PrepRam {
                icon_frames: [7; 5],
                ..Default::default()
            };
            assert!(matches!(
                c.prepare(1, &data(), &mut |d, _| Err(Error::MissingDraw(d)), &mut ram),
                Err(Error::Preparation { code: 2109, .. })
            ));
            assert!(c.shadow_card().is_none());
            assert_eq!(c.profile, p);
            assert_eq!(
                (
                    ram.ids,
                    ram.lives[0],
                    ram.body_frames[0],
                    ram.icon_frames[0]
                ),
                (
                    [101, 0, 0, 0, 0],
                    Life {
                        hp,
                        max: hp,
                        alive: true
                    },
                    1,
                    7
                )
            );
            assert_eq!(c.phase(), Phase::Fault(2109));
            assert!(c.new_battle(Formation::default(), &units()).is_err());
        }
    }
}
#[test]
fn mc21_empty_body_real_dispatch_and_impacts() {
    for mode in [Legacy, Strict] {
        for (j, hp, damage) in [(9, 0, 12000), (9, 54321, 4781), (1, 12345, 750)] {
            let mut c = warm(mode, j, hp);
            secret(&mut c);
            let w = prep(&mut c, 1);
            assert_eq!(w.body_children, Some(0));
            assert_eq!(w.portrait, Some(if j == 9 { 71 } else { 36 }));
            let e = w.wave.enemies[0].unwrap();
            assert_eq!((e.id, e.hp, e.max_hp), (101, hp, hp));
            let mut b = c.new_battle(Formation::default(), &units()).unwrap();
            enter(&mut b, &c.profile.party(&units()).unwrap(), &w.wave);
            assert_eq!(b.snapshot().outcome, None);
            assert!(b.snapshot().enemies[0].life.alive);
            let ally = AllySlot::new(1).unwrap();
            let slot = EnemySlot::new(1).unwrap();
            let out = if hp == 0 {
                assert_eq!(
                    b.step(Event::Dispatch, &[]).unwrap(),
                    [Request::SideDelay(15)]
                );
                for _ in 0..15 {
                    b.step(Event::SideDelayTick, &[]).unwrap();
                }
                assert_eq!(
                    (b.snapshot().outcome, b.snapshot().side),
                    (None, Side::Ally)
                );
                b.step(
                    Event::BasicImpact,
                    &[
                        (Draw::Critical(Target::Enemy(slot)), 26),
                        (Draw::HitSound, 1),
                        (Draw::Gem(slot), 26),
                        (Draw::Gold(slot), 26),
                        (Draw::GoldExtra(slot), 25),
                        (Draw::Chest(slot, 1), 26),
                        (Draw::Chest(slot, 2), 26),
                        (Draw::Chest(slot, 3), 26),
                    ],
                )
                .unwrap()
            } else {
                let cast = b
                    .step(Event::Dispatch, &[(Draw::Summon(Side::Enemy), 1)])
                    .unwrap();
                assert_eq!(cast[0], Request::BossCast(Pattern::Area));
                b.step(
                    Event::EnemySkillImpact,
                    &[
                        (Draw::Critical(Target::Ally(ally)), 26),
                        (Draw::CriticalSound, 1),
                    ],
                )
                .unwrap()
            };
            assert!(out
                .iter()
                .any(|r| matches!(r,Request::Hit(_,h) if h.amount==damage)));
            assert_eq!(
                out.last(),
                Some(&Request::End(if hp == 0 { Victory } else { Defeat }))
            );
            assert_eq!(b.snapshot().allies[0].hp, if hp == 0 { 100 } else { 0 });
        }
    }
}
#[test]
fn mc22_75_pulses_preserve_award_stamp_hp_and_live_xp() {
    let mut c = shadow_session(Legacy);
    c.profile.account_xp = 649950;
    c.profile.settings.repeat = true;
    select_start(&mut c, Shadow(1));
    let mut b = c.new_battle(Formation::default(), &units()).unwrap();
    enter(
        &mut b,
        &c.profile.party(&units()).unwrap(),
        &prep(&mut c, 1).wave,
    );
    let mut state = b.snapshot().clone();
    state.allies[0] = Life {
        hp: 0,
        max: 100,
        alive: false,
    };
    state.mp.balance = 7;
    state.mp.ready[0] = 12;
    let old = Battle::from_snapshot(state).unwrap();
    c.restore_found(Found {
        gems: 5,
        gold: 9,
        chests: [0; 3],
    })
    .unwrap();
    let mut saves = vec![settle(&mut c, Defeat, 123456).save];
    assert_eq!((c.stage().unwrap().preview_first, c.live_xp()), (3, 0));
    assert_eq!(
        [
            token(&saves[0], "mainstring", 401),
            token(&saves[0], "mainstring", 36),
            token(&saves[0], "cstring", 35)
        ],
        [2, 123456, 0]
    );
    let t = tick75(&mut c);
    assert!(t.retry && t.save.is_none());
    let w = prep(&mut c, 1);
    let e = w.wave.enemies[0].unwrap();
    assert_eq!(
        (
            e.hp,
            e.max_hp,
            e.drops.chests,
            c.profile.copies[35],
            c.live_xp(),
            c.stage().unwrap().preview_first
        ),
        (123456, 250000, [100, 0, 0], 0, 0, 3)
    );
    let mut b = c
        .new_battle(old.snapshot().formation.clone(), &units())
        .unwrap();
    enter(&mut b, &c.profile.party(&units()).unwrap(), &w.wave);
    let s = b.snapshot();
    assert_eq!(
        (
            s.wave,
            s.allies[0].hp,
            s.mp.balance,
            s.mp.limit,
            s.mp.ready[0]
        ),
        (1, 100, 75, 149, 360)
    );
    assert!(s.settings.auto && s.settings.fast && s.settings.repeat);
    assert_eq!(c.found(), Found::default());
    c.restore_found(Found {
        gems: 1,
        gold: 5000,
        chests: [1, 0, 0],
    })
    .unwrap();
    saves.push(settle(&mut c, Victory, 0).save);
    assert_eq!(saves.len(), 2);
    let s = &saves[1];
    assert_eq!(
        [
            token(s, "mainstring", 401),
            token(s, "mainstring", 36),
            token(s, "cstring", 35),
            token(s, "mainstring", 13),
            token(s, "ostring", 0),
            token(s, "ostring", 1)
        ],
        [3, 123456, 1, 649950, 101, 5000]
    );
    assert_eq!(c.stage().unwrap().preview_first, 1);
    assert!(!c.profile.settings.repeat);
    no_repeat(&mut c);
}
#[test]
fn mc23_last_attempt_cancels_repeat() {
    let mut c = shadow_session(Legacy);
    c.profile.settings.repeat = true;
    c.profile.bosses[0][0] = Series { tries: 1, hp: 4000 };
    c.profile.copies[35] = 19;
    select_start(&mut c, Shadow(1));
    assert_eq!(c.profile.bosses[0][0].tries, 0);
    let s = settle(&mut c, Defeat, 321).save;
    assert_eq!(
        [
            token(&s, "mainstring", 401),
            token(&s, "mainstring", 36),
            token(&s, "cstring", 35),
            token(&s, "mainstring", 170)
        ],
        [3, 321, 20, 1]
    );
    no_repeat(&mut c);
}

#[test]
fn all_56_story_cards_137_waves_and_boundaries() {
    let d = data();
    d.validate_story().unwrap();
    let mut c = session(Strict);
    let mut waves = 0;
    for chapter in 1..=2 {
        for part in 1..=7 {
            for pos in 1..=4 {
                let g = story_key(chapter, part, pos).unwrap();
                assert_eq!(story_front(&c.profile), Some(g));
                assert_eq!(
                    story_buttons(&c.profile, chapter, part).len(),
                    usize::from(pos)
                );
                let s = c.select(Story(g), &d).unwrap();
                assert_eq!(
                    s.before_scene,
                    if pos == 1 {
                        Some(8 * (chapter - 1) + part)
                    } else {
                        None
                    }
                );
                c.start().unwrap();
                for n in 1..=c.stage().unwrap().waves {
                    let mut ram = PrepRam::default();
                    let w = c
                        .prepare(n, &d, &mut |d, _| Err(Error::MissingDraw(d)), &mut ram)
                        .unwrap();
                    assert_eq!(ram.ids, d.story[&g].waves[usize::from(n - 1)]);
                    assert!(w.wave.boss.is_none());
                    waves += 1;
                }
                let r = settle(&mut c, Victory, 0);
                assert_eq!(r.clear_bonus, 10);
                assert_eq!(review_scene(&c.profile, g), story_scene(g));
                assert_eq!(
                    c.profile.story,
                    i64::from(g) + if matches!(g, 28 | 58) { 3 } else { 1 }
                );
            }
        }
    }
    assert_eq!((waves, story_front(&c.profile)), (137, Some(58)));
    for g in [0, 29, 30, 59, 60, 61, 89] {
        assert!(c.select(Story(g), &d).is_err());
    }
    let mut missing = d;
    missing.story.remove(&4);
    assert!(matches!(
        missing.validate_story(),
        Err(Error::MissingData(_, 4, _))
    ));
}
#[test]
fn towers_all_routes_floors_recipes_and_independent_progress() {
    let expected = [
        [(3, 0); 3],
        [(3, 0), (4, 0), (4, 0)],
        [(4, 0), (4, 0), (5, 0)],
        [(5, 0), (5, 0), (5, 1)],
        [(4, 0), (4, 0), (5, 1)],
        [(5, 1); 3],
        [(4, 1), (4, 2), (5, 3)],
        [(5, 2), (5, 3), (5, 5)],
    ];
    let d = data();
    for route in 1..=6 {
        let mut c = session(Strict);
        c.profile.gate = 2;
        for floor in 1..=20 {
            let set = if floor <= 10 { 1 } else { 2 };
            let sel = Tower { set, route };
            c.select(sel, &d).unwrap();
            assert_eq!(
                c.stage().unwrap().level,
                10 + 20 * u16::from(set - 1) + 2 * floor
            );
            c.start().unwrap();
            let recipe = expected[match floor {
                1..=3 => 0,
                4..=6 => 1,
                7..=9 => 2,
                10 => 3,
                11..=13 => 4,
                14..=16 => 5,
                17..=19 => 6,
                _ => 7,
            }];
            for (n, (count, high)) in recipe.into_iter().enumerate() {
                let mut calls = 0;
                let mut ram = PrepRam::default();
                c.prepare(
                    n as u16 + 1,
                    &d,
                    &mut |_, _| {
                        calls += 1;
                        Ok(2)
                    },
                    &mut ram,
                )
                .unwrap();
                assert_eq!(calls, 10);
                assert_eq!(
                    ram.ids,
                    std::array::from_fn(|i| if i >= count {
                        0
                    } else {
                        3 * u16::from(route) + if i < high { 25 } else { 0 }
                    })
                );
            }
            settle(&mut c, Victory, 0);
        }
        for (i, f) in c.profile.towers.iter().enumerate() {
            assert_eq!(*f, if i + 1 == usize::from(route) { 21 } else { 1 });
        }
    }
}
#[test]
fn logical_round_trip_preserves_foreign_tokens_and_load_width() {
    for mode in [Legacy, Strict] {
        let mut s = img();
        write(&mut s, "mainstring", 465, "opaque 004");
        write(&mut s, "ostring", 49, "000789");
        write(&mut s, "ostring", 0, "4294967297");
        write(&mut s, "mainstring", 400, "do-not-touch");
        write(&mut s, "mainstring", 252, "41");
        write(&mut s, "mainstring", 262, "73");
        write(&mut s, "pastring", 5, "4");
        write(&mut s, "cstring", 200, "27");
        s.insert("firsttime".into(), DataValue::Text("2".into()));
        let mut p = Profile::load(&s, mode).unwrap().unwrap();
        assert_eq!(p.balances[0], 1);
        p.account_xp = 42;
        p.options = [2, 1, 2];
        p.bosses[1][29] = Series { hp: 789, tries: 1 };
        p.materials = [1, 2, 3, 4, 5, 6, 7, 8, 9];
        p.shadow_token = 81;
        let out = p.emit();
        assert_eq!(out["opaque"], s["opaque"]);
        assert_eq!(out["firsttime"], DataValue::Number(2.));
        assert_eq!(field(&out, "mainstring", 465), "opaque 004");
        assert_eq!(field(&out, "mainstring", 400), "do-not-touch");
        assert_eq!(field(&out, "ostring", 49), "000789");
        assert_eq!(
            [
                token(&out, "mainstring", 95),
                token(&out, "mainstring", 460),
                token(&out, "mainstring", 35),
                token(&out, "cstring", 200)
            ],
            [789, 1, 81, 27]
        );
        assert_eq!(
            [
                token(&out, "mainstring", 252),
                token(&out, "mainstring", 262),
                token(&out, "pastring", 5)
            ],
            if mode == Legacy {
                [73, 2, 1]
            } else {
                [41, 73, 4]
            }
        );
        assert_eq!(Profile::load(&out, Strict).unwrap().unwrap().emit(), out);
        s.insert("firsttime".into(), DataValue::Number(1.));
        s.remove("mainstring");
        assert!(Profile::load(&s, mode).unwrap().is_none());
    }
}

#[test]
fn training_all_families_shadow_banks_and_missing_recipe() {
    let d = data();
    let mut c = shadow_session(Strict);
    c.profile.training = [5; 3];
    for k in 1..=15 {
        let s = c.select(Training(k), &d).unwrap();
        let grade = (k - 1) % 4;
        let i = usize::from(grade);
        if k <= 12 {
            let f = (k - 1) / 4;
            assert_eq!(
                (s.level, s.xp, s.loot.kinds),
                (
                    [10, 40, 70, 100][i],
                    [50, 200, 500, 1000][i],
                    [3 * f + 1, 3 * f + 2, 3 * f + 3]
                )
            );
        } else {
            assert_eq!(s.loot.chances.chests, [75; 3]);
        }
        c.start().unwrap();
        for n in 1..=3 {
            let mut draws = 0;
            let mut ram = PrepRam::default();
            let r = c.prepare(
                n,
                &d,
                &mut |tag, range: std::ops::RangeInclusive<u16>| {
                    let idx = draws % 5;
                    let bank = draws / 5;
                    assert_eq!(
                        tag,
                        Draw::Composition(
                            [Bank::Normal, Bank::High, Bank::Special, Bank::SpecialHigh][bank],
                            idx as u8 + 1
                        )
                    );
                    let expected = if k > 12 {
                        [22..=24, 46..=48][bank].clone()
                    } else {
                        [
                            1..=18,
                            25..=42,
                            if idx == 0 { 22..=24 } else { 19..=21 },
                            43..=45,
                        ][bank]
                            .clone()
                    };
                    assert_eq!(range, expected);
                    draws += 1;
                    Ok(*range.start() + (idx % 3) as u16)
                },
                &mut ram,
            );
            if k <= 12 && grade >= 2 && n == 3 {
                assert!(r.is_err());
                assert_eq!(draws, 0);
            } else {
                r.unwrap();
                assert_eq!(draws, if k <= 12 { 20 } else { 10 });
                if k <= 12 && grade >= 2 && n == 2 {
                    assert_eq!(ram.ids, [43, 45, 43, 25, 26]);
                }
                if k == 13 && n == 3 {
                    assert_eq!(ram.ids, [50, 49, 49, 49, 49]);
                }
            }
        }
    }
    select_start(&mut c, Training(2));
    assert!(matches!(
        c.prepare(
            2,
            &ModeCatalog::default(),
            &mut |d, _| Err(Error::MissingDraw(d)),
            &mut PrepRam::default()
        ),
        Err(Error::MissingData(_, 2, 2))
    ));
}

#[test]
fn receipts_use_active_slots_and_pre_award_stats() {
    let mut c = shadow_session(Strict);
    c.profile.copies[35] = 0;
    c.profile.teams[0] = [Some(uid(36)), Some(uid(36)), None, None, None, None, None];
    select_start(&mut c, Shadow(1));
    c.restore_found(Found {
        chests: [4, 0, 0],
        ..Default::default()
    })
    .unwrap();
    let r = settle(&mut c, Victory, 0);
    assert_eq!(c.profile.unit_xp[35], 10000);
    assert_eq!(c.profile.copies[35], 1);
    assert_eq!(r.formation.slots[0].unwrap().member.copy_factor(), 1.);
    assert_eq!(
        c.profile.party(&units()).unwrap().units[0]
            .unwrap()
            .copy_factor(),
        1.05
    );
    assert_eq!(r.clear_bonus, 0);
}

fn uid(n: usize) -> UnitId {
    UnitId::new(n).unwrap()
}

fn live_units() -> Collection {
    let mut units = [OwnedUnit::from_counts(-1, 0, 1, 1).unwrap(); 277];
    for n in [8, 15] {
        units[n - 1].copies = Some(0);
    }
    let mut unit_teams = [[None; 7]; 10];
    for t in &mut unit_teams {
        t[0] = Some(uid(15));
    }
    unit_teams[1][0] = Some(uid(8));
    let mut pet_teams = [[None; 10]; 6];
    for t in &mut pet_teams {
        t[0] = Some(PetId::new(25).unwrap());
    }
    pet_teams[2][0] = Some(PetId::new(1).unwrap());
    let mut stock = [0; 150];
    stock[0] = 20;
    stock[24] = 1;
    Collection {
        units,
        stock,
        unit_teams,
        pet_teams,
        unit_team: UnitTeam::new(2).unwrap(),
        pet_team: PetTeam::new(3).unwrap(),
        account_xp: 0,
        settings: Default::default(),
    }
}

fn live_wallet() -> units::Wallet {
    units::Wallet {
        account_xp: 9_007_199_254_740_993,
        balances: [7, 9_007_199_254_740_995, 5, 3],
        materials: [51; 9],
    }
}

#[test]
fn units_live_overlay_keeps_team_identity_across_five_campaign_entrances() {
    let catalog = units();
    for selection in [
        Story(1),
        Tower { set: 1, route: 1 },
        Gate(1),
        Training(1),
        Shadow(1),
        Secret,
    ] {
        let mut c = shadow_session(Strict);
        if selection == Gate(1) {
            c.profile.towers.fill(11);
        }
        if selection == Secret {
            c.select(Shadow(1), &data()).unwrap();
        }
        let mut live = live_units();
        c.profile.load_units(&live, live_wallet()).unwrap();
        if selection == Secret {
            secret(&mut c);
        } else {
            select_start(&mut c, selection);
        }
        let party = c.profile.party(&catalog).unwrap();
        assert_eq!(party, live.party(&catalog).unwrap());
        let mut b = c.new_battle(Formation::default(), &catalog).unwrap();
        c.setup_wave(
            &mut b,
            &party,
            &data(),
            &mut SeededDraws::new(0),
            &mut PrepRam::default(),
        )
        .unwrap();
        assert_eq!(b.snapshot().formation.slots[0].unwrap().member.id, uid(8));
        assert_eq!(b.snapshot().allies[0].hp, 104);
        assert!(b.snapshot().allies[1..]
            .iter()
            .all(|l| !l.alive && l.hp == 0));
        live.pet_team = PetTeam::new(1).unwrap();
        let mut f = Formation::default();
        f.rebuild(&live.party(&catalog).unwrap());
        assert_eq!(f.slots[0].unwrap().hp_on_build, 100);
        assert_eq!(f.slots[0].unwrap().member.id, uid(8));
    }
}

#[test]
fn live_profile_is_not_a_legacy_load_and_victory_crosses_enhance_cap() {
    let mut c = session(Legacy);
    let mut live = live_units();
    live.units[5].passive_rank = Rank::new(4).unwrap();
    live.units[7].xp = 20;
    live.units[14].xp = 9_007_199_254_740_997;
    c.profile.story = 4;
    c.profile.load_units(&live, live_wallet()).unwrap();
    assert_eq!(c.profile.pets, live.pet_teams);
    assert_eq!(c.profile.passive[5], 4);
    let previous = c.profile.clone();
    let mut bad = live_wallet();
    bad.materials[8] = -1;
    assert!(c.profile.load_units(&live, bad).is_err());
    assert_eq!(c.profile, previous);
    select_start(&mut c, Story(4));
    let result = settle(&mut c, Victory, 0);
    assert_eq!(result.earned_xp, 15);
    assert_eq!(c.profile.unit_xp[7], 35);
    assert_eq!(c.profile.account_xp, live_wallet().account_xp + 15);
    assert_eq!(c.profile.materials, previous.materials);
    assert_eq!(c.profile.balances[1], previous.balances[1]);
    assert_eq!(token(&result.save, "xpstring", 14), 9_007_199_254_740_997);
    assert_eq!(token(&result.save, "ostring", 1), live_wallet().balances[1]);
}

fn img() -> SaveData {
    let mut m = [0; 475];
    m[13] = 0;
    m[24..=35].fill(1);
    m[166..171].fill(1);
    m[171] = 9;
    m[401..461].fill(3);
    let mut copies = [-1; 277];
    copies[8] = 0;
    let mut s = SaveData::new();
    s.insert("firsttime".into(), DataValue::Number(2.));
    for (k, v) in [
        ("mainstring", &m[..]),
        ("ostring", &[0; 50]),
        ("cstring", &copies),
        ("xpstring", &[0; 277]),
        ("skstring", &[1; 277]),
        ("pastring", &[1; 277]),
        ("pstring", &[0; 150]),
    ] {
        s.insert(
            k.into(),
            DataValue::Text(
                v.iter()
                    .map(ToString::to_string)
                    .collect::<Vec<_>>()
                    .join("|"),
            ),
        );
    }
    s.insert("opaque".into(), DataValue::Text("unrelated|value".into()));
    s
}
fn field<'a>(s: &'a SaveData, k: &str, i: usize) -> &'a str {
    let DataValue::Text(t) = &s[k] else { panic!() };
    t.split('|').nth(i).unwrap()
}
fn token(s: &SaveData, k: &str, i: usize) -> i64 {
    field(s, k, i).parse().unwrap()
}
fn write(s: &mut SaveData, k: &str, i: usize, value: &str) {
    let DataValue::Text(t) = s.get_mut(k).unwrap() else {
        panic!()
    };
    let mut v: Vec<_> = t.split('|').collect();
    v[i] = value;
    *t = v.join("|");
}
fn session(m: CompatMode) -> Campaign {
    Campaign::new(Profile::load(&img(), m).unwrap().unwrap(), m)
}
fn units() -> Catalog {
    Catalog::new(
        (1..=277)
            .map(|n| CatalogRow {
                id: uid(n),
                label: format!("synthetic {n}"),
                unit: Unit {
                    element: Element::new(1).unwrap(),
                    active: Active::new(1).unwrap(),
                    passive: Passive::new(3).unwrap(),
                    base: BaseStats {
                        hp: 100,
                        atk: 80000,
                        def: 0,
                    },
                },
            })
            .collect(),
    )
    .unwrap()
}
fn data() -> ModeCatalog {
    let mut d = ModeCatalog::default();
    for g in (1..=28).chain(31..=58) {
        let (level, xp) = match g {
            4 => (4, 15),
            28 => (20, 45),
            58 => (40, 100),
            1..=27 => (1, 10),
            _ => (21, 50),
        };
        let waves = match g {
            28 => vec![[61, 49, 49, 0, 0]],
            58 => vec![[62, 50, 50, 0, 0]],
            1..=27 => vec![[1, 2, 3, 0, 0], [2, 3, 0, 0, 0]],
            _ => vec![[25, 26, 27, 0, 0]; 3],
        };
        d.story.insert(g, StoryRow { level, xp, waves });
    }
    for j in SHADOW_IDS {
        d.shadows.insert(
            j,
            ShadowRow {
                name: format!("Test {j}"),
                element: Element::new(if j == 9 { 2 } else { 1 }).unwrap(),
                portrait: featured(j).unwrap().get(),
                pattern: Boss {
                    actions: [
                        Pattern::Area,
                        Pattern::Basic,
                        if j == 1 {
                            Pattern::Double
                        } else {
                            Pattern::Area
                        },
                        Pattern::Basic,
                    ],
                    increase: Default::default(),
                    decrease: Default::default(),
                },
            },
        );
    }
    for k in [1, 2, 3, 4, 13, 14, 15] {
        for w in 1..=3 {
            d.training.insert(
                (k, w),
                if (k, w) == (13, 3) {
                    [50, 49, 49, 49, 49].map(Entry::Fixed)
                } else {
                    std::array::from_fn(|i| Entry::Draw(Bank::Normal, i as u8 + 1))
                },
            );
        }
    }
    d
}
fn select_start(c: &mut Campaign, s: Selection) -> Option<SaveData> {
    c.select(s, &data()).unwrap();
    c.start().unwrap()
}
fn settle(c: &mut Campaign, o: Outcome, hp: i64) -> Results {
    c.results(o, hp, &units(), &Formation::default()).unwrap()
}
fn shadow_session(m: CompatMode) -> Campaign {
    let mut c = session(m);
    c.profile.story = 61;
    c
}
fn prep(c: &mut Campaign, n: u16) -> Prepared {
    c.prepare(
        n,
        &data(),
        &mut |_, r| bounded_draw(0.25, r),
        &mut PrepRam::default(),
    )
    .unwrap()
}
fn secret(c: &mut Campaign) {
    assert!(c.illustration(uid(147), true).unwrap());
    assert!(c.start().unwrap().is_none());
}
fn enter(b: &mut Battle, p: &PartyInput, w: &Wave) {
    b.step(Event::Prepare(p, w), &[(Draw::InitialAlly, 1)])
        .unwrap();
    b.step(Event::EnableInput, &[]).unwrap();
}
fn drop_one(c: &mut Campaign, rolls: &[u16]) {
    // Use the engine's death event; the mode layer must not sample loot again.
    let stage = c.stage().unwrap();
    let mut enemy = Enemy::common(1, 1).unwrap();
    enemy.hp = 1;
    enemy.drops = stage.loot.chances;
    let mut w = Wave::default();
    w.enemies[0] = Some(enemy);
    let mut b = c.new_battle(Formation::default(), &units()).unwrap();
    enter(&mut b, &c.profile.party(&units()).unwrap(), &w);
    let e = EnemySlot::new(1).unwrap();
    let mut draws = vec![
        (Draw::Critical(Target::Enemy(e)), 100),
        (Draw::HitSound, 1),
        (Draw::Gem(e), rolls[0]),
        (Draw::Gold(e), rolls[1]),
    ];
    let mut i = 2;
    if rolls[1] <= u16::from(stage.loot.chances.gold) {
        draws.push((Draw::GoldExtra(e), rolls[i]));
        i += 1;
    }
    assert_eq!(rolls.len(), i + 3);
    for n in 0..3 {
        draws.push((Draw::Chest(e, n + 1), rolls[i + usize::from(n)]));
    }
    let out = b.step(Event::BasicImpact, &draws).unwrap();
    c.collect(&out).unwrap();
}
fn tick75(c: &mut Campaign) -> RepeatTick {
    for _ in 0..74 {
        let t = c.repeat_tick().unwrap();
        assert!(!t.retry && t.save.is_none());
    }
    assert_eq!(c.repeat_left(), Some(1));
    c.repeat_tick().unwrap()
}
fn no_repeat(c: &mut Campaign) {
    for _ in 0..80 {
        assert_eq!(
            c.repeat_tick().unwrap(),
            RepeatTick {
                retry: false,
                save: None
            }
        );
    }
    assert_eq!(c.repeat_left(), None);
}

#[test]
fn mc01_story_front() {
    let mut c = session(Legacy);
    c.profile.story = 4;
    assert_eq!(story_buttons(&c.profile, 1, 1), [1, 2, 3, 4]);
    assert!(c.select(Story(5), &data()).is_err());
    select_start(&mut c, Story(4));
    assert_eq!((c.stage().unwrap().level, c.live_xp()), (4, 15));
    let r = settle(&mut c, Victory, 0);
    assert_eq!(r.clear_bonus, 10);
    assert_eq!(story_buttons(&c.profile, 1, 2), [5]);
    select_start(&mut c, Story(4));
    assert_eq!(settle(&mut c, Victory, 0).clear_bonus, 0);
    assert_eq!(
        (
            c.profile.story,
            c.profile.account_xp,
            c.profile.balances[0],
            story_front(&c.profile)
        ),
        (5, 30, 10, Some(5))
    );
}
#[test]
fn mc02_full_xp_even_fallen() {
    let mut c = session(Legacy);
    let p = &mut c.profile;
    p.account_xp = 95;
    p.teams[0][1] = Some(uid(12));
    p.copies[11] = 0;
    p.unit_xp[8] = 245;
    p.unit_xp[11] = 99;
    p.unit_xp[0] = 100;
    p.balances = [7, 100, 0, 0];
    select_start(&mut c, Story(1));
    drop_one(&mut c, &[20, 30, 37, 10, 11, 1]);
    for _ in 0..4 {
        drop_one(&mut c, &[100; 5]);
    }
    let party = c.profile.party(&units()).unwrap();
    let mut battle = c.new_battle(Formation::default(), &units()).unwrap();
    enter(&mut battle, &party, &prep(&mut c, 1).wave);
    let mut state = battle.snapshot().clone();
    state.allies[1].hp = 0;
    state.allies[1].alive = false;
    let battle = Battle::from_snapshot(state).unwrap();
    let r = c
        .results(Victory, 0, &units(), &battle.snapshot().formation)
        .unwrap();
    let s = r.save;
    assert_eq!(
        [
            token(&s, "mainstring", 24),
            token(&s, "mainstring", 13),
            token(&s, "xpstring", 8),
            token(&s, "xpstring", 11),
            token(&s, "ostring", 0),
            token(&s, "ostring", 1),
            token(&s, "mainstring", 15),
            token(&s, "mainstring", 18),
            token(&s, "mainstring", 21)
        ],
        [2, 105, 255, 109, 18, 337, 1, 0, 1]
    );
    assert_eq!(
        (r.account_levels, r.after[0], r.after[1]),
        ([1, 2], Some(3), Some(2))
    );
    select_start(&mut c, Story(1));
    settle(&mut c, Victory, 0);
    assert_eq!(
        [
            c.profile.account_xp,
            c.profile.unit_xp[8],
            c.profile.unit_xp[11],
            c.profile.unit_xp[0]
        ],
        [115, 265, 119, 100]
    );
}
#[test]
fn mc03_story_closings() {
    for (g, front, xp, scene) in [(28, 31, 45, 8), (58, 61, 100, 16)] {
        let mut c = session(Legacy);
        c.profile.story = g.into();
        select_start(&mut c, Story(g));
        assert!(prep(&mut c, 1).wave.boss.is_none());
        let r = settle(&mut c, Victory, 0);
        assert_eq!(
            (c.profile.story, r.earned_xp, r.clear_bonus, r.after_scene),
            (front, xp, 10, Some(scene))
        );
        assert_eq!(shadow_open(&c.profile, 1), g == 58);
        assert!(!story_buttons(&c.profile, 2, 1).is_empty());
        assert_eq!(c.select(Training(13), &data()).is_ok(), g == 58);
        select_start(&mut c, Story(g));
        let r = settle(&mut c, Victory, 0);
        assert_eq!(
            (r.clear_bonus, r.after_scene, c.profile.story),
            (0, None, front)
        );
    }
}
#[test]
fn mc04_water_tower_old_floor() {
    for m in [Legacy, Strict] {
        let mut c = session(m);
        c.profile.gate = 2;
        c.profile.towers[0] = 11;
        select_start(&mut c, Tower { set: 2, route: 1 });
        let s = c.stage().unwrap();
        assert_eq!((s.local_floor(), s.level, s.xp), (Some(1), 52, 100));
        let mut ram = PrepRam::default();
        let mut draws = 0;
        let w = c
            .prepare(
                3,
                &data(),
                &mut |d, r| {
                    assert_eq!(r, 0..=2);
                    let bank = if draws < 5 { Bank::Normal } else { Bank::High };
                    assert_eq!(d, Draw::Composition(bank, (draws % 5 + 1) as u8));
                    let v = [0, 1, 2, 0, 1, 2, 1, 0, 2, 1][draws];
                    draws += 1;
                    Ok(v)
                },
                &mut ram,
            )
            .unwrap();
        assert_eq!((draws, ram.ids), (10, [28, 2, 3, 1, 2]));
        assert_eq!(w.wave.enemies[0].unwrap().element.get(), 2);
        let mut p = c.profile.party(&units()).unwrap();
        p.units[0].as_mut().unwrap().unit.element = Element::new(3).unwrap();
        let mut b = c.new_battle(Formation::default(), &units()).unwrap();
        enter(&mut b, &p, &w.wave);
        assert_eq!(
            b.snapshot().formation.slots[0]
                .unwrap()
                .member
                .unit
                .element
                .get(),
            3
        );
        assert_eq!(settle(&mut c, Victory, 0).clear_bonus, 10);
        assert_eq!(c.profile.towers[0], 12);
        assert_eq!(
            c.results(Victory, 0, &units(), &Formation::default())
                .is_ok(),
            m == Legacy
        );
        assert_eq!(c.profile.towers[0], if m == Legacy { 13 } else { 12 });
    }
}
#[test]
fn mc05_gate_101() {
    for m in [Legacy, Strict] {
        let mut c = session(m);
        c.profile.towers = [11, 11, 11, 11, 11, 10];
        assert!(c.select(Gate(1), &data()).is_err());
        select_start(&mut c, Tower { set: 1, route: 6 });
        settle(&mut c, Victory, 0);
        c.profile.balances[0] = 0;
        c.profile.account_xp = 0;
        for bonus in [10, 0] {
            select_start(&mut c, Gate(1));
            let w = prep(&mut c, 1);
            assert_eq!(
                w.wave.enemies.map(|e| e.map(|e| e.id)),
                [Some(61), None, None, None, None]
            );
            drop_one(&mut c, &[100; 5]);
            assert_eq!(settle(&mut c, Victory, 0).clear_bonus, bonus);
        }
        assert_eq!(
            (
                c.profile.gate,
                c.profile.balances[0],
                c.profile.account_xp,
                c.profile.copies[35]
            ),
            (2, 10, 100, if m == Legacy { 1 } else { -1 })
        );
    }
}
#[test]
fn mc06_gate_102() {
    let mut c = shadow_session(Legacy);
    c.profile.gate = 2;
    c.profile.towers = [21, 21, 21, 21, 21, 20];
    assert!(c.select(Gate(2), &data()).is_err());
    assert!(shadow_open(&c.profile, 8) && !shadow_open(&c.profile, 9));
    c.profile.towers[5] = 21;
    for bonus in [10, 0] {
        select_start(&mut c, Gate(2));
        let w = prep(&mut c, 1);
        let es: Vec<_> = w
            .wave
            .enemies
            .iter()
            .flatten()
            .map(|e| (e.id, e.max_hp))
            .collect();
        assert_eq!(es, [(62, 30000), (49, 6200), (49, 6200)]);
        assert_eq!(settle(&mut c, Victory, 0).clear_bonus, bonus);
        assert_eq!(c.profile.gate, 3);
        assert!(shadow_open(&c.profile, 9));
    }
}
#[test]
fn mc07_training_family() {
    let mut c = session(Legacy);
    assert!(c.select(Training(6), &data()).is_err());
    select_start(&mut c, Training(5));
    settle(&mut c, Victory, 0);
    assert_eq!(c.profile.training, [1, 2, 1]);
    c.profile.balances = [0; 4];
    c.profile.account_xp = 0;
    for bonus in [10, 0] {
        select_start(&mut c, Training(6));
        assert_eq!((c.stage().unwrap().level, c.live_xp()), (40, 200));
        if bonus == 10 {
            drop_one(&mut c, &[40, 35, 99, 55, 20, 6]);
        }
        let r = settle(&mut c, Victory, 0);
        assert_eq!(
            (r.clear_bonus, token(&r.save, "mainstring", 33)),
            (bonus, 3)
        );
    }
    assert_eq!(
        (
            c.profile.training,
            c.profile.account_xp,
            &c.profile.balances[..2],
            &c.profile.materials[3..6]
        ),
        ([1, 3, 1], 400, &[11, 699][..], &[1, 1, 0][..])
    );
}
#[test]
fn mc08_shadow_training_abandon() {
    for m in [Legacy, Strict] {
        let mut c = session(m);
        c.profile.story = 60;
        assert!(c.select(Training(15), &data()).is_err());
        c.profile.story = 61;
        assert!(select_start(&mut c, Training(15)).is_none());
        assert_eq!((c.stage().unwrap().level, c.live_xp()), (120, 4000));
        drop_one(&mut c, &[1, 1, 3, 75, 76, 1]);
        drop_one(&mut c, &[91, 71, 76, 75, 75]);
        assert_eq!(
            c.found(),
            Found {
                gems: 1,
                gold: 3003,
                chests: [1, 1, 2]
            }
        );
        let mut win = c.clone();
        assert_eq!(c.confirm_exit(false).unwrap(), None);
        assert_eq!(c.confirm_exit(true).unwrap(), Some(Defeat));
        let r = settle(&mut c, Defeat, 0);
        assert_eq!(
            (r.gems, r.gold, r.earned_xp, r.items_visible),
            (0, 0, 0, false)
        );
        assert_eq!(c.found().chests, [1, 1, 2]);
        assert_eq!(
            [2, 5, 8].map(|i| c.profile.materials[i]),
            if m == Legacy { [1, 1, 2] } else { [0; 3] }
        );
        assert_eq!(c.profile.training, [1; 3]);
        let r = settle(&mut win, Victory, 0);
        assert_eq!(
            (r.earned_xp, r.gems, r.gold, r.clear_bonus),
            (4000, 1, 3003, 0)
        );
    }
}
#[test]
fn mc09_training_fault() {
    for k in [3, 4] {
        for mode in [Legacy, Strict] {
            let mut c = session(mode);
            c.profile.training[0] = 4;
            select_start(&mut c, Training(k));
            let mut ram = PrepRam {
                ids: [25, 26, 27, 28, 29],
                body_frames: [25, 26, 27, 28, 29],
                ..Default::default()
            };
            ram.lives[4] = Life {
                hp: 0,
                max: 200,
                alive: false,
            };
            let old = ram.clone();
            let mut draws = 0;
            let err = c
                .prepare(
                    3,
                    &data(),
                    &mut |tag, r| {
                        assert_eq!(
                            tag,
                            Draw::Composition(
                                [Bank::Normal, Bank::High, Bank::Special, Bank::SpecialHigh]
                                    [draws / 5],
                                (draws % 5 + 1) as u8
                            )
                        );
                        draws += 1;
                        bounded_draw(0.25, r)
                    },
                    &mut ram,
                )
                .unwrap_err();
            assert!(matches!(err, Error::Preparation { code: 1065, .. }));
            assert_eq!(ram.lives, old.lives);
            assert_eq!(ram.body_frames, old.body_frames);
            if mode == Legacy {
                assert_eq!(
                    (draws, ram.ids, c.phase()),
                    (20, [43, 43, 43, 43, 29], Phase::Fault(1065))
                );
                assert!(c
                    .results(Defeat, 0, &units(), &Formation::default())
                    .is_err());
            } else {
                assert_eq!(draws, 0);
                assert_eq!(ram, old);
            }
        }
    }
}
#[test]
fn mc10_shadow_access_live_difficulty() {
    let mut c = session(Legacy);
    c.profile.story = 60;
    assert!(c.select(Shadow(1), &data()).is_err());
    c.profile.story = 61;
    for (g, n) in [(1, 7), (2, 8), (3, 9)] {
        c.profile.gate = g;
        assert_eq!(
            SHADOW_IDS
                .iter()
                .filter(|&&j| shadow_open(&c.profile, j))
                .count(),
            n
        );
    }
    c.select(Shadow(9), &data()).unwrap();
    assert!(c.toggle_difficulty(&data()).is_err());
    c.profile.copies[70] = 0;
    c.select(Shadow(9), &data()).unwrap();
    c.toggle_difficulty(&data()).unwrap();
    c.select(Shadow(1), &data()).unwrap();
    let s = c.stage().unwrap();
    assert_eq!(
        (
            c.shadow_card().unwrap().difficulty,
            s.preview_first,
            c.profile.bosses[1][0].hp,
            s.loot.gold_base
        ),
        (Difficulty::Hard, 3, 1000000, 5000)
    );
}
#[test]
fn mc11_defeat_shadow_save() {
    for m in [Legacy, Strict] {
        let mut c = shadow_session(m);
        let s = select_start(&mut c, Shadow(2)).unwrap();
        assert_eq!(
            [token(&s, "mainstring", 402), token(&s, "mainstring", 37)],
            [2, 250000]
        );
        c.confirm_exit(true).unwrap();
        let r = settle(&mut c, Defeat, 123456);
        assert_eq!(
            [
                token(&r.save, "mainstring", 402),
                token(&r.save, "mainstring", 37),
                token(&r.save, "cstring", 71)
            ],
            [2, 123456, if m == Legacy { 0 } else { -1 }]
        );
        assert_eq!((r.earned_xp, r.gold, r.gems), (0, 0, 0));
        assert_eq!(
            c.select(Shadow(2), &data()).unwrap().preview_first,
            if m == Legacy { 1 } else { 3 }
        );
        assert_eq!(c.profile.bosses[0][1].hp, 123456);
    }
}
#[test]
fn mc12_first_then_hard_shadow() {
    for m in [Legacy, Strict] {
        let mut c = shadow_session(m);
        select_start(&mut c, Shadow(1));
        drop_one(&mut c, &[100, 100, 0, 100, 100, 100]);
        let r = settle(&mut c, Victory, 0);
        assert_eq!(
            (
                r.gems,
                r.gold,
                r.earned_xp,
                token(&r.save, "mainstring", 36),
                token(&r.save, "cstring", 35)
            ),
            (101, 5000, 5000, 250000, 0)
        );
        c.select(Shadow(1), &data()).unwrap();
        c.toggle_difficulty(&data()).unwrap();
        c.start().unwrap();
        drop_one(&mut c, &[100, 100, 17, 51, 1, 1]);
        let r = settle(&mut c, Victory, 0);
        assert_eq!(r.clear_bonus, 0);
        assert_eq!(
            (
                c.profile.account_xp,
                c.profile.balances,
                c.profile.copies[35],
                c.profile.bosses[0][0].tries,
                c.profile.bosses[1][0].tries
            ),
            (
                10000,
                [102, 15017, 0, 0],
                if m == Legacy { 1 } else { 0 },
                3,
                3
            )
        );
    }
}
#[test]
fn mc13_card_and_award_22_and_23() {
    for (j, u, v) in [(22, 258, 260), (23, 259, 261)] {
        for m in [Legacy, Strict] {
            let mut c = shadow_session(m);
            for _ in 0..2 {
                select_start(&mut c, Shadow(j));
                drop_one(&mut c, &[1, 1, 0, 1, 100, 100]);
                settle(&mut c, Victory, 0);
            }
            let p = &c.profile;
            assert_eq!(
                (p.balances[0], p.copies[u - 1], p.copies[v - 1]),
                if m == Legacy {
                    (202, -1, 1)
                } else {
                    (102, 1, -1)
                }
            );
        }
    }
}
#[test]
fn mc14_exhaustion_and_reset_emissions() {
    for m in [Legacy, Strict] {
        let mut c = shadow_session(m);
        c.profile.bosses[0][0] = Series { hp: 9000, tries: 1 };
        let hard = c.profile.bosses[1];
        let s = select_start(&mut c, Shadow(1)).unwrap();
        assert_eq!(
            [token(&s, "mainstring", 401), token(&s, "mainstring", 36)],
            [0, 9000]
        );
        let r = settle(&mut c, Defeat, 4200);
        assert_eq!(
            [
                token(&r.save, "mainstring", 401),
                token(&r.save, "mainstring", 36)
            ],
            [3, 4200]
        );
        c.select(Shadow(1), &data()).unwrap();
        assert_eq!(
            c.profile.bosses[0][0],
            Series {
                tries: 3,
                hp: 250000
            }
        );
        c.profile.bosses[0][0] = Series { tries: 2, hp: 4200 };
        c.select(Shadow(1), &data()).unwrap();
        let s = c.reset_series(&data()).unwrap();
        assert_eq!(s.is_some(), m == Strict);
        assert_eq!(
            c.profile.bosses[0][0],
            Series {
                tries: 3,
                hp: 250000
            }
        );
        assert_eq!(c.profile.bosses[1], hard);
    }
}
#[test]
fn mc15_direct_retries_and_xp() {
    for m in [Legacy, Strict] {
        for manual in [true, false] {
            let mut c = shadow_session(m);
            c.profile.copies[35] = 0;
            c.profile.settings.repeat = true;
            select_start(&mut c, Shadow(1));
            let last = settle(&mut c, Defeat, 3456).save;
            assert_eq!(token(&last, "mainstring", 401), 2);
            let s = if manual {
                c.manual_retry().unwrap()
            } else {
                let t = tick75(&mut c);
                assert!(t.retry);
                t.save
            };
            assert_eq!(s.is_some(), m == Strict);
            assert_eq!(
                (
                    c.profile.bosses[0][0].tries,
                    token(s.as_ref().unwrap_or(&last), "mainstring", 401)
                ),
                if m == Strict {
                    (1, 1)
                } else if manual {
                    (1, 2)
                } else {
                    (2, 2)
                }
            );
            assert_eq!(
                settle(&mut c, Victory, 0).earned_xp,
                if m == Strict { 5000 } else { 0 }
            );
        }
    }
}
#[test]
fn mc16_caps_only_at_home() {
    let mut c = session(Legacy);
    let p = &mut c.profile;
    p.account_xp = 9079948;
    p.teams[0][1] = Some(uid(12));
    p.copies[11] = 0;
    p.unit_xp[8] = 649948;
    p.unit_xp[11] = 82495;
    p.balances = [99999996, 99999990, 4, 9];
    p.materials[0] = 99999999;
    select_start(&mut c, Story(1));
    drop_one(&mut c, &[1, 1, 0, 1, 100, 100]);
    let r = settle(&mut c, Victory, 0);
    assert_eq!(
        [
            token(&r.save, "mainstring", 13),
            token(&r.save, "xpstring", 8),
            token(&r.save, "xpstring", 11)
        ],
        [9079958, 649958, 82505]
    );
    assert_eq!(
        (r.account_levels[1], r.after[0], r.after[1]),
        (200, Some(100), Some(51))
    );
    c.profile.enter_home();
    assert_eq!(
        [
            token(&r.save, "ostring", 0),
            token(&r.save, "ostring", 1),
            token(&r.save, "mainstring", 15)
        ],
        [100000007, 100000190, 100000000]
    );
    assert_eq!(c.profile.balances, [99999999, 99999999, 4, 9]);
    assert_eq!(c.profile.materials[0], 99999999);
}
