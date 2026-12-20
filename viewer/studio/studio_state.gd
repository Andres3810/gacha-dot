extends RefCounted

signal changed
signal slots_changed
signal memory_loaded

const Store = preload("res://common/local_store.gd")
const AnimationFiles = preload("res://common/animation_store.gd")
const ASSIGNMENT := {"animation_id":"", "loop_mode":"inherit", "speed":1.0, "offset_sec":0.0}
const TRANSPORT := {"mode":"stopped", "seconds":0.0, "sync_audio":false}
const Media = preload("res://common/custom_media.gd")
const Entities = preload("res://common/editor_entities.gd")
const COUNTS := {"actor":10, "pet":20, "object":30}
const NARRATOR := {"mode":1, "position":1, "name_font":1, "message_font":1, "size":1,
	"message":"", "name":"", "name_color":"0xFFFFFF", "name_bg":"0x333333",
	"message_color":"0x020202", "message_bg":"0xFFFFFF"}
const BACKGROUND := {"id":1, "tint":"0x020202", "base1":"0xFFFFFF", "base2":"0x020202",
	"foreground":1, "foreground_tint":"0x020202", "x":0, "y":0, "step_x":1, "step_y":1,
	"intensity":0, "foreground_intensity":0}
const RULES := {"mode":Vector2i(1,3), "position":Vector2i(1,3), "name_font":Vector2i(1,20),
	"message_font":Vector2i(1,20), "size":Vector2i(1,4), "message":"text", "name":"text",
	"name_color":"rgb", "name_bg":"rgb", "message_color":"rgb", "message_bg":"rgb",
	"id":Vector2i(1,495), "tint":"rgb", "base1":"rgb", "base2":"rgb", "foreground":Vector2i(1,40),
	"foreground_tint":"rgb", "x":Vector2i(-300,300), "y":Vector2i(-200,200), "step_x":Vector2i(1,20),
	"step_y":Vector2i(1,20), "intensity":Vector2i(0,20), "foreground_intensity":Vector2i(0,20)}
const PLACEMENT := {"actor":["on","flip","chat","step","x","y"],
	"pet":["on","flip","chat","step","x","y","rotation"], "object":["on","flip","step","x","y","rotation"]}
const ENTITY_RULES := {"on":"flag", "flip":"flag", "chat":"text", "step":Vector2i(1,22),
	"x":"coord", "y":"coord", "rotation":Vector2i(0,355)}
const ACTOR_X := [80,180,280,380,480,580,680,780,780,780]
const ACTOR_Y := [414,436,414,436,414,436,414,436,436,436]
# Character-field indices in column order, not an editor copy mask. Includes the three map poses.
const ACTOR_FIELDS := {16:Vector2i(1,603), 79:Vector2i(1,22), 82:Vector2i(1,22),
	83:Vector2i(1,22), 17:Vector2i(0,357), 19:Vector2i(0,10)}
const OBJECT_FIELDS := ["modelo","intensidad del tinte","desplazamiento Y","contorno","sombra"]
const PET_FIELDS := ["modelo","intensidad del tinte","nombre","mensaje","contorno","fuente del nombre",
	"fuente del mensaje","bocadillo","sombra","estilo de diálogo"]
const COLORS := ["color 1","color 2","color 3","color 4","RGB del tinte"]
const PET_COLORS := COLORS + ["RGB del nombre","RGB del mensaje","RGB de bocadillo 1"]
const PET_TAIL := ["RGB de bocadillo 2","visibilidad"]
const MEMORY_COUNT := 15
const MAX_BYTES := 8 * 1024 * 1024
const BAD := "Invalid Studio data: "
const BLOCKED := "Studio save is protected; the original has not been replaced."

var path := "user://studio_state.dat"
var dirty := false
var protected_save := false
var narrator: Dictionary:
	get: return _current.narrator.duplicate()
var background: Dictionary:
	get: return _current.background.duplicate()
