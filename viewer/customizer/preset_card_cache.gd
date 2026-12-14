extends RefCounted

const ROOT := "user://cache/presets"
const VERSION := "v1"
const BYTE_LIMIT := 64 * 1024 * 1024
const FILE_LIMIT := 512
const MAX_PNG := 8 * 1024 * 1024


static func fingerprint(folder: String, swf: String, inputs: Array) -> String:
	var parts := PackedStringArray([VERSION,folder.simplify_path(),swf])
	for relative: String in inputs:
		var digest := FileAccess.get_sha256(folder.path_join(relative))
		if digest.is_empty(): return ""
		parts.append(digest)
	return "-".join(parts).sha256_text()


static func key(stamp: String, density: int, pixels: Vector2i, page: Vector2i, cell: int) -> String:
	return "%s-%s-%dx-%dx%d-%d-%d-%d" % [VERSION,stamp,density,pixels.x,pixels.y,page.x,page.y,cell+1]


static func directory(create: bool) -> DirAccess:
	# Windows change_dir mutates the process CWD. Open on main; hand each job its
	# own handle with a frozen, absolute base for FileAccess/rename/enumeration.
	var dir := DirAccess.open(ProjectSettings.globalize_path("user://"))
	for part in ["cache","presets"]:
		if not dir or dir.is_link(part): return null
		if not dir.dir_exists(part) and (not create or dir.make_dir(part) not in [OK,ERR_ALREADY_EXISTS]): return null
		if dir.change_dir(part) != OK: return null
	return dir


static func digest(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256); ctx.update(bytes)
	return ctx.finish().hex_encode()


static func list_entries(dir: DirAccess) -> Dictionary:
	var entries := {}
	if dir:
		for file in dir.get_files():
			if not file.begins_with(VERSION+"-") or not file.ends_with(".png") or dir.is_link(file): continue
			var name := file.get_basename(); var at := name.rfind("-")
			if name.length()-at == 65: entries.get_or_add(name.left(at),[]).append(file)
	return entries


# Only committed names are indexed. Verify both the encoded bytes and IHDR before
# invoking libpng: a torn/bit-rotted cache entry is a quiet miss, not a bad texture.
static func read(dir: DirAccess, names: Array, pixels: Vector2i) -> Image:
	for name: String in names:
		if dir.is_link(name): continue
		var file := FileAccess.open(dir.get_current_dir().path_join(name),FileAccess.READ)
		if not file or file.get_length() < 45 or file.get_length() > MAX_PNG: continue
		var bytes := file.get_buffer(file.get_length()); file.close()
		if not name.ends_with("-"+digest(bytes)+".png"): continue
		if bytes.slice(0,8).hex_encode() != "89504e470d0a1a0a" or bytes.slice(12,16).get_string_from_ascii() != "IHDR": continue
		var header := bytes.slice(16,24); header.bswap32(0,2)
		if header.decode_u32(0) != pixels.x or header.decode_u32(4) != pixels.y: continue
		var image := Image.new()
		if image.load_png_from_buffer(bytes) == OK and image.generate_mipmaps() == OK: return image
	return null


static func commit(dir: DirAccess, id: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.size() > MAX_PNG: return false
	var name := id+"-"+digest(bytes)+".png"
	var tmp := "%s-%d-%d-%d.part" % [VERSION,OS.get_process_id(),OS.get_thread_caller_id(),Time.get_ticks_usec()]
	if dir.file_exists(tmp) or dir.is_link(tmp) or dir.is_link(name): return false
	var file := FileAccess.open(dir.get_current_dir().path_join(tmp),FileAccess.WRITE)
	if not file: return false
	var ok := file.store_buffer(bytes); file.flush(); ok = ok and file.get_error() == OK; file.close()
	if ok and dir.rename(tmp,name) == OK: return true
	dir.remove(tmp); return false


static func prune(dir: DirAccess, byte_limit := BYTE_LIMIT, file_limit := FILE_LIMIT) -> void:
	var rows := []; var total := 0; var path := dir.get_current_dir()
	for name in dir.get_files():
		if not name.begins_with("v") or not name.get_slice("-",0).substr(1).is_valid_int() or dir.is_link(name): continue
		if name.ends_with(".part"):
			var pid := name.get_slice("-",1).to_int()
			if pid > 0 and not OS.is_process_running(pid): dir.remove(name)
			continue
		if not name.ends_with(".png"): continue
		var size := FileAccess.get_size(path.path_join(name))
		if size < 0: continue
		total += size; rows.append([FileAccess.get_modified_time(path.path_join(name)),name,size])
	if rows.size() <= file_limit and total <= byte_limit: return
	rows.sort_custom(func(a,b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var count := rows.size()
	for row: Array in rows:
		if count <= file_limit and total <= byte_limit: break
		if dir.remove(row[1]) == OK: count -= 1; total -= row[2]


static func save_page(dir: DirAccess, images: Dictionary) -> void:
	if not dir: return # Read-only/full disks do not prevent presentation.
	for id: String in images: commit(dir,id,images[id].save_png_to_buffer())
	prune(dir)
