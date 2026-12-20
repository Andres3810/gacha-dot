extends RefCounted

const IOS = preload("res://common/ios_policy.gd")
const DATA := "user://GameData"
const IMPORTS := "user://Imports"
const EXPORTS := "user://exports"
const DATA_HINT := "Files → Gacha Dot: copy the complete bundle into GameData, then tap Reload."


# Only the sandbox root is trusted. Check each component, including missing
# destinations (a dangling link isn't a free filename).
static func safe(path: String) -> bool:
	if not path.begins_with("user://") or path.contains("\\"): return false
	var dir := DirAccess.open("user://")
	if not dir: return false
	var current := ProjectSettings.globalize_path("user://")
	for part: String in path.trim_prefix("user://").split("/"):
		if part in ["", ".", ".."] or part.contains(":"): return false
		current = current.path_join(part)
		if dir.is_link(current): return false
	return true


static func ensure(path: String) -> bool:
	return safe(path) and DirAccess.make_dir_recursive_absolute(path) == OK and safe(path) and DirAccess.dir_exists_absolute(path)


static func vacant(path: String) -> bool:
	return safe(path) and not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)


static func length(path: String) -> int:
	if not safe(path): return -1
	var f := FileAccess.open(path,FileAccess.READ)
	return f.get_length() if f else -1


static func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


static func revision(path: String, limit: int) -> String:
	if vacant(path): return "absent"
	var n := length(path)
	return FileAccess.get_sha256(path) if n > 0 and n <= limit else ""


static func remove_owned(path: String, sha: String) -> Error:
	if vacant(path): return OK
	if sha.length() != 64 or not safe(path) or FileAccess.get_sha256(path) != sha: return ERR_FILE_CANT_WRITE
	return DirAccess.remove_absolute(path)


# Write once, verify after close and only then expose the final name. No
# unlink-first fallback or replacement of content copied in through Files.
static func write_new(path: String, bytes: PackedByteArray) -> Error:
	if bytes.is_empty() or not vacant(path): return ERR_FILE_CANT_WRITE
	var temp := path+"."+Crypto.new().generate_random_bytes(12).hex_encode()+".partial"
	if not vacant(temp): return ERR_FILE_CANT_WRITE
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if not f: return FileAccess.get_open_error()
	var stored := f.store_buffer(bytes)
	f.flush()
	var result := f.get_error()
	var written := f.get_length()
	f.close()
	if not stored or written != bytes.size() or result != OK or length(temp) != written or FileAccess.get_sha256(temp) != digest(bytes) or not vacant(path):
		result = ERR_FILE_CANT_WRITE
	else:
		result = DirAccess.rename_absolute(temp,path)
	if result != OK and safe(temp) and length(temp) == written:
		DirAccess.remove_absolute(temp)
	return result


static func valid_data(path: String, embedded: String) -> bool:
	if path == embedded: return FileAccess.file_exists(path+"/bundle.json")
	return path == DATA and length(DATA+"/bundle.json") > 0


# Bundle.open also accepts individual optional modules on desktop. A Files
# replacement must be usable in Home and validate every declared module.
static func open_data(candidate: RefCounted, path: String, session: RefCounted) -> bool:
	if not valid_data(path,candidate.EMBEDDED): return candidate.fail(TranslationServer.translate(DATA_HINT))
	if not candidate.open(path,session): return false
	for issue: String in [candidate.home_issue(),candidate.audio_issue,candidate.fonts_issue,candidate.texts_issue]:
		if not issue.is_empty(): return candidate.fail(issue)
	return true
