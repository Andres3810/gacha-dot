extends RefCounted

const DrawData = preload("res://scripts/draw_data.gd")
const BOSSES := [1,2,3,8,9,15,16,22,23]


static func integer(value: Variant, low: int, high: int) -> bool:
	return DrawData.integer(value) and value >= low and value <= high


static func bounded(row: Dictionary, key: String, low: int, high: int) -> bool:
	if not integer(row.get(key),low,high): return false
	row[key] = int(row[key])
	return true


static func fixed(values: Variant, n: int, low: int, high: int) -> bool:
	if not values is Array or values.size() != n: return false
	for i in n:
		if not integer(values[i],low,high): return false
		values[i] = int(values[i])
	return true


static func valid_story(rows: Dictionary, id: int) -> bool:
	var row: Variant = rows.get(str(id))
	if not row is Dictionary or not bounded(row,"level",1 if id < 31 else 21,20 if id < 31 else 40) or not bounded(row,"xp",10 if id < 31 else 50,45 if id < 31 else 100): return false
	var count := 1 if id in [28,58] else (2 if id < 31 else 3)
	if not row.get("waves") is Array or row.waves.size() != count: return false
	for wave: Variant in row.waves:
		if not fixed(wave,5,0,62) or wave.all(func(slot): return slot == 0): return false
	return not row.has("background") or bounded(row,"background",1,22)


static func training(rows: Dictionary, id: int) -> bool:
	var recipes: Variant = rows.get(str(id))
	if not recipes is Dictionary: return false
	var grade := (id-1)%4+1 if id <= 12 else id
	var by_wave := {}
	for w in range(1,4):
		# These branches, including the 1065 fault, belong to the session itself.
		if grade == 1 and w == 1 or grade in [3,4] and w >= 2: continue
		var slots: Variant = recipes.get(str(w))
		if not slots is Array or slots.size() != 5: return false
		for i in 5:
			var slot: Variant = slots[i]
			if integer(slot,0,51): slots[i] = int(slot)
			elif not slot is Dictionary or slot.size() != 2 or slot.get("bank") not in ["normal","high","special","special_high"] or not bounded(slot,"suffix",1,5): return false
			elif id > 12 and slot.bank not in ["normal","high"]: return false
		by_wave[w] = slots
	if by_wave.size() != recipes.size(): return false
	rows[str(id)] = by_wave
	return true


static func validate(doc: Dictionary, source_hash: String) -> String:
	if not integer(doc.get("schema_version"),1,1) or doc.get("source_swf_sha256") != source_hash: return "version/source hash"
	for pair in [["story",56],["training",15],["shadow",9]]:
		if not doc.get(pair[0]) is Dictionary or doc[pair[0]].size() != pair[1]: return str(pair[0])
	for id in range(1,59):
		if id not in [29,30] and not valid_story(doc.story,id): return "story/%d" % id
	for id in range(1,16):
		if not training(doc.training,id): return "training/%d" % id
	for id: int in BOSSES:
		var row: Variant = doc.shadow.get(str(id))
		var issue := "shadow/%d" % id
		if not row is Dictionary or row.size() != 6 or not row.get("name") is String or row.name.is_empty() or not bounded(row,"element",1,8) or not bounded(row,"portrait",1,277) or not fixed(row.get("actions"),4,1,3): return issue
		for key in ["increase","decrease"]:
			if not row.get(key) is Array or row[key].size() != 4: return issue
			for stat: Variant in row[key]:
				if not DrawData.number(stat) or stat < 0: return issue
	if not doc.get("units") is Array or doc.units.size() != 277: return "units"
	for i in doc.units.size():
		var u: Variant = doc.units[i]
		if not u is Dictionary or u.size() != 8 or not u.get("label") is String or u.label.is_empty() or not bounded(u,"id",i+1,i+1) or not bounded(u,"element",1,8) or not bounded(u,"active",1,24) or not bounded(u,"passive",1,6): return "units/%d" % (i+1)
		for key in ["hp","atk","def"]:
			if not bounded(u,key,1 if key == "hp" else 0,4294967295): return "units/%d/%s" % [i+1,key]
	if not doc.get("enemies") is Dictionary or doc.enemies.is_empty(): return "enemies"
	for id: String in doc.enemies:
		var enemy: Variant = doc.enemies[id]
		if not DrawData.valid_id(id) or not enemy is Dictionary or not enemy.get("name") is String or enemy.name.is_empty(): return "enemies/"+id
	for card: Dictionary in doc.story.values():
		for wave: Array in card.waves:
			for id: int in wave:
				if id and not doc.enemies.has(str(id)): return "enemies/%d" % id
	if not doc.get("arenas") is Dictionary: return "arenas"
	for mode: String in ["story","tower","gate","training","shadow","secret"]:
		var rows: Variant = doc.arenas.get(mode)
		if not rows is Dictionary: return "arenas/" + mode
		var keys: Array
		match mode:
			"story", "training", "shadow": keys = doc[mode].keys()
			"tower": keys = range(1,7)
			"gate": keys = [101,102]
			"secret": keys = [1]
		for id: Variant in keys:
			if not bounded(rows,str(id),1,22): return "arenas/%s/%s" % [mode,id]
	if not doc.get("tower") is Dictionary or not doc.tower.has_all(["routes","floors","gates"]): return "tower"
	var rewards: Variant = doc.get("rewards")
	if not rewards is Dictionary or not rewards.has_all(["story","tower","gate","training","shadow","secret","clear_bonus_gems"]): return "rewards"
	if not rewards.training is Dictionary or not rewards.shadow is Dictionary: return "rewards"
	for id: String in doc.training:
		var row: Variant = rewards.training.get(id)
		if not row is Dictionary or not fixed(row.get("chest_chances"),3,0,100): return "rewards/training/" + id
	for id: String in doc.shadow:
		var row: Variant = rewards.shadow.get(id)
		if not row is Dictionary: return "rewards/shadow/" + id
		for mode in ["easy","hard"]:
			var difficulty: Variant = row.get(mode)
			if not difficulty is Dictionary or not bounded(difficulty,"atk",0,4294967295) or not difficulty.get("modifiers") is Array or difficulty.modifiers.size() != 4: return "rewards/shadow/" + id
			for stat: Variant in difficulty.modifiers:
				if not DrawData.number(stat): return "rewards/shadow/" + id
	return ""
