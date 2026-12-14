use chara_combat::*;

fn a(n: usize) -> AllySlot {
    AllySlot::new(n).unwrap()
}
fn e(n: usize) -> EnemySlot {
    EnemySlot::new(n).unwrap()
}
fn el(n: usize) -> Element {
    Element::new(n).unwrap()
}
fn stats(atk_pct: f64, def: f64, crit_rate: f64, crit_factor: f64) -> Modifiers {
    Modifiers {
        atk_pct,
        def,
        crit_rate,
        crit_factor,
    }
}
fn unit(skill: usize, rank: usize, level: usize, atk: u32) -> Member {
    let u = Unit {
        element: el(1),
        active: Active::new(skill).unwrap(),
        passive: Passive::new(6).unwrap(),
        base: BaseStats {
            hp: 1000,
            atk,
            def: 0,
        },
    };
    Member::new(
        UnitId::new(1).unwrap(),
        u,
        OwnedUnit {
            copies: Some(0),
            xp: UNIT_XP[level - 1].start.into(),
            active_rank: Rank::new(rank).unwrap(),
            passive_rank: Rank::new(1).unwrap(),
        },
    )
    .unwrap()
}
fn party(u: Member) -> PartyInput {
    let mut p = PartyInput::default();
    p.units[0] = Some(u);
    p
}
fn enemy(hp: i64) -> Enemy {
    Enemy {
        id: 1,
        element: el(1),
        hp,
        max_hp: hp,
        atk: 100,
        stats: stats(0., 0., 0., 1.5),
        drops: DropChances::default(),
    }
}
fn wave(slots: &[(usize, Enemy)]) -> Wave {
    let mut w = Wave::default();
    for &(n, v) in slots {
        w.enemies[n - 1] = Some(v);
    }
    w
}
fn boss(action: Pattern) -> Boss {
    Boss {
        actions: [action; 4],
        increase: Modifiers::default(),
        decrease: Modifiers::default(),
    }
}
fn life(hp: i64, max: i64) -> Life {
    Life {
        hp,
        max,
        alive: hp > 0,
    }
}
fn none(b: &mut Battle, ev: Event<'_>) -> Vec<Request> {
    b.step(ev, &[]).unwrap()
}
fn setup(p: &PartyInput, w: &Wave, count: u16, f: Formation, level: u16) -> Battle {
    let mut b = Battle::new(f, level, count, Settings::default()).unwrap();
    b.step(Event::Prepare(p, w), &[(Draw::InitialAlly, 1)])
        .unwrap();
    none(&mut b, Event::EnableInput);
    b
}
fn edit(b: &mut Battle, change: impl FnOnce(&mut State)) {
    let mut s = b.snapshot().clone();
    change(&mut s);
    *b = Battle::from_snapshot(s).unwrap();
}
fn arena(u: Member, foes: &[(usize, Enemy)]) -> Battle {
    let mut b = setup(&party(u), &wave(foes), 1, Formation::default(), 1);
    edit(&mut b, |s| s.group.crit_rate = 0.);
    b
}
fn cast(b: &mut Battle, slot: usize) {
    none(b, Event::Select(a(slot)));
    assert_eq!(b.snapshot().pending, Some(a(slot)));
    let out = b
        .step(Event::Dispatch, &[(Draw::Summon(Side::Ally), 1)])
        .unwrap();
    assert_eq!(
        out,
        [
            Request::Cast(a(slot)),
            Request::Sound(Draw::Summon(Side::Ally), 1)
        ]
    );
}
fn launched(b: &mut Battle) {
    edit(b, |s| {
        s.pending = Some(a(1));
        s.skill_state = true;
        s.gates.effect = true;
        s.gates.dispatch = false;
        s.mp.registered = false;
    });
}
fn crit_e(n: usize, v: u16) -> (Draw, u16) {
    (Draw::Critical(Target::Enemy(e(n))), v)
}
fn crit_a(n: usize, v: u16) -> (Draw, u16) {
    (Draw::Critical(Target::Ally(a(n))), v)
}
fn sound(crit: bool) -> (Draw, u16) {
    (
        if crit {
            Draw::CriticalSound
        } else {
            Draw::HitSound
        },
        1,
    )
}
fn drop_miss(n: usize) -> [(Draw, u16); 5] {
    [
        (Draw::Gem(e(n)), 100),
        (Draw::Gold(e(n)), 100),
        (Draw::Chest(e(n), 1), 100),
        (Draw::Chest(e(n), 2), 100),
        (Draw::Chest(e(n), 3), 100),
    ]
}
fn heals(values: [u16; 7]) -> [(Draw, u16); 7] {
    std::array::from_fn(|i| (Draw::Heal(a(i + 1)), values[i]))
}
fn hits(out: &[Request]) -> Vec<Hit> {
    out.iter()
        .filter_map(|r| {
            if let Request::Hit(_, h) = r {
                Some(*h)
            } else {
                None
            }
        })
        .collect()
}
fn ehp(b: &Battle, n: usize) -> i64 {
    b.snapshot().enemies[n - 1].life.hp
}
fn group_is(m: Modifiers, want: [f64; 4]) {
    let actual = [m.atk_pct, m.def, m.crit_rate, m.crit_factor];
    assert_eq!(actual[..3], want[..3]);
    assert!(
        (actual[3] - want[3]).abs() < 1e-12,
        "{actual:?} != {want:?}"
    );
}

