use chara_combat::*;

fn unit(passive: usize, base: [u32; 3]) -> Unit {
    Unit {
        element: Element::new(1).unwrap(),
        active: Active::new(1).unwrap(),
        passive: Passive::new(passive).unwrap(),
        base: BaseStats {
            hp: base[0],
            atk: base[1],
            def: base[2],
        },
    }
}
fn saved(copies: u8, xp: u64, r: usize) -> OwnedUnit {
    OwnedUnit {
        copies: Some(copies),
        xp,
        active_rank: Rank::new(1).unwrap(),
        passive_rank: Rank::new(r).unwrap(),
    }
}
fn member(passive: usize, r: usize, base: [u32; 3]) -> Member {
    Member::new(
        UnitId::new(passive).unwrap(),
        unit(passive, base),
        saved(0, 0, r),
    )
    .unwrap()
}
fn mp(b: &Battle) -> (i32, i32, u8) {
    let m = b.snapshot().mp;
    (m.limit, m.balance, m.speed)
}
fn build(p: &PartyInput) -> Formation {
    let mut f = Formation::default();
    f.rebuild(p);
    f.rebuild(p);
    f
}
fn close(a: f64, b: f64) {
    assert!((a - b).abs() < 1e-12, "{a} != {b}");
}
struct Save {
    main: [i64; 301],
    copies: [i64; 277],
    xp: [i64; 277],
    active: [i64; 277],
    passive: [i64; 277],
    pets: [i64; 150],
}
impl Default for Save {
    fn default() -> Self {
        let mut main = [0; 301];
        main[166..171].fill(1);
        Self {
            main,
            copies: [0; 277],
            xp: [0; 277],
            active: [1; 277],
            passive: [1; 277],
            pets: [0; 150],
        }
    }
}
impl Save {
    fn tokens(&self) -> Tokens<'_> {
        Tokens {
            main: &self.main,
            copies: &self.copies,
            xp: &self.xp,
            active: &self.active,
            passive: &self.passive,
            pets: &self.pets,
        }
    }
    fn load(&self, mode: CompatMode) -> Collection {
        Collection::load(self.tokens(), mode).unwrap()
    }
}
fn rows() -> Vec<CatalogRow> {
    (1..=277)
        .map(|i| CatalogRow {
            id: UnitId::new(i).unwrap(),
            label: format!("Test {i}"),
            unit: unit(
                match i {
                    6 | 64 | 67 => 1,
                    61 => 2,
                    63 | 68 => 3,
                    62 => 4,
                    66 => 5,
                    _ => 6,
                },
                [100, 100, 10],
            ),
        })
        .collect()
}

