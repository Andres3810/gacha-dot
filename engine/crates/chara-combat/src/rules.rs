use crate::{Active, Element, Error};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct XpSpan {
    pub level: u16,
    pub start: u32,
    pub width: u32,
}

const fn spans<const N: usize>() -> [XpSpan; N] {
    let mut result = [XpSpan {
        level: 1,
        start: 0,
        width: 100,
    }; N];
    let (mut j, mut start, mut width) = (1, 0, 100);
    while j <= N {
        width += match j {
            1 => 0,
            2..=25 => 50,
            26..=50 => 100,
            51..=75 => 250,
            76..=100 => 500,
            101..=150 => 1000,
            _ => 2000,
        };
        result[j - 1] = XpSpan {
            level: j as u16,
            start,
            width: if j == N { 99_999_999 } else { width },
        };
        start += width;
        j += 1;
    }
    result
}

pub const UNIT_XP: [XpSpan; 100] = spans();
pub const ACCOUNT_XP: [XpSpan; 200] = spans();

fn lookup(table: &[XpSpan], xp: u64) -> XpSpan {
    table[table.partition_point(|row| u64::from(row.start) <= xp) - 1]
}
pub fn unit_level(xp: u64) -> XpSpan {
    lookup(&UNIT_XP, xp)
}
pub fn account_level(xp: u64) -> XpSpan {
    lookup(&ACCOUNT_XP, xp)
}
impl XpSpan {
    pub fn remaining(self, xp: u64) -> i128 {
        i128::from(self.start) + i128::from(self.width) - i128::from(xp)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Awakening {
    pub stars: u8,
    pub enhancement_cap: u32,
    /// XP to assign if the host authorizes awakening and its resource costs.
    pub next_xp: Option<u32>,
}
pub fn awakening(xp: u64) -> Awakening {
    let level = unit_level(xp).level;
    let tier = [50, 60, 70, 80, 90].partition_point(|&end| end < level);
    Awakening {
        stars: tier as u8 + 1,
        enhancement_cap: [78700, 127950, 202200, 303950, 451950, 649950][tier],
        next_xp: match level {
            50 => Some(82500),
            60 => Some(134250),
            70 => Some(211000),
            80 => Some(316500),
            90 => Some(469500),
            _ => None,
        },
    }
}

pub const ACTIVE_COSTS: [u8; 24] = [
    10, 15, 15, 15, 20, 15, 20, 15, 15, 15, 15, 20, 20, 20, 25, 20, 30, 20, 20, 20, 30, 30, 30, 5,
];
impl Active {
    pub fn cost(self) -> u8 {
        ACTIVE_COSTS[self.index()]
    }
}

// All four lookups use attacker rows, defender columns, including incoming area hits.
const AFFINITY: [[f64; 8]; 8] = [
    [1., 0.5, 1.5, 1., 1., 1.5, 0.9, 1.1],
    [1.5, 1., 0.5, 1., 1., 1.5, 0.9, 1.1],
    [0.5, 1.5, 1., 1., 1., 1.5, 0.9, 1.1],
    [1., 1., 1., 1., 1.5, 1.5, 0.9, 1.1],
    [1., 1., 1., 1.5, 1., 1.5, 0.9, 1.1],
    [1.5, 1.5, 1.5, 1.5, 1.5, 1.5, 1.5, 1.1],
    [1., 1., 1., 1., 1., 1.5, 1., 1.1],
    [1.1; 8],
];
pub fn affinity(attacker: Element, defender: Element) -> f64 {
    AFFINITY[attacker.index()][defender.index()]
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Modifiers {
    pub atk_pct: f64,
    pub def: f64,
    pub crit_rate: f64,
    pub crit_factor: f64,
}
impl Modifiers {
    pub(crate) fn validate(self) -> Result<(), Error> {
        if [self.atk_pct, self.def, self.crit_rate, self.crit_factor]
            .into_iter()
            .all(f64::is_finite)
        {
            Ok(())
        } else {
            Err(Error::Invalid("non-finite combat modifier"))
        }
    }
    pub(crate) fn normalize(&mut self) {
        for v in [&mut self.atk_pct, &mut self.def, &mut self.crit_rate] {
            if *v < 1. {
                *v = 0.;
            }
        }
        self.def = self.def.min(99.);
        self.crit_factor = self.crit_factor.max(1.);
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HitKind {
    Normal,
    Advantage,
    Resistance,
    Critical,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hit {
    pub amount: i64,
    pub kind: HitKind,
}

pub(crate) fn hit(
    atk: i64,
    stats: Modifiers,
    defense_points: f64,
    elements: (Element, Element),
    power: f64,
    roll: u16,
) -> Result<Hit, Error> {
    let raw = defense_points * 0.01;
    let defense = if raw <= 0. { 0.01 } else { raw };
    let critical = f64::from(roll) <= stats.crit_rate;
    let factor = if critical { stats.crit_factor } else { 1. };
    let e = affinity(elements.0, elements.1);
    let amount = (atk as f64 * (stats.atk_pct / 100. + 1.) * defense * factor * e * power).round();
    if !amount.is_finite() || amount >= i64::MAX as f64 {
        return Err(Error::Invalid("unrepresentable hit"));
    }
    let kind = if critical {
        HitKind::Critical
    } else if e >= 1.2 {
        HitKind::Advantage
    } else if e <= 0.8 {
        HitKind::Resistance
    } else {
        HitKind::Normal
    };
    Ok(Hit {
        amount: (amount as i64).max(1),
        kind,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{bounded_draw, Active};

    #[test]
    fn affinity_domain_labels_and_scalar_outliers() {
        let e = Element::new(1).unwrap();
        let group = Modifiers {
            crit_factor: 1.5,
            ..Default::default()
        };
        for attacker in 1..=8 {
            for defender in 1..=8 {
                let pair = (
                    Element::new(attacker).unwrap(),
                    Element::new(defender).unwrap(),
                );
                let factor = affinity(pair.0, pair.1);
                assert!(matches!(factor, 0.5 | 0.9 | 1. | 1.1 | 1.5));
                assert_eq!(
                    hit(10, group, 100., pair, 1., 100).unwrap().amount,
                    (10. * factor).round() as i64
                );
            }
        }
        assert_eq!(hit(100, group, -20., (e, e), 1., 1).unwrap().amount, 1);
        assert_eq!(hit(100, group, 140., (e, e), 1., 1).unwrap().amount, 140);
        assert!(Element::try_from(-1).is_err() && Element::try_from(9).is_err());
        assert!(Active::try_from(4_294_967_297).is_err());
    }

    #[test]
    fn bounded_fraction_edges_including_gold_and_singletons() {
        let last = f64::from_bits(1.0f64.to_bits() - 1);
        for (low, high) in [
            (1, 2),
            (1, 3),
            (1, 7),
            (1, 100),
            (1, 1),
            (0, 99),
            (0, u16::MAX),
        ] {
            assert_eq!(bounded_draw(0., low..=high), Ok(low));
            assert_eq!(bounded_draw(last, low..=high), Ok(high));
        }
        assert_eq!(bounded_draw(0.5, 1..=100), Ok(51));
        for u in [1., -0.01, f64::NAN, f64::INFINITY] {
            assert!(bounded_draw(u, 1..=100).is_err());
        }
    }
}