#[test]
fn b06_threshold_and_enemy_defense() {
    for (element, roll, amount, kind) in [
        (3, 15, 224, HitKind::Critical),
        (3, 16, 112, HitKind::Advantage),
        (2, 16, 37, HitKind::Resistance),
    ] {
        let mut foe = enemy(1000);
        foe.element = el(element);
        foe.stats.def = 25.;
        let mut b = arena(unit(1, 1, 1, 83), &[(1, foe)]);
        edit(&mut b, |s| s.group = stats(20., 0., 15., 2.));
        let out = b
            .step(Event::BasicImpact, &[crit_e(1, roll), sound(roll == 15)])
            .unwrap();
        assert_eq!(hits(&out), [Hit { amount, kind }]);
        assert_eq!(ehp(&b, 1), 1000 - amount);
    }
}
#[test]
fn b07_positive_group_defense_on_all_incoming_paths() {
    for (pattern, amount) in [
        (Pattern::Basic, 135),
        (Pattern::Double, 271),
        (Pattern::Area, 68),
    ] {
        let mut u = unit(1, 1, 1, 100);
        u.unit.base.def = 30;
        let mut foe = enemy(1000);
        foe.stats = stats(10., 0., 10., 1.5);
        let mut b = arena(u, &[(1, foe)]);
        edit(&mut b, |s| {
            s.group.def = 12.;
            s.side = Side::Enemy;
            s.boss = Some(boss(pattern));
        });
        let mut draws = Vec::new();
        if pattern != Pattern::Area {
            draws.push((Draw::TargetAlly, 7));
        }
        draws.extend([crit_a(1, 10), sound(true)]);
        let out = b
            .step(
                if pattern == Pattern::Basic {
                    Event::BasicImpact
                } else {
                    Event::EnemySkillImpact
                },
                &draws,
            )
            .unwrap();
        assert_eq!(
            hits(&out),
            [Hit {
                amount,
                kind: HitKind::Critical
            }]
        );
        assert_eq!(b.snapshot().allies[0].hp, 1000 - amount);
    }
}
#[test]
fn b08_four_oriented_matrices_256_delivered_hits() {
    let rows = [
        [100, 50, 150, 100, 100, 150, 90, 110],
        [150, 100, 50, 100, 100, 150, 90, 110],
        [50, 150, 100, 100, 100, 150, 90, 110],
        [100, 100, 100, 100, 150, 150, 90, 110],
        [100, 100, 100, 150, 100, 150, 90, 110],
        [150, 150, 150, 150, 150, 150, 150, 110],
        [100, 100, 100, 100, 100, 150, 100, 110],
        [110; 8],
    ];
    let mut checked = 0;
    for (i, row) in rows.iter().enumerate() {
        for (j, &amount) in row.iter().enumerate() {
            for (side, area) in [
                (Side::Ally, false),
                (Side::Ally, true),
                (Side::Enemy, false),
                (Side::Enemy, true),
            ] {
                let mut u = unit(11, 1, 1, 100);
                let mut foe = enemy(1000);
                (u.unit.element, foe.element) = if side == Side::Ally {
                    (el(i + 1), el(j + 1))
                } else {
                    (el(j + 1), el(i + 1))
                };
                if area && side == Side::Enemy {
                    foe.atk = 200;
                } // Cancel the area pattern's half damage.
                let mut b = arena(u, &[(1, foe)]);
                edit(&mut b, |s| {
                    s.side = side;
                    if side == Side::Enemy {
                        s.boss = Some(boss(if area { Pattern::Area } else { Pattern::Basic }));
                    }
                });
                let out = match (side, area) {
                    (Side::Ally, false) => {
                        b.step(Event::BasicImpact, &[crit_e(1, 100), sound(false)])
                    }
                    (Side::Ally, true) => {
                        launched(&mut b);
                        b.step(Event::SkillImpact, &[crit_e(1, 100)])
                    }
                    (Side::Enemy, false) => b.step(
                        Event::BasicImpact,
                        &[(Draw::TargetAlly, 1), crit_a(1, 100), sound(false)],
                    ),
                    (Side::Enemy, true) => {
                        b.step(Event::EnemySkillImpact, &[crit_a(1, 100), sound(true)])
                    }
                }
                .unwrap();
                let kind = match amount {
                    50 => HitKind::Resistance,
                    150 => HitKind::Advantage,
                    _ => HitKind::Normal,
                };
                assert_eq!(
                    hits(&out),
                    [Hit { amount, kind }],
                    "{side:?} area={area} {i}->{j}"
                );
                checked += 1;
            }
        }
    }
    assert_eq!(checked, 256);
}
#[test]
fn b09_area_once_and_per_target_rounding() {
    let mut fire = enemy(500);
    fire.element = el(3);
    let mut wind = enemy(500);
    wind.element = el(2);
    wind.stats.def = 20.;
    let mut b = arena(unit(11, 1, 1, 60), &[(1, fire), (3, wind)]);
    edit(&mut b, |s| s.group = stats(0., 0., 30., 2.));
    launched(&mut b);
    none(&mut b, Event::Effect);
    assert_eq!(b.snapshot().power, 1.2);
    let out = b
        .step(Event::SkillImpact, &[crit_e(1, 30), crit_e(3, 31)])
        .unwrap();
    assert_eq!(
        hits(&out).iter().map(|h| h.amount).collect::<Vec<_>>(),
        [216, 29]
    );
    assert!(!b.snapshot().gates.area);
    assert!(none(&mut b, Event::SkillImpact).is_empty());
    assert_eq!((ehp(&b, 1), ehp(&b, 3)), (284, 471));
}
#[test]
fn b10_three_single_hits_all_ranks() {
    for rank in 1..=5 {
        let mut b = arena(unit(1, rank, 1, 30), &[(1, enemy(1000))]);
        launched(&mut b);
        assert_eq!(b.snapshot().power, 1.);
        none(&mut b, Event::Effect);
        let dmg = if rank == 1 { 60 } else { 30 };
        assert_eq!(b.snapshot().power, if rank == 1 { 2. } else { 1. });
        for j in 1..=3 {
            b.step(Event::SkillImpact, &[crit_e(1, 100)]).unwrap();
            assert_eq!(ehp(&b, 1), 1000 - dmg * j);
            assert!(b.snapshot().gates.area);
        }
        none(&mut b, Event::EndSkill);
        assert_eq!(b.snapshot().power, 1.);
        assert_eq!(b.snapshot().cursor, 1);
    }
}
#[test]
fn b11_support_heal_each_limit_including_dead_and_empty_rolls() {
    let u = unit(21, 2, 8, 100);
    let mut p = party(u);
    p.units[1..4].fill(Some(u));
    let mut b = setup(&p, &wave(&[(1, enemy(1000))]), 1, Formation::default(), 1);
    edit(&mut b, |s| {
        s.allies[..4].copy_from_slice(&[life(50, 201), life(97, 100), life(0, 300), life(100, 300)])
    });
    launched(&mut b);
    b.step(Event::Effect, &heals([1, 8, 5, 2, 4, 6, 7]))
        .unwrap();
    assert_eq!(b.snapshot().by_slot, [91, 98, 95, 92, 94, 96, 97]);
    assert_eq!(
        b.snapshot().allies.map(|a| a.hp),
        [141, 100, 0, 192, 0, 0, 0]
    );
    assert!(!b.snapshot().allies[2].alive);
    assert_eq!(ehp(&b, 1), 1000);
}
#[test]
fn b12_hybrid_single_reuses_scalar() {
    let mut p = party(unit(6, 1, 4, 15));
    p.units[1] = Some(unit(1, 1, 1, 100));
    let mut b = setup(&p, &wave(&[(1, enemy(80))]), 1, Formation::default(), 1);
    edit(&mut b, |s| {
        s.scalar = 17;
        s.allies[0] = life(30, 100);
        s.allies[1] = life(20, 40);
        s.formation.slots[0].as_mut().unwrap().atk = 20;
    });
    launched(&mut b);
    b.step(Event::Effect, &heals([1, 4, 3, 2, 1, 3, 2]))
        .unwrap();
    assert_eq!(b.snapshot().by_slot, [13, 16, 15, 14, 13, 15, 14]);
    assert_eq!(
        (
            b.snapshot().allies[0].hp,
            b.snapshot().allies[1].hp,
            ehp(&b, 1),
            b.snapshot().scalar
        ),
        (43, 36, 63, 17)
    );
    b.step(Event::SkillImpact, &[crit_e(1, 100)]).unwrap();
    assert_eq!((b.snapshot().scalar, ehp(&b, 1)), (30, 33));
}
#[test]
fn b13_buffs_stack_normalize_and_reset_only_on_setup() {
    let mut u = unit(22, 3, 1, 100);
    u.unit.passive = Passive::new(1).unwrap();
    let mut p = party(u);
    u = unit(23, 5, 1, 100);
    u.unit.passive = Passive::new(2).unwrap();
    u.passive_rank = Rank::new(5).unwrap();
    p.units[1] = Some(u);
    let mut f = Formation::default();
    f.rebuild(&p);
    let mut foe = enemy(1000);
    foe.stats = stats(7., 8., 9., 1.3);
    let w = wave(&[(1, foe)]);
    let mut b = setup(&p, &w, 2, f, 200);
    group_is(b.snapshot().group, [2., 10., 5., 1.5]);
    edit(&mut b, |s| s.group.def = 98.);
    for (n, j) in [(1, 0), (1, 1), (2, 0), (2, 1)] {
        // Four independently delivered launches, with ready cooldowns as fixture preconditions.
        edit(&mut b, |s| s.mp.ready[n - 1] = 360);
        cast(&mut b, n);
        none(&mut b, Event::Effect);
        none(&mut b, Event::EndSkill);
        if n == 1 {
            group_is(
                b.snapshot().group,
                if j == 0 {
                    [5., 99., 8., 1.6]
                } else {
                    [8., 99., 11., 1.7]
                },
            );
        } else {
            group_is(
                b.snapshot().enemies[0].stats,
                if j == 0 {
                    [2., 3., 4., 1.1]
                } else {
                    [0., 0., 0., 1.]
                },
            );
        }
    }
    none(&mut b, Event::CloseWave);
    none(&mut b, Event::AdvanceWave);
    b.step(Event::Prepare(&p, &w), &[(Draw::InitialAlly, 1)])
        .unwrap();
    group_is(b.snapshot().group, [2., 10., 5., 1.5]);
    group_is(b.snapshot().enemies[0].stats, [7., 8., 9., 1.3]);
}

