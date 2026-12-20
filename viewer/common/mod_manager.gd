extends Node

signal catalog_changed

const Refs = preload("res://common/mod_refs.gd")
const Store = preload("res://common/local_store.gd")
const Media = preload("res://common/custom_media.gd")
const IOS = preload("res://common/ios_policy.gd")
const ROOT := "user://mods"
const CONFIG := "user://mods_config.json"
const CACHE_SIZE := 64
const CHANNELS := ["base","sub","outline"]
const INVENTORY := &"customizer_entities"
const MANIFEST_LIMIT := 1024 * 1024
var _detected := []
var _order := []
var _enabled := []
var catalog := {}
var generation := 0
var config_revision := "absent"
var _cache := {}
var _bound := {}
var issue := ""
var _path_pattern := RegEx.create_from_string(r"\A(?:[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*/)*[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.png\z")
var _json_token := RegEx.create_from_string(r'''\G(?:[ \t\r\n]+|"(?:[^"\\\x00-\x1f]++|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*+"|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?(?![0-9.eE])|true|false|null|[][{}:,])''')


func _ready() -> void:
	issue = reload_mods()


static func _keys(d: Dictionary, required: Array, optional := []) -> bool:
	return d.has_all(required) and d.keys().all(func(k): return k in required or k in optional)


static func _number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)


