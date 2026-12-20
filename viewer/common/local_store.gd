extends RefCounted

const Entities = preload("res://common/editor_entities.gd")
const Refs = preload("res://common/mod_refs.gd")
const IOS = preload("res://common/ios_policy.gd")
const Sandbox = preload("res://common/ios_files.gd")
const SAVE_DELAY := 0.9
const CONFLICT := "Files changed on disk. Restore the originals before retrying."

# Files can replace a document while the app is inactive. Compare the actual
# bytes opened, not a normalized payload or a coarse modification timestamp.
class Revision:
	var hash := "absent"
	var limit: int

	func _init(max_bytes := 8 * 1024 * 1024) -> void:
		limit = max_bytes

	func capture(path: String) -> void:
		if IOS.enabled: hash = Sandbox.revision(path, limit)

	func matches(path: String) -> bool:
		return not IOS.enabled or (not hash.is_empty() and hash == Sandbox.revision(path, limit))

var revision := Revision.new()

var save_path := "user://save_slots.dat"
var protected_save := false
var new_profile := false
var migrated_slots := false
var last_payload := ""
var dirty := false
# Clave de traducción: pasar por tr() al concatenarla con otro texto.
const PROTECTED_NOTICE := "Autosave is paused: use Save to replace the file."


static func T(message: String) -> String:
	return TranslationServer.translate(message)


# Validate scalar encodings before Godot can replace malformed bytes during decoding.
static func utf8_text(bytes: PackedByteArray) -> bool:
	var i := 0
	while i < bytes.size():
		var lead := bytes[i]; i += 1
		if lead < 0x80:
			if lead == 0: return false
			continue
		if lead < 0xc2 or lead > 0xf4: return false
		var n := 1 if lead < 0xe0 else (2 if lead < 0xf0 else 3)
		if i+n > bytes.size(): return false
		var first := bytes[i]
		if (lead == 0xe0 and first < 0xa0) or (lead == 0xed and first > 0x9f): return false
		if (lead == 0xf0 and first < 0x90) or (lead == 0xf4 and first > 0x8f): return false
		for j in n:
			if bytes[i+j] < 0x80 or bytes[i+j] > 0xbf: return false
		i += n
	return true


# Mismo directorio y volumen; nunca borrar el destino para intentar un segundo rename.
static func write_text(path: String, text: String, expected: Revision = null) -> String:
	var tmp := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	if IOS.enabled and expected and (not Sandbox.vacant(tmp) or text.to_utf8_buffer().size() > expected.limit):
		return T("Could not save changes.")
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return T("Could not create the temporary file: ") + error_string(FileAccess.get_open_error())
	var written := file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	var conflict := expected != null and not expected.matches(path)
	if written and error == OK and not conflict:
		error = DirAccess.rename_absolute(tmp, path)
		if error == OK:
			if IOS.enabled and expected: expected.hash = text.sha256_text()
			return ""
	var message := T(CONFLICT) if conflict else T("Could not save %s: %s") % [path.get_file(), error_string(error if error != OK else ERR_FILE_CANT_WRITE)]
	var cleanup := DirAccess.remove_absolute(tmp)
	if cleanup != OK:
		message += T(" · temporary file left behind: ") + error_string(cleanup)
	return message


