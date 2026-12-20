use super::*;
use crate::{rules::hit, Element, HitKind};

fn subtract(life: &mut Life, amount: i64) -> Result<(), Error> {
    life.hp = life
        .hp
        .checked_sub(amount)
        .ok_or(Error::Invalid("HP outside integer range"))?;
    Ok(())
}

impl State {
    fn outgoing(
        &self,
        attacker: SlotStats,
        element: Element,
        target: EnemySlot,
        power: f64,
        src: &mut impl DrawSource,
    ) -> Result<Hit, Error> {
        let e = &self.enemies[target.index()];
        let receiver = e.template.ok_or(Error::Invalid("empty enemy target"))?;
        hit(
            attacker.atk,
            self.group,
            100. - e.stats.def,
            (element, receiver.element),
            power,
            roll(src, Draw::Critical(Target::Enemy(target)), 1..=100)?,
        )
    }
    fn incoming(
        &self,
        attacker: EnemySlotState,
        target: AllySlot,
        power: f64,
        src: &mut impl DrawSource,
    ) -> Result<Hit, Error> {
        let e = attacker
            .template
            .ok_or(Error::Invalid("empty enemy attacker"))?;
        let u = self.formation.slots[target.index()].ok_or(Error::Invalid("empty ally target"))?;
        hit(
            e.atk,
            attacker.stats,
            100. - u.def as f64 + self.group.def,
            (e.element, u.member.unit.element),
            power,
            roll(src, Draw::Critical(Target::Ally(target)), 1..=100)?,
        )
    }
    fn hit_sound(
        &self,
        kind: HitKind,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        if kind == HitKind::Critical {
            self.sound(Draw::CriticalSound, 2, src, out)
        } else {
            self.sound(Draw::HitSound, 3, src, out)
        }
    }
    pub(super) fn basic_impact(
        &mut self,
        enemy_skill: bool,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        let i = usize::from(self.cursor - 1);
        match self.side {
            Side::Ally => {
                if enemy_skill {
                    return Err(Error::Invalid("enemy skill callback on allied side"));
                }
                let u = self
                    .formation
                    .slots
                    .get(i)
                    .copied()
                    .flatten()
                    .ok_or(Error::Invalid("missing basic attacker"))?;
                let target = self.marked_enemy.ok_or(Error::Invalid("no marked enemy"))?;
                let element = if self.pending.is_some() {
                    self.caster()?.1.member.unit.element
                } else {
                    u.member.unit.element
                };
                let h = self.outgoing(u, element, target, 1., src)?;
                self.scalar = h.amount;
                out.push(Request::Hit(Target::Enemy(target), h));
                self.hit_sound(h.kind, src, out)?;
            }
            Side::Enemy => {
                let e = *self
                    .enemies
                    .get(i)
                    .ok_or(Error::Invalid("enemy cursor beyond formation"))?;
                let pattern = if enemy_skill {
                    self.pattern()
                } else {
                    Pattern::Basic
                };
                if pattern == Pattern::Area {
                    for n in 1..=7 {
                        let slot = AllySlot(n);
                        if self.allies[slot.index()].alive {
                            let h = self.incoming(e, slot, 0.5, src)?;
                            self.by_slot[slot.index()] = h.amount;
                            out.push(Request::Hit(Target::Ally(slot), h));
                        }
                    }
                    self.sound(Draw::CriticalSound, 2, src, out)?;
                } else {
                    let slot = self.target_ally(roll(src, Draw::TargetAlly, 1..=7)?);
                    self.marked_ally = slot;
                    let h = self.incoming(
                        e,
                        slot,
                        if pattern == Pattern::Double { 2. } else { 1. },
                        src,
                    )?;
                    self.scalar = h.amount;
                    out.push(Request::Hit(Target::Ally(slot), h));
                    self.hit_sound(h.kind, src, out)?;
                }
            }
        }
        self.apply(false, src, out)?;
        self.cursor += 1;
        Ok(())
    }
    pub(super) fn skill_impact(
        &mut self,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        if !self.gates.hit || !self.gates.area || self.pending.is_none() {
            return Ok(());
        }
        let (_, u) = self.caster()?;
        match u.member.unit.active.get() {
            1..=10 => {
                let Some(slot) = self.marked_enemy else {
                    return Ok(());
                };
                if !self.enemies[slot.index()].life.alive {
                    return Ok(());
                }
                let h = self.outgoing(u, u.member.unit.element, slot, self.power, src)?;
                self.scalar = h.amount;
                out.push(Request::Hit(Target::Enemy(slot), h));
            }
            11..=20 => {
                for n in 1..=5 {
                    let slot = EnemySlot(n);
                    if self.enemies[slot.index()].life.alive {
                        let h = self.outgoing(u, u.member.unit.element, slot, self.power, src)?;
                        self.by_slot[slot.index()] = h.amount;
                        out.push(Request::Hit(Target::Enemy(slot), h));
                    }
                }
                self.gates.area = false;
            }
            _ => return Ok(()),
        }
        self.apply(false, src, out)
    }
    pub(super) fn apply(
        &mut self,
        healing: bool,
        src: &mut impl DrawSource,
        out: &mut Vec<Request>,
    ) -> Result<(), Error> {
        if healing {
            for (life, &value) in self.allies.iter_mut().zip(&self.by_slot) {
                if life.alive {
                    life.hp = life.hp.saturating_add(value).min(life.max);
                }
            }
        }
        let active = if self.pending.is_some() {
            Some(self.caster()?.1.member.unit.active.get())
        } else {
            None
        };
        if (self.side == Side::Ally && active.is_none()) || matches!(active, Some(1..=10)) {
            if let Some(slot) = self.marked_enemy {
                subtract(&mut self.enemies[slot.index()].life, self.scalar)?;
            }
        } else if self.skill_state && matches!(active, Some(11..=20)) {
            for (e, &damage) in self.enemies.iter_mut().zip(&self.by_slot) {
                if e.life.alive {
                    subtract(&mut e.life, damage)?;
                }
            }
        } else if self.side == Side::Enemy {
            if self.pattern() == Pattern::Area {
                for (life, &damage) in self.allies.iter_mut().zip(&self.by_slot) {
                    if life.alive {
                        subtract(life, damage)?;
                    }
                }
            } else {
                subtract(&mut self.allies[self.marked_ally.index()], self.scalar)?;
            }
        }
        for n in 1..=5 {
            let slot = EnemySlot(n);
            let i = slot.index();
            if !self.enemies[i].life.alive || self.enemies[i].life.hp > 0 {
                continue;
            }
            self.enemies[i].life.hp = 0;
            out.push(Request::Death(Target::Enemy(slot)));
            if self.pending.is_some() {
                self.gates.hit = false;
            }
            if self.marked_enemy == Some(slot) {
                self.marked_enemy = self.first_enemy();
            }
            let d = self.enemies[i]
                .template
                .ok_or(Error::Invalid("live enemy without template"))?
                .drops;
            let gem = roll(src, Draw::Gem(slot), 1..=100)? <= u16::from(d.gem);
            let gold_extra = if roll(src, Draw::Gold(slot), 1..=100)? <= u16::from(d.gold) {
                Some(roll(src, Draw::GoldExtra(slot), 0..=99)?)
            } else {
                None
            };
            let mut chests = [false; 3];
            for (i, c) in chests.iter_mut().enumerate() {
                *c = roll(src, Draw::Chest(slot, i as u8 + 1), 1..=100)? <= u16::from(d.chests[i]);
            }
            out.push(Request::Drop {
                slot,
                gem,
                gold_extra,
                chests,
            });
            self.enemies[i].life.alive = false;
        }
        for (i, life) in self.allies.iter_mut().enumerate() {
            if life.alive && life.hp < 1 {
                life.hp = 0;
                life.alive = false;
                out.push(Request::Death(Target::Ally(AllySlot(i as u16 + 1))));
            }
        }
        if self.enemies.iter().all(|e| e.life.hp <= 0) {
            self.gates.dispatch = false;
            if self.wave == self.wave_count {
                self.outcome = Some(Outcome::Victory);
                out.push(Request::End(Outcome::Victory));
            } else {
                out.push(Request::NextWave);
            }
        }
        if self.allies.iter().all(|a| a.hp <= 0) {
            self.gates.dispatch = false;
            self.outcome = Some(Outcome::Defeat);
            out.push(Request::End(Outcome::Defeat));
        }
        Ok(())
    }
}
