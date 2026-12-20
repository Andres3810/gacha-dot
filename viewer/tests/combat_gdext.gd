extends SceneTree

const EXTENSION := "res://native/chara.gdextension"
const SEED := 472
const STORY := {"level": 1, "xp": 10, "waves": [[1, 2, 3, 0, 0], [2, 3, 0, 0, 0]]}
const NO_DROP := [100, 1, 100, 100, 100, 100, 100]
const BOSS_DROP := [100, 1, 100, 100, 0, 100, 100, 100]
var failures := 0


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func series(n: int, value: String) -> PackedStringArray:
	var a := PackedStringArray()
	a.resize(n)
	a.fill(value)
	return a


func put(d: Dictionary, key: String, index: int, value: Variant) -> void:
	var a: PackedStringArray = d[key].split("|")
	a[index] = str(value)
	d[key] = "|".join(a)


func token(d: Dictionary, key: String, index: int) -> String:
	return d[key].split("|")[index]


func image(team := [9]) -> Dictionary:
	var main := series(475, "0")
	for i in range(24, 36): main[i] = "1"
	for i in range(166, 171): main[i] = "1"
	for i in range(401, 461): main[i] = "3"
	var copies := series(277, "-1")
	for i in team.size():
		main[171 + i] = str(team[i])
		copies[team[i] - 1] = "0"
	main[465] = "opaque 004"
	var wallet := series(50, "0")
	wallet[49] = "000789"
	return {"firsttime": "2", "mainstring": "|".join(main), "ostring": "|".join(wallet),
		"cstring": "|".join(copies), "xpstring": "|".join(series(277, "0")), "skstring": "|".join(series(277, "1")),
		"pastring": "|".join(series(277, "1")), "pstring": "|".join(series(150, "0")),
		"foreign": {"nested": [9007199254740993, "000|keep"]}}


func units(hp := 100, atk := 80000, active := 1) -> Array:
	var u := []
	for id in range(1, 278):
		u.append({"id": id, "label": "fixture %d" % id, "element": 1, "active": active, "passive": 3,
			"hp": hp, "atk": atk, "def": 0})
	return u


func shadow_row(id: int, portrait: int) -> Dictionary:
	return {"name": "fixture %d" % id, "element": 2 if id == 9 else 1, "portrait": portrait,
		"actions": [2, 1, 3 if id == 1 else 2, 1], "increase": [0, 0, 0, 0.0], "decrease": [0, 0, 0, 0.0]}


func session(mode: String, data: Dictionary, catalog: Array) -> Variant:
	var g: Variant = ClassDB.instantiate(&"CombatSession")
	var r: Dictionary = g.initialize(mode, data, catalog, SEED, null)
	check(r.ok, "initialize: %s" % r.get("error"))
	return g


func rejected(r: Dictionary) -> bool:
	return r.get("ok") == false and r.get("error") is String and not r.error.is_empty()


func step(g: Variant, name: String, tape: Variant = null, arg: Variant = null) -> Dictionary:
	var r: Dictionary = g.step(name, arg, tape)
	check(r.ok, "%s: %s" % [name, r.get("error")])
	return r.get("snapshot", {})


func change_wave(g: Variant) -> void:
	check(g.snapshot().next_wave, "next_wave must come from a real impact")
	step(g, "close_wave", [])
	step(g, "advance_wave", [])


func delay(g: Variant, ticks: int) -> Dictionary:
	var s: Dictionary = g.snapshot()
	check(s.battle.side_delay == ticks, "side delay before pulsing")
	for i in ticks: s = step(g, "side_delay_tick", [])
	return s


# These fixtures equip five strong allies. Each living enemy takes one real basic impact.
func clear_wave(g: Variant, first_tape: Array = NO_DROP) -> Dictionary:
	var s := step(g, "enable_input", [])
	for i in 5:
		if not s.battle.enemies[i].alive: continue
		s = step(g, "dispatch", [])
		check(s.events[0] == {"kind": "basic", "side": "ally", "slot": i + 1}, "ordered basic request")
		s = step(g, "basic_impact", first_tape if i == 0 else NO_DROP)
	return s