#[test]
fn b01_level_boundary_and_awakening() {
    for (xp, level, stats) in [(99, 1, [113, 58, 9]), (100, 2, [125, 64, 9])] {
        let m = Member::new(
            UnitId::new(1).unwrap(),
            unit(1, [103, 53, 9]),
            saved(2, xp, 1),
        )
        .unwrap();
        assert_eq!(m.level(), level);
        close(m.copy_factor(), 1.10);
        assert_eq!(m.grown(), stats);
    }
    let a = awakening(78700);
    assert_eq!(
        (unit_level(78700).level, a.stars, a.enhancement_cap),
        (50, 1, 78700)
    );
    let xp = a.next_xp.unwrap();
    assert_eq!(
        (xp, unit_level(xp.into()).level, awakening(xp.into()).stars),
        (82500, 51, 2)
    );
}
#[test]
fn b02_stabilized_group() {
    let mut p = PartyInput::default();
    for (i, r) in [3, 2, 4, 2, 4, 2].into_iter().enumerate() {
        p.units[i] = Some(member(i + 1, r, [200, 80, 10]));
    }
    for (i, (m, n)) in [(1, 40), (25, 20), (49, 25), (73, 50), (145, 75)]
        .into_iter()
        .enumerate()
    {
        p.pets[i] = Some(PetId::new(m).unwrap());
        p.stock[m - 1] = n;
    }
    let f = build(&p);
    assert_eq!(
        [1, 25, 49, 73, 145].map(|id| f.pet_values()[id - 1]),
        [5, 3, 2, 2, 16]
    );
    let s = f.slots[0].unwrap();
    assert_eq!([s.hp_on_build, s.atk, s.def], [234, 80, 10]);
    let g = f.group;
    assert_eq!(
        (g.hp_pct, g.stats.atk_pct, g.stats.def, g.stats.crit_rate),
        (17, 9., 6., 15.)
    );
    close(g.stats.crit_factor, 1.86);
    assert_eq!(
        mp(&Battle::new(f, 8, 1, Settings::default()).unwrap()),
        (67, 34, 1)
    );
}
#[test]
fn b03_mp_precedes_setup_pass() {
    let mut p = PartyInput::default();
    let mut f = Formation::default();
    p.units[0] = Some(member(5, 4, [100, 80, 10]));
    f.rebuild(&p);
    assert_eq!(f.group.hp_pct, 0);
    p.units[0] = Some(member(6, 3, [100, 80, 10]));
    f.rebuild(&p);
    let pass = |f: &Formation| {
        (
            f.slots[0].unwrap().hp_on_build,
            f.group.extra_capacity,
            f.group.speed_units,
        )
    };
    assert_eq!(pass(&f), (112, 0, 0));
    let mut b = Battle::new(f, 1, 1, Settings::default()).unwrap();
    b.step(
        Event::Prepare(&p, &Wave::default()),
        &[(Draw::InitialAlly, 1)],
    )
    .unwrap();
    assert_eq!(pass(&b.snapshot().formation), (100, 15, 1));
    assert_eq!(mp(&b), (50, 25, 0));
}
#[test]
fn b04_pet_team_addresses() {
    let cat = Catalog::new(rows()).unwrap();
    let mut t = Save::default();
    t.main[171] = 1;
    t.main[252] = 41;
    t.main[262] = 73;
    t.pets[40] = 60;
    t.pets[72] = 50;
    t.pets[1] = 20;
    let mut result = Vec::new();
    for mode in [CompatMode::Legacy, CompatMode::Strict] {
        let mut c = t.load(mode);
        let mut f = Formation::default();
        for team in [2, 3] {
            c.pet_team = PetTeam::new(team).unwrap();
            let p = c.party(&cat).unwrap();
            f.rebuild(&p);
            result.push((
                p.pets[1].unwrap().get(),
                f.slots[0].unwrap().hp_on_build,
                f.group.stats.atk_pct,
                f.group.stats.crit_rate,
            ));
        }
    }
    assert_eq!(
        result,
        [
            (73, 100, 0., 7.),
            (2, 104, 0., 5.),
            (41, 100, 5., 5.),
            (73, 100, 0., 7.)
        ]
    );
}
#[test]
fn b05_eleven_passive_destinations() {
    let mut t = Save::default();
    let cat = Catalog::new(rows()).unwrap();
    for id in [6, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69] {
        t.passive[id - 1] = 4;
    }
    for id in [7, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79] {
        t.passive[id - 1] = 2;
    }
    t.main[171..178].copy_from_slice(&[6, 60, 61, 62, 63, 66, 67]);
    t.main[178..182].copy_from_slice(&[64, 65, 68, 69]);
    for (mode, strict) in [(CompatMode::Legacy, false), (CompatMode::Strict, true)] {
        let mut c = t.load(mode);
        for (i, u) in c.units.iter().enumerate() {
            assert_eq!(
                i64::from(u.passive_rank.get()),
                if !strict && matches!(i, 5 | 59..=68) {
                    1
                } else {
                    t.passive[i]
                }
            );
        }
        let f = build(&c.party(&cat).unwrap());
        let g = f.group.stats;
        assert_eq!(
            (
                g.atk_pct,
                g.def,
                g.crit_rate,
                f.slots[0].unwrap().hp_on_build
            ),
            if strict {
                (16., 8., 13., 112)
            } else {
                (4., 2., 7., 103)
            }
        );
        close(g.crit_factor, if strict { 1.9 } else { 1.6 });
        assert_eq!(
            mp(&Battle::new(f, 1, 1, Settings::default()).unwrap()),
            if strict { (70, 35, 1) } else { (55, 28, 1) }
        );
        c.unit_team = UnitTeam::new(2).unwrap();
        let f = build(&c.party(&cat).unwrap());
        assert_eq!(
            (f.group.stats.atk_pct, f.group.stats.crit_rate),
            if strict { (8., 13.) } else { (2., 7.) }
        );
        assert_eq!(
            mp(&Battle::new(f, 1, 1, Settings::default()).unwrap()),
            if strict { (90, 45, 2) } else { (60, 30, 2) }
        );
    }
}