func _parse(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or not Store.utf8_text(bytes): return {"error":"Invalid UTF-8 or empty JSON."}
	var text := bytes.get_string_from_utf8(); var pos := 0; var previous := ""
	# Godot accepts trailing commas, literal control characters and non-JSON numbers.
	# Validate tokens without modifying quoted strings; leave grammar to the JSON parser.
	while pos < text.length():
		var token := _json_token.search(text,pos)
		if not token: return {"error":"Invalid JSON at line %s.","detail":str(1+text.left(pos).count("\n"))}
		var c := text[pos]; pos = token.get_end()
		if c in " \t\r\n": continue
		if previous == "," and c in "]}": return {"error":"Invalid JSON at line %s.","detail":str(1+text.count("\n",0,pos))}
		previous = c
	var json := JSON.new()
	if json.parse(text) != OK: return {"error":"Invalid JSON at line %s.","detail":str(json.get_error_line()+1)}
	return {"data":json.data}


func _config() -> Dictionary:
	if IOS.enabled:
		config_revision = Media.Files.revision(CONFIG,MANIFEST_LIMIT)
		if config_revision.is_empty(): return {"error":tr("Invalid mod settings.")}
	var f := FileAccess.open(CONFIG,FileAccess.READ)
	if not f and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND and not DirAccess.dir_exists_absolute(CONFIG): return {"order":[],"active":[]}
	var bad := {"error":Store.T("Invalid mod settings.")}
	if not f or f.get_length() > MANIFEST_LIMIT: return bad
	var bytes := f.get_buffer(f.get_length())
	if bytes.size() != f.get_length(): return bad
	var json := _parse(bytes)
	if not json.get("data") is Dictionary: return bad
	var d: Dictionary = json.data
	if not _keys(d,["version","order","active"]) or not _number(d.version) or d.version != 1 or not d.order is Array or not d.active is Array: return bad
	for list: Array in [d.order,d.active]:
		var seen := {}
		for id: Variant in list:
			if not Refs.slug(id) or seen.has(id) or id not in d.order: return bad
			seen[id] = true
	return d


func _png_path(path: Variant) -> bool:
	if not path is String or path.length() > 240 or not _path_pattern.search(path): return false
	for part: String in path.split("/"):
		var stem := part.get_slice(".",0).to_upper()
		if stem in ["AUX","CON","NUL","PRN"] or (stem.length() == 4 and stem.left(3) in ["COM","LPT"] and stem[3] in "123456789"): return false
	return true


static func _file(folder: String, relative: String) -> String:
	if IOS.enabled:
		var path := ROOT+"/"+folder+"/"+relative
		return path if not folder.contains("/") and Media.Files.safe(path) else ""
	var dir := DirAccess.open("user://")
	if not dir or dir.is_link("mods") or dir.change_dir("mods") != OK or dir.is_link(folder) or dir.change_dir(folder) != OK: return ""
	var parts := relative.split("/")
	for i in parts.size():
		if dir.is_link(parts[i]): return ""
		if i+1 < parts.size() and dir.change_dir(parts[i]) != OK: return ""
	return dir.get_current_dir().path_join(parts[-1])


static func read_image(folder: String, path: String) -> Image:
	# The caller has already validated the relative PNG name against the manifest schema.
	var safe := _file(folder,path)
	if safe.is_empty(): return null
	if IOS.enabled: return _ios_image({"path":safe})
	return decode_image(safe)


static func _ios_image(job: Dictionary) -> Image:
	var n := Media.Files.length(job.path)
	if n <= 0 or n > Media.IMAGE_LIMIT or not IOS.reserve(n): return null
	var bytes := Media.read_bytes(job.path,n)
	var size := Media.dimensions(bytes,"png")
	var image: Image
	if bytes.size() == n and Media.allowed_size(size):
		var crop: Rect2i = job.get("crop",Rect2i(Vector2i.ZERO,size))
		var cost := IOS.rgba(size,false)+IOS.rgba(crop.size,false)
		if IOS.reserve(cost):
			image = Media.decode_picture(bytes,"png")
			if image and crop != Rect2i(Vector2i.ZERO,size):
				image.convert(Image.FORMAT_RGBA8)
				image = image.get_region(crop)
			IOS.release(cost)
	IOS.release(n)
	return image


static func decode_image(absolute: String) -> Image:
	if IOS.enabled and not Media.Files.safe(absolute): return null
	var bytes := Media.read_bytes(absolute,Media.IMAGE_LIMIT)
	var expected := Media.dimensions(bytes,"png")
	if not Media.allowed_size(expected) or bytes.size() < 45 or bytes.slice(-12) != PackedByteArray([0,0,0,0,73,69,78,68,174,66,96,130]): return null
	var img := Image.new()
	return img if img.load_png_from_buffer(bytes) == OK and img.get_size() == expected else null


static func cropped_image(job: Dictionary) -> Image:
	var img := decode_image(job.path)
	if img and job.has("crop") and job.crop != Rect2i(Vector2i.ZERO,img.get_size()):
		img.convert(Image.FORMAT_RGBA8)
		return img.get_region(job.crop)
	return img


func _parse_entry(e: Variant, id: String, folder: String, checked: Dictionary) -> Dictionary:
	if not e is Dictionary or not _keys(e,["entry_id","category","mode","tintable"],["target_id","image","layers","offset","scale","fit","flip_x","thumbnail"]): return {"error":"Invalid entry fields."}
	if not Refs.slug(e.entry_id) or not e.category is String or not Refs.MAXIMUM.has(e.category) or e.mode not in ["add","override"]: return {"error":"Invalid entry ID, category or mode."}
	if e.mode == "override":
		var target: Variant = e.get("target_id")
		if not _number(target) or floor(target) != target or target < 1 or target > Refs.MAXIMUM[e.category]: return {"error":"Invalid vanilla target."}
	elif e.has("target_id"): return {"error":"An additive item cannot specify target_id."}
	var offset: Variant = e.get("offset",[0,0]); var density: Variant = e.get("scale",1.0)
	if not offset is Array or offset.size() != 2 or not offset.all(func(v): return _number(v) and absf(v) <= 1_000_000) or not _number(density) or density <= 0 or density > 10_000 or not e.get("flip_x",false) is bool: return {"error":"Invalid item geometry."}
	if not e.tintable is bool or e.has("image") == e.has("layers") or e.tintable != e.has("layers"): return {"error":"Invalid image or tint layers."}
	var files := {}
	if e.tintable:
		if not e.layers is Dictionary or not _keys(e.layers,CHANNELS): return {"error":"Expected base, sub and outline layers."}
		files = e.layers.duplicate()
	else: files.image = e.image
	if e.has("thumbnail"): files.thumbnail = e.thumbnail
	var fit: Variant = e.get("fit","auto")
	if fit not in ["auto","raw"]: return {"error":"Invalid item geometry."}
	var useful := Rect2i(); var crops := {}
	for channel: String in files:
		var path: Variant = files[channel]
		if not _png_path(path): return {"error":"Invalid PNG path: %s","detail":str(path).left(120)}
		if not checked.has(path):
			var img := read_image(folder,path)
			if img == null: return {"error":"Unreadable or invalid PNG: %s","detail":path}
			checked[path] = [img.get_size(),img.get_used_rect()]
		var used: Rect2i = checked[path][1]
		if channel == "thumbnail":
			if used.has_area(): crops[channel] = used
		elif fit == "auto" and used.has_area():
			var size: Vector2i = checked[path][0]
			used.position -= Vector2i(Vector2(size*0.5).floor())
			useful = useful.merge(used) if useful.has_area() else used
	if fit == "auto":
		if not useful.has_area() or not Media.allowed_size(useful.size): return {"error":"Invalid item geometry."}
		for channel: String in files:
			if channel == "thumbnail": continue
			var size: Vector2i = checked[files[channel]][0]
			crops[channel] = Rect2i(useful.position+Vector2i(Vector2(size*0.5).floor()),useful.size)
	return {"ref":id+":"+e.entry_id,"category":e.category,"mode":e.mode,"target_id":int(e.get("target_id",0)),
		"channels":CHANNELS.duplicate() if e.tintable else ["image"],"offset":offset,"scale":float(density),"fit_size":useful.size,"flip_x":e.get("flip_x",false),"tintable":e.tintable,"files":files,"folder":folder,"crops":crops}


func _scan(folder: String) -> Dictionary:
	var row := {"folder":folder,"id":"","name":folder,"author":"","version":"","count":0,"error":"Invalid or inaccessible mod.json.","entries":[]}
	var path := _file(folder,"mod.json")
	if path.is_empty(): return row
	var bytes := Media.read_bytes(path,MANIFEST_LIMIT)
	if bytes.is_empty(): return row
	var json := _parse(bytes)
	if json.has("error"): row.merge(json,true); return row
	var d: Variant = json.data
	if not d is Dictionary or not _keys(d,["schema_version","id","name","author","version","entries"],["description"]): return row
	if not _number(d.schema_version) or d.schema_version != 1 or not Refs.slug(d.id) or not d.entries is Array or d.entries.is_empty() or d.entries.size() > 4096 or not d.get("description","") is String: return row
	for k: String in ["name","author","version"]:
		if not d[k] is String or d[k].strip_edges().is_empty(): return row
		row[k] = d[k]
	row.id = d.id
	var checked := {}; var seen := {}
	for raw: Variant in d.entries:
		var item := _parse_entry(raw,row.id,folder,checked)
		if item.has("error"):
			row.error = item.error; row.ordinal = row.entries.size()+1
			if item.has("detail"): row.detail = item.detail
			return row
		if seen.has(item.ref): row.error = "Duplicate entry_id: %s"; row.detail = item.ref; return row
		seen[item.ref] = true; row.entries.append(item)
	row.count = row.entries.size(); row.error = ""
	return row


func reload_mods() -> String:
	var conf := _config()
	if conf.has("error"): issue = conf.error; return issue
	var root_dir := DirAccess.open("user://")
	if not root_dir or root_dir.is_link("mods"): issue = tr("Invalid mods directory."); return issue
	var found := []; var by_id := {}; var order: Array = conf.order.duplicate()
	if root_dir.dir_exists("mods"):
		var dir := DirAccess.open(ROOT)
		if not dir: issue = tr("Cannot read mods directory."); return issue
		for folder: String in dir.get_directories():
			var row := _scan(folder); found.append(row)
			if row.id.is_empty(): continue
			if by_id.has(row.id):
				row.error = "Duplicate mod ID: %s"; row.detail = row.id
				by_id[row.id].error = row.error; by_id[row.id].detail = row.id
			else: by_id[row.id] = row
			if row.id not in order: order.append(row.id)
	issue = _apply(found,order,conf.active,false)
	return issue


static func _build(found: Array, order: Array, enabled: Array) -> Dictionary:
	var result := {"entries":[],"items":{},"refs":{},"max":{}}
	for id: String in order:
		if id not in enabled: continue
		for row: Dictionary in found:
			if row.id != id or not row.error.is_empty(): continue
			for source: Dictionary in row.entries:
				var e := source.duplicate(); var cat: String = e.category
				if e.mode == "add":
					e.target_id = int(result.max.get(cat,Refs.MAXIMUM[cat]))+1; result.max[cat] = e.target_id
				result.items.get_or_add(cat,{})[e.target_id] = e; result.refs[e.ref] = e
				var wire := e.duplicate(); wire.erase("files"); wire.erase("folder"); wire.erase("crops"); result.entries.append(wire)
	return result


static func _install(target: RefCounted, cat: Dictionary, state: Dictionary) -> String:
	var reply: Dictionary = target.call(&"set_mod_catalog",cat.get("entries",[]))
	if not reply.ok: return str(reply.error)
	if not state.is_empty():
		reply = target.call(&"import_save_payload",state.slots)
		if not reply.ok: return str(reply.error)
		if not state.inventory.is_empty(): target.set_meta(INVENTORY,state.inventory)
	return ""


func _apply(found: Array, order: Array, enabled: Array, persist: bool) -> String:
	var next := _build(found,order,enabled); var updates := []
	if next.entries.size() > 16_384: return tr("Too many active mod entries (limit: 16384).")
	for key: int in _bound.keys():
		var target: RefCounted = _bound[key].get_ref()
		if not target: _bound.erase(key); continue
		var before := {}; var after := {}
		if target.has_method(&"export_save_payload") and not catalog.get("max",{}).is_empty():
			var saved: Dictionary = target.call(&"export_save_payload")
			if not saved.ok: return str(saved.error)
			before = {"slots":saved.payload,"inventory":target.get_meta(INVENTORY,{})}
			var packed := Refs.pack(before.slots,before.inventory,catalog)
			if not packed.mod_refs.is_empty():
				after = Refs.unpack(packed.slots,packed.inventory,packed.mod_refs,next)
				if after.has("error"): return str(after.error)
		updates.append([target,before,after])
	var applied := 0; var err := ""
	for u: Array in updates:
		applied += 1
		err = _install(u[0],next,u[2])
		if not err.is_empty(): break
	if err.is_empty() and persist:
		var text := JSON.stringify({"version":1,"order":order,"active":enabled})
		if IOS.enabled and Media.Files.revision(CONFIG,MANIFEST_LIMIT) != config_revision: err = tr("Invalid mod settings.")
		else: err = Store.write_text(CONFIG,text)
		if IOS.enabled and err.is_empty(): config_revision = text.sha256_text()
	if not err.is_empty():
		for i in range(applied-1,-1,-1):
			var undo := _install(updates[i][0],catalog,updates[i][1])
			if not undo.is_empty(): err += " / "+undo
		return err
	if IOS.enabled: generation += 1
	catalog = next; _detected = found; _order = order; _enabled = enabled; _cache.clear(); catalog_changed.emit()
	return ""


func bind_native(target: RefCounted) -> String:
	if not target: return tr("Missing native mod target.")
	if not target.has_method(&"set_mod_catalog"): return "" if catalog.get("entries",[]).is_empty() else tr("Update the native library to use mods.")
	var key := target.get_instance_id()
	if _bound.has(key) and _bound[key].get_ref() == target: return ""
	for id: int in _bound.keys():
		if not _bound[id].get_ref(): _bound.erase(id)
	var err := _install(target,catalog,{})
	if err.is_empty(): _bound[key] = weakref(target)
	return err


func rows() -> Array:
	var result := []
	for r: Dictionary in _detected:
		var row := r.duplicate(); row.erase("entries"); row.active = row.error.is_empty() and row.id in _enabled
		if not row.error.is_empty():
			row.error = tr(row.error)
			if row.has("detail"): row.error = row.error % row.detail
			if row.has("ordinal"): row.error = "#%d: %s" % [row.ordinal,row.error]
		result.append(row)
	result.sort_custom(func(a,b): return (_order.find(a.id) if not a.id.is_empty() else _order.size()) < (_order.find(b.id) if not b.id.is_empty() else _order.size()))
	return result


func set_active(id: String, on: bool) -> String:
	if not issue.is_empty(): return issue
	if not _detected.any(func(r): return r.id == id and r.error.is_empty()): return tr("Mod not available.")
	var active := _enabled.duplicate(); active.erase(id)
	if on: active.append(id)
	return _apply(_detected,_order,active,true)


func move_mod(id: String, delta: int) -> String:
	if not issue.is_empty(): return issue
	var visible := rows().filter(func(r): return not r.id.is_empty() and r.error.is_empty()).map(func(r): return r.id)
	var i := visible.find(id)
	if delta not in [-1,1] or i < 0 or i+delta < 0 or i+delta >= visible.size(): return tr("Cannot move mod.")
	var next := _order.duplicate(); var a := next.find(id); var b := next.find(visible[i+delta]); next[a] = next[b]; next[b] = id
	return _apply(_detected,next,_enabled,true)


func open_folder() -> String:
	var root_dir := DirAccess.open("user://")
	if not root_dir or root_dir.is_link("mods"): return tr("Invalid mods directory.")
	var err := DirAccess.make_dir_recursive_absolute(ROOT)
	if err == OK and not IOS.enabled: err = OS.shell_open(ProjectSettings.globalize_path(ROOT))
	return "" if err == OK else error_string(err)


func entry(category: String, n: int) -> Dictionary: return catalog.get("items",{}).get(category,{}).get(n,{})
func effective_max(category: String, vanilla: int) -> int: return maxi(vanilla,catalog.get("max",{}).get(category,vanilla))
func category_for_field(index: int) -> String: return Refs.FIELDS.get(index,"")
func has_thumbnail(ref_id: String) -> bool: return catalog.get("refs",{}).get(ref_id,{}).get("files",{}).has("thumbnail")


func image_job(resource: String) -> Dictionary:
	var e: Dictionary = catalog.get("refs",{}).get(resource.get_slice("/",0),{}); var channel := resource.get_slice("/",1)
	if resource.count("/") != 1 or not e.get("files",{}).has(channel) or not _png_path(e.files[channel]): return {}
	var safe := _file(e.folder,e.files[channel])
	if safe.is_empty(): return {}
	var job := {"path":safe if IOS.enabled else ProjectSettings.globalize_path(safe)}
	if IOS.enabled: job.generation = generation
	if e.crops.has(channel): job.crop = e.crops[channel]
	return job


func texture(resource: String) -> Texture2D:
	if _cache.has(resource):
		var existing: Texture2D = _cache[resource].get_ref()
		if existing: return existing
	var job := image_job(resource)
	if job.is_empty(): return null
	var img := _ios_image(job) if IOS.enabled else cropped_image(job)
	if not img: return null
	var cost := IOS.rgba(img.get_size(),img.has_mipmaps()) if IOS.enabled else 0
	if IOS.enabled and not IOS.reserve(cost*2): return null
	var tex := ImageTexture.create_from_image(img)
	if IOS.enabled:
		IOS.release(cost*2)
		if not tex or not IOS.admit(tex,cost): return null
	if _cache.size() >= CACHE_SIZE: _cache.erase(_cache.keys().front())
	_cache[resource] = weakref(tex)
	return tex