#[test]
fn b14_stun_releases_without_advancing() {
    let foes = [(1, enemy(1000)), (2, enemy(1000))];
    let mut b = arena(unit(17, 2, 1, 100), &foes);
    launched(&mut b);
    let mut rolls: Vec<_> = [25, 1, 100, 1, 1]
        .into_iter()
        .enumerate()
        .map(|(i, v)| (Draw::MonsterStun(e(i + 1)), v))
        .collect();
    rolls.push((Draw::BossStun, 1));
    b.step(Event::Effect, &rolls).unwrap();
    assert_eq!(
        b.snapshot().monster_stun,
        [true, false, false, false, false]
    );
    assert!(!b.snapshot().boss_stun);
    edit(&mut b, |s| s.side = Side::Enemy);
    assert_eq!(none(&mut b, Event::EndSkill), [Request::Stun(e(1))]);
    assert!(!b.snapshot().monster_stun[0]);
    assert_eq!(b.snapshot().cursor, 1);
    assert_eq!(
        none(&mut b, Event::Dispatch),
        [Request::Basic(Target::Enemy(e(1)))]
    );
    let mut b = arena(unit(7, 2, 1, 100), &foes);
    edit(&mut b, |s| s.boss = Some(boss(Pattern::Basic)));
    none(&mut b, Event::Mark(e(2)));
    launched(&mut b);
    b.step(
        Event::Effect,
        &[(Draw::MonsterStun(e(2)), 1), (Draw::BossStun, 4)],
    )
    .unwrap();
    assert!(b.snapshot().boss_stun);
    assert_eq!(b.snapshot().monster_stun, [false; 5]);
    b.step(Event::Effect, &[(Draw::MonsterStun(e(2)), 100)])
        .unwrap();
    assert!(b.snapshot().boss_stun);
}
#[test]
fn b15_mp_registration_saturation_and_cooldown_overshoot() {
    let p = party(unit(24, 3, 1, 100));
    let mut f = Formation::default();
    f.rebuild(&p);
    f.rebuild(&p);
    let mut b = setup(&p, &wave(&[(1, enemy(1000))]), 1, f, 11);
    let m = b.snapshot().mp;
    assert_eq!(
        (m.limit, m.balance, m.speed, m.countdown, m.ready),
        (65, 33, 1, 50, [360; 7])
    );
    cast(&mut b, 1);
    let m = b.snapshot().mp;
    assert_eq!((m.balance, m.ready[0], m.registered), (28, 0, false));
    none(&mut b, Event::MpTick);
    assert_eq!(b.snapshot().mp, m);
    none(&mut b, Event::Effect);
    assert_eq!((b.snapshot().mp.balance, b.snapshot().mp.speed), (58, 1));
    none(&mut b, Event::EndSkill);
    let fast = Settings {
        fast: true,
        ..Default::default()
    };
    none(&mut b, Event::Settings(fast));
    for _ in 0..24 {
        none(&mut b, Event::MpTick);
    }
    assert_eq!(
        (b.snapshot().mp.balance, b.snapshot().mp.countdown),
        (58, 2)
    );
    none(&mut b, Event::MpTick);
    let m = b.snapshot().mp;
    assert_eq!((m.balance, m.countdown, m.ready[0]), (60, 35, 50));
    none(&mut b, Event::Settings(Settings::default()));
    none(&mut b, Event::MpTick);
    none(&mut b, Event::Settings(fast));
    for _ in 0..154 {
        none(&mut b, Event::MpTick);
    }
    let m = b.snapshot().mp;
    assert_eq!((m.balance, m.ready[0]), (65, 359));
    none(&mut b, Event::Select(a(1)));
    assert_eq!(b.snapshot().pending, None);
    none(&mut b, Event::MpTick);
    assert_eq!(b.snapshot().mp.ready, [361, 360, 360, 360, 360, 360, 360]);
    cast(&mut b, 1);
    assert_eq!(b.snapshot().mp.balance, 60);
}
#[test]
fn b16_priority_circular_target_and_delayed_dispatch() {
    let mut p = PartyInput::default();
    p.units[1] = Some(unit(1, 1, 1, 100));
    p.units[4] = p.units[1];
    let w = wave(&[(1, enemy(1000))]);
    let mut b = setup(&p, &w, 1, Formation::default(), 1);
    edit(&mut b, |s| s.mp.balance = 10);
    let mut auto = b.clone();
    none(
        &mut auto,
        Event::Settings(Settings {
            auto: true,
            ..Default::default()
        }),
    );
    let out = auto
        .step(Event::Dispatch, &[(Draw::Summon(Side::Ally), 1)])
        .unwrap();
    assert_eq!(out[0], Request::Cast(a(2)));
    let mut manual = b.clone();
    none(&mut manual, Event::Select(a(2)));
    cast(&mut manual, 5);
    let mut bw = w.clone();
    bw.boss = Some(boss(Pattern::Basic));
    let mut locked = setup(&p, &bw, 1, Formation::default(), 1);
    none(&mut locked, Event::Select(a(5)));
    none(
        &mut locked,
        Event::Settings(Settings {
            auto: true,
            ..Default::default()
        }),
    );
    assert_eq!(
        none(&mut locked, Event::Dispatch),
        [Request::Basic(Target::Enemy(e(1)))]
    );
    assert_eq!(locked.snapshot().pending, None);
    for (roll, slot) in [(1, 2), (3, 5), (7, 2)] {
        let mut b = b.clone();
        edit(&mut b, |s| s.side = Side::Enemy);
        b.step(
            Event::BasicImpact,
            &[(Draw::TargetAlly, roll), crit_a(slot, 100), sound(false)],
        )
        .unwrap();
        assert_eq!(b.snapshot().marked_ally, a(slot));
    }
    let mut t = arena(unit(1, 1, 1, 100), &[(2, enemy(1000)), (4, enemy(1))]);
    assert_eq!(t.snapshot().marked_enemy, Some(e(2)));
    none(&mut t, Event::Mark(e(4)));
    assert_eq!(t.snapshot().marked_enemy, Some(e(4)));
    let mut draws = vec![crit_e(4, 100), sound(false)];
    draws.extend(drop_miss(4));
    t.step(Event::BasicImpact, &draws).unwrap();
    assert_eq!(t.snapshot().marked_enemy, Some(e(2)));
    assert_eq!(ehp(&t, 4), 0);
    none(
        &mut b,
        Event::Settings(Settings {
            fast: true,
            ..Default::default()
        }),
    );
    edit(&mut b, |s| s.cursor = 8);
    assert_eq!(none(&mut b, Event::Dispatch), [Request::SideDelay(8)]);
    for _ in 0..7 {
        none(&mut b, Event::SideDelayTick);
    }
    assert_eq!(
        (b.snapshot().side, b.snapshot().side_delay),
        (Side::Ally, Some(1))
    );
    assert_eq!(
        none(&mut b, Event::SideDelayTick),
        [Request::Basic(Target::Enemy(e(1)))]
    );
    assert_eq!((b.snapshot().side, b.snapshot().cursor), (Side::Enemy, 1));
}
#[test]
fn b17_intermediate_wave_preserves_live_registers() {
    let mut p = party(unit(1, 1, 1, 10));
    p.units[1] = Some(unit(1, 1, 1, 100));
    let mut b = setup(&p, &wave(&[(1, enemy(9))]), 2, Formation::default(), 1);
    edit(&mut b, |s| {
        s.allies[0] = life(37, 100);
        s.allies[1] = life(0, 80);
        s.mp.balance = 31;
        s.mp.countdown = 17;
        s.mp.ready[0] = 123;
        s.group.atk_pct = 9.;
        s.monster_stun[0] = true;
    });
    let mut draws = vec![crit_e(1, 100), sound(false)];
    draws.extend(drop_miss(1));
    let out = b.step(Event::BasicImpact, &draws).unwrap();
    assert_eq!(hits(&out)[0].amount, 11);
    assert_eq!(out.last(), Some(&Request::NextWave));
    assert_eq!(ehp(&b, 1), 0);
    assert!(!b.snapshot().gates.dispatch);
    none(&mut b, Event::CloseWave);
    assert!(!b.snapshot().mp.registered && !b.snapshot().gates.wave && !b.snapshot().gates.input);
    none(&mut b, Event::AdvanceWave);
    let w = wave(&[(1, Enemy::common(1, 2).unwrap())]);
    b.step(Event::Prepare(&p, &w), &[(Draw::InitialAlly, 2)])
        .unwrap();
    assert!(!b.snapshot().gates.input);
    none(&mut b, Event::EnableInput);
    let s = b.snapshot();
    assert_eq!(
        (s.wave, s.allies[0], s.allies[1]),
        (2, life(37, 100), life(0, 80))
    );
    assert_eq!(
        (
            s.mp.limit,
            s.mp.balance,
            s.mp.speed,
            s.mp.countdown,
            s.mp.ready
        ),
        (50, 31, 0, 17, [123, 360, 360, 360, 360, 360, 360])
    );
    assert_eq!(
        (
            s.group.atk_pct,
            ehp(&b, 1),
            s.enemies[0].template.unwrap().atk,
            s.monster_stun[0]
        ),
        (0., 250, 40, true)
    );
    assert_eq!(
        (s.cursor, s.marked_ally, s.side, s.delay_aux),
        (1, a(1), Side::Ally, 20)
    );
    assert!(s.mp.registered && s.gates.input && s.gates.hit && s.gates.wave && s.gates.dispatch);
}
#[test]
fn b18_independent_victory_and_defeat_requests() {
    let ends = |out: Vec<Request>| {
        out.into_iter()
            .filter_map(|r| {
                if let Request::End(o) = r {
                    Some(o as u8)
                } else {
                    None
                }
            })
            .collect::<Vec<_>>()
    };
    let mut b = arena(unit(1, 1, 1, 4), &[(1, enemy(3))]);
    let mut draws = vec![crit_e(1, 100), sound(false)];
    draws.extend(drop_miss(1));
    assert_eq!(ends(b.step(Event::BasicImpact, &draws).unwrap()), [2]);
    assert_eq!(ehp(&b, 1), 0);
    assert_eq!(b.snapshot().outcome, Some(Outcome::Victory));
    let mut f = enemy(1000);
    f.atk = 4;
    let mut b = arena(unit(1, 1, 1, 100), &[(1, f)]);
    edit(&mut b, |s| {
        s.side = Side::Enemy;
        s.allies[0] = life(3, 1000);
    });
    assert_eq!(
        ends(
            b.step(
                Event::BasicImpact,
                &[(Draw::TargetAlly, 7), crit_a(1, 100), sound(false)]
            )
            .unwrap()
        ),
        [1]
    );
    assert_eq!(b.snapshot().allies[0], life(0, 1000));
    let mut b = setup(
        &PartyInput::default(),
        &Wave::default(),
        1,
        Formation::default(),
        1,
    );
    assert_eq!(b.snapshot().outcome, None);
    edit(&mut b, |s| s.scalar = 0);
    assert_eq!(ends(none(&mut b, Event::ApplyRegisters)), [2, 1]);
    assert_eq!(b.snapshot().outcome, Some(Outcome::Defeat));
}
#[test]
fn b19_minimum_one_and_round_half_up() {
    let mut u = unit(1, 1, 1, 3);
    u.unit.base.def = 120;
    let mut f = enemy(1000);
    f.atk = 3;
    let mut b = arena(u, &[(1, f)]);
    edit(&mut b, |s| s.side = Side::Enemy);
    let out = b
        .step(
            Event::BasicImpact,
            &[(Draw::TargetAlly, 1), crit_a(1, 100), sound(false)],
        )
        .unwrap();
    assert_eq!(hits(&out)[0].amount, 1);
    assert_eq!(b.snapshot().allies[0].hp, 999);
    f.element = el(2);
    let mut b = arena(u, &[(1, f)]);
    let out = b
        .step(Event::BasicImpact, &[crit_e(1, 100), sound(false)])
        .unwrap();
    assert_eq!(hits(&out)[0].amount, 2);
    assert_eq!(ehp(&b, 1), 998);
}
#[test]
fn b20_heal_registers_are_also_routed_damage() {
    let mut b = arena(unit(16, 1, 2, 100), &[(1, enemy(60)), (2, enemy(80))]);
    launched(&mut b);
    edit(&mut b, |s| s.allies[0] = life(20, 100));
    let out = b
        .step(Event::Effect, &heals([2, 1, 1, 1, 1, 1, 1]))
        .unwrap();
    assert!(hits(&out).is_empty());
    assert_eq!(b.snapshot().by_slot, [14, 13, 13, 13, 13, 13, 13]);
    assert_eq!(
        (b.snapshot().allies[0].hp, ehp(&b, 1), ehp(&b, 2)),
        (34, 46, 67)
    );
    let mut b = arena(unit(21, 1, 1, 100), &[(1, enemy(1000))]);
    launched(&mut b);
    edit(&mut b, |s| {
        s.allies[0] = life(20, 100);
        s.side = Side::Enemy;
        s.scalar = 7;
    });
    let out = b.step(Event::Effect, &heals([1; 7])).unwrap();
    assert!(hits(&out).is_empty());
    assert_eq!(b.snapshot().by_slot, [41; 7]);
    assert_eq!(b.snapshot().allies[0].hp, 54);
}
#[test]
fn b21_kill_blocks_remaining_hits_before_retarget() {
    let mut b = arena(unit(1, 1, 1, 10), &[(1, enemy(15)), (2, enemy(40))]);
    launched(&mut b);
    none(&mut b, Event::Effect);
    let mut draws = vec![crit_e(1, 100)];
    draws.extend(drop_miss(1));
    let out = b.step(Event::SkillImpact, &draws).unwrap();
    assert_eq!(hits(&out)[0].amount, 20);
    assert!(!b.snapshot().gates.hit);
    for _ in 0..2 {
        assert!(none(&mut b, Event::SkillImpact).is_empty());
    }
    assert_eq!(
        (ehp(&b, 1), ehp(&b, 2), b.snapshot().marked_enemy),
        (0, 40, Some(e(2)))
    );
    none(&mut b, Event::EndSkill);
    assert!(b.snapshot().gates.hit);
}

