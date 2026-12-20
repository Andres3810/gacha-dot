extends RefCounted

const DrawData = preload("res://scripts/draw_data.gd")
const TINT = preload("res://shaders/color_transform.gdshader")
const VIEW = preload("res://scenes/draw_list_view.tscn")
const DrawView = preload("res://scripts/stage.gd")

var batch := DrawData.new()
var folder := ""
var faces := {}
var back := 0
var bounds := Rect2()
var material := ShaderMaterial.new()
var status := "No card art: faces show their ID."
var engine: RefCounted
var clips := {}
var frames := {}


func load_assets(path: String) -> bool:
	var index := path.path_join("leaf-assets.json") if DirAccess.dir_exists_absolute(path) else path
	folder = index.get_base_dir()
	if not batch.load_index(index):
		status = batch.error
		return false
	var map_path := folder.path_join("memory-match-map.json")
	if not FileAccess.file_exists(map_path):
		status = tr("memory-match-map.json is missing: faces will show their ID.")
		return true
	var mapping := batch.read_object(map_path)
	if not batch.error.is_empty():
		status = batch.error
		return false
	if mapping.has("swfSha256") and (not mapping.swfSha256 is String or batch.leaf_hash == null or mapping.swfSha256.nocasecmp_to(batch.leaf_hash) != 0):
		status = tr("%s: swfSha256 does not match leaf-assets.") % map_path
		return false
	if mapping.has("clips"):
		if not load_clips(mapping):
			clips.clear()
			engine = null
			status = tr("Card art unavailable: %s Faces will show their ID.") % status
		return true
	if not mapping.get("faces") is Dictionary:
		status = tr("%s: a faces object was expected.") % map_path
		return false
	for frame: String in mapping.faces:
		var id: Variant = mapping.faces[frame]
		if not DrawData.valid_id(frame) or frame.to_int() > 276 or not is_leaf_id(id):
			status = tr("%s: invalid mapping for face %s.") % [map_path, frame]
			return false
		faces[frame.to_int()] = int(id)
	if mapping.has("back"):
		if not is_leaf_id(mapping.back):
			status = tr("%s: back must be the CharacterID of a leaf.") % map_path
			return false
		back = int(mapping.back)
	# Un encuadre común conserva el registro entre caras y dorso, también a 2x.
	for id: int in faces.values() + [back]:
		var key := str(id)
		if batch.assets.has(key):
			var entry: Dictionary = batch.assets[key]
			var box := Rect2(entry.offset_x, entry.offset_y, ceilf(entry.width), ceilf(entry.height))
			bounds = bounds.merge(box) if bounds.has_area() else box
	material.shader = TINT
	status = tr("Local map: %d faces. Missing leaves show their ID.") % faces.size()
	return true


static func is_leaf_id(value: Variant) -> bool:
	return DrawData.integer(value) and value >= 1 and value <= 65535


func show_card(button: Button, card: Dictionary) -> void:
	var sprite: Sprite2D = button.get_child(0)
	if not clips.is_empty():
		sprite.texture = null
		show_clip(button, card)
		return
	var old_view := button.get_node_or_null("DrawListView")
	if old_view != null:
		old_view.free()
	var id: int = faces.get(card.display_id, 0) if card.revealed else back
	var key := str(id)
	sprite.texture = batch.direct_leaf(folder, key) if id != 0 else null
	if sprite.texture == null:
		button.text = str(card.display_id) if card.revealed else "?"
		button.accessibility_description = preload("res://common/player_message.gd").problem(batch.missing.get(key, batch.unsupported.get(key, "")),"Some artwork is unavailable.")
		return
	button.text = ""
	button.accessibility_description = ""
	var room := button.size - Vector2(8, 8)
	var zoom := minf(room.x / bounds.size.x, room.y / bounds.size.y)
	var origin := button.size * 0.5 - bounds.get_center() * zoom
	sprite.material = material
	sprite.transform = Transform2D(0.0, Vector2.ONE * zoom, 0.0, origin) * batch.leaf_transform(key)


