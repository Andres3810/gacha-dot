use super::*;

pub(super) use crate::optional;

fn array<T: ToGodot>(values: impl IntoIterator<Item = T>) -> VarArray {
    values.into_iter().map(|v| v.to_variant()).collect()
}

pub(super) fn image(data: SaveData, foreign: &VarDictionary) -> VarDictionary {
    let mut d = foreign.duplicate_deep();
    // The projection contains only the marker and the seven strings imported by this bridge.
    for (key, v) in data {
        match v {
            DataValue::Text(s) => d.set(key, s),
            DataValue::Number(n) => d.set(key, n),
            _ => unreachable!("non-combat fields are kept opaque"),
        }
    }
    d
}

pub(super) fn outcome(o: Outcome) -> &'static str {
    match o {
        Outcome::Victory => "victory",
        Outcome::Defeat => "defeat",
    }
}

fn stats(m: Modifiers) -> VarDictionary {
    vdict! { "atk_pct" => m.atk_pct, "def" => m.def, "crit_rate" => m.crit_rate, "crit_factor" => m.crit_factor }
}

fn settings(s: Settings) -> VarDictionary {
    vdict! { "auto" => s.auto, "fast" => s.fast, "repeat" => s.repeat }
}

pub(super) fn profile(p: &Profile) -> VarDictionary {
    vdict! { "account_xp" => p.account_xp, "level" => p.level(), "gems" => p.balances[0], "gold" => p.balances[1],
    "tickets" => p.balances[2], "bits" => p.balances[3], "materials" => &array(p.materials),
    "story" => p.story, "towers" => &array(p.towers), "gate" => p.gate, "training" => &array(p.training),
    "settings" => &settings(p.settings) }
}

pub(super) fn stage(s: &Stage) -> VarDictionary {
    let (mode, id) = match s.selection {
        Selection::Story(g) => ("story", g),
        Selection::Tower { route, .. } => ("tower", route),
        Selection::Gate(t) => ("gate", t),
        Selection::Training(k) => ("training", k),
        Selection::Shadow(j) => ("shadow", j),
        Selection::Secret => ("secret", 1),
    };
    let set = match s.selection {
        Selection::Tower { set, .. } | Selection::Gate(set) => Some(set),
        _ => None,
    };
    vdict! { "mode" => mode, "id" => id, "set" => &optional(set), "local_floor" => &optional(s.local_floor()),
    "pick" => s.pick, "level" => s.level, "waves" => s.waves, "xp" => s.xp, "preview_first" => s.preview_first,
    "before_scene" => &optional(s.before_scene), "loot" => &vdict! { "gem" => s.loot.chances.gem, "gold" => s.loot.chances.gold,
    "gold_base" => s.loot.gold_base, "chests" => &array(s.loot.chances.chests), "kinds" => &array(s.loot.kinds) } }
}

pub(super) fn card(c: &ShadowCard, p: &Profile) -> VarDictionary {
    let series = p.bosses[c.difficulty as usize][usize::from(c.id - 1)];
    vdict! { "id" => c.id, "difficulty" => if c.difficulty == Difficulty::Easy { "easy" } else { "hard" },
    "featured" => c.featured.get(), "tries_on_card" => c.tries_on_card, "tries" => series.tries, "hp" => series.hp,
    "max_hp" => c.max_hp(), "name" => c.row.name.as_str(), "element" => c.row.element.get(), "portrait" => c.row.portrait }
}

pub(super) fn found(f: Found) -> VarDictionary {
    vdict! { "gems" => f.gems, "gold" => f.gold, "chests" => &array(f.chests) }
}

fn life(l: Life) -> VarDictionary {
    vdict! { "hp" => l.hp, "max_hp" => l.max, "alive" => l.alive }
}

pub(super) fn ram(r: &PrepRam) -> VarDictionary {
    vdict! { "ids" => &array(r.ids), "lives" => &array(r.lives.map(life)),
    "body_frames" => &array(r.body_frames), "icon_frames" => &array(r.icon_frames) }
}

pub(super) fn prepared(p: &Prepared) -> VarDictionary {
    vdict! { "name" => &optional(p.name.as_deref()), "portrait" => &optional(p.portrait), "body_children" => &optional(p.body_children),
    "music" => &optional(p.music), "background" => &optional(p.background) }
}

pub(super) fn reward(r: &Results) -> VarDictionary {
    vdict! { "earned_xp" => r.earned_xp, "gems" => r.gems, "gold" => r.gold, "clear_bonus" => r.clear_bonus,
    "items_visible" => r.items_visible, "copy" => &optional(r.copy.map(UnitId::get)), "secret00" => r.secret00,
    "after_scene" => &optional(r.after_scene), "account_levels" => &array(r.account_levels),
    "before" => &array(r.before.map(optional)), "after" => &array(r.after.map(optional)) }
}

