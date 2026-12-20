extends RefCounted

const Bundle = preload("res://common/bundle.gd")
const Table = preload("res://customizer/control_table.gd")
const VIEW = preload("res://scenes/draw_list_view.tscn")


static func named(tree: Dictionary, id: int, frame: int, key: String) -> Dictionary:
	for p: Dictionary in Bundle.placements(tree, id, frame):
		if p.instanceName == key: return p
	return {}


static func rect(bundle, tree: Dictionary, frame: int, record: Array) -> Rect2:
	var xf := Transform2D.IDENTITY
	var parent := int(tree.root)
	var names := str(record[0]).split(".")
	var route: Array = record[1]
	for i in route.size():
		var found := false
		for p: Dictionary in Bundle.placements(tree, parent, frame if i == 0 else 1):
			if int(p.depth) != route[i][1] or int(p.symbolId) != route[i][0]: continue
			if i < names.size() and p.instanceName != names[i]: return Rect2()
			if p.get("visible") == false: return Rect2()
			if i + 1 == route.size(): return xf * bundle.hit_rect(tree, p)
			xf *= Bundle.placement_matrix(p)
			parent = int(p.symbolId)
			found = true
			break
		if not found: break
	return Rect2()


static func selector_symbols(tree: Dictionary, path: String) -> Array:
	var parents := [int(tree.get("root", 0))]
	for segment in path.split("."):
		var next := []
		for id: int in parents:
			for p: Dictionary in Bundle.placements(tree, id):
				if p.instanceName == segment and int(p.symbolId) not in next: next.append(int(p.symbolId))
		parents = next
	return parents


static func preview_bank(bundle, tree: Dictionary, index: int, actor: Dictionary) -> int:
	var candidates := []
	match index:
		10,11,12:
			var part: String = {10:"avatarx",11:"clubx",12:"titlex"}[index]
			var holder := named(tree, 28001, 108, part)
			if not holder.is_empty(): candidates = selector_symbols({"root":int(holder.symbolId), "layout":tree.layout}, part)
		-1:
			var pet := named(tree, 28001, 97, "petpicx")
			if not pet.is_empty(): candidates = [int(pet.symbolId)]
		-2:
			var obj := named(tree, 28001, 103, "objecta")
			if not obj.is_empty(): candidates = selector_symbols({"root":int(obj.symbolId), "layout":tree.layout}, "objectx")
		_:
			for path: String in Table.SELECTORS.get(index, []): candidates.append_array(selector_symbols(actor, path))
	# Algunos receptores homónimos o dependientes de la pose tienen sólo un estado.
	# Se usa un banco completo para la vista previa, sin cambiar el dominio del campo.
	var best := 0
	for id: int in candidates:
		if tree.frames.get(id, 0) > tree.frames.get(best, 0): best = id
	return best


static func selector_layout(bundle) -> Dictionary:
	if not bundle.has_method("tree_for") or not bundle.modules.get("character", {}).get("timelines", {}).has("actor"): return {}
	return bundle.tree_for("actor")


static func thumbnail(bundle, tree: Dictionary, parent: Control, bank: int, frame: int) -> void:
	if not bank or frame > tree.frames.get(bank, 0) or not bundle.has_method("clip_engine"): return
	var engine = bundle.clip_engine(tree)
	if engine == null: return
	var result: Dictionary = engine.compose_clip(bank, frame, [])
	if not result.ok: return
	var data = bundle.prepare_module("ui", result.draw_list)
	if not data.error.is_empty() or data.items.is_empty(): return
	var picture = VIEW.instantiate()
	parent.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_bottom = -16
	picture.origin_visible = false
	picture.home_masks = true
	picture.display(data)
	picture.view.render_target_update_mode = SubViewport.UPDATE_ONCE
