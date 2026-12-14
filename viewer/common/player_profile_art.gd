extends Control

const Bundle = preload("res://common/bundle.gd")
const Clips = preload("res://common/ui_clips.gd")
const Numbers = preload("res://common/number_format.gd")
const STAGE := Rect2(0,0,900,500)
const SELECTORS := {"avatars":[25546,"avatarId"], "titlex":[25525,"titleId"], "clubx":[26468,"clubId"]}
const NAMES := {"name":"Player name", "title":"Title", "bio":"Bio"}
const INPUTS := {"name":"namex", "bio":"bio"}

var bundle: Bundle
var tree := {}
var host: Control
var view: Clips.DrawView
var members := {}
var buttons := {}
var painted := {}
var fields: Dictionary
var bar: Sprite2D
var bar_matrix := Transform2D.IDENTITY
var bar_leaf := Transform2D.IDENTITY


func mount(source: Bundle, active_fields: Dictionary, registration: Vector2) -> bool:
	bundle = source
	tree = bundle.ui_tree("player_profile")
	if tree.get("frames",{}).get(28729,0) < 2: return false
	fields = active_fields
	var overrides := []
	for p: Dictionary in Bundle.placements(tree,28729,2):
		if p.visible == false or not p.instanceName is String: continue
		var key: String = p.instanceName
		members[key] = p
		var id := int(p.symbolId)
		if SELECTORS.has(key) and id == SELECTORS[key][0] and tree.frames.has(id):
			var frame := clampi(fields.get(SELECTORS[key][1],1),1,tree.frames[id])
			overrides.append({"path":[int(p.depth)],"frame":frame})
		elif id == 28728 and key.begins_with("unitx") and tree.frames.get(id,0) >= 5:
			# No persistent party roster: never present frame 1 as a player's unit.
			overrides.append({"path":[int(p.depth)],"frame":5})
	if not members.has_all(["avatars","namex","closebt"]): return false
	var data := Clips.new()
	data.bind(bundle)
	var batch := data.compose("ui",tree,2,overrides)
	if not batch.error.is_empty(): return false
	batch.text_role = "player_profile"
	for cmd: Dictionary in batch.items:
		if bundle.texts != null and bundle.texts.entries.get(int(cmd.symbol_id),{}).get("tag") == "DefineEditText": cmd.text_value = ""
	host = Control.new(); host.name = "Registered"; host.position = registration; host.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(host)
	view = Clips.VIEW.instantiate(); view.name = "Clip"
	host.add_child(view)
	view.home_masks = true
	view.display(batch)
	if not view.has_bounds or not view.bounds.intersects(Rect2(-registration,STAGE.size)):
		host.free(); view = null
		return false
	view.position = -registration; view.size = STAGE.size
	view.shared_bounds = Rect2(-registration,STAGE.size); view.fit()
	var targets := {}
	for key: String in members:
		var p: Dictionary = members[key]
		var xf := Bundle.placement_matrix(p)
		targets[key] = [int(p.symbolId),xf]
		if key == "profilex":
			for q: Dictionary in Bundle.placements(tree,int(p.symbolId)):
				if q.instanceName == "textx": targets["bio"] = [int(q.symbolId),xf * Bundle.placement_matrix(q)]
		elif key == "xpbar":
			for q: Dictionary in Bundle.placements(tree,int(p.symbolId)):
				if q.symbolId == 25538:
					targets["fill"] = [25538, xf * Bundle.placement_matrix(q)]
					bar_matrix = xf
					bar_leaf = Bundle.placement_matrix(q) * batch.leaf_transform("25538") if batch.assets.has("25538") else Transform2D.IDENTITY
	for i in view.sprites.size():
		var sprite := view.sprites[i]
		if sprite == null: continue
		var cmd: Dictionary = batch.items[i]
		var id := int(cmd.symbol_id)
		for key: String in targets:
			if targets[key][0] != id or not targets[key][1].is_equal_approx(Bundle.placement_matrix(cmd)): continue
			if key == "fill": bar = sprite
			elif sprite is Clips.DrawView.TextLeaf and sprite.row.tag == "DefineEditText": painted[key] = i
			break
	for key: String in INPUTS:
		var leaf := field_leaf(key)
		if leaf != null:
			var area := host.get_transform() * leaf.transform * Rect2(Vector2.ZERO,leaf.box.size)
			if STAGE.encloses(area): button_at(key,NAMES[key],area)
	var close_rect := host.get_transform() * bundle.hit_rect(tree,members.closebt)
	if not close_rect.has_area() or not STAGE.encloses(close_rect): return false
	button_at("dismiss","Close",close_rect)
	return true


func field_leaf(key: String) -> Clips.DrawView.TextLeaf:
	return view.sprites[painted[INPUTS[key]]] if painted.has(INPUTS[key]) else null


func button_at(key: String, title: String, area: Rect2) -> void:
	var b := Button.new(); Clips.hitbox(b); b.name = key; b.position = area.position; b.size = area.size
	b.accessibility_name = tr(title)
	buttons[key] = b; add_child(b)


func set_values(values: Dictionary) -> void:
	for key: String in values:
		if painted.has(key):
			var i: int = painted[key]
			var cmd: Dictionary = view.batch.items[i]
			if cmd.text_value == values[key]: continue
			cmd.text_value = values[key]
			# Only rebuild the changed text leaf, preserving z order, mask policy and the artwork.
			var old := view.sprites[i]; var index := old.get_index(); old.free()
			var sprite := view.make_sprite(cmd); view.layers.add_child(sprite); view.layers.move_child(sprite,index)
			sprite.visibility_changed.connect(view.invalidate)
			view.sprites[i] = sprite; view.update_item(i)


static func grouped(n: int) -> String:
	return Numbers.grouped(n)


func update_profile(draft: Dictionary, progress: Dictionary, locked: bool) -> void:
	var vals := {"namex":draft.name, "bio":draft.bio, "levelx":"—", "xpx":"—", "gemsx":"—", "goldx":"—", "ticketsx":"—", "bitsx":"—"}
	var units: Array = bundle.combat_data.get("units",[])
	var favorite := int(fields.get("avatarId",0)) - 1
	if favorite >= 0 and favorite < units.size(): vals.favnamex = units[favorite].label
	for key: String in ["enh1","enh2","enh3","ski1","ski2","ski3","awa1","awa2","awa3"]: vals[key] = "—"
	if not progress.is_empty():
		vals.levelx = tr("Level %d") % progress.level
		vals.xpx = tr("Maximum level") if progress.level >= 200 else "XP %s/%s" % [grouped(progress.account_xp-progress.xphigh),grouped(progress.xpneed)]
		for key: String in ["gems","gold","tickets","bits"]: vals[key+"x"] = grouped(progress[key])
	if bar != null:
		var xf := bar_matrix
		xf.x = xf.x.normalized() * clampf(progress.get("xp_ratio",0),0,1)
		bar.transform = xf * bar_leaf
		bar.visible = xf.x.length_squared() > 0
		view.invalidate()
	set_values(vals)
	for key: String in INPUTS:
		if buttons.has(key): buttons[key].disabled = locked; buttons[key].accessibility_name = tr(NAMES[key])