func parse_recipes(mapping: Dictionary) -> bool:
	var recipes: Variant = mapping.get("clips")
	if not recipes is Dictionary or recipes.size() != 2 or mapping.has("faces") or mapping.has("back"):
		status = tr("clips needs back and front recipes, without a leaf map.")
		return false
	for side: String in ["back", "front"]:
		var recipe: Variant = recipes.get(side)
		if not recipe is Dictionary or not is_leaf_id(recipe.get("root")):
			status = tr("clips.%s.root must be a timeline ID.") % side
			return false
		var path: Variant = recipe.get("face_depth_path", [])
		if not path is Array or not path.all(is_leaf_id) or (recipe.has("face_depth_path") and path.is_empty()):
			status = tr("clips.%s.face_depth_path must be a non-empty path of depths 1..65535.") % side
			return false
		var fixed: bool = recipe.has("frame")
		if (fixed and not is_leaf_id(recipe.frame)) or (side == "back" and not fixed) or (not path.is_empty() and not fixed):
			status = tr("clips.%s needs a physical frame 1..65535 for a cover or an override.") % side
			return false
		for field in recipe:
			if field not in ["root", "frame", "face_depth_path"]:
				status = tr("clips.%s: unknown field %s.") % [side, field]
				return false
		clips[side] = {"root": int(recipe.root), "frame": int(recipe.get("frame", 0)), "path": path.map(func(d): return int(d))}
	return true


func load_clips(mapping: Dictionary) -> bool:
	if not parse_recipes(mapping):
		return false
	var name: Variant = mapping.get("timelines", "timelines-v2.json")
	var directory := DirAccess.open(folder if not folder.is_empty() else ".")
	if directory == null or not name is String or not RegEx.create_from_string(r"\A[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.json\z").search(name) or directory.is_link(name):
		status = tr("timelines must be a JSON file next to the index, without links.")
		return false
	if not ClassDB.can_instantiate(&"CharaEngine"):
		status = tr("Could not load the game engine for the card art.")
		return false
	engine = ClassDB.instantiate(&"CharaEngine")
	var loaded: Dictionary = engine.call(&"load_timelines", folder.path_join(name))
	if not loaded.ok:
		status = loaded.error
		return false
	status = tr("Card art: backs and faces from the local batch.")
	return true


func compose_frame(recipe: Dictionary, face: int) -> DrawData:
	var data := DrawData.new()
	var overrides := [] if recipe.path.is_empty() else [{"path": recipe.path, "frame": face}]
	var requested: int = recipe.frame if recipe.frame else face
	var reply: Dictionary = engine.call(&"compose_clip", recipe.root, requested, overrides)
	if not reply.ok:
		data.error = reply.error
		return data
	var draw: Dictionary = reply.draw_list
	if not draw.warnings.is_empty():
		data.error = "; ".join(draw.warnings)
	elif draw.items.is_empty():
		data.error = tr("The frame has no visible leaves.")
	else:
		data.use_index(batch)
		if data.prepare_draw_list(folder, draw, true):
			if data.hash_mismatch:
				data.error = tr("swfSha256 differs between timelines and index.")
			else:
				data.error = DrawView.mask_limit(data)
	return data


func show_clip(button: Button, card: Dictionary) -> void:
	var side := "front" if card.revealed else "back"
	var recipe: Dictionary = clips[side]
	var face: int = card.display_id if recipe.frame == 0 or not recipe.path.is_empty() else 0
	var key := "%s:%d" % [side, face]
	var data: DrawData = frames.get(key)
	if not data:
		data = compose_frame(recipe, face)
		if not DrawData.IOS.enabled: frames[key] = data
		elif data.error.is_empty(): DrawData.IOS.cache(self,"frames",key,data,"memory",16)
	var view: DrawView = button.get_node_or_null("DrawListView")
	if not data.error.is_empty():
		if view != null:
			view.hide()
		button.text = str(card.display_id) if card.revealed else "?"
		button.accessibility_description = preload("res://common/player_message.gd").problem("%s · clip %d: %s" % [side, recipe.root, data.error],"Some artwork is unavailable.")
		return
	if view == null:
		view = VIEW.instantiate()
		button.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.show()
	if view.batch != data:
		view.display(data)
	button.text = ""
	button.accessibility_description = ""