#[test]
fn xp_all_300_intervals_and_caps() {
    for (table, terminal, lookup) in [
        (&UNIT_XP[..], 649950, unit_level as fn(u64) -> XpSpan),
        (&ACCOUNT_XP[..], 9079950, account_level),
    ] {
        let (mut start, mut width) = (0u32, 100u32);
        for (i, row) in table.iter().enumerate() {
            assert_eq!((row.start, usize::from(row.level)), (start, i + 1));
            assert_eq!(lookup(start.into()), *row);
            if i + 1 == table.len() {
                assert_eq!((start, row.width), (terminal, 99_999_999));
                assert_eq!(lookup(u64::MAX), *row);
                break;
            }
            assert_eq!(row.width, width);
            let end = u64::from(start + width - 1);
            assert_eq!(lookup(end), *row);
            assert_eq!(row.remaining(end), 1);
            assert_eq!(row.remaining(start.into()), width.into());
            start += width;
            width += match i + 2 {
                2..=25 => 50,
                26..=50 => 100,
                51..=75 => 250,
                76..=100 => 500,
                101..=150 => 1000,
                _ => 2000,
            };
        }
    }
    for (cap, after, stars) in [
        (78700, 82500, 1),
        (127950, 134250, 2),
        (202200, 211000, 3),
        (303950, 316500, 4),
        (451950, 469500, 5),
    ] {
        let a = awakening(cap);
        assert_eq!(
            (a.stars, a.next_xp, a.enhancement_cap),
            (stars, Some(after), cap as u32)
        );
        assert_eq!(awakening(after.into()).stars, stars + 1);
    }
    assert_eq!(
        awakening(649950),
        Awakening {
            stars: 6,
            enhancement_cap: 649950,
            next_xp: None
        }
    );
}

#[test]
fn costs_all_24_by_family() {
    for (ids, expected) in [
        (&[1][..], 10),
        (&[2, 3, 4, 6, 8, 9, 10, 11], 15),
        (&[5, 7, 12, 13, 14, 16, 18, 19, 20], 20),
        (&[15], 25),
        (&[17, 21, 22, 23], 30),
        (&[24], 5),
    ] {
        for &id in ids {
            assert_eq!(Active::new(id).unwrap().cost(), expected);
        }
    }
    assert!(Active::new(0).is_err() && Active::new(25).is_err());
}

#[test]
fn pet_cache_empty_duplicates_and_stock_cap() {
    let mut p = PartyInput::default();
    let mut f = Formation::default();
    p.pets[..2].fill(Some(PetId::new(150).unwrap()));
    f.rebuild(&p);
    close(f.group.stats.crit_factor, 1.6);
    p.stock.fill(101);
    f.rebuild(&p);
    for (i, v) in f.pet_values().iter().enumerate() {
        assert_eq!(
            *v,
            if i < 120 {
                [8, 7, 5, 3, 10][i / 24]
            } else {
                [16, 14, 10, 6, 20][(i - 120) / 6]
            }
        );
    }
    close(f.group.stats.crit_factor, 1.9);
    p.stock.fill(0);
    p.pets[0] = None;
    f.rebuild(&p);
    close(f.group.stats.crit_factor, 1.7);
}

#[test]
fn invalid_inputs_and_ordinary_team_edits() {
    let mut r = rows();
    r.swap(9, 10);
    assert!(Catalog::new(r).is_err());
    assert!(Catalog::new(Vec::new()).is_err());
    assert!(Element::new(9).is_err() && Rank::new(0).is_err());
    assert!(Enemy::common(52, 1).is_err() && Enemy::common(1, 0).is_err());
    let mut t = Save::default();
    let mut bad = t.tokens();
    bad.pets = &[];
    assert!(Collection::load(bad, CompatMode::Strict).is_err());
    t.main[252] = 151;
    assert!(Collection::load(t.tokens(), CompatMode::Legacy).is_err());
    t.main[252] = 0;
    t.passive[5] = 0;
    assert!(Collection::load(t.tokens(), CompatMode::Legacy).is_err());
    t.passive[5] = 1;
    t.main[171..174].copy_from_slice(&[1, 2, 3]);
    t.copies[3] = -1;
    let mut c = t.load(CompatMode::Strict);
    let a = AllySlot::new(1).unwrap();
    let b = AllySlot::new(2).unwrap();
    let id = |i| UnitId::new(i).ok();
    assert!(c.equip_unit(a, None).is_err());
    assert!(c.equip_unit(b, id(1)).is_err());
    assert!(c.equip_unit(b, id(4)).is_err());
    assert!(c
        .equip_pet(PetSlot::new(2).unwrap(), PetId::new(1).ok())
        .is_err());
    c.equip_unit(b, id(3)).unwrap();
    c.equip_unit(a, id(2)).unwrap();
    assert_eq!(c.unit_teams[0][..3], [id(2), id(3), id(1)]);
    c.equip_unit(b, None).unwrap();
    assert_eq!(c.total_unit_level(), 276);
    c.unit_teams[0][1] = id(4);
    assert!(c.party(&Catalog::new(rows()).unwrap()).is_err());
}