#[test]
fn offensive_ranks_keep_prior_power_and_apply_real_auxiliary_effect() {
    for id in 1..=20 {
        for rank in 2..=5 {
            let mut foe = enemy(1000);
            foe.stats = stats(30., 20., 30., 2.);
            let mut b = arena(unit(id, rank, 1, 10), &[(1, foe), (3, foe)]);
            launched(&mut b);
            edit(&mut b, |s| {
                s.power = 1.25;
                s.mp.balance = 0;
                s.allies[0] = life(300, 1000);
            });
            let family = (id - 1) % 10 + 1;
            let r = rank as f64;
            let extra = if rank == 5 { 0.2 } else { 0.1 };
            let mut draws = vec![];
            if family == 6 {
                draws.extend(heals([1; 7]));
            }
            if family == 7 {
                for n in 1..=if id == 7 { 1 } else { 5 } {
                    draws.push((Draw::MonsterStun(e(n)), 100));
                }
                draws.push((Draw::BossStun, 100));
            }
            b.step(Event::Effect, &draws).unwrap();
            let s = b.snapshot();
            assert_eq!(s.power, 1.25);
            match family {
                2 => assert_eq!(s.group.atk_pct, r),
                3 => assert_eq!(s.group.def, r),
                4 => group_is(s.group, [0., 0., r, 1.5 + extra]),
                5 => assert_eq!(s.mp.balance, 5 + 5 * rank as i32),
                6 => assert_eq!(s.allies[0].hp, 301 + [180, 220, 260, 300][rank - 2]),
                7 => assert_eq!(s.monster_stun, [false; 5]),
                8..=10 => {
                    let want = match family {
                        8 => [30. - r, 20., 30., 2.],
                        9 => [30., 20. - r, 30., 2.],
                        _ => [30., 20., 30. - r, 2. - extra],
                    };
                    group_is(s.enemies[0].stats, want);
                    group_is(
                        s.enemies[2].stats,
                        if id > 10 { want } else { [30., 20., 30., 2.] },
                    );
                    if id == 20 {
                        group_is(s.enemies[1].stats, [0., 0., -r, -extra]);
                    }
                }
                _ => (),
            }
            let mut draws = vec![crit_e(1, 100)];
            if id > 10 {
                draws.push(crit_e(3, 100));
            }
            let out = b.step(Event::SkillImpact, &draws).unwrap();
            let damage = (10.
                * (1. + if family == 2 { r / 100. } else { 0. })
                * (80. + if family == 9 { r } else { 0. })
                * 0.01
                * 1.25)
                .round() as i64;
            assert!(hits(&out).iter().all(|h| h.amount == damage));
            assert_eq!(hits(&out).len(), if id > 10 { 2 } else { 1 });
        }
    }
}

