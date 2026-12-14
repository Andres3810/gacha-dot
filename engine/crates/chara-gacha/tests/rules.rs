use chara_gacha::*;
use std::collections::BTreeMap;

fn fixture() -> (Vec<Banner>, BTreeMap<String, Pool>) {
    let mut pools = BTreeMap::new();
    let mut range = |key: &str, kind, first, count| {
        pools.insert(
            key.to_owned(),
            Pool {
                kind,
                selection: Selection::Range { first, count },
            },
        );
    };
    for (i, (first, count)) in [
        (11, 2),
        (21, 1),
        (31, 1),
        (41, 1),
        (51, 1),
        (61, 1),
        (71, 2),
    ]
    .into_iter()
    .enumerate()
    {
        range(&format!("u{i}"), Kind::Unit, first, count);
    }
    range("p", Kind::Pet, 7, 3);
    range("q", Kind::Pet, 19, 2);
    for i in 0..3 {
        range(&format!("m{i}"), Kind::Material, 1 + 3 * i, 3);
    }
    pools.insert(
        "t".into(),
        Pool {
            kind: Kind::Ticket,
            selection: Selection::Fixed(1),
        },
    );
    let band = |through, keys: &[&str]| Band {
        through,
        pools: keys.iter().map(|k| (*k).to_owned()).collect(),
    };
    let general = |n| band(n, &["u0", "u1", "u2", "u3", "u4"]);
    let special = || band(1000, &["u5", "u6"]);
    let mut pages = vec![];
    for page in 1..=18 {
        let mut bands = vec![band(800, &["p"]), band(900, &["q"])];
        let (family, currency, mode, price) = match page {
            1 => {
                bands.extend([general(990), special()]);
                (Family::Standard, Currency::Gems, 1, 5)
            }
            7 => {
                bands = vec![general(900), special()];
                (Family::Ticket, Currency::Tickets, 4, 1)
            }
            8 => {
                bands = vec![
                    band(810, &["m0"]),
                    band(960, &["m1"]),
                    band(996, &["m2"]),
                    band(1000, &["t"]),
                ];
                (Family::Gold, Currency::Gold, 9, 1000)
            }
            _ => {
                let element = page < 7;
                let fixed = format!("f{page}");
                let third = if element {
                    format!("u{}", page - 2)
                } else {
                    format!("c{page}")
                };
                pools.insert(
                    fixed.clone(),
                    Pool {
                        kind: Kind::Unit,
                        selection: Selection::Fixed(81),
                    },
                );
                if !element {
                    pools.insert(
                        third.clone(),
                        Pool {
                            kind: Kind::Unit,
                            selection: Selection::Choices(vec![21, 31, 41]),
                        },
                    );
                }
                bands.extend([
                    general(if element { 940 } else { 960 }),
                    band(990, &[&third]),
                    band(996, &[&fixed]),
                    special(),
                ]);
                (
                    if element {
                        Family::Elemental
                    } else {
                        Family::Featured
                    },
                    Currency::Gems,
                    6,
                    5,
                )
            }
        };
        let offers = [1, 10, 40]
            .into_iter()
            .take(if page == 7 { 2 } else { 3 })
            .enumerate()
            .map(|(i, pulls)| Offer {
                mode: mode + i as u8,
                pulls,
                cost: i64::from(pulls) * price,
                currency,
                counter: if page == 8 { 0 } else { pulls },
            })
            .collect();
        pages.push(Banner {
            page,
            family,
            offers,
            preview: vec![],
            bands,
        });
    }
    (pages, pools)
}
fn catalog() -> Catalog {
    let (pages, pools) = fixture();
    Catalog::new(pages, pools, [200, 500, 2000]).unwrap()
}
fn funded() -> Stock {
    Stock {
        gems: 200,
        gold: 40000,
        tickets: 10,
        ..Stock::default()
    }
}
fn pull(page: u8, n: u8, s: &Stock, tape: &[u16]) -> Receipt {
    catalog()
        .prepare(page, n, s, Tape(tape))
        .unwrap()
        .consume()
        .0
}

