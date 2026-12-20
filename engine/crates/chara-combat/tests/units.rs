use chara_combat::{units::*, *};

fn tables() -> ([Level; 100], [Tier; 6], Enhance, [Price; 5], [Price; 5]) {
    let mut start = 0;
    let levels = std::array::from_fn(|i| {
        let l = Level {
            start,
            width: if i == 2 { 15 } else { 10 },
        };
        start += l.width;
        l
    });
    let tiers = [3, 8, 15, 27, 65, 100].map(|level| Tier {
        level,
        cap_xp: levels[level - 1].start,
        next_xp: levels.get(level).map(|l| l.start),
        price: Price {
            materials: [2, 0, 1],
            gold: 13,
        },
    });
    let enhance = Enhance {
        xp: [3, 7, 11],
        gold_each: 4,
        max_items: 3,
    };
    let mut a = [Price::default(); 5];
    a[1] = Price {
        materials: [3, 1, 0],
        gold: 9,
    };
    let mut p = [Price::default(); 5];
    p[1] = Price {
        materials: [1, 0, 2],
        gold: 5,
    };
    (levels, tiers, enhance, a, p)
}

fn rules() -> Rules {
    let (l, t, e, a, p) = tables();
    Rules::new(l, t, e, a, p).unwrap()
}

fn id(n: usize) -> UnitId {
    UnitId::new(n).unwrap()
}
fn pet(n: usize) -> PetId {
    PetId::new(n).unwrap()
}
fn inventory() -> Inventory {
    let mut units = [OwnedUnit::from_counts(-1, 0, 1, 1).unwrap(); 277];
    for n in [8, 15, 23] {
        units[n - 1] = OwnedUnit::from_counts(0, 16, 2, 2).unwrap();
    }
    let mut stock = [0; 150];
    stock[..3].copy_from_slice(&[20, 1, 2]);
    let team = [
        Some(id(8)),
        Some(id(15)),
        Some(id(23)),
        None,
        None,
        None,
        None,
    ];
    let mut pets = [None; 10];
    pets[..3].copy_from_slice(&[Some(pet(1)), Some(pet(2)), Some(pet(3))]);
    let c = Collection {
        account_xp: 42,
        settings: Settings {
            fast: true,
            ..Default::default()
        },
        units,
        unit_team: UnitTeam::new(1).unwrap(),
        pet_team: PetTeam::new(1).unwrap(),
        unit_teams: [team; 10],
        pet_teams: [pets; 6],
        stock,
    };
    Inventory {
        collection: c,
        gold: 8,
        materials: [1, 1, 0, 3, 1, 0, 2, 0, 1],
    }
}

fn rejected(r: &Rules, inv: &mut Inventory, a: Action) {
    let before = inv.clone();
    assert!(r.apply(inv, a).is_err());
    assert_eq!(*inv, before);
}

#[test]
fn provisional_selection_and_exact_payment_at_old_cap() {
    let r = rules();
    let mut inv = inventory();
    let original = inv.clone();
    let mut b = Basket::default();
    b.select(1, &r, &inv.materials).unwrap();
    b.select(2, &r, &inv.materials).unwrap();
    assert_eq!(b.price(&r, &inv.materials).unwrap().gold, 8);
    b = Basket::default();
    assert_eq!(inv, original);
    assert!(b.select(3, &r, &inv.materials).is_err());
    let mut held = inv.materials;
    held[0] = 4;
    for _ in 0..3 {
        b.select(1, &r, &held).unwrap();
    }
    assert!(b.select(1, &r, &held).is_err());
    assert_eq!(
        (held[0] - b.0[0], b.price(&r, &held).unwrap().gold),
        (1, 12)
    );
    let action = Action::Enhance(id(8), [1, 1, 0]);
    inv.gold = 7;
    rejected(&r, &mut inv, action);
    inv.gold = 8;
    for items in [[0; 3], [1, 0, 1], [4, 0, 0], [u64::MAX, 1, 0]] {
        rejected(&r, &mut inv, Action::Enhance(id(8), items));
    }
    rejected(&r, &mut inv, Action::Enhance(id(9), [0, 1, 0]));
    r.apply(&mut inv, action).unwrap();
    let mut expected = original;
    expected.collection.units[7].xp = 20;
    expected.gold = 0;
    expected.materials[..2].fill(0);
    assert_eq!(inv, expected);
}

#[test]
fn awakening_assigns_next_start_even_after_combat_xp() {
    let r = rules();
    let mut inv = inventory();
    inv.gold = 13;
    let action = Action::Awaken(id(8));
    rejected(&r, &mut inv, action);
    inv.collection.units[7].xp = 24;
    rejected(&r, &mut inv, Action::Enhance(id(8), [1, 0, 0]));
    inv.gold = 12;
    rejected(&r, &mut inv, action);
    inv.gold = 13;
    let mut expected = inv.clone();
    expected.gold = 0;
    expected.materials[6..].fill(0);
    expected.collection.units[7].xp = 35;
    r.apply(&mut inv, action).unwrap();
    assert_eq!(inv, expected);
    assert_eq!(r.level(inv.collection.units[7].xp), 4);
    inv.collection.units[7].xp = i64::MAX as u64;
    inv.gold = 100;
    inv.materials.fill(100);
    rejected(&r, &mut inv, action);
    rejected(&r, &mut inv, Action::Enhance(id(8), [1, 0, 0]));
}

