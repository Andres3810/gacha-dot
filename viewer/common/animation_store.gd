extends RefCounted

const Local = preload("res://common/local_store.gd")
const DIR := "user://animations"
const LIMIT := 1048576
var slug := RegEx.create_from_string(r"\A[a-z0-9][a-z0-9_-]{0,63}\z")


func directory() -> Dictionary:
	var home := DirAccess.open("user://")
	if not home or home.is_link("animations"): return {"error":tr("Invalid animation directory.")}
	if not home.dir_exists("animations"):
		var err := home.make_dir("animations")
		if err != OK: return {"error":error_string(err)}
	var dir := DirAccess.open(DIR)
	return {"dir":dir} if dir else {"error":error_string(DirAccess.get_open_error())}


func safe_id(id: String) -> bool:
	return slug.search(id) != null and id not in ["aux","con","nul","prn"] and not (id.length()==4 and id.left(3) in ["com","lpt"] and id[3] in "123456789")


func read_clip(session: RefCounted, id: String) -> Dictionary:
	var d := directory()
	if d.has("error"): return d
	var file := id+".json"
	if not safe_id(id) or d.dir.is_link(file): return {"error":tr("Invalid clip file.")}
	var f := FileAccess.open(DIR.path_join(file),FileAccess.READ)
	if not f: return {"error":error_string(FileAccess.get_open_error())}
	var n := f.get_length()
	if n > LIMIT: return {"error":tr("Clip exceeds 1 MiB.")}
	var bytes := f.get_buffer(n)
	if bytes.size()!=n or not Local.utf8_text(bytes): return {"error":tr("Invalid clip file.")}
	var text := bytes.get_string_from_utf8()
	var valid: Dictionary = session.validate_animation_json(text)
	if not valid.ok: return {"error":valid.error}
	var clip: Dictionary = JSON.parse_string(text)
	if clip.id != id: return {"error":tr("Clip ID differs from filename.")}
	return {"clip":clip,"revision":text.sha256_text()}


func library(session: RefCounted) -> Dictionary:
	var d := directory()
	if d.has("error"): return d
	var rows := []
	for file: String in d.dir.get_files():
		if file.get_extension().to_lower() != "json": continue
		var id := file.get_basename()
		var r := read_clip(session,id) if file.ends_with(".json") else {"error":tr("Invalid clip file.")}
		rows.append({"id":id,"name":r.get("clip",{}).get("name",file),"error":r.get("error",""),"revision":r.get("revision","")})
	return {"rows":rows}


# Only replace the exact, valid revision that was opened. An empty revision means create.
func check_revision(session: RefCounted, id: String, revision: String) -> String:
	var d := directory()
	if d.has("error"): return d.error
	var file := id+".json"
	if not safe_id(id) or d.dir.is_link(file) or d.dir.dir_exists(file): return tr("Invalid clip file.")
	if revision.is_empty() and not d.dir.file_exists(file): return ""
	var prior := read_clip(session,id)
	if prior.has("error"): return prior.error
	return "" if prior.revision == revision else tr("Clip changed on disk. Duplicate to keep your edits.")


func write_clip(session: RefCounted, clip: Dictionary, revision: String) -> Dictionary:
	var text := JSON.stringify(clip,"",true,true)
	var valid: Dictionary = session.validate_animation_json(text)
	if not valid.ok: return {"error":valid.error}
	var issue := check_revision(session,clip.id,revision)
	if issue.is_empty(): issue = Local.write_text(DIR.path_join(clip.id+".json"),text)
	return {"revision":text.sha256_text()} if issue.is_empty() else {"error":issue}


func remove_clip(session: RefCounted, id: String, revision: String) -> String:
	if revision.is_empty(): return tr("Invalid clip file.")
	var issue := check_revision(session,id,revision)
	if not issue.is_empty(): return issue
	var err := DirAccess.remove_absolute(DIR.path_join(id+".json"))
	return "" if err==OK else error_string(err)