func profiles() -> bool:
	for mode in ["legacy", "strict"]:
		var d := image()
		put(d, "mainstring", 252, 41)
		put(d, "mainstring", 262, 73)
		put(d, "pastring", 5, 4)
		put(d, "ostring", 0, 100000005)
		put(d, "ostring", 1, -3)
		put(d, "ostring", 2, "4294967297")
		put(d, "mainstring", 15, -1)
		var g: Variant = session(mode, d, units())
		var saved: Dictionary = g.emit_save().save
		check(token(saved, "mainstring", 252) == ("73" if mode == "legacy" else "41") and
			token(saved, "mainstring", 262) == ("2" if mode == "legacy" else "73") and
			token(saved, "pastring", 5) == ("1" if mode == "legacy" else "4"), "compatibility redirects: " + mode)
		var p: Dictionary = g.snapshot().profile
		check([p.gems, p.gold, p.tickets, p.materials[0]] == [100000005, -3, 1, -1], "load width, no clamps")
		d.foreign.nested.clear()
		check(saved.foreign.nested == [9007199254740993, "000|keep"], "foreign Variants keep type and precision")
		saved.foreign.nested.clear()
		check(g.emit_save().save.foreign.nested.size() == 2, "detached logical images")
		p = g.enter_home().snapshot.profile
		check([p.gems, p.gold, p.materials[0]] == [99999999, 0, 0] and token(saved,"ostring",0) == "100000005", "home clamps RAM only")
		var before: Dictionary = g.snapshot()
		check(rejected(g.initialize(mode, {}, [], 1, null)) and rejected(g.initialize(mode, d, units(), 1.5, null)) and
			rejected(g.initialize("other", d, units(), 1, null)) and g.snapshot() == before, "bad initialization is atomic")
		check(g.initialize(mode, {"firsttime": 1, "mainstring": false}, units(), 1, image()).ok, "closed gate ignores payload, uses supplied initial image")
	return true


func story() -> bool:
	var d := image([9, 12, 13, 14, 15])
	put(d, "mainstring", 13, 95)
	put(d, "xpstring", 8, 245)
	put(d, "xpstring", 11, 99)
	put(d, "ostring", 0, 7)
	put(d, "ostring", 1, 100)
	var g: Variant = session("legacy", d, units())
	var before: Dictionary = g.snapshot()
	check(rejected(g.select_stage("story", 1, null)) and rejected(g.select_stage("story", 1, {"level":1, "xp":10, "waves":[[1]]})) and
		rejected(g.select_stage("story", 1.5, STORY)) and rejected(g.select_stage("story", -1, STORY)) and
		rejected(g.select_stage("tower", 7, {"set":1})) and g.snapshot() == before, "IDs, missing rows and malformed waves are rejected")
	var s: Dictionary = g.select_stage("story", 1, STORY).snapshot
	check(s.stage.waves == 2 and s.stage.before_scene == 1 and g.preview().reward == null and rejected(g.settle_into()), "story card is not a payment")
	check(g.start().save == null, "no story entry save")
	before = g.snapshot()
	for bad in [[], [8], [1, 2], [1.5]]:
		check(rejected(g.step("prepare", null, bad)) and g.snapshot() == before, "exact prepare tape: %s" % [bad])
	step(g, "prepare", [1])
	before = g.snapshot()
	for bad in [["select", 8], ["mark", 0], ["select", 1.5], ["advance_wave", null], ["close_wave", null], ["complete", null], ["bogus", null]]:
		check(rejected(g.step(bad[0], bad[1], null)) and g.snapshot() == before, "invalid callback %s" % [bad])
	check(rejected(g.enter_home()) and rejected(g.select_stage("story", 1, STORY)), "cannot bypass a pending battle")
	s = clear_wave(g, [100, 1, 20, 30, 37, 10, 11, 1])
	check(s.events[-1].kind == "next_wave" and s.found == {"gems":1, "gold":237, "chests":[1,0,1]}, "first-wave drop only accumulated")
	change_wave(g)
	step(g, "prepare", [1])
	s = clear_wave(g)
	check(s.outcome == "victory" and not s.settled and s.profile.gems == 7, "end does not pay")
	step(g, "complete", [])
	var unchanged: Dictionary = g.emit_save().save
	var preview: Dictionary = g.preview()
	check(preview.reward.earned_xp == 10 and preview.reward.gems == 11 and g.preview() == preview and g.emit_save().save == unchanged, "preview simulates only")
	var r: Dictionary = g.settle_into()
	check(r.ok and r.earned_xp == 10 and r.clear_bonus == 10 and r.gold == 237 and r.before[1] == 1 and r.after[1] == 2, "story receipt")
	var p: Dictionary = r.snapshot.profile
	check([p.story,p.account_xp,p.gems,p.gold,p.materials[0],p.materials[3],p.materials[6]] == [2,105,18,337,1,0,1], "story balances and frontier")
	check(token(r.save,"xpstring",8) == "255" and token(r.save,"xpstring",11) == "109" and r.save.foreign == d.foreign and
		token(r.save,"mainstring",465) == "opaque 004" and token(r.save,"ostring",49) == "000789", "XP for slots and opaque tokens")
	check(rejected(g.settle_into()) and g.emit_save().save == r.save, "Legacy writer cannot be consumed twice")
	return true