#[test]
fn skill_prices_are_independent_and_terminal_rows_are_not_purchases() {
    let r = rules();
    let mut inv = inventory();
    inv.gold = 9;
    rejected(&r, &mut inv, Action::Passive(id(8)));
    let mut expected = inv.clone();
    expected.materials[3..6].fill(0);
    expected.gold = 0;
    expected.collection.units[7].active_rank = Rank::new(3).unwrap();
    r.apply(&mut inv, Action::Active(id(8))).unwrap();
    assert_eq!(inv, expected);
    inv.gold = 5;
    inv.materials[3..6].copy_from_slice(&[1, 0, 2]);
    expected.collection.units[7].passive_rank = Rank::new(3).unwrap();
    r.apply(&mut inv, Action::Passive(id(8))).unwrap();
    assert_eq!(inv, expected);
    inv.collection.units[7].active_rank = Rank::new(5).unwrap();
    inv.collection.units[7].passive_rank = Rank::new(5).unwrap();
    rejected(&r, &mut inv, Action::Active(id(8)));
    rejected(&r, &mut inv, Action::Passive(id(8)));
}

#[test]
fn equip_swaps_with_holes_and_replaces_but_never_removes_leaders() {
    let r = rules();
    let mut inv = inventory();
    let original = inv.clone();
    r.apply(&mut inv, Action::Party(UnitTeam::new(2).unwrap()))
        .unwrap();
    r.apply(&mut inv, Action::PetParty(PetTeam::new(3).unwrap()))
        .unwrap();
    let unit = |s, n| Action::Equip(AllySlot::new(s).unwrap(), UnitId::new(n).ok());
    let pet = |s, n| Action::EquipPet(PetSlot::new(s).unwrap(), PetId::new(n).ok());
    for a in [unit(4, 15), pet(4, 2)] {
        r.apply(&mut inv, a).unwrap();
    }
    for a in [
        unit(4, 8),
        pet(4, 1),
        unit(1, 0),
        pet(1, 0),
        unit(2, 11),
        pet(2, 5),
    ] {
        rejected(&r, &mut inv, a);
    }
    for a in [unit(1, 23), pet(1, 3)] {
        r.apply(&mut inv, a).unwrap();
    }
    let mut expected = original;
    expected.collection.unit_team = UnitTeam::new(2).unwrap();
    expected.collection.pet_team = PetTeam::new(3).unwrap();
    expected.collection.unit_teams[1][..4].copy_from_slice(&[
        Some(id(23)),
        None,
        Some(id(8)),
        Some(id(15)),
    ]);
    expected.collection.pet_teams[2][..4].copy_from_slice(&[
        Some(PetId::new(3).unwrap()),
        None,
        Some(PetId::new(1).unwrap()),
        Some(PetId::new(2).unwrap()),
    ]);
    assert_eq!(inv, expected);
}

#[test]
fn injected_tables_and_all_formations_must_be_consistent() {
    let (l, t, e, a, p) = tables();
    let mut bad = l;
    bad[18].width += 1;
    assert!(Rules::new(bad, t, e, a, p).is_err());
    for f in [0, 1, 2, 3] {
        let mut bad = t;
        match f {
            0 => bad[0].cap_xp += 1,
            1 => bad[0].next_xp = None,
            2 => bad.swap(1, 2),
            _ => bad[5].next_xp = Some(9999),
        }
        assert!(Rules::new(l, bad, e, a, p).is_err());
    }
    let c = inventory().collection;
    assert!(c.validate_units().is_ok());
    for f in [0, 1, 2, 3] {
        let mut bad = c.clone();
        match f {
            0 => bad.unit_teams[9][0] = None,
            1 => bad.pet_teams[5][9] = Some(pet(2)),
            2 => bad.unit_teams[7][2] = Some(id(9)),
            _ => bad.stock[99] = 101,
        }
        assert!(bad.validate_units().is_err());
    }
}

#[test]
fn limit_break_changes_growth_not_the_injected_thresholds() {
    let u = Unit {
        element: Element::new(1).unwrap(),
        active: Active::new(1).unwrap(),
        passive: Passive::new(1).unwrap(),
        base: BaseStats {
            hp: 80,
            atk: 1,
            def: 1,
        },
    };
    let r = rules();
    for (lb, first, second) in [(0, 80, 96), (20, 160, 112)] {
        for (xp, expected) in [(0, first), (10, second)] {
            let owned = OwnedUnit::from_counts(lb, xp, 1, 1).unwrap();
            assert_eq!(r.member(id(8), u, owned).unwrap().grown()[0], expected);
        }
        let mut inv = inventory();
        inv.collection.units[7].copies = Some(lb as u8);
        r.apply(&mut inv, Action::Enhance(id(8), [1, 1, 0]))
            .unwrap();
        assert_eq!(inv.collection.units[7].xp, 20);
    }
}
