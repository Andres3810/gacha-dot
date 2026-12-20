extends RefCounted

const Store = preload("res://common/local_store.gd")
const FILE_NAME := "player_identity.json"
const LIMITS := {"name":64, "title":96, "bio":1200}
const INVALID := "Player identity is unreadable or invalid. The file has not been changed."
const CHANGED := "Player identity changed on disk. Close and reopen this panel before saving."

var path: String
var data := {"name":"", "title":"", "bio":""}
var issue := ""
var exists := false


func _init(file_path: String) -> void:
	path = file_path


func valid(fields: Dictionary) -> bool:
	for key: String in LIMITS:
		if not fields.get(key) is String or fields[key].length() > LIMITS[key]: return false
	return true


func restore() -> void:
	issue = ""
	exists = false
	data = {"name":"", "title":"", "bio":""}
	if Store.IOS.enabled and not Store.Sandbox.safe(path): issue = INVALID; return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		if FileAccess.get_open_error() != ERR_FILE_NOT_FOUND or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path): issue = INVALID
		return
	exists = true
	issue = INVALID
	var length := file.get_length()
	if length > 65536: return
	var bytes := file.get_buffer(length)
	var text := bytes.get_string_from_utf8()
	var json := JSON.new()
	if bytes.size() != length or text.to_utf8_buffer() != bytes or json.parse(text) != OK: return
	var raw: Variant = json.data
	if not raw is Dictionary or raw.size() != 4 or raw.get("schemaVersion") != 1 or not valid(raw): return
	for key: String in LIMITS: data[key] = raw[key]
	issue = ""


func check_revision() -> String:
	if Store.IOS.enabled and not Store.Sandbox.safe(path): return CHANGED
	var current := new(path)
	current.restore()
	if not current.issue.is_empty(): return current.issue
	return CHANGED if exists != current.exists or data != current.data else ""


func save(draft: Dictionary) -> String:
	if not issue.is_empty(): return issue
	if not valid(draft): return "Player identity is too long. Shorten the text before saving."
	var conflict := check_revision()
	if not conflict.is_empty(): return conflict
	var next := {"schemaVersion":1}
	for key: String in LIMITS: next[key] = draft[key]
	var error := Store.write_text(path, JSON.stringify(next))
	if error.is_empty():
		exists = true
		for key: String in LIMITS: data[key] = draft[key]
	return "" if error.is_empty() else preload("res://common/player_message.gd").problem(error,"Could not save changes.")