#[test]
fn area_deaths_draw_after_all_hits_and_in_slot_order() {
    let mut foe = enemy(1);
    foe.drops = DropChances {
        gem: 50,
        gold: 25,
        chests: [50, 50, 50],
    };
    let mut b = arena(unit(11, 1, 1, 100), &[(2, foe), (5, enemy(1))]);
    launched(&mut b);
    let mut draws = vec![
        crit_e(2, 100),
        crit_e(5, 100),
        (Draw::Gem(e(2)), 50),
        (Draw::Gold(e(2)), 25),
        (Draw::GoldExtra(e(2)), 0),
        (Draw::Chest(e(2), 1), 51),
        (Draw::Chest(e(2), 2), 50),
        (Draw::Chest(e(2), 3), 1),
    ];
    draws.extend(drop_miss(5));
    let out = b.step(Event::SkillImpact, &draws).unwrap();
    assert_eq!(
        &out[2..],
        &[
            Request::Death(Target::Enemy(e(2))),
            Request::Drop {
                slot: e(2),
                gem: true,
                gold_extra: Some(0),
                chests: [false, true, true]
            },
            Request::Death(Target::Enemy(e(5))),
            Request::Drop {
                slot: e(5),
                gem: false,
                gold_extra: None,
                chests: [false; 3]
            },
            Request::End(Outcome::Victory)
        ]
    );
}

