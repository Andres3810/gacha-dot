extends RefCounted

signal changed

const Store = preload("res://common/local_store.gd")
const Units = preload("res://common/unit_profile.gd")
const Bundle = preload("res://common/bundle.gd")
const CAP := 99_999_999
const MAX_INT := 9223372036854775807
const SAFE_JSON_INT := 9007199254740991
const ACTIVE := &"viewer_profile_economy"
const GAMES := ["dance", "whack", "usagi", "memory"] # Orden de los récords en mainstring.
const BALANCES := ["gems", "gold", "tickets", "bits"]
const EXCHANGE_UNITS := [31,32,33,34,67,68,69,70,103,104,105,106,139,140,141,142,
	175,176,177,178,211,212,213,214,247,248,249,250]
const MAX_LB := 20
const UNIT_COUNT := 277
const PET_COUNT := 150
const MATERIAL_COUNT := 9

var path := "user://profile_economy.json"
var revision := Store.Revision.new(65536)
var data := initial()
var issue := ""
var sandbox_mode := false


static func for_tree(tree: SceneTree):
	var prefs := tree.root.get_node("I18n")
	if not tree.has_meta(ACTIVE):
		var profile := new()
		if prefs.sandbox_mode: profile.set_sandbox(true)
		else: profile.restore()
		tree.set_meta(ACTIVE, profile)
	var active = tree.get_meta(ACTIVE)
	if not prefs.sandbox_changed.is_connected(active.set_sandbox):
		prefs.sandbox_changed.connect(active.set_sandbox)
		active.set_sandbox(prefs.sandbox_mode)
	return active


static func initial(welcome := true) -> Dictionary:
	var profile := {"schemaVersion":1, "account_xp":0, "gems":0, "gold":0, "tickets":0, "bits":0, "records":{}, "exchange_units":{}, "combat_units":{}, "materials":[], "pets":{}, "gacha_counter":0}
	if welcome: profile.merge({"gems":10000,"gold":80000,"bits":1500},true)
	profile.materials.resize(MATERIAL_COUNT)
	profile.materials.fill(0)
	for game: String in GAMES: profile.records[game] = {"easy":0, "hard":0}
	return profile


static func fund_sandbox(profile: Dictionary) -> void:
	# The displayed and native wallets share the same spendable balance, refilled after each receipt.
	for key: String in BALANCES: profile[key] = CAP
	profile.materials.fill(CAP)


func set_sandbox(enabled: bool) -> void:
	if sandbox_mode == enabled: return
	sandbox_mode = enabled
	if enabled:
		issue = ""
		data = initial()
		fund_sandbox(data)
		for id in range(1, UNIT_COUNT + 1):
			var bank: Dictionary = data.exchange_units if id in EXCHANGE_UNITS else data.combat_units
			bank[str(id)] = 0
		for id in range(1, PET_COUNT + 1): data.pets[str(id)] = 1
	else: read_profile()
	changed.emit()


static func counter(value: Variant) -> int:
	if value is int and value >= 0: return value
	if value is float and value >= 0 and value <= SAFE_JSON_INT and floor(value) == value: return int(value)
	if value is String and value.is_valid_int():
		var n: int = value.to_int()
		if n >= 0 and str(n) == value: return n
	return -1


func restore() -> String:
	var previous := data
	var previous_issue := issue
	var result := read_profile()
	if previous != data or previous_issue != issue: changed.emit()
	return result