func towers() -> bool:
	var d := image([9, 12, 13, 14, 15])
	put(d, "mainstring", 31, 2)
	for i in 6: put(d, "mainstring", 25+i, 11)
	var g: Variant = session("strict", d, units())
	for route in range(1,7): check(g.select_stage("tower", route, {"set":2}).ok, "tower route %d" % route)
	check(g.select_stage("gate", 1, null).snapshot.stage.pick == 101 and rejected(g.select_stage("gate", 2, null)), "six route gate condition")
	var s: Dictionary = g.select_stage("tower", 1, {"set":2}).snapshot
	check(s.stage.pick == 11 and s.stage.local_floor == 1 and s.stage.level == 52, "second tower set, shared floor")
	g.start()
	for w in 3:
		s = step(g, "prepare", [0,1,2,0,1, 2,1,0,2,1, 1])
		if w == 2: check(s.ram.ids == [28,2,3,1,2] and s.draws == 11, "MC04 ordered banks")
		clear_wave(g)
		if w != 2: change_wave(g)
	var r: Dictionary = g.settle_into()
	check(r.earned_xp == 100 and r.gems == 10 and r.gold == 0 and r.snapshot.profile.towers == [12,11,11,11,11,11] and rejected(g.settle_into()), "tower clear advances only its route")
	var a: Variant = session("strict", d, units())
	var b: Variant = session("strict", d, units())
	for game: Variant in [a,b]:
		game.select_stage("tower", 4, {"set":2})
		game.start()
	check(rejected(a.step("prepare", null, [0,0,5])) and step(a,"prepare") == step(b,"prepare"), "seeded composition reproducible after rejected tape")
	return true


func training() -> bool:
	var d := image([9, 12, 13, 14, 15])
	put(d,"mainstring",24,61)
	for i in 3: put(d,"mainstring",32+i,4)
	var banks := [5,5,5,5,5, 29,29,29,29,29, 22,19,19,19,19, 43,43,43,43,43]
	var recipe := {1: [{"bank":"normal", "suffix":1},2,3,4,5]}
	var all: Variant = session("strict", d, units())
	for id in range(1,16): check(all.select_stage("training", id, null).ok, "training button %d" % id)
	for mode in ["legacy", "strict"]:
		for grade in [3,4]:
			var g: Variant = session(mode,d,units())
			g.select_stage("training", grade, recipe)
			g.start()
			for w in 2:
				var s := step(g, "prepare", banks + [1])
				check(s.ram.ids == ([5,2,3,4,5] if w == 0 else [43,43,43,29,29]), "training composition")
				clear_wave(g)
				change_wave(g)
			var before: Dictionary = g.snapshot()
			var saved: Dictionary = g.emit_save().save
			if mode == "legacy":
				check(rejected(g.step("prepare",null,banks + [1])) and g.snapshot() == before, "surplus tape cannot commit partial fault")
			var fault: Dictionary = g.step("prepare", null, banks if mode == "legacy" else [])
			var after: Dictionary = g.snapshot()
			check(rejected(fault) and fault.get("code") == 1065 and after.battle == before.battle and after.outcome == null and
				g.emit_save().save == saved and rejected(g.settle_into()), "1065 is not a defeat or a save")
			if mode == "legacy":
				check(after.phase == "fault" and after.fault_code == 1065 and after.draws == 20 and after.ram.ids == [43,43,43,43,29] and
					after.ram.lives == before.ram.lives and after.ram.lives[4].hp == 0 and not after.ram.lives[4].alive and
					after.ram.body_frames == before.ram.body_frames and after.ram.icon_frames == before.ram.icon_frames, "four writes only; fifth ID, life and frames retained")
			else: check(after == before, "Strict 1065 is entirely atomic")
	return true


