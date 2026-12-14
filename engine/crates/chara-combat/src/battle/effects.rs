use super::*;

impl State {
    pub(super) fn effect(
        &mut self,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        if !self.gates.effect {
            return Ok(());
        }
        let (caster, u) = self.caster()?;
        let id = u.member.unit.active.get();
        let rank = u.member.active_rank;
        let r = f64::from(rank.get());
        let extra = if rank.get() == 5 { 0.2 } else { 0.1 };
        if rank.get() == 1 && id <= 20 {
            self.power = match id {
                1 => 2.,
                2..=10 => 1.5,
                11 => 1.2,
                _ => 1.,
            };
        }
        match id {
            1 | 11 => (),
            2 | 12 => self.group.atk_pct += r,
            3 | 13 => self.group.def += r,
            4 | 14 => {
                self.group.crit_rate += r;
                self.group.crit_factor += extra;
            }
            5 | 15 => self.mp.change(5 + 5 * i32::from(rank.get())),
            6 | 16 | 21 => {
                let fraction = if id == 21 {
                    [0.40, 0.45, 0.50, 0.55, 0.60]
                } else {
                    [0.12, 0.18, 0.22, 0.26, 0.30]
                };
                let base = (self.allies[caster.index()].max as f64 * fraction[rank.index()]).round()
                    as i64;
                for (i, reg) in self.by_slot.iter_mut().enumerate() {
                    *reg = base
                        + i64::from(roll(
                            src,
                            Draw::Heal(AllySlot(i as u16 + 1)),
                            1..=u.member.level(),
                        )?);
                }
                self.apply(true, src, out)?;
            }
            7 | 17 => {
                for n in 1..=5 {
                    let slot = EnemySlot(n);
                    let i = slot.index();
                    if (id == 17 || self.marked_enemy == Some(slot))
                        && !self.monster_stun[i]
                        && roll(src, Draw::MonsterStun(slot), 1..=100)? <= 15 + 5 * rank.get()
                        && i == 0
                        && self.boss.is_none()
                    {
                        self.monster_stun[i] = true;
                    }
                }
                if !self.boss_stun
                    && roll(src, Draw::BossStun, 1..=100)? <= 2 * rank.get()
                    && self.boss.is_some()
                {
                    self.boss_stun = true;
                }
            }
            8..=10 | 18..=20 | 23 => {
                for (i, e) in self.enemies.iter_mut().enumerate() {
                    if (id <= 10 && Some(EnemySlot(i as u16 + 1)) != self.marked_enemy)
                        || (matches!(id, 18 | 19) && !e.life.alive)
                    {
                        continue;
                    }
                    match id {
                        8 | 18 => e.stats.atk_pct -= r,
                        9 | 19 => e.stats.def -= r,
                        10 | 20 => {
                            e.stats.crit_rate -= r;
                            e.stats.crit_factor -= extra;
                        }
                        _ => {
                            e.stats.atk_pct -= r;
                            e.stats.def -= r;
                            e.stats.crit_rate -= r;
                            e.stats.crit_factor -= if e.stats.crit_factor >= 1. && rank.get() <= 4 {
                                0.1
                            } else {
                                0.2
                            };
                        }
                    }
                }
            }
            22 => {
                self.group.atk_pct += r;
                self.group.def += r;
                self.group.crit_rate += r;
                self.group.crit_factor += extra;
            }
            24 => self.mp.change(15 + 5 * i32::from(rank.get())),
            _ => unreachable!(),
        }
        self.menu();
        Ok(())
    }
    pub(super) fn boss_effect(&mut self) {
        if let Some(boss) = self.boss.filter(|_| self.boss_phase == 1) {
            for (stats, d, sign) in [
                (&mut self.enemies[0].stats, boss.increase, 1.),
                (&mut self.group, boss.decrease, -1.),
            ] {
                if d.atk_pct >= 1. {
                    stats.atk_pct += sign * d.atk_pct;
                }
                if d.def >= 1. {
                    stats.def += sign * d.def;
                }
                if d.crit_rate >= 1. {
                    stats.crit_rate += sign * d.crit_rate;
                }
                if d.crit_factor > 0. {
                    stats.crit_factor += sign * d.crit_factor;
                }
            }
            self.menu();
        }
    }
}
