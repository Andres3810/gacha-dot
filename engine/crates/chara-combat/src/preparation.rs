//! Composition draws are separate from the first battle-setup draw. IDs can be written before stats.
use crate::battle::roll;
use crate::*;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PrepRam {
    pub ids: [u16; 5],
    pub lives: [Life; 5],
    pub body_frames: [u16; 5],
    pub icon_frames: [u16; 5],
}
impl Default for PrepRam {
    fn default() -> Self {
        Self {
            ids: [0; 5],
            lives: [Life::default(); 5],
            body_frames: [1; 5],
            icon_frames: [1; 5],
        }
    }
}
impl PrepRam {
    pub fn from_battle(s: &State) -> Self {
        let mut r = Self::default();
        for (i, e) in s.enemies.iter().enumerate() {
            r.lives[i] = e.life;
            if let Some(t) = e.template {
                r.ids[i] = t.id;
                r.body_frames[i] = t.id;
                r.icon_frames[i] = t.element.get();
            }
        }
        r
    }
}
#[derive(Clone, Debug, PartialEq)]
pub struct Prepared {
    pub wave: Wave,
    pub name: Option<String>,
    pub portrait: Option<u16>,
    pub body_children: Option<u16>,
    pub music: Option<u8>,
    pub background: Option<u8>,
}
fn modifiers(atk_pct: f64, def: f64, crit_rate: f64, crit_factor: f64) -> Modifiers {
    Modifiers {
        atk_pct,
        def,
        crit_rate,
        crit_factor,
    }
}
fn gate_pattern(set: u8) -> Boss {
    let (increase, decrease) = if set == 1 {
        (modifiers(5., 0., 5., 0.2), modifiers(0., 3., 3., 0.1))
    } else {
        (modifiers(0., 5., 2., 0.2), modifiers(5., 0., 0., 0.2))
    };
    Boss {
        actions: [
            Pattern::Area,
            Pattern::Double,
            Pattern::Area,
            Pattern::Basic,
        ],
        increase,
        decrease,
    }
}
fn tower_layout(f: u8, w: usize) -> (usize, usize) {
    match f {
        1..=3 => (3, 0),
        4..=6 => ([3, 4, 4][w], 0),
        7..=9 => ([4, 4, 5][w], 0),
        10 => (5, [0, 0, 1][w]),
        11..=13 => ([4, 4, 5][w], [0, 0, 1][w]),
        14..=16 => (5, 1),
        17..=19 => ([4, 4, 5][w], [1, 2, 3][w]),
        20 => (5, [2, 3, 5][w]),
        _ => unreachable!(),
    }
}
type Banks = [[u16; 5]; 4];
fn bank(
    src: &mut impl DrawSource,
    b: Bank,
    range: std::ops::RangeInclusive<u16>,
    first: std::ops::RangeInclusive<u16>,
) -> Result<[u16; 5], Error> {
    let mut a = [0; 5];
    for (i, v) in a.iter_mut().enumerate() {
        *v = roll(
            src,
            Draw::Composition(b, i as u8 + 1),
            if i == 0 { first.clone() } else { range.clone() },
        )?;
    }
    Ok(a)
}
fn compose_training(
    k: u8,
    w: u8,
    data: &ModeCatalog,
    src: &mut impl DrawSource,
    ram: &mut PrepRam,
    mode: CompatMode,
) -> Result<(), Error> {
    use Bank::*;
    use Entry::{Draw as D, Fixed as F};
    let grade = if k <= 12 { (k - 1) % 4 + 1 } else { k };
    let recipe = match (grade, w) {
        (1, 1) => [
            D(Special, 1),
            D(Normal, 2),
            D(Normal, 3),
            D(Normal, 4),
            D(Normal, 5),
        ],
        (3 | 4, 2) => [
            D(SpecialHigh, 1),
            D(SpecialHigh, 3),
            D(SpecialHigh, 4),
            D(High, 4),
            D(High, 5),
        ],
        (3 | 4, 3) => [
            D(SpecialHigh, 1),
            D(SpecialHigh, 3),
            D(SpecialHigh, 4),
            D(SpecialHigh, 5),
            D(SpecialHigh, 6),
        ],
        // The contract specifies counts but not the positions of the 50 and four 49s in 13/3.
        _ => *data.training.get(&(grade, w)).ok_or(Error::MissingData(
            "training recipe",
            grade.into(),
            w.into(),
        ))?,
    };
    let fault = Error::Preparation {
        code: 1065,
        phase: "training lexical suffix 6",
    };
    if mode == CompatMode::Strict && matches!((grade, w), (3 | 4, 3)) {
        return Err(fault);
    }
    if (grade, w) == (13, 3)
        && !(recipe.iter().filter(|&&e| e == F(49)).count() == 4 && recipe.contains(&F(50)))
    {
        return Err(Error::Invalid("shadow training 13 closing wave"));
    }
    let mut banks: Banks = [[0; 5]; 4];
    let shadow = k > 12;
    for (b, r, first) in if shadow {
        vec![(Normal, 22..=24, 22..=24), (High, 46..=48, 46..=48)]
    } else {
        vec![
            (Normal, 1..=18, 1..=18),
            (High, 25..=42, 25..=42),
            (Special, 19..=21, 22..=24),
            (SpecialHigh, 43..=45, 43..=45),
        ]
    } {
        banks[b as usize] = bank(src, b, r, first)?;
    }
    for (i, entry) in recipe.into_iter().enumerate() {
        ram.ids[i] = match entry {
            F(id) => id,
            D(SpecialHigh, 6) if matches!((grade, w), (3 | 4, 3)) => return Err(fault),
            D(b, n) if (1..=5).contains(&n) && (!shadow || matches!(b, Normal | High)) => {
                banks[b as usize][usize::from(n - 1)]
            }
            _ => return Err(Error::Invalid("unknown training bank/suffix")),
        };
    }
    Ok(())
}
fn fixed_enemy(id: u16, level: u16) -> Result<Enemy, Error> {
    if !matches!(id, 61 | 62) {
        return Enemy::common(id, level.into());
    }
    let (hp, atk, stats) = if id == 61 {
        (20000, 250, modifiers(50., 20., 20., 2.))
    } else {
        (30000, 350, modifiers(60., 30., 30., 2.5))
    };
    Ok(Enemy {
        id,
        hp,
        max_hp: hp,
        atk,
        element: Element(8),
        stats,
        drops: Default::default(),
    })
}

