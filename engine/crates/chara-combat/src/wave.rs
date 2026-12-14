use crate::{Element, Error, Modifiers};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Pattern {
    Basic = 1,
    Area,
    Double,
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Boss {
    pub actions: [Pattern; 4],
    pub increase: Modifiers,
    pub decrease: Modifiers,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct DropChances {
    pub gem: u8,
    pub gold: u8,
    pub chests: [u8; 3],
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Enemy {
    pub id: u16,
    pub element: Element,
    pub hp: i64,
    pub max_hp: i64,
    pub atk: i64,
    pub stats: Modifiers,
    pub drops: DropChances,
}
impl Enemy {
    /// Common templates only. Special encounters must supply their resolved values.
    pub fn common(id: u16, level: u32) -> Result<Self, Error> {
        if level == 0 {
            return Err(Error::Invalid("zero encounter level"));
        }
        let n = i64::from(level);
        let (hp, atk, def, rate, factor, bonus) = match (id, id.wrapping_sub(1) % 3) {
            (1..=24, 0) => (100 + 75 * n, 20 + 10 * n, 10., 10., 1.5, 0.),
            (1..=24, 1) => (80 + 50 * n, 30 + 15 * n, 10., 10., 1.5, 0.),
            (1..=24, _) => (80 + 50 * n, 20 + 10 * n, 20., 20., 1.5, 0.),
            (25..=48, 0) => (200 + 100 * n, 30 + 15 * n, 15., 20., 1.5, 10.),
            (25..=48, 1) => (150 + 75 * n, 50 + 20 * n, 15., 20., 1.5, 20.),
            (25..=48, _) => (150 + 75 * n, 30 + 15 * n, 30., 30., 1.5, 10.),
            (49, _) => (200 + 100 * n, 30 + 15 * n, 20., 40., 2., 25.),
            (50, _) => (200 + 200 * n, 30 + 25 * n, 30., 50., 2., 30.),
            (51, _) => (500 + 300 * n, 30 + 40 * n, 40., 60., 2.5, 40.),
            _ => return Err(Error::Value("no common enemy template", id.into())),
        };
        Ok(Self {
            id,
            element: Element(if id > 48 { 8 } else { 1 + (id - 1) % 24 / 3 }),
            hp,
            max_hp: hp,
            atk,
            stats: Modifiers {
                atk_pct: bonus,
                def,
                crit_rate: rate,
                crit_factor: factor,
            },
            drops: DropChances::default(),
        })
    }
    fn validate(self) -> Result<(), Error> {
        let secret_zero = self.id == 101 && self.hp == 0 && self.max_hp == 0;
        if self.id == 0 || self.hp < 0 || (self.max_hp < 1 && !secret_zero) || self.atk < 0 {
            return Err(Error::Invalid("invalid occupied enemy"));
        }
        if [self.drops.gem, self.drops.gold]
            .into_iter()
            .chain(self.drops.chests)
            .any(|p| p > 100)
        {
            return Err(Error::Invalid("drop chance outside 0..=100"));
        }
        self.stats.validate()
    }
}
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Wave {
    pub enemies: [Option<Enemy>; 5],
    pub boss: Option<Boss>,
}
impl Wave {
    pub(crate) fn validate(&self) -> Result<(), Error> {
        for e in self.enemies.iter().flatten() {
            e.validate()?;
        }
        if let Some(b) = self.boss {
            b.increase.validate()?;
            b.decrease.validate()?;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn all_common_templates_at_two_levels_and_special_boundary() {
        let examples = [
            (175, 30, 75, 10, 10., 10., 1.5, 0.),
            (130, 45, 50, 15, 10., 10., 1.5, 0.),
            (130, 30, 50, 10, 20., 20., 1.5, 0.),
            (300, 45, 100, 15, 15., 20., 1.5, 10.),
            (225, 70, 75, 20, 15., 20., 1.5, 20.),
            (225, 45, 75, 15, 30., 30., 1.5, 10.),
            (300, 45, 100, 15, 20., 40., 2., 25.),
            (400, 55, 200, 25, 30., 50., 2., 30.),
            (800, 70, 300, 40, 40., 60., 2.5, 40.),
        ];
        for id in 1..=51 {
            let row = match id {
                1..=24 => (id - 1) % 3,
                25..=48 => 3 + (id - 25) % 3,
                _ => 6 + id - 49,
            };
            let (hp, atk, hstep, astep, def, crit_rate, crit_factor, atk_pct) =
                examples[usize::from(row)];
            for n in [1, 2] {
                let e = Enemy::common(id, n).unwrap();
                let i = i64::from(n - 1);
                assert_eq!(
                    (e.hp, e.max_hp, e.atk),
                    (hp + i * hstep, hp + i * hstep, atk + i * astep)
                );
                assert_eq!(
                    e.stats,
                    Modifiers {
                        def,
                        crit_rate,
                        crit_factor,
                        atk_pct
                    }
                );
                assert_eq!(
                    e.element.get(),
                    if id > 48 { 8 } else { 1 + ((id - 1) / 3) % 8 }
                );
            }
        }
        for id in [0, 52, 81, 101, 121] {
            assert!(Enemy::common(id, 2).is_err());
        }
    }
}
