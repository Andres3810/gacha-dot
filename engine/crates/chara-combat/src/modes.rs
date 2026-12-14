//! Selection and nominal encounter data. No catalog rows are inferred from neighboring stages.
use crate::*;
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Selection {
    Story(u8),
    Tower { set: u8, route: u8 },
    Gate(u8),
    Training(u8),
    Shadow(u8),
    Secret,
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StoryRow {
    pub level: u16,
    pub xp: u16,
    pub waves: Vec<[u16; 5]>,
}
#[derive(Clone, Debug, PartialEq)]
pub struct ShadowRow {
    pub name: String,
    pub element: Element,
    pub portrait: u16,
    pub pattern: Boss,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(usize)]
pub enum Bank {
    Normal,
    High,
    Special,
    SpecialHigh,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Entry {
    Fixed(u16),
    Draw(Bank, u8),
}
#[derive(Clone, Debug, Default)]
pub struct ModeCatalog {
    pub story: BTreeMap<u8, StoryRow>,
    pub shadows: BTreeMap<u8, ShadowRow>,
    /// Material recipes are keyed by grade 1..4, shadow training by pick 13..15. Second key: wave 1..3.
    pub training: BTreeMap<(u8, u8), [Entry; 5]>,
}
pub const SHADOW_IDS: [u8; 9] = [1, 2, 3, 8, 9, 15, 16, 22, 23];
pub const fn story_key(chapter: u8, part: u8, stage: u8) -> Option<u8> {
    if chapter < 1 || chapter > 2 || part < 1 || part > 7 || stage < 1 || stage > 4 {
        None
    } else {
        Some(30 * (chapter - 1) + 4 * (part - 1) + stage)
    }
}
pub fn story_buttons(p: &Profile, chapter: u8, part: u8) -> Vec<u8> {
    (1..=4)
        .filter_map(|s| story_key(chapter, part, s))
        .filter(|&g| p.story >= g.into())
        .collect()
}
pub fn story_front(p: &Profile) -> Option<u8> {
    (1..=58)
        .rev()
        .find(|&g| matches!(g,1..=28|31..=58) && p.story >= g.into())
}
pub fn story_scene(g: u8) -> Option<u8> {
    if !matches!(g,1..=28|31..=58) {
        return None;
    }
    let k = (g - 1) % 30;
    let offset = (g / 31) * 8;
    if k == 27 {
        Some(8 + offset)
    } else if k.is_multiple_of(4) {
        Some(k / 4 + 1 + offset)
    } else {
        None
    }
}
pub fn review_scene(p: &Profile, g: u8) -> Option<u8> {
    story_scene(g).filter(|_| p.story > g.into())
}
pub fn tower_default(p: &Profile) -> Selection {
    let set = if p.gate >= 2 { 2 } else { 1 };
    p.towers
        .iter()
        .position(|&f| f <= 10 * i64::from(set))
        .map_or(Selection::Gate(set), |i| Selection::Tower {
            set,
            route: i as u8 + 1,
        })
}
pub fn tower_choices(p: &Profile, set: u8) -> Vec<Selection> {
    if !(1..=2).contains(&set) || p.gate < i64::from(set) {
        return vec![];
    }
    let end = i64::from(10 * set);
    let mut v: Vec<_> = p
        .towers
        .iter()
        .enumerate()
        .filter(|(_, f)| (end - 9..=end).contains(f))
        .map(|(i, _)| Selection::Tower {
            set,
            route: i as u8 + 1,
        })
        .collect();
    if p.towers.iter().all(|&f| f > end) {
        v.push(Selection::Gate(set));
    }
    v
}
pub fn training_default(p: &Profile) -> Selection {
    Selection::Training(p.training[0].clamp(1, 4) as u8)
}
pub fn shadow_open(p: &Profile, j: u8) -> bool {
    p.story >= 61
        && SHADOW_IDS.contains(&j)
        && match j {
            8 => p.gate >= 2,
            9 => p.gate >= 3,
            _ => true,
        }
}
pub fn secret_prompt(p: &Profile, illustration: UnitId) -> bool {
    illustration.get() == 147 && p.level() >= 100
}
pub fn featured(j: u8) -> Result<UnitId, Error> {
    let n = match j {
        1 => 36,
        2 => 72,
        3 => 108,
        8 => 35,
        9 => 71,
        15 => 253,
        16 => 254,
        22 => 258,
        23 => 259,
        _ => return Err(Error::Value("not a selectable boss", j.into())),
    };
    UnitId::new(n)
}

impl ModeCatalog {
    fn story_row(&self, g: u8) -> Result<&StoryRow, Error> {
        if !matches!(g,1..=28|31..=58) {
            return Err(Error::Value("story stage", g.into()));
        }
        let row = self
            .story
            .get(&g)
            .ok_or(Error::MissingData("story row", g.into(), 0))?;
        let count = if matches!(g, 28 | 58) {
            1
        } else if g < 31 {
            2
        } else {
            3
        };
        if row.waves.len() != count {
            return Err(Error::Length("story waves", row.waves.len()));
        }
        let valid = if g < 31 {
            (1..=20).contains(&row.level) && (10..=45).contains(&row.xp)
        } else {
            (21..=40).contains(&row.level) && (50..=100).contains(&row.xp)
        };
        if !valid
            || row.waves.iter().flatten().any(|&id| {
                if g < 31 {
                    !matches!(id, 0..=18 | 49 | 61)
                } else {
                    !matches!(id,0..=18|25..=42|50|62)
                }
            })
        {
            return Err(Error::Invalid("story row outside verified domain"));
        }
        if (g == 28 && row.waves[0] != [61, 49, 49, 0, 0])
            || (g == 58 && row.waves[0] != [62, 50, 50, 0, 0])
        {
            return Err(Error::Invalid("story closing wave"));
        }
        Ok(row)
    }
    pub fn validate_story(&self) -> Result<(), Error> {
        for g in (1..=28).chain(31..=58) {
            self.story_row(g)?;
        }
        if self.story.len() != 56 {
            return Err(Error::Length("story stages", self.story.len()));
        }
        Ok(())
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Loot {
    pub chances: DropChances,
    pub gold_base: u32,
    pub kinds: [u8; 3],
}
fn loot(gem: u8, gold: u8, base: u32, chests: [u8; 3], kinds: [u8; 3]) -> Loot {
    Loot {
        chances: DropChances { gem, gold, chests },
        gold_base: base,
        kinds,
    }
}
#[derive(Clone, Debug, PartialEq)]
pub struct ShadowCard {
    pub id: u8,
    pub difficulty: Difficulty,
    pub row: ShadowRow,
    pub featured: UnitId,
    pub tries_on_card: i64,
}
impl ShadowCard {
    pub fn max_hp(&self) -> i64 {
        if self.difficulty == Difficulty::Easy {
            250000
        } else {
            1000000
        }
    }
    pub fn series<'a>(&self, p: &'a mut Profile) -> &'a mut Series {
        &mut p.bosses[self.difficulty as usize][usize::from(self.id - 1)]
    }
    pub(crate) fn loot(&self, new: bool) -> Loot {
        let hard = self.difficulty == Difficulty::Hard;
        loot(
            100,
            100,
            if hard && !new { 10000 } else { 5000 },
            [
                if new {
                    100
                } else if hard {
                    50
                } else {
                    20
                },
                0,
                0,
            ],
            [10 + self.id, 0, 0],
        )
    }
}
#[derive(Clone, Debug, PartialEq)]
pub struct Stage {
    pub selection: Selection,
    pub pick: u8,
    pub level: u16,
    pub waves: u16,
    pub xp: u16,
    pub loot: Loot,
    pub preview_first: u8,
    pub before_scene: Option<u8>,
    pub(crate) fixed: Vec<[u16; 5]>,
    pub(crate) mode: CompatMode,
}
impl Stage {
    pub fn local_floor(&self) -> Option<u8> {
        if let Selection::Tower { set, .. } = self.selection {
            Some(self.pick - 10 * (set - 1))
        } else {
            None
        }
    }
    pub(crate) fn select(
        p: &mut Profile,
        sel: Selection,
        data: &ModeCatalog,
        difficulty: Difficulty,
        previous: u8,
        mode: CompatMode,
    ) -> Result<(Self, Option<ShadowCard>), Error> {
        let blocked = Error::Invalid("selection not unlocked");
        let mut fixed = Vec::new();
        let mut before_scene = None;
        let mut card = None;
        let (pick, level, waves, xp, l, first) = match sel {
            Selection::Story(g) => {
                if p.story < i64::from(g) {
                    return Err(blocked);
                }
                let row = data.story_row(g)?;
                let first = p.story == i64::from(g);
                if first && !matches!(g, 28 | 58) {
                    before_scene = story_scene(g);
                }
                fixed = row.waves.clone();
                (
                    g,
                    row.level,
                    row.waves.len() as u16,
                    row.xp,
                    if g < 31 {
                        loot(20, 30, 200, [10; 3], [1, 4, 7])
                    } else {
                        loot(25, 40, 300, [5; 3], [2, 5, 8])
                    },
                    first,
                )
            }
            Selection::Tower { set, route } => {
                if !(1..=2).contains(&set) || !(1..=6).contains(&route) || p.gate < i64::from(set) {
                    return Err(blocked);
                }
                let f = p.towers[usize::from(route - 1)];
                if !(i64::from(10 * (set - 1) + 1)..=i64::from(10 * set)).contains(&f) {
                    return Err(blocked);
                }
                (
                    f as u8,
                    10 + 20 * u16::from(set - 1) + 2 * f as u16,
                    3,
                    50 * u16::from(set),
                    loot(80, 80, 500, [50, 30, 10], [1, 2, 3]),
                    true,
                )
            }
            Selection::Gate(set) => {
                if !(1..=2).contains(&set)
                    || p.gate < i64::from(set)
                    || p.towers.iter().any(|&f| f <= i64::from(10 * set))
                {
                    return Err(blocked);
                }
                fixed.push(if set == 1 {
                    [61, 0, 0, 0, 0]
                } else {
                    [62, 49, 49, 0, 0]
                });
                (
                    100 + set,
                    20 + 20 * u16::from(set),
                    1,
                    50 * u16::from(set),
                    loot(80, 80, 1000, [50, 0, 0], [10 + set, 0, 0]),
                    p.gate == i64::from(set),
                )
            }
            Selection::Training(k @ 1..=12) => {
                let f = (k - 1) / 4;
                let d = (k - 1) % 4;
                let i = usize::from(d);
                if p.training[usize::from(f)] <= i64::from(d) {
                    return Err(blocked);
                }
                let types = [3 * f + 1, 3 * f + 2, 3 * f + 3];
                (
                    k,
                    [10, 40, 70, 100][i],
                    3,
                    [50, 200, 500, 1000][i],
                    loot(
                        30 + 10 * d,
                        30 + 5 * d,
                        [300, 600, 900, 1400][i],
                        [50 + 5 * d, 10 + 10 * d, [2, 5, 10, 20][i]],
                        types,
                    ),
                    p.training[usize::from(f)] == i64::from(d + 1),
                )
            }
            Selection::Training(k @ 13..=15) => {
                if p.story < 61 {
                    return Err(blocked);
                }
                let i = k - 13;
                let t = i + 1;
                (
                    k,
                    80 + 20 * u16::from(i),
                    3,
                    [750, 1500, 4000][usize::from(i)],
                    loot(
                        70 + 10 * i,
                        50 + 10 * i,
                        1000 * u32::from(t),
                        [75; 3],
                        [t, t + 3, t + 6],
                    ),
                    false,
                )
            }
            Selection::Training(k) => return Err(Error::Value("training stage", k.into())),
            Selection::Shadow(j) => {
                if !shadow_open(p, j) {
                    return Err(blocked);
                }
                let row = data
                    .shadows
                    .get(&j)
                    .ok_or(Error::MissingData("shadow card", j.into(), 0))?
                    .clone();
                row.pattern.increase.validate()?;
                row.pattern.decrease.validate()?;
                let mut c = ShadowCard {
                    id: j,
                    difficulty,
                    row,
                    featured: featured(j)?,
                    tries_on_card: 0,
                };
                let first = p.copies[c.featured.index()] == -1;
                let b = c.series(p);
                c.tries_on_card = b.tries;
                if b.tries == 3 || b.hp <= 0 {
                    b.hp = c.max_hp();
                }
                let l = c.loot(first);
                card = Some(c);
                (
                    j,
                    if difficulty == Difficulty::Easy {
                        100
                    } else {
                        125
                    },
                    1,
                    5000,
                    l,
                    first,
                )
            }
            Selection::Secret => {
                if !secret_prompt(p, UnitId(147)) {
                    return Err(blocked);
                }
                fixed.push([101, 0, 0, 0, 0]);
                (1, 666, 1, 0, loot(66, 66, 66666, [66; 3], [7, 8, 9]), false)
            }
        };
        let preview_first = if first {
            if card.is_some() {
                3
            } else {
                2
            }
        } else if mode == CompatMode::Legacy
            && matches!(
                sel,
                Selection::Training(_) | Selection::Tower { .. } | Selection::Gate(_)
            )
            && previous == 2
        {
            2
        } else {
            1
        };
        Ok((
            Self {
                selection: sel,
                pick,
                level,
                waves,
                xp,
                loot: l,
                preview_first,
                before_scene,
                fixed,
                mode,
            },
            card,
        ))
    }
}