func read_profile() -> String:
	if sandbox_mode: return ""
	data = initial(false)
	issue = ""
	revision.capture(path)
	if Store.IOS.enabled and revision.hash.is_empty():
		issue = tr("The economy profile is invalid; the file is kept untouched.")
		return issue
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var error := FileAccess.get_open_error()
		if error != ERR_FILE_NOT_FOUND or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			issue = tr("The economy profile is inaccessible: ") + error_string(error)
		else: data = initial()
		return issue
	issue = tr("The economy profile is invalid; the file is kept untouched.")
	var length := file.get_length()
	if length > 65536: return issue
	var bytes := file.get_buffer(length)
	var text := bytes.get_string_from_utf8()
	var json := JSON.new()
	if bytes.size() != length or text.to_utf8_buffer() != bytes or json.parse(text) != OK: return issue
	var raw: Variant = json.data
	if not raw is Dictionary or raw.get("schemaVersion") != 1 or not raw.get("records") is Dictionary: return issue
	var next := initial(false)
	for key: String in ["exchange_units", "combat_units"]:
		var units: Variant = raw.get(key, {})
		if not units is Dictionary: return issue
		for id: String in units:
			var unit := counter(id)
			var lb := counter(units[id])
			if unit < 1 or unit > UNIT_COUNT or (unit in EXCHANGE_UNITS) != (key == "exchange_units") or lb < 0 or lb > MAX_LB: return issue
			next[key][id] = lb
	var materials: Variant = raw.get("materials", next.materials)
	if not materials is Array or materials.size() != MATERIAL_COUNT: return issue
	for i in MATERIAL_COUNT:
		var n := counter(materials[i])
		if n < 0: return issue
		next.materials[i] = n
	for key: String in BALANCES + ["account_xp"]:
		next[key] = counter(raw.get(key))
		if next[key] < 0: return issue
	next.gacha_counter = counter(raw.get("gacha_counter", 0))
	var pets: Variant = raw.get("pets", {})
	if next.gacha_counter < 0 or not pets is Dictionary or pets.size() > PET_COUNT: return issue
	for id: String in pets:
		var level := counter(pets[id])
		if counter(id) < 1 or counter(id) > PET_COUNT or level < 0 or level > 100: return issue
		next.pets[id] = level
	for game: String in GAMES:
		if not raw.records.get(game) is Dictionary: return issue
		for mode: String in ["easy", "hard"]:
			var n := counter(raw.records[game].get(mode))
			if n < 0: return issue
			next.records[game][mode] = n
	if raw.has("unit_progress"):
		var owned: Dictionary = next.combat_units.duplicate()
		owned.merge(next.exchange_units)
		next.unit_progress = Units.decode(raw.unit_progress,owned,next.pets)
		if next.unit_progress.is_empty(): return issue
	if raw.has("campaign"):
		next.campaign = Units.decode_campaign(raw.campaign)
		if next.campaign.is_empty() or not next.has("unit_progress"): return issue
	data = next
	issue = ""
	return issue


# Inicio limita en RAM; no reescribir el último recibo al abrir Home.
func enter_home() -> void:
	var capped := false
	for key: String in BALANCES:
		if data[key] > CAP:
			data[key] = CAP
			capped = true
	for i in MATERIAL_COUNT:
		if data.materials[i] > CAP:
			data.materials[i] = CAP
			capped = true
	if capped: changed.emit()


func progress() -> Dictionary:
	var xp: int = data.account_xp
	var level := 1
	var start := 0
	var span := 100
	while level < 200 and xp >= start + span:
		start += span
		level += 1
		if level == 200: span = CAP
		elif level <= 25: span += 50
		elif level <= 50: span += 100
		elif level <= 75: span += 250
		elif level <= 100: span += 500
		elif level <= 150: span += 1000
		else: span += 2000
	var gained := xp - start
	return {"level":level, "account_xp":xp, "xphigh":start, "xpneed":span, "xp_remaining":span-gained,
		"xp_ratio":float(gained)/span, "gems":data.gems, "gold":data.gold, "bits":data.bits, "tickets":data.tickets}


func load_arcade(session: RefCounted) -> Dictionary:
	var main := PackedStringArray()
	main.resize(150)
	for i in GAMES.size():
		for j in 2:
			main[136+i+10*j] = str(data.records[GAMES[i]][["easy", "hard"][j]])
	var wallet := PackedStringArray()
	for key: String in BALANCES: wallet.append(str(data[key]))
	return session.call(&"load_arcade", "|".join(main), "|".join(wallet))


func arcade_receipt(game: String, mode: String, score: int, reward: Dictionary) -> String:
	if game not in GAMES or mode not in ["easy", "hard"] or score < 0: return tr("Invalid arcade receipt.")
	var next := data.duplicate(true)
	next.records[game][mode] = maxi(next.records[game][mode], score)
	return credit(next, {"bits":reward.get("bits"), "gems":reward.get("gems")})