var _current := _initial_scene()
var _session: RefCounted
var _bundle: RefCounted
var _memories := PackedStringArray()
var _bound_path := ""
var _disk_hash := ""
var _baseline := ""
var transport: Dictionary:
	get: return _current.transport.duplicate()


static func _initial_scene() -> Dictionary:
	var scene := {"narrator":NARRATOR.duplicate(), "background":BACKGROUND.duplicate(), "custom_bg":"", "transport":TRANSPORT.duplicate()}
	for kind: String in COUNTS:
		var rows := []
		for i in COUNTS[kind]:
			var row := {"on":false, "flip":false, "step":1,
				"x":ACTOR_X[i] if kind == "actor" else 50 * (1 + i % 10),
				"y":ACTOR_Y[i] if kind == "actor" else 300 + 50 * floori(i / 10.0)}
			if kind != "actor": row.rotation = 0
			else: row.merge(ASSIGNMENT)
			if kind != "object": row.chat = ""
			rows.append(row)
		scene[kind] = rows
	return scene


static func _slot(kind: String, slot: int) -> bool:
	return slot >= 1 and slot <= int(COUNTS.get(kind,0))


static func _key(v: Variant) -> bool:
	return v is String or v is StringName # Dot-assignment in GDScript creates a StringName key.


static func _integer(text: String) -> Variant:
	if text.length() > 11 or not text.is_valid_int(): return null
	var n := text.to_int()
	return n if n >= -2147483648 and n <= 2147483647 and str(n) == text else null


static func _safe_text(v: Variant) -> bool:
	return v is String and not v.contains("|") and not v.contains("¦") and v.length() <= MAX_BYTES and v.to_utf8_buffer().find(0) == -1


static func _value(rule: Variant, v: Variant, disk := false) -> Variant:
	if rule is Vector2i:
		if disk: v = _integer(v)
		return v if v is int and v >= rule.x and v <= rule.y else null
	match rule:
		"flag":
			if disk: return (v == "2") if v in ["1","2"] else null
			return v if v is bool else null
		"text": return v if _safe_text(v) else null
		"rgb": return v if Entities.rgb(v) else null
		"coord":
			if disk: return _integer(v)
			return v if (v is int or v is float) and v >= -2147483648 and v <= 2147483647 else null
	return null


func _guard() -> String:
	if protected_save: return BLOCKED
	if _session == null or path != _bound_path: return "Studio must be bound before editing."
	return ""


func _mark(shared := false) -> void:
	dirty = true
	if shared: slots_changed.emit()
	changed.emit()


func _edit_header(group: String, edits: Dictionary) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	var row: Dictionary = _current[group]
	for key: Variant in edits:
		if not _key(key) or not row.has(key) or _value(RULES[key],edits[key]) == null: return BAD + group
	var next := row.merged(edits,true)
	if next != row:
		_current[group] = next
		_mark()
	return ""


func set_narrator(changes: Dictionary) -> String:
	return _edit_header("narrator",changes)


func set_background(changes: Dictionary) -> String:
	var err := _edit_header("background",changes)
	if err.is_empty() and changes.has("id"): return set_custom_bg("")
	return err


var custom_bg: String:
	get: return _current.custom_bg


func set_custom_bg(id: String) -> String:
	var err := _guard()
	if not err.is_empty(): return err
	if id != "" and not Media.managed(id,true): return BAD + "custom background"
	if id != custom_bg:
		_current.custom_bg = id
		_mark()
	return ""


static func resolve_background(scene: Dictionary) -> void:
	if scene.custom_bg != "" and not Media.managed(str(scene.custom_bg),true):
		scene.custom_bg = ""
		scene.background.id = 1


func get_entity(kind: String, slot: int) -> Dictionary:
	if not _slot(kind,slot): return {}
	var row: Dictionary = _current[kind][slot-1].duplicate()
	if kind == "actor": row.rotation = _session.get_field(slot-1,17).get("value",0) if _session else 0
	if kind == "object": row.chat = ""
	return row