#[test]
fn boss_opening_phase_effects_and_companion_dispatch() {
    let mut pattern = boss(Pattern::Area);
    pattern.actions = [
        Pattern::Area,
        Pattern::Double,
        Pattern::Basic,
        Pattern::Area,
    ];
    pattern.increase = stats(3., 0.5, 0., 0.25);
    pattern.decrease = stats(0., -1., 2., 0.1);
    let mut w = wave(&[(1, enemy(1000)), (3, enemy(1000))]);
    w.boss = Some(pattern);
    let mut b = setup(&party(unit(1, 1, 1, 100)), &w, 1, Formation::default(), 1);
    let mp = b.snapshot().mp;
    assert_eq!(
        b.step(Event::Dispatch, &[(Draw::Summon(Side::Enemy), 3)])
            .unwrap()[0],
        Request::BossCast(Pattern::Area)
    );
    assert_eq!(b.snapshot().mp, mp);
    none(&mut b, Event::BossEffect);
    group_is(b.snapshot().enemies[0].stats, [3., 0., 0., 1.75]);
    group_is(b.snapshot().group, [0., 0., 3., 1.4]);
    b.step(Event::EnemySkillImpact, &[crit_a(1, 100), sound(true)])
        .unwrap();
    assert_eq!(b.snapshot().allies[0].hp, 948);
    assert!(b.snapshot().boss_opening);
    assert_eq!(
        none(&mut b, Event::EnemySkillEnd),
        [Request::Basic(Target::Enemy(e(3)))]
    );
    assert!(!b.snapshot().boss_opening);
    edit(&mut b, |s| s.boss_stun = true);
    assert_eq!(
        none(&mut b, Event::Dispatch),
        [Request::Basic(Target::Enemy(e(3)))]
    );
    b.step(
        Event::BasicImpact,
        &[(Draw::TargetAlly, 1), crit_a(1, 100), sound(false)],
    )
    .unwrap();
    assert_eq!(none(&mut b, Event::Dispatch), [Request::SideDelay(15)]);
    assert_eq!(b.snapshot().boss_phase, 2);
    none(&mut b, Event::BossEffect);
    group_is(b.snapshot().group, [0., 0., 3., 1.4]);
    edit(&mut b, |s| {
        s.side_delay = None;
        s.boss_phase = 4;
    });
    none(&mut b, Event::Dispatch);
    assert_eq!(b.snapshot().boss_phase, 1);
}