impl Stage {
    pub(crate) fn prepare(
        &self,
        p: &Profile,
        card: Option<&ShadowCard>,
        n: u16,
        data: &ModeCatalog,
        src: &mut impl DrawSource,
        ram: &mut PrepRam,
    ) -> Result<Prepared, Error> {
        if !(1..=self.waves).contains(&n) {
            return Err(Error::Value("wave index", n.into()));
        }
        let w = usize::from(n - 1);
        let mut result = Prepared {
            wave: Wave::default(),
            name: None,
            portrait: None,
            body_children: None,
            music: None,
            background: None,
        };
        match self.selection {
            Selection::Tower { route, .. } | Selection::Gate(route) => {
                let gate = matches!(self.selection, Selection::Gate(_));
                let start = if gate {
                    0
                } else {
                    1 + 3 * u16::from(route - 1)
                };
                let normals = bank(src, Bank::Normal, 0..=2, 0..=2)?;
                let highs = bank(src, Bank::High, 0..=2, 0..=2)?;
                if gate {
                    ram.ids = self.fixed[w];
                    result.wave.boss = Some(gate_pattern(route));
                } else {
                    let (count, high) = tower_layout(self.pick, w);
                    ram.ids = std::array::from_fn(|i| {
                        if i >= count {
                            0
                        } else if i < high {
                            start + 25 + highs[i]
                        } else {
                            start + normals[i]
                        }
                    });
                }
            }
            Selection::Training(k) => compose_training(k, n as u8, data, src, ram, self.mode)?,
            Selection::Shadow(j) => ram.ids = [80 + u16::from(j), 0, 0, 0, 0],
            Selection::Story(_) | Selection::Secret => ram.ids = self.fixed[w],
        }
        if matches!(self.selection, Selection::Secret | Selection::Shadow(_)) {
            let secret = self.selection == Selection::Secret;
            let difficulty = card.map_or(Difficulty::Easy, |c| c.difficulty);
            let j = if secret { 1 } else { self.pick };
            let hp = p.bosses[difficulty as usize][usize::from(j - 1)].hp;
            let max = if secret {
                hp
            } else {
                card.ok_or(Error::Invalid("missing selected card"))?
                    .max_hp()
            };
            ram.lives[0] = Life {
                hp,
                max,
                alive: true,
            };
            let c = card.ok_or(Error::Preparation {
                code: 2109,
                phase: "secret element icon before body",
            })?;
            let (atk, stats) = if difficulty == Difficulty::Easy {
                (1000, modifiers(50., 50., 20., 2.))
            } else {
                (1250, modifiers(70., 70., 30., 3.))
            };
            result.wave.enemies[0] = Some(Enemy {
                id: ram.ids[0],
                element: c.row.element,
                hp,
                max_hp: max,
                atk,
                stats,
                drops: self.loot.chances,
            });
            result.name = Some(c.row.name.clone());
            result.portrait = Some(c.row.portrait);
            result.wave.boss = Some(if secret {
                result.body_children = Some(0);
                result.music = Some(6);
                result.background = Some(22);
                Boss {
                    actions: [Pattern::Area; 4],
                    increase: Modifiers::default(),
                    decrease: Modifiers::default(),
                }
            } else {
                c.row.pattern
            });
        } else {
            for (i, &id) in ram.ids.iter().enumerate() {
                if id != 0 {
                    let mut e = fixed_enemy(id, self.level)?;
                    e.drops = self.loot.chances;
                    result.wave.enemies[i] = Some(e);
                }
            }
        }
        result.wave.validate()?;
        for (i, e) in result.wave.enemies.iter().enumerate() {
            if let Some(e) = e {
                ram.lives[i] = Life {
                    hp: e.hp,
                    max: e.max_hp,
                    alive: true,
                };
                ram.body_frames[i] = e.id;
                ram.icon_frames[i] = e.element.get();
            } else {
                ram.lives[i] = Life::default();
            }
        }
        Ok(result)
    }
}
