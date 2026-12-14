extends RefCounted

const FIELDS := ["xp", "active", "passive", "parties", "pet_parties", "party", "pet_party"]
const SAFE_INTEGER := 9007199254740991


static func number(v: Variant, high: int) -> int:
	if v is int: return v if v >= 0 and v <= high else -1
	if v is float and v >= 0 and v <= SAFE_INTEGER and v <= high and floor(v) == v: return int(v)
	if v is String and v.is_valid_int():
		var n: int = v.to_int()
		if n >= 0 and n <= high and str(n) == v: return n
	return -1


static func vector(raw: Variant, count: int, low: int, high: int) -> Array:
	if not raw is Array or raw.size() != count: return []
	var values := []
	for value: Variant in raw:
		var n := number(value, high)
		if n < low: return []
		values.append(n)
	return values


static func teams(raw: Variant, count: int, slots: int, owned: Dictionary) -> Array:
	if not raw is Array or raw.size() != count: return []
	var result := []
	for value: Variant in raw:
		var row := vector(value, slots, 0, 277 if slots == 7 else 150)
		if row.is_empty() or row[0] == 0: return []
		var seen := {}
		for id: int in row:
			if id == 0: continue
			if seen.has(id) or not owned.has(str(id)) or (slots == 10 and owned[str(id)] == 0): return []
			seen[id] = true
		result.append(row)
	return result


static func decode(raw: Variant, owned: Dictionary, pets: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.size() != FIELDS.size() or not raw.has_all(FIELDS): return {}
	var result := {"xp":vector(raw.xp,277,0,9223372036854775807), "active":vector(raw.active,277,1,5), "passive":vector(raw.passive,277,1,5),
		"parties":teams(raw.parties,10,7,owned), "pet_parties":teams(raw.pet_parties,6,10,pets), "party":number(raw.party,10), "pet_party":number(raw.pet_party,6)}
	for key: String in ["xp","active","passive","parties","pet_parties"]:
		if result[key].is_empty(): return {}
	return result if result.party >= 1 and result.pet_party >= 1 else {}


static func progress(state: Dictionary) -> Dictionary:
	var result := {}
	for key: String in FIELDS: result[key] = state[key].duplicate(true) if state[key] is Array else state[key]
	return result


static func campaign_defaults() -> Dictionary:
	var state := {}
	for entry: Array in [["fronts",12,1],["hp",60,0],["tries",60,3],["settings",3,1]]:
		var items := []; items.resize(entry[1]); items.fill(entry[2]); state[entry[0]] = items
	return state


static func decode_campaign(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != 4 or not raw.has_all(["fronts","hp","tries","settings"]): return {}
	var decoded := {"fronts":vector(raw.fronts,12,1,2147483647), "hp":vector(raw.hp,60,0,2147483647),
		"tries":vector(raw.tries,60,0,3), "settings":vector(raw.settings,3,1,2)}
	for row: Array in decoded.values():
		if row.is_empty(): return {}
	return decoded


static func tokens(count: int, value: String) -> PackedStringArray:
	var row := PackedStringArray(); row.resize(count); row.fill(value); return row


static func campaign_image(campaign: Dictionary) -> Dictionary:
	var main := tokens(475,"0")
	main[166] = "1"; main[167] = "1"
	for pair: Array in [[24,"fronts"],[36,"hp"],[168,"settings"],[401,"tries"]]:
		var values: Array = campaign[pair[1]]
		for i in values.size(): main[pair[0]+i] = str(values[i])
	# Unit data and wallet are installed as native i64, not AIR's int32 import tokens.
	return {"firsttime":2,"mainstring":"|".join(main),"ostring":"|".join(tokens(50,"0")),"cstring":"|".join(tokens(277,"-1")),
		"xpstring":"|".join(tokens(277,"0")),"skstring":"|".join(tokens(277,"1")),"pastring":"|".join(tokens(277,"1")),"pstring":"|".join(tokens(150,"0"))}


static func campaign_from_save(save: Dictionary) -> Dictionary:
	var raw: Variant = save.get("mainstring")
	if not raw is String: return {}
	var main: PackedStringArray = raw.split("|")
	if main.size() != 475: return {}
	return decode_campaign({"fronts":Array(main.slice(24,36)),"hp":Array(main.slice(36,96)),"settings":Array(main.slice(168,171)),"tries":Array(main.slice(401,461))})