#[test]
fn standard_exact_and_insufficient() {
    let mut s = Stock {
        gems: 4,
        ..Stock::default()
    };
    assert_eq!(
        catalog().prepare(1, 1, &s, Tape(&[])).unwrap_err(),
        Error::Insufficient
    );
    s.gems = 5;
    let r = pull(1, 1, &s, &[901, 1, 0]);
    assert_eq!((r.gems, r.counter), (-5, 1));
    assert_eq!(
        r.items,
        vec![Item {
            kind: Kind::Unit,
            id: 21,
            before: -1,
            after: 0,
            gold: 0
        }]
    );
    assert!(s.units.is_empty());
    assert_eq!(s.gems, 5);
}
#[test]
fn boosted_boundaries_and_rng_consumption() {
    for (page, tape, id) in [
        (2, &[940, 1, 0][..], 21),
        (2, &[941, 1], 12),
        (2, &[990, 0], 11),
        (2, &[991], 81),
        (2, &[996], 81),
        (2, &[997, 1, 1], 72),
        (9, &[960, 2, 0], 31),
        (9, &[961, 2], 41),
        (9, &[990, 0], 21),
        (9, &[991], 81),
        (7, &[901, 0, 0], 61),
    ] {
        assert_eq!(pull(page, 1, &funded(), tape).items[0].id, id);
    }
}
#[test]
fn repeated_units_cross_the_cap_in_order() {
    let mut s = funded();
    s.units.insert(21, 19);
    let r = pull(7, 10, &s, &[900, 1, 0].repeat(10));
    assert_eq!(
        (r.gold, r.tickets, r.counter, r.items.len()),
        (18000, -10, 10, 10)
    );
    assert_eq!(
        (r.items[0].before, r.items[0].after, r.items[0].gold),
        (19, 20, 0)
    );
    assert!(r.items[1..]
        .iter()
        .all(|item| item.gold == 2000 && item.after == 20 && item.id == 21));
    s.units.clear();
    let r = pull(2, 40, &s, &[991; 40]);
    assert_eq!((r.gems, r.gold, r.counter), (-200, 38000, 40));
    assert_eq!(
        (
            r.items[0].after,
            r.items[20].after,
            r.items[20].gold,
            r.items[21].gold
        ),
        (0, 20, 0, 2000)
    );
}
#[test]
fn pets_at_cap_and_fortieth_is_not_a_guarantee() {
    let mut s = funded();
    let r = pull(1, 40, &s, &[1, 0].repeat(40));
    assert_eq!((r.counter, r.gems, r.gold), (40, -200, 0));
    assert!(r
        .items
        .iter()
        .enumerate()
        .all(|(i, v)| v.kind == Kind::Pet && v.id == 7 && v.after == i as i64 + 1));
    s.pets.insert(7, 100);
    s.pets.insert(19, 100);
    for (n, gold) in [(800, 200), (801, 500), (900, 500)] {
        let r = pull(1, 1, &s, &[n, 0]);
        assert_eq!(
            (r.gold, r.items[0].after, r.items[0].gold),
            (gold, 100, gold)
        );
    }
}
#[test]
fn gold_grades_and_ticket_counter() {
    let s = Stock {
        gold: 1000,
        counter: 17,
        materials: [1, 2, 3, 4, 5, 6, 7, 8, 9],
        ..Stock::default()
    };
    let ticket = pull(8, 1, &s, &[997]);
    assert_eq!((ticket.gold, ticket.tickets, ticket.counter), (-1000, 1, 0));
    for (roll, family, id, before) in [
        (810, 0, 1, 1),
        (811, 0, 4, 2),
        (960, 1, 5, 5),
        (961, 0, 7, 3),
        (996, 2, 9, 9),
    ] {
        let r = pull(8, 1, &s, &[roll, family]);
        let v = &r.items[0];
        assert_eq!(
            (r.gold, r.tickets, r.counter, v.kind, v.id, v.before, v.after),
            (-1000, 0, 0, Kind::Material, id, before, before + 1)
        );
    }
}
#[test]
fn invalid_catalogs_cannot_be_used() {
    for change in 0..9 {
        let (mut pages, mut pools) = fixture();
        let extra = pages[0].offers[2];
        match change {
            0 => {
                pools.remove("q");
            }
            1 => pages[0].bands[2].pools[0] = "unknown".into(),
            2 => pages[0].bands[0].through = 801,
            3 => pages[6].offers.push(extra),
            4 => pages[7].offers[0].currency = Currency::Gems,
            5 => {
                pools.get_mut("q").unwrap().selection = Selection::Range {
                    first: 65535,
                    count: 2,
                }
            }
            6 => pages[8].bands[3].pools[0] = "u1".into(),
            7 => pages[17].page = 19,
            _ => pages[1].bands[3].pools[0] = "u4".into(),
        };
        assert!(
            Catalog::new(pages, pools, [200, 500, 2000]).is_err(),
            "mutation {change}"
        );
    }
}
#[test]
fn reject_invalid_stock_overflow_and_inexact_tapes() {
    let c = catalog();
    let s = funded();
    for (page, n, tape) in [
        (7, 40, &[][..]),
        (0, 1, &[]),
        (19, 1, &[]),
        (1, 1, &[1001]),
        (1, 1, &[0]),
        (1, 1, &[901, 5, 0]),
        (1, 1, &[901, 1]),
        (2, 1, &[991, 0]),
    ] {
        assert!(c.prepare(page, n, &s, Tape(tape)).is_err());
    }
    let s = Stock {
        gems: 5,
        gold: i64::MAX,
        pets: [(7, 100)].into(),
        ..Stock::default()
    };
    assert_eq!(
        c.prepare(1, 1, &s, Tape(&[1, 0])).unwrap_err(),
        Error::Overflow
    );
    let s = Stock {
        tickets: i64::MAX,
        ..funded()
    };
    assert_eq!(
        c.prepare(8, 1, &s, Tape(&[1000])).unwrap_err(),
        Error::Overflow
    );
    let s = Stock {
        counter: i64::MAX,
        ..funded()
    };
    assert_eq!(c.prepare(7, 1, &s, Tape(&[])).unwrap_err(), Error::Overflow);
    let s = Stock {
        units: [(278, 20)].into(),
        ..funded()
    };
    assert!(c.prepare(1, 1, &s, Tape(&[1, 0])).is_err());
}
#[test]
fn seeded_replay_all_pages_and_supported_sizes() {
    let c = catalog();
    let mut seed = Seed(42);
    for (expected_id, expected_state) in [
        (7, 0x3c6e_f372_fe94_f854),
        (8, 0x78dd_e6e5_fd29_f07e),
        (9, 0xb54c_da58_fbbe_e8a8),
    ] {
        let (r, next) = c.prepare(1, 1, &funded(), seed).unwrap().consume();
        assert_eq!(
            (r.items[0].kind, r.items[0].id, next.0),
            (Kind::Pet, expected_id, expected_state)
        );
        seed = next;
    }
    for page in 1..=18 {
        for n in [1, 10, 40] {
            if page == 7 && n == 40 {
                continue;
            }
            let run = || c.prepare(page, n, &funded(), Seed(42)).unwrap().consume();
            let (first, advanced) = run();
            let (second, replay) = run();
            assert_eq!((first, advanced.0), (second, replay.0));
            assert_ne!(advanced.0, 42);
        }
    }
}
