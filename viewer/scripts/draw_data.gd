extends RefCounted

const IOS = preload("res://common/ios_policy.gd")
const EMBEDDED := "res://embedded_data"
var index_id := 0

var error := ""
var warnings := PackedStringArray()
var hash_mismatch := false
var items: Array
var masks: Array
var parameters: Dictionary
var raster_scale := 1.0
var leaf_hash: Variant
var assets: Dictionary
var unsupported: Dictionary
var textures := {}
var mod_textures := {} # Owned by the prepared frame, never by a bundle index.
var missing := {}
var text_bank: RefCounted
var font_bank: RefCounted
var text_role := ""


func read_object(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		error = "%s: %s" % [path, error_string(FileAccess.get_open_error())]
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		error = "%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()]
	elif not json.data is Dictionary:
		error = tr("%s: a JSON object was expected.") % path
	else:
		return json.data
	return {}


static func T(message: String) -> String:
	return TranslationServer.translate(message)


static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func integer(value: Variant) -> bool:
	return number(value) and value == floor(value)


static func valid_id(key: String) -> bool:
	var n := key.to_int()
	return n > 0 and n <= 65535 and str(n) == key


func load_batch(folder: String, draw_path: String) -> bool:
	var draw := read_object(draw_path)
	if not error.is_empty():
		return false
	return load_draw_list(folder, draw)


func load_index(path: String, strict := false) -> bool:
	var manifest := read_object(path)
	if not error.is_empty():
		return false
	if not integer(manifest.get("schemaVersion")) or manifest.schemaVersion != 1:
		error = tr("leaf-assets with schemaVersion 1 is required.")
		return false
	if manifest.has("swfSha256") and not manifest.swfSha256 is String:
		error = tr("swfSha256 is not text.")
		return false
	leaf_hash = manifest.get("swfSha256")
	if not manifest.get("assets") is Dictionary or not manifest.get("unsupported") is Dictionary:
		error = tr("leaf-assets: the assets and unsupported objects were expected.")
		return false
	var scale_value: Variant = manifest.get("scale", 1.0)
	if not number(scale_value) or scale_value <= 0:
		error = tr("leaf-assets: scale must be a finite number greater than zero.")
		return false
	raster_scale = scale_value
	assets = manifest.assets
	unsupported = manifest.unsupported
	if strict and not manifest.keys().all(func(k): return k in ["schemaVersion", "swfSha256", "scale", "assets", "unsupported"]):
		error = tr("leaf-assets: unknown field.")
		return false
	var relative_image := RegEx.create_from_string(r"\A(?:[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*/)*[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.(?:png|webp)\z")
	for key: String in assets:
		var entry: Variant = assets[key]
		if not valid_id(key) or not entry is Dictionary or not entry.get("type") in ["shape", "bitmap"]:
			error = tr("leaf-assets: invalid definition for ID %s.") % key
			return false
		if strict and entry.size() != 6:
			error = tr("leaf-assets: invalid fields for ID %s.") % key
			return false
		if not entry.get("png") is String or not relative_image.search(entry.png):
			error = tr("leaf-assets: image path not allowed for ID %s.") % key
			return false
		for field in ["offset_x", "offset_y", "width", "height"]:
			if not number(entry.get(field)):
				error = tr("leaf-assets: invalid %s for ID %s.") % [field, key]
				return false
		if entry.width <= 0 or entry.height <= 0 or (entry.type == "bitmap" and (
				entry.offset_x != 0 or entry.offset_y != 0 or not integer(entry.width) or not integer(entry.height))):
			error = tr("leaf-assets: invalid local box for ID %s.") % key
			return false
	var tag := RegEx.create_from_string(r"\A[A-Za-z][A-Za-z0-9]*\z")
	for key: String in unsupported:
		if not valid_id(key) or assets.has(key) or not unsupported[key] is String or (strict and not tag.search(unsupported[key])):
			error = tr("leaf-assets: invalid unsupported entry for ID %s.") % key
			return false
	return true


func load_draw_list(folder: String, draw: Dictionary) -> bool:
	if not load_index(folder.path_join("leaf-assets.json")):
		return false
	return prepare_draw_list(folder, draw)


# A new frame owns its commands/diagnostics but shares one batch's validated index and PNGs.
func use_index(index) -> void:
	assets = index.assets
	unsupported = index.unsupported
	if IOS.enabled:
		index_id = index.index_id if index.index_id else index.get_instance_id()
		# A slice of an already prepared batch borrows the same immutable pins.
		textures = index.textures.duplicate()
	else: textures = index.textures
	mod_textures = index.mod_textures.duplicate()
	missing = index.missing
	leaf_hash = index.leaf_hash
	raster_scale = index.raster_scale


func prepare_draw_list(folder: String, draw: Dictionary, require_complete := false, mods: Node = null, preloaded_only := false) -> bool:
	if draw.get("schemaVersion") != 1:
		error = tr("A DrawList with schemaVersion 1 is required.")
		return false
	if not draw.get("items") is Array or not draw.get("masks") is Array or not draw.get("warnings") is Array or not draw.get("parameters") is Dictionary:
		error = tr("DrawList: invalid items, masks, warnings or parameters.")
		return false
	items = draw.items
	masks = draw.masks
	parameters = draw.parameters
	if not integer(parameters.get("pose")) or not integer(parameters.get("shirt")):
		error = tr("DrawList: parameters.pose and parameters.shirt must be integers.")
		return false
	if draw.get("draw_calls") != items.size():
		error = tr("DrawList: draw_calls does not match the number of items.")
		return false
	for warning in draw.warnings:
		if not warning is String:
			error = tr("DrawList: a warning is not text.")
			return false
		warnings.append(warning)
	if draw.has("swfSha256") and not draw.swfSha256 is String:
		error = tr("swfSha256 is not text.")
		return false
	if leaf_hash != null and draw.has("swfSha256"):
		hash_mismatch = leaf_hash.nocasecmp_to(draw.swfSha256) != 0
	var needed := {}
	if not validate_commands(items, "items", needed):
		return false
	for i in masks.size():
		if not masks[i] is Array:
			error = tr("masks[%d]: a group was expected.") % i
			return false
		if not validate_commands(masks[i], "masks[%d]" % i, needed):
			return false
	if IOS.enabled:
		for key in textures.keys():
			if not needed.has(key): textures.erase(key)
		for key in mod_textures.keys():
			if not needed.has(key): mod_textures.erase(key)
	for key: String in needed:
		if needed[key] == "mod":
			var tex: Texture2D = mod_textures.get(key) if preloaded_only else (mods.texture(key) if mods else null)
			if tex == null:
				error = tr("Mod image unavailable: %s") % key
				return false
			mod_textures[key] = tex
			continue
		if not textures.has(key) and not missing.has(key) and not unsupported.has(key):
			if preloaded_only:
				error = tr("Leaf %s: %s") % [key,tr("ID missing from the index")]
				return false
			load_leaf(folder, key)
			if IOS.enabled and not error.is_empty(): return false
		if require_complete and not textures.has(key):
			error = tr("Leaf %s: %s") % [key, missing.get(key, unsupported.get(key))]
			return false
	return true


func validate_commands(commands: Array, where: String, needed: Dictionary) -> bool:
	for i in commands.size():
		var cmd: Variant = commands[i]
		var at := "%s[%d]" % [where, i]
		if not cmd is Dictionary or cmd.get("z") != i or not integer(cmd.get("symbol_id")):
			error = tr("%s: invalid Z or symbol_id.") % at
			return false
		var modded: bool = cmd.has("mod_resource")
		if modded and (cmd.symbol_id != 0 or not cmd.mod_resource is String or not ":" in cmd.mod_resource or cmd.get("is_image") != true):
			error = tr("%s: invalid mod resource.") % at
			return false
		if not modded and not valid_id(str(int(cmd.symbol_id))):
			error = tr("%s: invalid Z or symbol_id.") % at
			return false
		if not cmd.get("is_image") is bool or cmd.get("visible") != true or not cmd.get("matrix") is Dictionary:
			error = tr("%s: invalid is_image, visible or matrix.") % at
			return false
		for field in ["a", "b", "c", "d", "tx", "ty"]:
			if not number(cmd.matrix.get(field)):
				error = tr("%s: matrix.%s needs a finite number.") % [at, field]
				return false
		for field in ["multipliers", "offsets"]:
			if not cmd.get("color_transform") is Dictionary or not cmd.color_transform.get(field) is Array or cmd.color_transform[field].size() != 4 or not cmd.color_transform[field].all(number):
				error = tr("%s: invalid RGBA in color_transform.%s.") % [at, field]
				return false
		if not cmd.get("masks") is Array:
			error = tr("%s: an array of masks was expected.") % at
			return false
		for index in cmd.masks:
			if not integer(index) or index < 0 or index >= masks.size():
				error = tr("%s: invalid mask index: %s.") % [at, index]
				return false
		needed[leaf_key(cmd)] = "mod" if modded else "bundle"
	return true


static func leaf_key(cmd: Dictionary) -> String:
	return cmd.mod_resource if cmd.has("mod_resource") else str(int(cmd.symbol_id))


func texture_for(cmd: Dictionary) -> Texture2D:
	return mod_textures.get(cmd.mod_resource) if cmd.has("mod_resource") else textures.get(str(int(cmd.symbol_id)))


func density(entry: Dictionary) -> float:
	return raster_scale if entry.type == "shape" else 1.0


func leaf_transform(key: String) -> Transform2D:
	if mod_textures.has(key): return Transform2D(0,-mod_textures[key].get_size()/2)
	var entry: Dictionary = assets[key]
	var local := Transform2D(0.0, Vector2(entry.offset_x, entry.offset_y))
	return local.scaled_local(Vector2.ONE / density(entry))


# El llamador ya validó la sintaxis relativa (PNG o JSON). No seguir enlaces intermedios.
static func apk_assets(folder: String) -> bool:
	if not (folder == EMBEDDED or folder.begins_with(EMBEDDED + "/")): return false
	return OS.has_feature("android") or (IOS.enabled and folder.simplify_path() == folder and not "\\" in folder)


static func check_file(folder: String, relative: String) -> String:
	if IOS.enabled and (relative.is_absolute_path() or "\\" in relative or ".." in relative.split("/") or (folder.begins_with(EMBEDDED) and not apk_assets(folder))):
		return T("Invalid asset path.")
	if apk_assets(folder):
		return "" if FileAccess.file_exists(folder.path_join(relative)) else T("File not found: ") + relative
	if IOS.enabled and folder.begins_with("user://") and not preload("res://common/ios_files.gd").safe(folder.path_join(relative)):
		return T("Links are not allowed: ") + relative
	var path := folder
	for segment in relative.split("/"):
		var parent := DirAccess.open(path)
		if not parent:
			return T("Folder is inaccessible: ") + relative
		if parent.is_link(segment):
			return T("Links are not allowed: ") + relative
		path = path.path_join(segment)
	return "" if FileAccess.file_exists(path) else T("File not found: ") + relative


func load_leaf(folder: String, key: String) -> void:
	if unsupported.has(key):
		return
	if not assets.has(key):
		missing[key] = tr("ID missing from the index")
		return
	var entry: Dictionary = assets[key]
	if IOS.enabled:
		var texture := ios_leaf(folder, key, entry)
		if texture: textures[key] = texture
		return
	var result := read_leaf_image(folder,entry,density(entry))
	if result.has("error"): missing[key] = result.error
	else: textures[key] = ImageTexture.create_from_image(result.image)


func direct_leaf(folder: String, key: String) -> Texture2D:
	if missing.has(key) or unsupported.has(key): return null
	if IOS.enabled and assets.has(key): return ios_leaf(folder, key, assets[key])
	if not textures.has(key): load_leaf(folder, key)
	return textures.get(key)


func ios_leaf(folder: String, key: String, entry: Dictionary) -> Texture2D:
	if error == IOS.PRESSURE: error = ""
	var d := density(entry)
	var identity := [index_id if index_id else get_instance_id(), folder, key, d]
	var texture := IOS.lookup(identity)
	if texture: return texture
	if entry.width * d > 16384 or entry.height * d > 16384:
		error = IOS.PRESSURE
		return null
	var cost := IOS.rgba(Vector2i(ceili(entry.width * d), ceili(entry.height * d)))
	var issue := check_file(folder, entry.png)
	if not issue.is_empty():
		missing[key] = issue
		return null
	var path := folder.path_join(entry.png)
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		missing[key] = tr("Unreadable image: %s") % entry.png
		return null
	var length := file.get_length()
	var scratch := cost * 2 + length
	if not IOS.make_room(cost) or not IOS.reserve(scratch):
		error = IOS.PRESSURE
		return null
	var bytes := file.get_buffer(length)
	file.close()
	var expected := Vector2i(ceili(entry.width * d),ceili(entry.height * d))
	# Check mutable Files content before allocating, using the same bytes as the decoder.
	if bytes.size() != length or (not apk_assets(folder) and load("res://common/custom_media.gd").dimensions(bytes,path.get_extension()) != expected):
		IOS.release(scratch)
		missing[key] = tr("Unreadable image: %s") % entry.png
		return null
	var result := decode_bytes(path, entry, d, bytes)
	if result.has("error"): missing[key] = result.error
	else:
		texture = ImageTexture.create_from_image(result.image)
		if texture and IOS.admit(texture, cost): IOS.remember(identity, texture)
		else:
			error = IOS.PRESSURE
			texture = null
	IOS.release(scratch)
	return texture


static func read_leaf_image(folder: String, entry: Dictionary, d: float) -> Dictionary:
	var issue := check_file(folder, entry.png)
	if not issue.is_empty(): return {"error":issue}
	return decode_leaf_image(folder.path_join(entry.png),entry,d)


static func decode_leaf_image(path: String, entry: Dictionary, d: float) -> Dictionary:
	return decode_bytes(path,entry,d,FileAccess.get_file_as_bytes(path))


static func decode_bytes(path: String, entry: Dictionary, d: float, bytes: PackedByteArray) -> Dictionary:
	var image := Image.new()
	if bytes.is_empty(): return {"error":T("Unreadable image: %s") % entry.png}
	var decoded := image.load_webp_from_buffer(bytes) if path.ends_with(".webp") else image.load_png_from_buffer(bytes)
	if decoded != OK or image.is_empty():
		return {"error":T("Unreadable image: %s") % entry.png}
	if image.get_width() != ceil(entry.width * d) or image.get_height() != ceil(entry.height * d):
		return {"error":T("Image size does not match the box at scale %s: %s") % [d, entry.png]}
	image.convert(Image.FORMAT_RGBA8)
	image.premultiply_alpha()
	var result := image.generate_mipmaps()
	return {"image":image} if result==OK else {"error":T("mipmaps of %s: %s") % [entry.png,error_string(result)]}