func combat_receipt(receipt: Dictionary, previous_materials: Array = []) -> String:
	if not issue.is_empty(): return issue
	var next := data.duplicate(true)
	if previous_materials.is_empty() and not receipt.has("snapshot"):
		# API económica histórica: sólo importes; reward de preview no es un recibo.
		for key: Variant in receipt:
			if key not in ["earned_xp", "gems", "gold", "clear_bonus"]: return tr("Invalid reward amount.")
	else:
		var snapshot: Variant = receipt.get("snapshot")
		if not is_same(receipt.get("ok"), true) or not snapshot is Dictionary: return tr("Invalid reward amount.")
		if not is_same(snapshot.get("settled"), true) or not snapshot.get("profile") is Dictionary: return tr("Invalid reward amount.")
		var stock: Variant = snapshot.profile.get("materials")
		if previous_materials.size() != MATERIAL_COUNT or not stock is Array or stock.size() != MATERIAL_COUNT: return tr("Invalid reward amount.")
		for i in MATERIAL_COUNT:
			var before: Variant = previous_materials[i]
			var after: Variant = stock[i]
			if not before is int or not after is int or before < 0 or after < before: return tr("Invalid reward amount.")
			var gained: int = after - before
			if next.materials[i] > MAX_INT - gained: return tr("Invalid reward amount.")
			next.materials[i] += gained
		if not receipt.has("copy"): return tr("Invalid reward amount.")
		var id: Variant = receipt.copy
		if id != null:
			if not id is int or id < 1 or id > UNIT_COUNT: return tr("Invalid reward amount.")
			# Las unidades del canje conservan su único LB en el campo histórico.
			var units: Dictionary = next.exchange_units if id in EXCHANGE_UNITS else next.combat_units
			units[str(id)] = mini(units.get(str(id), -1) + 1, MAX_LB)
	# Las gemas ya incluyen el bono; no importar los saldos ni los niveles de la demo.
	return credit(next, {"gems":receipt.get("gems"), "gold":receipt.get("gold"), "account_xp":receipt.get("earned_xp")})


func gacha_purchase(session: RefCounted, page: int, pulls: int, tape: Variant = null) -> Dictionary:
	if not issue.is_empty(): return {"ok":false,"error":issue}
	if session == null or not session.is_class(&"GachaSession") or session.get_script() != null: return {"ok":false,"error":tr("Gacha needs the native extension.")}
	var units: Dictionary = data.combat_units.duplicate()
	units.merge(data.exchange_units)
	var stock := {"units":units,"pets":data.pets,"materials":data.materials,"counter":data.gacha_counter,
		"gems":data.gems,"gold":data.gold,"tickets":data.tickets}
	var receipt: Dictionary = session.call(&"prepare",page,pulls,stock,tape)
	if not receipt.ok: return receipt
	var next := data.duplicate(true)
	for key: String in ["gems","gold","tickets"]: next[key] += receipt.deltas[key]
	next.gacha_counter += receipt.deltas.counter
	for item: Dictionary in receipt.items:
		match item.kind:
			"unit":
				var dest: Dictionary = next.exchange_units if item.id in EXCHANGE_UNITS else next.combat_units
				dest[str(item.id)] = item.after
			"pet": next.pets[str(item.id)] = item.after
			"material":
				var k := int(item.id) - 1
				next.materials[k % 3 * 3 + floori(k / 3.0)] = item.after
	# Observers may request the next purchase synchronously from changed.
	var message := persist(next, false)
	var finished: Dictionary = session.call(&"finish",message.is_empty())
	changed.emit()
	if not message.is_empty(): return {"ok":false,"error":message}
	return receipt if finished.ok else finished


func exchange_price(id: int) -> int:
	if id not in EXCHANGE_UNITS: return 0
	var lb: int = data.exchange_units.get(str(id), -1)
	if lb == MAX_LB: return 0
	return 3000 if lb == -1 else 1000


func units_open(bundle: Bundle) -> Dictionary:
	if not issue.is_empty(): return {"ok":false,"error":issue}
	if bundle.units_session == null or bundle.units_data.is_empty() or not bundle.modules.has_all(["units","units_data","combat_data"]):
		return {"ok":false,"error":tr("Load a bundle with Units artwork and progression data.")}
	if not data.has("unit_progress"):
		var source: Dictionary = bundle.units_data.initial
		if sandbox_mode:
			data.unit_progress = Units.progress(source)
			return {"ok":true}
		var next := data.duplicate(true)
		# Legacy profiles counted acquisitions from an empty collection. LB0 represents one earned copy.
		for i in source.copies.size():
			if source.copies[i] < 0: continue
			var owned: Dictionary = next.exchange_units if i+1 in EXCHANGE_UNITS else next.combat_units
			var key := str(i+1)
			owned[key] = mini(MAX_LB, int(source.copies[i])+1+int(owned.get(key,-1)))
		for i in source.stock.size():
			if source.stock[i] > 0: next.pets[str(i+1)] = mini(100, int(next.pets.get(str(i+1),0))+int(source.stock[i]))
		next.unit_progress = Units.progress(source)
		# Migration is lazy. Reading a legacy profile must not write to disk.
		data = next
	return {"ok":true}