func restore(session: RefCounted) -> String:
	protected_save = false
	new_profile = false
	migrated_slots = false
	dirty = false
	revision.capture(save_path)
	if IOS.enabled and revision.hash.is_empty():
		protected_save = true
		return tr("Your save is unavailable.")
	var mods := Refs.manager()
	if mods:
		var issue: String = mods.bind_native(session)
		if not issue.is_empty(): protected_save = true; return issue
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		var error := FileAccess.get_open_error()
		if error == ERR_FILE_NOT_FOUND and not FileAccess.file_exists(save_path) and not DirAccess.dir_exists_absolute(save_path):
			var initial: Dictionary = session.call(&"export_save_payload")
			if not initial.ok:
				protected_save = true
				return str(initial.error)
			last_payload = initial.payload
			new_profile = true
			return ""
		protected_save = true
		return tr("The save file is inaccessible: ") + error_string(error)
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	var payload := bytes.get_string_from_utf8()
	if bytes.size() != length or payload.to_utf8_buffer() != bytes:
		protected_save = true
		return tr("The save file is invalid: incomplete read or non-UTF-8 text.")
	var slots := payload
	var records := {}
	if payload.strip_edges().begins_with("{"):
		var envelope: Variant = JSON.parse_string(payload)
		if not envelope is Dictionary or envelope.size() != (4 if envelope.has("mod_refs") else 3) or not (envelope.get("version") is int or envelope.get("version") is float) or envelope.version != 2 or not envelope.get("slots") is String or not Entities.decode(envelope.get("inventory"),records,true):
			protected_save = true
			return tr("The save file is invalid: ") + "inventory"
		slots = envelope.slots
		if envelope.has("mod_refs"):
			var live := Refs.unpack(slots,records,envelope.mod_refs,mods.catalog if mods else {})
			if live.has("error"):
				protected_save = true; return tr("The save file is invalid: ") + str(live.error)
			slots = live.slots; records = live.inventory
	var result: Dictionary = session.call(&"import_save_payload", slots)
	if not result.ok:
		protected_save = true
		return tr("The save file is invalid: ") + str(result.error)
	if not records.is_empty(): session.set_meta(Entities.META,records)
	elif session.has_meta(Entities.META): session.remove_meta(Entities.META)
	# Compare the restored state, not whitespace/key order in a valid envelope.
	last_payload = encode(session.call(&"export_save_payload").payload, records)
	migrated_slots = slots.begins_with("editor-v1|")
	return ""


func protect_new_file() -> String:
	if not new_profile or not FileAccess.file_exists(save_path): return ""
	protected_save = true
	new_profile = false
	return tr("A slot file appeared on disk. It was not replaced.")


func seed_candidate(next: RefCounted, original: String, slots: PackedStringArray, reserves := {}) -> String:
	if protected_save or not (new_profile or migrated_slots): return ""
	var inventory: Dictionary = next.get_meta(Entities.META,{})
	if encode(original,inventory) != last_payload: return ""
	var seed_active := new_profile and inventory.is_empty() and not slots.is_empty()
	if not seed_active and reserves.is_empty(): return ""
	# A file created after Welcome opened takes precedence too.
	var issue := protect_new_file()
	if not issue.is_empty(): return issue
	var records := original.split("¦")
	if seed_active:
		for i in slots.size(): records[i + 1] = "0||" + slots[i]
	if not reserves.is_empty():
		if records.size() != 101: return tr("Update the native library to use extra slots.")
		for i in 90:
			var label: String = reserves.names[i]
			records[11+i] = "|".join([label,label,reserves.template_tail])
	var reply: Dictionary = next.call(&"import_save_payload", "¦".join(records))
	return "" if reply.ok else str(reply.error)


static func encode(slots: String, records: Dictionary) -> String:
	var mods := Refs.manager()
	if mods and not mods.catalog.get("max",{}).is_empty():
		var packed := Refs.pack(slots,records,mods.catalog)
		if not packed.mod_refs.is_empty():
			packed.version = 2
			return JSON.stringify(packed)
	if records.values().any(func(group): return not group.is_empty()):
		return JSON.stringify({"version":2,"slots":slots,"inventory":records})
	return slots


func write_payload(payload: String) -> String:
	return write_text(save_path, payload, revision)


func save(session: RefCounted, explicit: bool) -> String:
	if protected_save and not explicit:
		return PROTECTED_NOTICE
	var result: Dictionary = session.call(&"export_save_payload")
	if not result.ok:
		return str(result.error)
	var payload := encode(result.payload, session.get_meta(Entities.META,{}))
	if not protected_save and payload == last_payload and (not explicit or (not new_profile and FileAccess.file_exists(save_path))):
		dirty = false
		return ""
	dirty = true
	var issue := protect_new_file()
	if not issue.is_empty(): return issue
	var message := write_payload(payload)
	if message.is_empty():
		protected_save = false
		new_profile = false
		migrated_slots = false
		last_payload = payload
		dirty = false
	return message
