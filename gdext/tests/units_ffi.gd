extends SceneTree

# Run in an isolated, empty Godot project beside the debug DLL.
const HASH := "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
const BIG := 9007199254740993
var checked := 0
var failed := 0

func check(ok: bool, message: String) -> bool:
	checked += 1
	if not ok:
		failed += 1
		push_error(message)
	return ok

func vector(n: int, value: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(value)
	return a

func live() -> Dictionary:
	var s := {"copies": vector(277, -1), "xp": vector(277, 0), "active": vector(277, 2),
		"passive": vector(277, 2), "stock": vector(150, 0), "parties": [], "pet_parties": [], "party": 2, "pet_party": 3}
	for id in [8, 15, 23]: s.copies[id - 1] = 0
	for id in [1, 25, 41, 73]: s.stock[id - 1] = 1
	s.stock[0] = 20
	s.xp[7] = 16
	for i in 10: s.parties.append([8, 15, 23, 0, 0, 0, 0])
	for i in 6: s.pet_parties.append([1, 25, 0, 0, 0, 0, 0, 0, 0, 0])
	s.pet_parties[1][1] = 41
	s.pet_parties[2][1] = 73
	return s

func fixture() -> Dictionary:
	var s := live()
	s.party = 1
	s.pet_party = 1
	s.xp.fill(0)
	s.active.fill(1)
	s.passive.fill(1)
	var ids := [8, 15, 23, 29, 32, 44, 61]
	var pets := [1, 25, 41, 62, 73, 78, 86, 90, 93, 127]
	for id in ids: s.copies[id - 1] = 0
	for id in pets: s.stock[id - 1] = 1
	for i in 10: s.parties[i] = ids.duplicate()
	for i in 6: s.pet_parties[i] = pets.duplicate()
	var d := {"schema_version": 1, "source_swf_sha256": HASH, "initial": s, "levels": [], "awaken": [],
		"enhance": {"xp": [3, 7, 11], "gold_each": 4, "max_items": 3}, "skills": {"active": [], "passive": []}}
	var start := 0
	for i in 100:
		var width := 15 if i == 2 else 10
		d.levels.append({"start": start, "width": width})
		start += width
	for level in [3, 8, 15, 27, 65, 100]:
		d.awaken.append({"level": level, "cap_xp": d.levels[level - 1].start,
			"next_xp": d.levels[level].start if level < 100 else null, "materials": [2, 0, 1], "gold": 13})
	for i in 5:
		d.skills.active.append({"gold": 9, "materials": [3, 1, 0]})
		d.skills.passive.append({"gold": 5, "materials": [1, 0, 2]})
	return d

func reject(d: Dictionary) -> bool:
	return d.get("ok") == false and d.get("error") is String and not d.has("state") and not d.has("save")

func units() -> void:
	var u = ClassDB.instantiate(&"UnitsSession")
	var d: Dictionary = JSON.parse_string(JSON.stringify(fixture()))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var real = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
		var loaded: Dictionary = u.configure(real)
		if check(loaded.ok, "read-only audited index"):
			check(u.apply(loaded.initial, 0, vector(9, 0), {"kind": "party", "team": loaded.initial.party}).ok, "audited defaults usable without coercion")
	var fresh: Dictionary = u.configure(d)
	if not check(fresh.ok, "synthetic index parsed from JSON"): return
	check(fresh.initial == fixture().initial and fresh.initial.party is int and fresh.initial.xp[7] is int, "injected defaults returned as runtime INTs")
	var s := live()
	for k in 18:
		var bad := d.duplicate(true)
		match k:
			0: bad.initial.parties[9][0] = 0
			1: bad.initial.pet_parties[5][9] = 25
			2: bad.initial.parties[0][6] = 277
			3: bad.skills.active[4].materials[2] = -1
			4: bad.levels[51].width += 1
			5: bad.awaken[5].next_xp = 1
			6: bad.initial.stock[149] = 101
			7: bad.enhance.extra = true
			8: bad.source_swf_sha256 = "0".repeat(64)
			9: bad.initial.xp[3] = 1
			10: bad.initial.active[0] = 2
			11: bad.initial.passive[276] = 5
			12: bad.initial.copies[7] = 1
			13: bad.initial.copies[1] = 0
			14: bad.initial.stock[1] = 1
			15: bad.initial.pet_parties[5].reverse()
			16: bad.initial.parties[9][6] = 0
			17: bad.initial.party = 2
		check(reject(u.configure(bad)), "invalid index %s" % k)
	d.initial.xp.clear()
	d.enhance.gold_each = 12345
	var before := s.duplicate(true)
	var materials := [1, 1, 0, 3, 1, 0, 2, 0, 1]
	var a := {"kind": "enhance", "id": 8, "items": [1, 1, 0]}
	var r: Dictionary = u.apply(s, 8, materials, a)
	if not check(r.ok, "failed configure retained previous rules; configured index detached"): return
	check(r.state.xp[7] == 20 and r.gold == 0 and r.materials.slice(0, 3) == [0, 0, 0], "enhance cap and payment")
	r.state.pet_parties[5].clear()
	r.materials.clear()
	check(s == before and materials == [1, 1, 0, 3, 1, 0, 2, 0, 1], "all outputs detached")
	var awake := s.duplicate(true)
	awake.xp[7] = 24
	check(u.apply(awake, 13, materials, {"kind": "awaken", "id": 8}).state.xp[7] == 35, "awakening action")
	check(u.apply(s, 9, materials, {"kind": "active", "id": 8}).state.active[7] == 3, "active action")
	check(u.apply(s, 5, vector(9, 9), {"kind": "passive", "id": 8}).state.passive[7] == 3, "passive action")
	check(u.apply(s, 0, materials, {"kind": "equip", "slot": 4, "id": 15}).state.parties[1] == [8, 0, 23, 15, 0, 0, 0], "unit swap")
	check(u.apply(s, 0, materials, {"kind": "equip_pet", "slot": 2, "id": 0}).state.pet_parties[2][1] == 0, "pet removal")
	check(u.apply(s, BIG, materials, {"kind": "pet_party", "team": 5}).gold == BIG, "i64 amount")
	var row: Dictionary = catalog()[7]
	row.hp = 80
	row.def = 75
	row.active = 24
	check(u.member(8, row, 10, 20, 2, 1) == {"ok": true, "level": 2, "hp": 112, "atk": 280, "def": 81, "mp": 5}, "injected card level, grown HP/ATK/DEF and active MP")
	for bad in [[8.0, row, 0, 0, 1, 1], [7, row, 0, 0, 1, 1], [8, row, -1, 0, 1, 1], [8, row, 0, -1, 1, 1], [8, row, 0, 0, 1, 6]]:
		check(reject(u.callv("member", bad)), "strict card inputs")
	row.hp = 80.0
	check(reject(u.member(8, row, 0, 0, 1, 1)), "strict base row")
	for k in 16:
		var bad := s.duplicate(true)
		var act := a.duplicate(true)
		var gold = 8
		var mat := materials.duplicate()
		match k:
			0: bad.party = 2.0
			1: bad.erase("xp")
			2: bad.extra = u
			3: bad.passive[276] = true
			4: bad.pet_parties[5].pop_back()
			5: gold = 8.0
			6: gold = -1
			7: mat[8] = 1.0
			8: act.id = 8.0
			9: act.items[0] = "1"
			10: act.id = u
			11: act.items = [0, 1]
			12: act.extra = u
			13: act = {"kind": "party", "team": 11}
			14: act = {"kind": "equip_pet", "slot": 1, "id": 0}
			15: act = {"kind": "equip", "slot": 1, "id": -1}
		check(reject(u.apply(bad, gold, mat, act)) and s == before, "strict apply %s" % k)

func image() -> Dictionary:
	var m := vector(475, 0)
	for i in range(24, 36): m[i] = 1
	m[24] = 61
	for i in range(166, 171): m[i] = 1
	m[170] = 2
	m[401] = 2
	return {"firsttime": 2, "mainstring": "|".join(m), "ostring": "|".join(vector(50, 0)),
		"cstring": "|".join(vector(277, -1)), "xpstring": "|".join(vector(277, 0)), "skstring": "|".join(vector(277, 1)),
		"pastring": "|".join(vector(277, 1)), "pstring": "|".join(vector(150, 0)), "opaque": {"keep": [BIG]}}

func catalog() -> Array:
	var rows := []
	for i in range(1, 278):
		rows.append({"id": i, "label": "fixture", "element": 1, "active": 1, "passive": 5 if i == 8 else 3, "hp": 100, "atk": 200, "def": 1})
	return rows

func compare_command(g: Variant, name: String) -> Dictionary:
	var before: Dictionary = g.snapshot()
	var image_before: Dictionary = g.emit_save()
	var preview: Dictionary = g.preview_command(name)
	if not check(preview.ok, "valid preview " + name): return {}
	var next: Dictionary = g.preview_command(name)
	if preview.save is Dictionary: preview.save.opaque.keep.clear()
	preview.snapshot.profile.materials.clear()
	check(g.snapshot() == before and g.emit_save() == image_before, "discarded preview " + name)
	var result: Dictionary = g.call(name)
	check(result == next, "entire reply equals committed command " + name)
	return result

func combat() -> void:
	var g = ClassDB.instantiate(&"CombatSession")
	var s := live()
	s.xp[14] = BIG
	s.passive[5] = 4
	var w := {"account_xp": BIG, "gold": BIG + 2, "gems": 6, "bits": 3, "tickets": 4, "materials": vector(9, BIG)}
	if not check(g.initialize("strict", image(), catalog(), 72, null).ok, "initialize with seven empty slots"): return
	var loaded: Dictionary = g.load_units(s, w)
	if not check(loaded.ok and loaded.snapshot.profile.gold == BIG + 2, "live wallet bypasses int32"): return
	s.xp[14] = 0
	w.materials[8] = 0
	loaded.snapshot.profile.materials.clear()
	var save: Dictionary = g.emit_save().save
	check(save.xpstring.split("|")[14] == str(BIG) and save.mainstring.split("|")[23] == str(BIG), "detached live state and wallet")
	for i in 6:
		var wallet_bad := w.duplicate(true)
		var state_bad := s.duplicate(true)
		match i:
			0: wallet_bad.account_xp = 7.0
			1: wallet_bad.bits = -1
			2: wallet_bad.extra = true
			3: wallet_bad.materials.pop_back()
			4: state_bad.stock[149] = 0.0
			5: wallet_bad.erase("tickets")
		check(reject(g.load_units(state_bad, wallet_bad)) and g.emit_save().save == save, "atomic live overlay %s" % i)
	for bad in ["step", "emit_save", "call", null, g, 1, &"start"]:
		check(reject(g.preview_command(bad)), "closed preview allowlist")
	check(g.preview_command("retry") == g.retry(), "identical invalid-phase reply")
	s.parties[1] = [8, 0, 0, 0, 0, 0, 0]
	g.load_units(s, w)
	g.rebuild_formation()
	var row := {"name": "boss fixture", "element": 1, "portrait": 1, "actions": [1, 1, 1, 1], "increase": [0, 0, 0, 0], "decrease": [0, 0, 0, 0]}
	if not check(g.select_stage("shadow", 1, row).ok, "shadow card selected"): return
	s.parties[1][0] = 23
	var changed: Dictionary = g.load_units(s, w)
	check(changed.ok and changed.snapshot.shadow_card.id == 1 and changed.snapshot.phase == "card", "live overlay preserves card")
	if not check(compare_command(g, "reset_series").get("save") is Dictionary, "reset save"): return
	var started := compare_command(g, "start")
	if not check(started.get("save") is Dictionary and started.snapshot.shadow_card.tries == 2, "one shadow debit"): return
	check(reject(g.load_units(s, w)), "live load disallowed throughout fighting")
	var prep: Dictionary = g.step("prepare", null, null)
	if not check(prep.ok, "prepare with live team"): return
	var ally: Dictionary = prep.snapshot.battle.allies[0]
	check(ally.id == 23 and ally.hp == 110, "previous rank-2 HP passive (+6) and active pet (+4), exactly one rebuild")
	if not check(g.confirm_exit(true).ok and reject(g.load_units(s, w)), "ended but unsettled stays fighting"): return
	var paid := compare_command(g, "settle_into")
	if not check(paid.get("save") is Dictionary and paid.snapshot.repeat_left == 75, "preview never consumed the attempt"): return
	check(reject(g.preview_command("settle_into")), "no second settlement")
	var tick := compare_command(g, "repeat_tick")
	check(not tick.retry and tick.snapshot.repeat_left == 74, "repeat countdown advances once")
	var retry := compare_command(g, "retry")
	check(retry.save is Dictionary and retry.snapshot.shadow_card.tries == 1, "manual retry debits once")
	g.step("prepare", null, null)
	g.confirm_exit(true)
	g.settle_into()
	for i in 74: g.repeat_tick()
	var auto_retry := compare_command(g, "repeat_tick")
	check(auto_retry.retry and auto_retry.save is Dictionary and auto_retry.snapshot.shadow_card.tries == 0, "automatic retry debits once")
	var legacy = ClassDB.instantiate(&"CombatSession")
	legacy.initialize("legacy", image(), catalog(), 1, null)
	legacy.load_units(s, w)
	var legacy_save: Dictionary = legacy.emit_save().save
	var main: PackedStringArray = legacy_save.mainstring.split("|")
	check(legacy_save.pastring.split("|")[5] == "4" and main[252] == "41" and main[262] == "73", "no legacy redirects for a live overlay")
	var story = ClassDB.instantiate(&"CombatSession")
	var attackers := catalog()
	attackers[14].atk = 80000
	s.parties[1][0] = 15
	s.xp[14] = BIG
	var manual := image()
	var counters: PackedStringArray = manual.mainstring.split("|")
	counters[170] = "1"
	manual.mainstring = "|".join(counters)
	story.initialize("strict", manual, attackers, 5, null)
	if not check(story.load_units(s, w).ok and story.select_stage("story", 1, {"level": 1, "xp": 15, "waves": [[1, 0, 0, 0, 0], [2, 0, 0, 0, 0]]}).ok and story.start().ok, "story victory fixture"): return
	for wave in 2:
		for step in [["prepare", [1]], ["enable_input", []], ["dispatch", []], ["basic_impact", [100, 1, 100, 100, 100, 100, 100]]]:
			var delivered: Dictionary = story.step(step[0], null, step[1])
			if not check(delivered.ok, "story %s: %s" % [step[0], delivered.get("error", "")]): return
		if wave == 0:
			if not check(story.step("close_wave", null, []).ok and story.step("advance_wave", null, []).ok, "next story wave"): return
	var victory := compare_command(story, "settle_into")
	check(victory.earned_xp == 15 and victory.snapshot.profile.account_xp == BIG + 15 and victory.save.xpstring.split("|")[14] == str(BIG + 15), "post-victory preview preserves exact account and member XP")

func _initialize() -> void:
	if check(GDExtensionManager.load_extension("res://units.gdextension") in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED], "load debug extension"):
		units()
		combat()
	print("UNITS_FFI checks=%d failures=%d" % [checked, failed])
	quit(1 if failed else 0)