static func _seconds(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= 0


static func _assignment(row: Dictionary, files: AnimationFiles) -> bool:
	return row.has_all(ASSIGNMENT.keys()) and row.animation_id is String and (row.animation_id == "" or files.safe_id(row.animation_id)) and row.loop_mode in ["inherit","on","off"] and row.speed in [0.5,1.0,2.0] and _seconds(row.offset_sec)


func assign(slot: int, changes: Dictionary) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	if not _slot("actor",slot) or not ASSIGNMENT.has_all(changes.keys()): return BAD + "clip assignment"
	var row: Dictionary = _current.actor[slot-1].merged(changes,true)
	if not _assignment(row,AnimationFiles.new()): return BAD + "clip assignment"
	if row != _current.actor[slot-1]: _current.actor[slot-1] = row; _mark()
	return ""


static func _transport_valid(row: Dictionary) -> bool:
	return row.size()==TRANSPORT.size() and row.has_all(TRANSPORT.keys()) and row.mode in ["playing","paused","stopped"] and _seconds(row.seconds) and row.sync_audio is bool


func set_transport(mode: String, seconds: float, sync_audio: bool) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	var row := {"mode":mode,"seconds":seconds,"sync_audio":sync_audio}
	if not _transport_valid(row): return BAD + "transport"
	if _current.transport != row: _current.transport = row; _mark()
	return ""


# Checkpoint the running clock only at save boundaries, not on every display frame.
func checkpoint(seconds: float) -> void:
	if _current.transport.mode == "playing": _current.transport.seconds = seconds


static func _animation_token(scene: Dictionary) -> String:
	var slots := {}
	for i in 10:
		var entry := {}
		for key: String in ASSIGNMENT: entry[key] = scene.actor[i][key]
		if entry != ASSIGNMENT: slots[str(i+1)] = entry
	if slots.is_empty() and scene.transport == TRANSPORT: return ""
	return JSON.stringify({"slots":slots,"transport":scene.transport},"",true,true)


static func _read_animations(scene: Dictionary, text: Variant) -> bool:
	if not text is String: return false
	var parsed := JSON.new()
	if parsed.parse(text)!=OK: return false
	var data: Variant = parsed.data
	if not data is Dictionary or data.size()!=2 or not data.get("slots") is Dictionary or not data.get("transport") is Dictionary or not _transport_valid(data.transport): return false
	var files := AnimationFiles.new()
	for key: String in data.slots:
		var slot: Variant = _integer(key)
		var row: Variant = data.slots[key]
		if slot==null or not _slot("actor",slot) or not row is Dictionary or row.size()!=ASSIGNMENT.size() or not _assignment(row,files): return false
		scene.actor[slot-1].merge(row,true)
	scene.transport = data.transport
	return true


func set_entity(kind: String, slot: int, changes: Dictionary) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	if not _slot(kind,slot): return BAD + "entity slot"
	var old := get_entity(kind,slot)
	for key: Variant in changes:
		if not _key(key) or not ENTITY_RULES.has(key): return BAD + "placement field"
		if kind == "object" and key == "chat" and changes[key] != "": return BAD + "objects have no chat"
		var rule: Variant = ACTOR_FIELDS[17] if kind == "actor" and key == "rotation" else ENTITY_RULES[key]
		if _value(rule,changes[key]) == null: return BAD + "%s %d %s" % [kind,slot,key]
	var next := old.merged(changes,true)
	if old == next: return ""
	var rotated: bool = kind == "actor" and old.rotation != next.rotation
	if rotated:
		var reply: Dictionary = _session.set_field(slot-1,17,next.rotation)
		if not reply.ok: return str(reply.error)
	if kind == "actor": next.erase("rotation")
	if kind == "object": next.erase("chat")
	_current[kind][slot-1] = next
	_mark(rotated)
	return ""


static func _group(kind: String) -> String:
	return Entities.PET if kind == "pet" else Entities.OBJECT


static func _record(kind: String, slot: int, inventory: Dictionary, presets: Dictionary) -> Dictionary:
	var pet := kind == "pet"
	var saved: Dictionary = inventory.get(_group(kind),{})
	var raw: Variant = saved.get(slot) if saved.has(slot) else (Entities.initial(true,slot) if pet else Entities.object_record(slot,{},presets))
	var row := Entities.validate_record(pet,slot,raw,true)
	if not row.is_empty() and pet:
		row.merge(Entities.PET_EXTRAS)
		if not _safe_text(row.nombre) or not _safe_text(row.mensaje): return {}
	return row


static func _presets(bundle: RefCounted) -> Dictionary:
	return bundle.get("initial_objects") if bundle and bundle.get("initial_objects") is Dictionary else {}


func get_record(kind: String, slot: int) -> Dictionary:
	if kind == "actor" or not _slot(kind,slot): return {}
	return _record(kind,slot,_session.get_meta(Entities.META,{}) if _session else {},_presets(_bundle))


func set_record(kind: String, slot: int, changes: Dictionary) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	var old := get_record(kind,slot)
	if old.is_empty(): return BAD + "inventory slot"
	for key: Variant in changes:
		if not _key(key): return BAD + "inventory field"
		var previous: Variant = old.get(key,Entities.OBJECT_EXTRAS.get(key) if kind == "object" else null)
		if previous == null or typeof(previous) != typeof(changes[key]): return BAD + "inventory field"
	var row := Entities.validate_record(kind == "pet",slot,old.merged(changes,true),true)
	if row.is_empty() or (kind == "pet" and (not _safe_text(row.nombre) or not _safe_text(row.mensaje))): return BAD + "inventory value"
	if old != row:
		var inventory: Dictionary = _session.get_meta(Entities.META,{})
		inventory.get_or_add(Entities.PET,{})
		inventory.get_or_add(_group(kind),{})[slot] = row
		_session.set_meta(Entities.META,inventory)
		_mark(true)
	return ""


func has_memory(slot: int) -> bool:
	return slot >= 1 and slot <= _memories.size() and not _memories[slot-1].is_empty()


func memory_background(slot: int) -> int:
	return _memories[slot-1].get_slice("|",11).to_int() if has_memory(slot) else 0


func scene_snippet(slot: int) -> String:
	return _memories[slot-1] if has_memory(slot) else ""


# The wire layout is field-major for placements, but slot-major within each inventory block.
static func _scene_tokens(scene: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in NARRATOR: out.append(str(scene.narrator[key]))
	for key: String in BACKGROUND: out.append(str(scene.background[key]))
	for kind: String in COUNTS:
		for key: String in PLACEMENT[kind]:
			for row: Dictionary in scene[kind]:
				match key:
					"on", "flip": out.append("2" if row[key] else "1")
					"x", "y": out.append(str(int(row[key]))) # Logical reload truncates towards zero.
					_: out.append(str(row[key]))
	return out


static func _read_scene(tokens: PackedStringArray) -> Dictionary:
	var scene := _initial_scene()
	var offset := 0
	for group: String in ["narrator","background"]:
		for key: String in scene[group]:
			var v: Variant = _value(RULES[key],tokens[offset],true)
			if v == null: return {}
			scene[group][key] = v
			offset += 1
	for kind: String in COUNTS:
		for key: String in PLACEMENT[kind]:
			for row: Dictionary in scene[kind]:
				var v: Variant = _value(ENTITY_RULES[key],tokens[offset],true)
				if v == null: return {}
				row[key] = v
				offset += 1
	return scene


static func _inventory_tokens(rows: Array, pet: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var mods := Store.Refs.manager()
	for fields: Array in [(PET_FIELDS if pet else OBJECT_FIELDS),(PET_COLORS if pet else COLORS)]:
		for row: Dictionary in rows:
			for key: String in fields:
				var token := str(row[key])
				if key == "modelo" and mods:
					var ref_id := Store.Refs.stable_id(mods.catalog,"pet" if pet else "object",row[key])
					if not ref_id.is_empty(): token = ref_id
				out.append(token)
	if pet:
		for key: String in PET_TAIL:
			for row: Dictionary in rows: out.append(str(row[key]))
	return out


static func _read_inventory(tokens: PackedStringArray, pet: bool) -> Array:
	var rows := []
	var mods := Store.Refs.manager()
	for i in (20 if pet else 30):
		var row := Entities.initial(pet,i+1)
		if pet: row.merge(Entities.PET_EXTRAS)
		rows.append(row)
	var offset := 0
	for fields: Array in [(PET_FIELDS if pet else OBJECT_FIELDS),(PET_COLORS if pet else COLORS)]:
		for row: Dictionary in rows:
			for key: String in fields:
				if key == "modelo" and Store.Refs.stable(tokens[offset]):
					row[key] = Store.Refs.resolve(mods.catalog if mods else {},"pet" if pet else "object",tokens[offset])
				else:
					row[key] = _integer(tokens[offset]) if row[key] is int else tokens[offset]
					if key == "modelo" and (row[key] == null or row[key] > Store.Refs.MAXIMUM["pet" if pet else "object"]): return []
				offset += 1
	if pet:
		for key: String in PET_TAIL:
			for row: Dictionary in rows:
				row[key] = _integer(tokens[offset]) if row[key] is int else tokens[offset]
				offset += 1
	for i in rows.size():
		if Entities.validate_record(pet,i+1,rows[i],true).is_empty(): return []
		if pet and (not _safe_text(rows[i].nombre) or not _safe_text(rows[i].mensaje)): return []
	return rows


static func _split(raw: Variant, separator: String, count: int) -> PackedStringArray:
	if not raw is String or raw.count(separator) != count-1: return PackedStringArray()
	return raw.split(separator,true)


static func _object_adjustments(rows: Array) -> Dictionary:
	var out := {}
	for i in rows.size():
		var patch := {}
		for key: String in Entities.OBJECT_EXTRAS:
			if rows[i].get(key,Entities.OBJECT_EXTRAS[key]) != Entities.OBJECT_EXTRAS[key]: patch[key] = rows[i][key]
		if not patch.is_empty(): out[str(i+1)] = patch
	return out


static func _apply_object_adjustments(rows: Array, adjustments: Variant) -> bool:
	if not adjustments is Dictionary or adjustments.is_empty() or adjustments.size() > rows.size(): return false
	for key: Variant in adjustments:
		var slot: Variant = _integer(key) if key is String else null
		if slot == null or not _slot("object",slot): return false
		var patch: Variant = adjustments[key]
		if not patch is Dictionary or patch.is_empty() or not Entities.OBJECT_EXTRAS.has_all(patch.keys()): return false
		var checked := Entities.validate_record(false,slot,rows[slot-1].merged(patch,true),true)
		if checked.is_empty(): return false
		rows[slot-1] = checked # Rows are private to this decode until the entire document validates.
	return true


static func _read_snapshot(raw: String) -> Dictionary:
	var tokens := raw.split("|",true,1166)
	if tokens.size() < 1163 or tokens.size() > 1166: return {}
	var scene := _read_scene(tokens)
	var objects := _read_inventory(tokens.slice(403,703),false)
	var pets := _read_inventory(tokens.slice(703,1063) + tokens.slice(1123,1163),true)
	if scene.is_empty() or objects.is_empty() or pets.is_empty(): return {}
	var extra := 1163
	if extra < tokens.size() and Media.valid_id(tokens[extra],Media.IMAGES):
		scene.custom_bg = tokens[extra]; extra += 1
	if extra < tokens.size() and tokens[extra].begins_with("obj1:"):
		if not _apply_object_adjustments(objects,JSON.parse_string(tokens[extra].trim_prefix("obj1:"))): return {}
		extra += 1
	if extra < tokens.size():
		if extra+1 != tokens.size() or not tokens[extra].begins_with("anim1:") or not _read_animations(scene,tokens[extra].trim_prefix("anim1:")): return {}
	var actors := []
	for i in 10: actors.append({})
	var offset := 1063
	for field: int in ACTOR_FIELDS:
		for row: Dictionary in actors:
			var value: Variant = _value(ACTOR_FIELDS[field],tokens[offset],true)
			if value == null: return {}
			row[field] = value
			offset += 1
	return {"scene":scene,"object":objects,"pet":pets,"actor":actors}


static func _live_rows(session: RefCounted, bundle: RefCounted) -> Dictionary:
	var inventory: Variant = session.get_meta(Entities.META,{})
	if not inventory is Dictionary: return {}
	var presets := _presets(bundle)
	for group: Variant in inventory:
		if group not in [Entities.OBJECT,Entities.PET] or not inventory[group] is Dictionary: return {}
		for key: Variant in inventory[group]:
			if not key is int or not _slot("pet" if group == Entities.PET else "object",key): return {}
	var out := {}
	for kind: String in ["object","pet"]:
		var rows := []
		for i in COUNTS[kind]:
			var row := _record(kind,i+1,inventory,presets)
			if row.is_empty(): return {}
			rows.append(row)
		out[kind] = rows
	return out


# Current inventory mirrors a shared store. Restore missing records only; a materialized
# record from Home is authoritative. An explicit memory load replaces all recorded values.
static func _merge_records(session: RefCounted, live: Dictionary, saved: Dictionary, only_missing: bool) -> bool:
	var inventory: Dictionary = session.get_meta(Entities.META,{}).duplicate(true)
	var edited := false
	for kind: String in ["object","pet"]:
		var group := _group(kind)
		for i in COUNTS[kind]:
			if only_missing and inventory.get(group,{}).has(i+1): continue
			if live[kind][i] == saved[kind][i]: continue
			inventory.get_or_add(group,{})[i+1] = saved[kind][i]
			live[kind][i] = saved[kind][i]
			edited = true
	if edited:
		inventory.get_or_add(Entities.PET,{})
		session.set_meta(Entities.META,inventory)
	return edited


func _actor_tokens() -> PackedStringArray:
	var tokens := PackedStringArray()
	for field: int in ACTOR_FIELDS:
		for i in 10:
			var reply: Dictionary = _session.get_field(i,field)
			if not reply.ok or _value(ACTOR_FIELDS[field],reply.value) == null: return PackedStringArray()
			tokens.append(str(reply.value))
	return tokens


# The native payload import validates and commits ALL ten actors at once. Patch only
# the six columns in its current payload; keep unrelated fields, selection and metadata.
func _restore_actors(actors: Array) -> Dictionary:
	var reply: Dictionary = _session.export_save_payload()
	if not reply.ok: return reply
	var slots: PackedStringArray = reply.payload.split("¦")
	var count: int = {"editor-v1":11,"editor-v2":101}.get(slots[0].get_slice("|",0),0)
	if slots.size() != count: return {"ok":false,"error":BAD + "editor session"}
	var edited := false
	for i in 10:
		var fields := _split(slots[i+1],"|",447) # Two native slot metadata tokens, then the 445 character fields.
		if fields.is_empty(): return {"ok":false,"error":BAD + "editor slot"}
		for field: int in ACTOR_FIELDS:
			var token := str(actors[i][field])
			if fields[2+field] != token:
				fields[2+field] = token
				edited = true
		slots[i+1] = "|".join(fields)
	if edited:
		reply = _session.import_save_payload("¦".join(slots))
		if not reply.ok: return reply
	return {"ok":true,"edited":edited}


func save_memory(slot: int) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	if slot < 1 or slot > MEMORY_COUNT: return BAD + "memory slot"
	var rows := _live_rows(_session,_bundle)
	var actors := _actor_tokens()
	if rows.is_empty() or actors.is_empty(): return BAD + "live snapshot source"
	var pets := _inventory_tokens(rows.pet,true)
	var tokens := _scene_tokens(_current) + _inventory_tokens(rows.object,false) + pets.slice(0,360) + actors + pets.slice(360)
	var staged := _memories.duplicate()
	if not custom_bg.is_empty(): tokens.append(custom_bg)
	var adjusted := _object_adjustments(rows.object)
	if not adjusted.is_empty(): tokens.append("obj1:"+JSON.stringify(adjusted))
	var animation := _animation_token(_current)
	if animation != "": tokens.append("anim1:"+animation)
	staged[slot-1] = "|".join(tokens)
	var updated := staged != _memories
	issue = _persist(_document(_current,rows,staged),true)
	if issue.is_empty():
		_memories = staged
		if updated: changed.emit()
	return issue


func load_memory(slot: int) -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	if not has_memory(slot): return "Studio memory is empty or out of range."
	var saved := _read_snapshot(_memories[slot-1])
	var live := _live_rows(_session,_bundle)
	if saved.is_empty() or live.is_empty(): return BAD + "snapshot or live inventory"
	resolve_background(saved.scene)
	var reply := _restore_actors(saved.actor)
	if not reply.ok: return str(reply.error)
	var shared := _merge_records(_session,live,saved,false) or bool(reply.edited)
	if shared or saved.scene != _current:
		_current = saved.scene
		_mark(shared)
	memory_loaded.emit()
	return ""


static func _document(scene: Dictionary, rows: Dictionary, memories: PackedStringArray) -> Dictionary:
	var envelope := memories.duplicate()
	for memory in memories: envelope.append("0" if memory.is_empty() else memory.get_slice("|",11))
	var doc := {"version":1, "scenestring":"|".join(_scene_tokens(scene)),
		"objectstring":"|".join(_inventory_tokens(rows.object,false)), "petstring":"|".join(_inventory_tokens(rows.pet,true)),
		"extrascenestring":"¦".join(envelope)}
	if scene.custom_bg != "": doc.custom_bg = scene.custom_bg
	var adjusted := _object_adjustments(rows.object)
	if not adjusted.is_empty(): doc.object_adjust = adjusted
	var animation := _animation_token(scene)
	if animation != "": doc.anim1 = animation
	return doc


static func _read_document(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary: return {}
	var doc: Dictionary = json.data
	if doc.size() != 6+int(doc.has("custom_bg"))+int(doc.has("object_adjust"))+int(doc.has("anim1")) or not doc.has_all(["version","scenestring","objectstring","petstring","extrascenestring","sha256"]): return {}
	if doc.has("custom_bg") and not Media.valid_id(doc.custom_bg,Media.IMAGES): return {}
	if not (doc.version is int or doc.version is float) or doc.version != 1 or not doc.sha256 is String: return {}
	var checksum: String = doc.sha256
	doc.erase("sha256")
	doc.version = 1
	var s := _split(doc.scenestring,"|",403)
	var o := _split(doc.objectstring,"|",300)
	var p := _split(doc.petstring,"|",400)
	var m := _split(doc.extrascenestring,"¦",30)
	if s.is_empty() or o.is_empty() or p.is_empty() or m.is_empty(): return {}
	var scene := _read_scene(s)
	if not scene.is_empty(): scene.custom_bg = doc.get("custom_bg","")
	var objects := _read_inventory(o,false)
	var pets := _read_inventory(p,true)
	if scene.is_empty() or objects.is_empty() or pets.is_empty(): return {}
	if doc.has("anim1") and not _read_animations(scene,doc.anim1): return {}
	if doc.has("object_adjust"):
		if not _apply_object_adjustments(objects,doc.object_adjust): return {}
		doc.object_adjust = _object_adjustments(objects) # Restore integer types lost by the JSON reader.
	if checksum != JSON.stringify(doc).sha256_text(): return {}
	for i in MEMORY_COUNT:
		if m[i].is_empty():
			if m[MEMORY_COUNT+i] != "0": return {}
		else:
			var snapshot := _read_snapshot(m[i])
			if snapshot.is_empty() or m[MEMORY_COUNT+i] != str(snapshot.scene.background.id): return {}
	return {"scene":scene,"object":objects,"pet":pets,"memories":m.slice(0,MEMORY_COUNT),"checksum":checksum}


func revision_matches() -> bool:
	if not _guard().is_empty(): return false
	var disk := _read_file(path)
	return not disk.has("error") and disk.hash == _disk_hash


static func _read_file(file_path: String) -> Dictionary:
	if Store.IOS.enabled and not Store.Sandbox.safe(file_path): return {"error":BLOCKED}
	var file := FileAccess.open(file_path,FileAccess.READ)
	if file == null:
		if FileAccess.get_open_error() == ERR_FILE_NOT_FOUND and not FileAccess.file_exists(file_path) and not DirAccess.dir_exists_absolute(file_path):
			return {"hash":"", "text":""}
		return {"error":"Studio save is inaccessible."}
	var length := file.get_length()
	if length <= 0 or length > MAX_BYTES: return {"error":BAD + "file length"}
	var bytes := file.get_buffer(length)
	if bytes.size() != length or not Store.utf8_text(bytes): return {"error":BAD + "incomplete read or invalid UTF-8"}
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes: return {"error":BAD + "noncanonical UTF-8"}
	return {"hash":text.sha256_text(),"text":text}


func bind(session: RefCounted, bundle: RefCounted) -> String:
	if not session or not session.has_method(&"get_field") or not session.has_method(&"import_save_payload"):
		protected_save = true
		return "Studio needs an editor session."
	var live := _live_rows(session,bundle)
	if live.is_empty():
		protected_save = true
		return BAD + "editor inventory"
	var file := _read_file(path)
	var saved := {}
	if not file.has("error") and not file.hash.is_empty():
		saved = _read_document(file.text)
		if saved.is_empty(): file.error = BAD + "Studio envelope, current scene or memory"
	if file.has("error"):
		protected_save = true
		return file.error
	var shared := false
	_session = session
	_bundle = bundle
	_bound_path = path
	_disk_hash = file.hash
	protected_save = false
	dirty = false
	if saved.is_empty():
		_current = _initial_scene()
		_memories = PackedStringArray()
		_memories.resize(MEMORY_COUNT)
		_baseline = JSON.stringify(_document(_current,live,_memories)).sha256_text()
	else:
		_current = saved.scene
		resolve_background(_current)
		_memories = saved.memories
		_baseline = saved.checksum
		shared = _merge_records(session,live,saved,true)
		dirty = JSON.stringify(_document(_current,live,_memories)).sha256_text() != _baseline
	if shared: slots_changed.emit()
	return ""


func flush() -> String:
	var issue := _guard()
	if not issue.is_empty(): return issue
	var rows := _live_rows(_session,_bundle)
	if rows.is_empty(): return BAD + "live inventory"
	return _persist(_document(_current,rows,_memories))


func _persist(doc: Dictionary, verify_memory := false) -> String:
	var checksum := JSON.stringify(doc).sha256_text()
	if checksum == _baseline:
		if verify_memory:
			var disk := _read_file(path)
			if disk.has("error") or disk.hash != _disk_hash:
				protected_save = true
				return BLOCKED
		dirty = false
		return ""
	if Store.IOS.enabled: dirty = true # A transport-only checkpoint may still fail to commit.
	doc.sha256 = checksum
	var text := JSON.stringify(doc)
	if text.to_utf8_buffer().size() > MAX_BYTES: return "Studio save exceeds the file size limit."
	# Serialize the compare-and-replace between cooperating Studio writers. Never unlink a
	# destination as a fallback. A crash holding the lock fails closed rather than losing data.
	var lock := path + ".lock"
	if DirAccess.make_dir_absolute(lock) != OK: return "Studio save is busy or inaccessible."
	var file := _read_file(path)
	var issue := ""
	if file.has("error") or file.hash != _disk_hash:
		protected_save = true
		issue = BLOCKED
	else:
		issue = Store.write_text(path,text)
		if issue.is_empty():
			_disk_hash = text.sha256_text()
			_baseline = checksum
			dirty = false
	if DirAccess.remove_absolute(lock) != OK: push_warning("Could not release Studio save lock: " + lock)
	return issue