#[test]
fn end_timer_counts_deliveries_not_speed_and_wave_setup_is_selective() {
    for (id, ticks) in [(11, 12), (21, 10), (22, 12), (23, 12), (24, 12)] {
        let p = party(unit(id, 1, 1, 100));
        let w = wave(&[(1, enemy(1000))]);
        let mut b = setup(&p, &w, 2, Formation::default(), 1);
        launched(&mut b);
        none(&mut b, Event::PlaySkillAnimation);
        none(
            &mut b,
            Event::Settings(Settings {
                fast: true,
                ..Default::default()
            }),
        );
        for _ in 1..ticks {
            none(&mut b, Event::SkillEndTick);
        }
        assert_eq!(b.snapshot().skill_end_ticks, Some(1));
        edit(&mut b, |s| {
            s.boss_phase = 3;
            s.power = 1.5;
            s.gates.hit = false;
            s.gates.area = false;
        });
        none(&mut b, Event::CloseWave);
        none(&mut b, Event::AdvanceWave);
        b.step(Event::Prepare(&p, &w), &[(Draw::InitialAlly, 1)])
            .unwrap();
        let s = b.snapshot();
        assert_eq!(
            (s.boss_phase, s.pending, s.power, s.skill_end_ticks),
            (3, Some(a(1)), 1.5, Some(1))
        );
        assert!(s.gates.hit && !s.gates.area);
        none(&mut b, Event::SkillEndTick);
        let s = b.snapshot();
        assert_eq!((s.pending, s.power, s.skill_end_ticks), (None, 1., None));
        assert!(s.gates.area && !s.gates.effect);
    }
}