fn target(t: Target) -> (&'static str, u16) {
    match t {
        Target::Ally(s) => ("ally", s.get()),
        Target::Enemy(s) => ("enemy", s.get()),
    }
}

pub(super) fn events(rs: &[Request]) -> VarArray {
    array(rs.iter().map(|r| match *r {
        Request::Basic(t) | Request::Death(t) => { let (side,slot) = target(t);
            vdict! { "kind" => if matches!(r,Request::Basic(_)) { "basic" } else { "death" }, "side" => side, "slot" => slot } }
        Request::Hit(t,h) => { let (side,slot) = target(t);
            vdict! { "kind" => "hit", "side" => side, "slot" => slot, "amount" => h.amount,
                "hit_kind" => match h.kind { HitKind::Normal => "normal", HitKind::Advantage => "advantage", HitKind::Resistance => "resistance", HitKind::Critical => "critical" } } }
        Request::Cast(s) => vdict! { "kind" => "cast", "slot" => s.get() },
        Request::BossCast(p) => vdict! { "kind" => "boss_cast", "pattern" => p as u8 },
        Request::SkillAnimation(s) => vdict! { "kind" => "skill_animation", "slot" => s.get() },
        Request::Stun(s) => vdict! { "kind" => "stun", "slot" => s.get() },
        Request::Sound(d,v) => vdict! { "kind" => "sound", "usage" => match d { Draw::HitSound => "hit", Draw::CriticalSound => "critical",
            Draw::Summon(Side::Ally) => "summon_ally", Draw::Summon(Side::Enemy) => "summon_enemy", _ => unreachable!("non-sound request") }, "value" => v },
        Request::Drop { slot, gem, gold_extra, chests } => vdict! { "kind" => "drop", "slot" => slot.get(), "gem" => gem,
            "gold_extra" => &optional(gold_extra), "chests" => &array(chests) },
        Request::SideDelay(n) => vdict! { "kind" => "side_delay", "ticks" => n },
        Request::NextWave => vdict! { "kind" => "next_wave" },
        Request::End(o) => vdict! { "kind" => "end", "outcome" => outcome(o) },
    }))
}

pub(super) fn battle(s: &State) -> VarDictionary {
    let allies = array(s.formation.slots.iter().zip(&s.allies).map(|(slot, l)| {
        let mut d = life(*l);
        d.set("id", &optional(slot.map(|u| u.member.id.get())));
        if let Some(u) = slot {
            let m = u.member;
            d.set("element", m.unit.element.get());
            d.set("level", m.level());
            d.set("atk", u.atk);
            d.set("def", u.def);
            d.set("active", m.unit.active.get());
            d.set("cost", m.unit.active.cost());
            d.set("active_rank", m.active_rank.get());
            d.set("passive", m.unit.passive.get());
            d.set("passive_rank", m.passive_rank.get());
        }
        d
    }));
    let enemies = array(s.enemies.map(|e| {
        let mut d = life(e.life);
        d.set("id", &optional(e.template.map(|t| t.id)));
        if let Some(t) = e.template {
            d.set("element", t.element.get());
            d.set("atk", t.atk);
            d.set("stats", &stats(e.stats));
        }
        d
    }));
    let g = s.gates;
    vdict! { "wave" => s.wave, "wave_count" => s.wave_count, "prepared_wave" => s.prepared_wave,
    "allies" => &allies, "enemies" => &enemies, "group" => &stats(s.group), "hp_pct" => s.formation.group.hp_pct,
    "mp" => &vdict! { "balance" => s.mp.balance, "limit" => s.mp.limit, "countdown" => s.mp.countdown,
    "speed" => s.mp.speed, "registered" => s.mp.registered, "ready" => &array(s.mp.ready) },
    "gates" => &vdict! { "input" => g.input, "wave" => g.wave, "dispatch" => g.dispatch, "effect" => g.effect, "hit" => g.hit, "area" => g.area },
    "side" => if s.side == Side::Ally { "ally" } else { "enemy" }, "cursor" => s.cursor, "marked_ally" => s.marked_ally.get(),
    "marked_enemy" => &optional(s.marked_enemy.map(EnemySlot::get)), "pending" => &optional(s.pending.map(AllySlot::get)),
    "boss" => &optional(s.boss.map(|b| vdict! { "actions" => &array(b.actions.map(|p| p as u8)), "increase" => &stats(b.increase), "decrease" => &stats(b.decrease) })),
    "boss_phase" => s.boss_phase, "boss_opening" => s.boss_opening, "boss_stun" => s.boss_stun, "monster_stun" => &array(s.monster_stun),
    "scalar" => s.scalar, "by_slot" => &array(s.by_slot), "power" => s.power, "skill_state" => s.skill_state,
    "side_delay" => &optional(s.side_delay), "skill_end_ticks" => &optional(s.skill_end_ticks) }
}