func shadows() -> bool:
	var d := image()
	put(d,"mainstring",24,61)
	put(d,"mainstring",13,649950)
	put(d,"mainstring",170,2)
	var g: Variant = session("legacy",d,units(800,160000))
	g.select_stage("shadow", 1, shadow_row(1,36))
	var start: Dictionary = g.start()
	check(token(start.save,"mainstring",401) == "2", "shadow start debits and emits")
	step(g,"prepare",[1])
	step(g,"enable_input",[])
	step(g,"dispatch",[1])
	var s := step(g,"enemy_skill_impact",[26,1])
	check(s.battle.allies[0].hp == 50, "boss area before auto cast")
	s = step(g,"enemy_skill_end",[1])
	check(s.events[0].kind == "cast" and s.battle.mp.ready[0] == 0, "repeat forces auto, cast charges MP")
	step(g,"effect",[])
	step(g,"skill_impact",[100])
	step(g,"end_skill",[])
	delay(g,8)
	s = step(g,"basic_impact",[100,1])
	check(s.battle.enemies[0].hp == 10000, "remaining HP after two distinct allied impacts")
	step(g,"dispatch",[])
	delay(g,8)
	s = step(g,"basic_impact",[1,100,1])
	check(s.end_reason == "defeat" and s.found.chests == [0,0,0] and g.preview().reward.copy == 36, "Legacy defeat preview without a chest")
	var r: Dictionary = g.settle_into()
	check(r.copy == 36 and r.earned_xp == 0 and token(r.save,"mainstring",36) == "10000" and
		token(r.save,"cstring",35) == "0" and r.snapshot.repeat_left == 75 and rejected(g.settle_into()), "defeat pays exactly one copy")
	for i in range(1,76):
		var t: Dictionary = g.repeat_tick()
		check(t.ok and t.save == null and t.retry == (i == 75), "Legacy retry/save at pulse %d" % i)
		if i < 75: check(t.snapshot.repeat_left == 75-i and t.snapshot.phase == "results", "repeat countdown")
	s = step(g,"prepare",[1])
	check(s.shadow_card.tries == 2 and s.battle.enemies[0].hp == 10000 and s.live_xp == 0 and s.stage.preview_first == 3 and
		s.battle.allies[0].hp == 800 and s.battle.mp.ready[0] == 360 and g.emit_save().save == r.save, "retry retains HP, award stamp and XP, resets battle")
	step(g,"dispatch",[1])
	step(g,"enemy_skill_impact",[26,1])
	step(g,"enemy_skill_end",[1])
	step(g,"effect",[])
	step(g,"skill_impact",[100,100,100,0,100,100,100])
	r = g.settle_into()
	check(r.earned_xp == 0 and r.gold == 5000 and r.gems == 101 and r.snapshot.profile.account_xp == 649950 and
		r.snapshot.repeat_left == null and token(r.save,"cstring",35) == "1" and token(r.save,"mainstring",36) == "10000" and
		token(r.save,"mainstring",401) == "3", "actual victory on the unpaid retry")
	return true


func shadow_ids() -> bool:
	var d := image()
	put(d,"mainstring",24,61)
	put(d,"mainstring",31,3)
	var choices := {1:36,2:72,3:108,8:35,9:71,15:253,16:254,22:258,23:259}
	var a: Variant = session("legacy",d,units())
	for id: int in choices:
		check(a.select_stage("shadow",id,shadow_row(id,choices[id])).snapshot.shadow_card.featured == choices[id], "nine selectable shadow IDs")
	check(rejected(a.select_stage("shadow",24,shadow_row(24,260))), "unselectable boss")
	for id in [22,23]:
		put(d,"mainstring",35+id,1)
		put(d,"mainstring",400+id,2)
		for mode in ["legacy","strict"]:
			var g: Variant = session(mode,d,units(10000))
			g.select_stage("shadow",id,shadow_row(id,choices[id]))
			g.start()
			var s := step(g,"prepare",[1])
			check(s.ram.ids[0] == 80+id and s.battle.enemies[0].hp == 1, "correct boss series")
			step(g,"dispatch",[1])
			step(g,"enemy_skill_impact",[26,1])
			step(g,"enemy_skill_end",[])
			delay(g,15)
			step(g,"basic_impact",BOSS_DROP)
			var r: Dictionary = g.settle_into()
			var expected: int = choices[id] + (2 if mode == "legacy" else 0)
			check(r.copy == expected and token(r.save,"cstring",expected-1) == "0" and r.gems == 101 and r.earned_xp == 5000, "22/23 copy target: %s %d" % [mode,id])
	return true