#[test]
fn queued_skill_during_basic_uses_caster_element_and_literal_route() {
    let mut p = party(unit(1, 1, 1, 100));
    let mut caster = unit(1, 1, 1, 10);
    caster.unit.element = el(3);
    p.units[1] = Some(caster);
    let mut f = enemy(1000);
    f.element = el(2);
    let mut b = setup(&p, &wave(&[(1, f)]), 1, Formation::default(), 1);
    assert_eq!(
        none(&mut b, Event::Dispatch),
        [Request::Basic(Target::Ally(a(1)))]
    );
    none(&mut b, Event::Select(a(2)));
    b.step(Event::BasicImpact, &[crit_e(1, 100), sound(false)])
        .unwrap();
    assert_eq!(ehp(&b, 1), 850);
    edit(&mut b, |s| {
        s.side = Side::Enemy;
        s.cursor = 1;
    });
    b.step(
        Event::BasicImpact,
        &[(Draw::TargetAlly, 1), crit_a(1, 100), sound(false)],
    )
    .unwrap();
    assert_eq!(ehp(&b, 1), 700);
    assert_eq!(b.snapshot().allies[0].hp, 1000);
}

#[test]
fn invalid_draws_or_wave_do_not_partially_commit() {
    let mut b = arena(unit(1, 1, 1, 100), &[(1, enemy(1000))]);
    let initial = b.clone();
    for (draws, error) in [
        (vec![], Error::MissingDraw(crit_e(1, 100).0)),
        (vec![crit_e(1, 100)], Error::MissingDraw(Draw::HitSound)),
        (
            vec![sound(false)],
            Error::WrongDraw {
                expected: crit_e(1, 100).0,
                actual: Draw::HitSound,
            },
        ),
        (
            vec![crit_e(1, 101)],
            Error::DrawOutside {
                draw: crit_e(1, 100).0,
                value: 101,
                min: 1,
                max: 100,
            },
        ),
        (
            vec![crit_e(1, 100), sound(false), sound(false)],
            Error::UnusedDraws(1),
        ),
    ] {
        assert_eq!(b.step(Event::BasicImpact, &draws), Err(error));
        assert_eq!(b, initial);
    }
    let mut bad = b.snapshot().clone();
    bad.boss_phase = 0;
    assert!(Battle::from_snapshot(bad).is_err());
    let mut b = Battle::new(Formation::default(), 1, 1, Settings::default()).unwrap();
    let initial = b.clone();
    let mut f = enemy(100);
    f.stats.def = f64::NAN;
    assert!(b
        .step(
            Event::Prepare(&PartyInput::default(), &wave(&[(1, f)])),
            &[]
        )
        .is_err());
    assert_eq!(b, initial);
}

#[test]
fn pending_cast_survives_boss_setup_and_checks_life_at_dispatch() {
    let p = party(unit(1, 1, 1, 100));
    let mut w = wave(&[(1, enemy(1000)), (2, enemy(1000))]);
    let mut b = setup(&p, &w, 2, Formation::default(), 1);
    none(&mut b, Event::Select(a(1)));
    none(&mut b, Event::CloseWave);
    none(&mut b, Event::AdvanceWave);
    w.boss = Some(boss(Pattern::Double));
    b.step(Event::Prepare(&p, &w), &[(Draw::InitialAlly, 1)])
        .unwrap();
    none(&mut b, Event::EnableInput);
    let out = b
        .step(Event::Dispatch, &[(Draw::Summon(Side::Enemy), 1)])
        .unwrap();
    assert_eq!(out[0], Request::BossCast(Pattern::Double));
    assert_eq!(b.snapshot().pending, Some(a(1)));
    assert_eq!(b.snapshot().mp.balance, 25);
    edit(&mut b, |s| {
        s.mp.balance = 1;
        s.mp.ready[0] = 5;
        s.cursor = 2;
    });
    let mut dead = b.clone();
    edit(&mut dead, |s| s.allies[0] = life(0, 1000));
    assert_eq!(
        none(&mut dead, Event::EnemySkillEnd),
        [Request::Basic(Target::Enemy(e(2)))]
    );
    assert_eq!(dead.snapshot().pending, None);
    let mut tape = b.clone();
    let out = tape
        .step(Event::EnemySkillEnd, &[(Draw::Summon(Side::Ally), 2)])
        .unwrap();
    let streamed = b
        .deliver(Event::EnemySkillEnd, &mut |draw, range| {
            assert_eq!(draw, Draw::Summon(Side::Ally));
            assert_eq!(range, 1..=3);
            bounded_draw(0.5, range)
        })
        .unwrap();
    assert_eq!(out, streamed);
    assert_eq!(tape, b);
    assert_eq!(out[0], Request::Cast(a(1)));
    assert_eq!((b.snapshot().mp.balance, b.snapshot().mp.ready[0]), (0, 0));
}