func units_state(bundle: Bundle) -> Dictionary:
	var state: Dictionary = Units.progress(data.unit_progress)
	state.copies = bundle.units_data.initial.copies.duplicate()
	state.stock = bundle.units_data.initial.stock.duplicate()
	for bank: Dictionary in [data.combat_units,data.exchange_units]:
		for key: String in bank: state.copies[int(key)-1] = bank[key]
	for key: String in data.pets: state.stock[int(key)-1] = data.pets[key]
	return state


func units_apply(bundle: Bundle, action: Dictionary) -> Dictionary:
	var ready := units_open(bundle)
	if not ready.ok: return ready
	var result: Dictionary = bundle.units_session.call(&"apply",units_state(bundle),data.gold,data.materials,action)
	if not result.ok: return result
	var next := data.duplicate(true)
	next.unit_progress = Units.progress(result.state)
	next.gold = result.gold
	next.materials = result.materials
	var message := persist(next)
	return {"ok":false,"error":message} if not message.is_empty() else result


func campaign_wallet() -> Dictionary:
	return {"account_xp":data.account_xp,"gold":data.gold,"gems":data.gems,"bits":data.bits,"tickets":data.tickets,"materials":data.materials}


func save_campaign(result: Dictionary, settling: bool) -> String:
	if not issue.is_empty(): return issue
	var next := data.duplicate(true)
	next.campaign = Units.campaign_from_save(result.save)
	if next.campaign.is_empty(): return tr("Invalid Units profile.")
	if settling:
		var profile: Dictionary = result.snapshot.profile
		var xp := Units.vector(Array(result.save.xpstring.split("|")), UNIT_COUNT, 0, MAX_INT)
		if xp.is_empty() or not result.snapshot.settled: return tr("Invalid Units profile.")
		next.unit_progress.xp = xp
		for key: String in BALANCES + ["account_xp", "materials"]: next[key] = profile[key]
		if result.copy != null:
			var id: int = result.copy
			var bank: Dictionary = next.exchange_units if id in EXCHANGE_UNITS else next.combat_units
			bank[str(id)] = mini(bank.get(str(id),-1)+1,MAX_LB)
	# A failed replace did not invalidate the loaded profile; the same attempt may retry.
	var message := persist(next,false)
	if not message.is_empty(): issue = ""
	return message


func exchange(id: int) -> String:
	if not issue.is_empty(): return issue
	var price := exchange_price(id)
	if price == 0: return tr("Unit unavailable.")
	if data.bits < price: return tr("Not enough Bits.")
	var next := data.duplicate(true)
	next.bits -= price
	next.exchange_units[str(id)] = int(data.exchange_units.get(str(id), -1)) + 1
	return persist(next)


func credit(next: Dictionary, amounts: Dictionary) -> String:
	if not issue.is_empty(): return issue
	for key: String in amounts:
		var amount: Variant = amounts[key]
		if not amount is int or amount < 0 or next[key] > MAX_INT - amount: return tr("Invalid reward amount.")
		next[key] += amount
	return persist(next)


func persist(next: Dictionary, notify := true) -> String:
	if sandbox_mode:
		data = next
		fund_sandbox(data)
		if notify: changed.emit()
		return ""
	var encoded := next.duplicate(true)
	if encoded.has("unit_progress"):
		for i in UNIT_COUNT:
			if encoded.unit_progress.xp[i] > SAFE_JSON_INT: encoded.unit_progress.xp[i] = str(encoded.unit_progress.xp[i])
	# JSON de Godot lee los números como double: conservar también los enteros grandes.
	for key: String in BALANCES + ["account_xp", "gacha_counter"]:
		if encoded[key] > SAFE_JSON_INT: encoded[key] = str(encoded[key])
	for i in MATERIAL_COUNT:
		if encoded.materials[i] > SAFE_JSON_INT: encoded.materials[i] = str(encoded.materials[i])
	for record: Dictionary in encoded.records.values():
		for mode: String in record:
			if record[mode] > SAFE_JSON_INT: record[mode] = str(record[mode])
	issue = Store.write_text(path, JSON.stringify(encoded), revision)
	if issue.is_empty(): data = next
	if notify: changed.emit()
	return issue