func secret() -> bool:
	var d := image()
	put(d,"mainstring",24,61)
	put(d,"mainstring",31,3)
	put(d,"mainstring",13,649950)
	for mode in ["legacy","strict"]:
		var g: Variant = session(mode,d,units())
		check(not g.illustration(146,true).entered and not g.illustration(147,false).entered and g.illustration(147,true).entered, "illustration entrance")
		var fault: Dictionary = g.start()
		if mode == "legacy": fault = g.step("prepare",null,[])
		var s: Dictionary = g.snapshot()
		check(rejected(fault) and fault.get("code") == 2109 and rejected(g.settle_into()) and s.outcome == null, "cold card 2109, never results")
		if mode == "legacy": check(s.phase == "fault" and s.ram.ids[0] == 101 and s.ram.lives[0].alive and s.ram.body_frames[0] == 1, "cold before body")
		else: check(s.phase == "card" and s.battle == null, "Strict rejects cold start")
	put(d,"cstring",70,0)
	put(d,"mainstring",74,765432)
	put(d,"mainstring",439,2)
	for hp in [0,54321]:
		put(d,"mainstring",66,hp)
		var g: Variant = session("legacy",d,units())
		g.select_stage("shadow",9,shadow_row(9,71))
		check(g.toggle_difficulty().snapshot.shadow_card.hp == 765432, "warm hard boss 9")
		var old: Dictionary = g.emit_save().save
		g.illustration(147,true)
		check(g.start().save == null, "secret no debit or save")
		var s := step(g,"prepare",[1])
		var e: Dictionary = s.battle.enemies[0]
		check(s.prepared == {"name":"fixture 9", "portrait":71, "body_children":0, "music":6, "background":22} and
			s.ram.body_frames[0] == 101 and [e.id,e.element,e.atk,e.hp,e.max_hp,e.alive] == [101,2,1250,hp,hp,true] and
			s.outcome == null and g.emit_save().save == old, "000: empty body, identity of 9, HP of 1")
		if hp == 0:
			step(g,"dispatch",[])
			s = delay(g,15)
			check(s.outcome == null and s.events[0].kind == "basic" and rejected(g.settle_into()), "0/0 does not end at setup or dispatch")
			s = step(g,"basic_impact",[26,1,26,26,25,26,26,26])
			check(s.events[0].amount == 12000 and s.outcome == "victory" and g.settle_into().secret00, "only impact requests secret victory")
		else:
			s = step(g,"dispatch",[1])
			check(s.events[0] == {"kind":"boss_cast","pattern":2}, "positive HP opens with area")
			s = step(g,"enemy_skill_impact",[26,1])
			check(s.events[0].amount == 4781 and s.outcome == "defeat" and not g.settle_into().secret00, "positive HP deals actual hard-card damage")
	return true


func skills() -> bool:
	var d := image()
	put(d,"mainstring",13,649950)
	var catalog := units(1000,20,21)
	catalog[8].passive = 2
	var g: Variant = session("strict",d,catalog)
	g.rebuild_formation()
	g.select_stage("story",1,STORY)
	g.start()
	step(g,"prepare",[1])
	step(g,"enable_input",[])
	step(g,"dispatch",[])
	step(g,"basic_impact",[100,1])
	step(g,"dispatch",[])
	delay(g,15)
	var s := step(g,"basic_impact",[1,100,1])
	check(s.battle.allies[0].hp == 969 and s.battle.group.def == 2.0, "incoming damage includes the prior formation DEF bonus")
	step(g,"select",[],1)
	s = step(g,"dispatch",[1])
	check(s.battle.mp.balance == 45 and s.battle.mp.ready[0] == 0, "manual heal consumes MP and cooldown on dispatch")
	step(g,"play_skill_animation",[])
	step(g,"mp_tick",[])
	s = step(g,"effect",[1,1,1,1,1,1,1])
	check(s.battle.allies[0].hp == 969 and s.battle.by_slot[0] == 401, "heal capped then previous incoming scalar reapplied")
	step(g,"end_skill",[])
	s = step(g,"mp_tick",[])
	check(s.battle.mp.ready[0] == 1 and s.battle.mp.countdown == 49, "MP clock resumes on skill end")
	check(g.confirm_exit(false).snapshot.outcome == null and g.confirm_exit(true).snapshot.end_reason == "abandoned" and
		g.settle_into().earned_xp == 0 and g.retry().snapshot.battle.prepared_wave == 0, "exit/settlement/manual retry")
	return true


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var loaded := GDExtensionManager.load_extension(EXTENSION)
	if check(loaded in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] and ClassDB.can_instantiate(&"CombatSession"), "CombatSession DLL unavailable"):
		for test: Callable in [profiles,story,towers,training,shadows,shadow_ids,secret,skills]:
			check(test.call() == true, "incomplete fixture: " + test.get_method())
	print("CombatSession: perfil, Historia, Torres, 1065, Sombras/75, 22/23, 000/2109 y activas; %d fallo(s)" % failures)
	quit(0 if failures == 0 else 1)
