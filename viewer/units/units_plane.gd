extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Text = preload("res://units/spanish.gd")
const Cards = preload("res://units/card_cache.gd")
const Caption = preload("res://units/button_caption.gd")
const SIZE := Vector2(900,500)
const ORIGINS := {"backdrop":Vector2(449.05,298.95),"plate":Vector2(451.35,253.10),"pet_plate":Vector2.ZERO,
	"pets":Vector2(473.70,303.85),"grid":Vector2(205.50,222.45),"detail":Vector2(163.05,222.75),"party":Vector2(176.55,230.15),
	"options_header_plate":Vector2(712.70,36.80),"hint":Vector2(552.45,100.25),"pet_notice":Vector2(1123,167.20),
	"heading":Vector2(711.10,34.60),"pet_heading":Vector2(711.10,34.60),"navigation":Vector2(450.10,466.10),
	"top_bar":Vector2(8,6.50),"enhance":Vector2(1013.75,307.65),"illustration":Vector2(1129.65,269.70)}
const SHARED := {"backdrop":["arcade_menu",Bundle.ARCADE_MENU],"options_header_plate":["screens",Bundle.SCREENS],
	"top_bar":["ui",Bundle.UI_ROOTS],"navigation":["ui",Bundle.UI_ROOTS],"illustration":["combat_secret",Bundle.COMBAT_SECRET]}
signal action(key: String)
var skin := Clips.new()
var cards := Cards.new()
var hosts := {}
var frames := {}
var poses := {}
var hits := {}
var targets := Control.new()
var card_slots := {}
var issue := ""
var error_field: Clips.DrawView.TextLeaf


func _ready() -> void:
	size = SIZE; clip_contents = true; mouse_filter = MOUSE_FILTER_IGNORE
	for role: String in ORIGINS:
		var host := Control.new(); host.name = role; host.mouse_filter = MOUSE_FILTER_IGNORE
		host.position = ORIGINS[role]; host.hide(); add_child(host); hosts[role] = host
	hosts.options_header_plate.scale = Vector2.ONE * (50925.0/65536.0)
	targets.mouse_filter = MOUSE_FILTER_IGNORE; targets.size = SIZE; add_child(targets)
	get_parent().resized.connect(fit); fit()


func fit() -> void:
	var available: Vector2 = get_parent().size
	scale = Vector2.ONE * minf(available.x/SIZE.x,available.y/SIZE.y); position = (available-SIZE*scale)/2


func reset() -> void:
	for host: Control in hosts.values(): host.hide()
	for b: Button in hits.values(): b.hide()
	if is_instance_valid(error_field): error_field.hide()
	issue = ""; queue_redraw()


func fault(message: String) -> void:
	if issue.is_empty(): issue = message
	queue_redraw()


func show_error(message: String) -> void:
	fault(message)
	var b := skin.bundle
	if b.texts == null or not b.texts.entries.has(29087): return
	if is_instance_valid(error_field): error_field.free()
	error_field = Clips.DrawView.TextLeaf.new(); add_child(error_field)
	var row: Dictionary = b.texts.entries[29087].duplicate(false); row.bounds = [-410,-2,410,85]; row.multiline=true; row.word_wrap=true
	error_field.configure(row,{"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":450,"ty":86},"font_height":22,"text_value":message},b.fonts,"heading",true)


func _draw() -> void:
	# No bundle/font or DLL: report the actual failure without creating mock game chrome.
	if not issue.is_empty() and not is_instance_valid(error_field): draw_multiline_string(ThemeDB.fallback_font,Vector2(20,86),issue,HORIZONTAL_ALIGNMENT_CENTER,860,19,-1,Color.WHITE)


func tree(role: String) -> Dictionary:
	if SHARED.has(role): return skin.bundle.audited_tree(SHARED[role][0],role,SHARED[role][1])
	return skin.bundle.units_tree(role)


# A numeric component identifies an anonymous placement by depth, not symbol ID.
static func address(doc: Dictionary, frame: int, text: String, overrides: Array) -> Dictionary:
	var id := int(doc.root); var xf := Transform2D.IDENTITY; var path := []
	for part in text.split(".",false):
		var found := false
		for p: Dictionary in Bundle.placements(doc,id,frame):
			if (int(p.depth) != part.to_int() if part.is_valid_int() else p.instanceName != part): continue
			xf *= Bundle.placement_matrix(p); id = int(p.symbolId); path.append(int(p.depth)); frame = 1
			for override: Dictionary in overrides:
				if override.path == path: frame = int(override.frame); break
			found = true; break
		if not found: return {}
	return {"id":id,"frame":frame,"xf":xf,"path":path}


func layer(role: String, frame := 1, states := {}, fields := {}, styles := {}, split_cards := false) -> void:
	var doc := tree(role)
	if doc.is_empty(): fault(Text.text("Missing Units resource: %s")%role); return
	var overrides := []
	for name_path: String in states:
		var child := address(doc,frame,name_path,overrides)
		if not child.is_empty() and int(states[name_path])>=1 and int(states[name_path])<=int(doc.frames.get(child.id,0)):
			overrides.append({"path":child.path,"frame":int(states[name_path])})
	var extra := {}
	for key: String in fields.keys():
		if Array(key.split(".")).any(func(part): return part.is_valid_int()): extra[key] = fields[key]; fields.erase(key)
	var decorate := finish_batch.bind(doc,frame,overrides,extra,split_cards) if split_cards or not extra.is_empty() else Callable()
	var host: Control = hosts[role]; var module: String = SHARED[role][0] if SHARED.has(role) else "units"
	frames[role] = frame; poses[role] = overrides
	if not skin.screen_layer(host,role,frame,overrides,fields,module,0,styles,decorate,[extra,split_cards]):
		fault(str(skin.issues.get(role,role))); return
	if role=="enhance": localize_buttons(skin.views[host])
	host.show()


func localize_buttons(view: Clips.DrawView) -> void:
	var es := TranslationServer.get_locale()=="es"
	for i in view.batch.items.size():
		var cmd: Dictionary=view.batch.items[i]; var id:=int(cmd.symbol_id)
		if not Caption.FACES.has(id): continue
		var sprite:=view.sprites[i]; var caption:=sprite.get_node_or_null("Caption") as Caption
		if caption==null:
			if not es: continue
			caption=Caption.new(); caption.name="Caption"; caption.configure(id,sprite,skin.bundle.fonts,view.batch.density(view.batch.assets[str(id)])); sprite.add_child(caption); view.invalidate()
		var visible_ink: bool = es and (cmd.color_transform.multipliers[3]>0 or cmd.color_transform.offsets[3]>0)
		if caption.visible!=visible_ink: caption.visible=visible_ink; view.invalidate()


func finish_batch(data: Bundle.DrawData, doc: Dictionary, frame: int, overrides: Array, extra: Dictionary, split_cards: bool) -> String:
	var fields := {}
	for key: String in extra:
		var field := address(doc,frame,key,overrides)
		if not field.is_empty(): fields.get_or_add(field.id,[]).append([field.xf,{"text_value":str(extra[key])}])
	Clips.apply_leaf_colors(data,fields)
	if split_cards:
		# 28728s are the leading contiguous placements, before all badges, selectors and stats.
		# Ask the compositor for their empty-base pose and remove those exact leaf instances.
		var omit := {}
		for p: Dictionary in Bundle.placements(doc,doc.root,frame):
			if int(p.symbolId) != 28728: break
			skin.style_leaves(omit,doc,28728,5,Bundle.placement_matrix(p),[int(p.depth)],overrides,{})
		data.items = data.items.filter(func(cmd):
			var xf := Bundle.placement_matrix(cmd)
			return not omit.get(int(cmd.symbol_id),[]).any(func(pair): return xf.is_equal_approx(pair[0])))
	return ""


func card(role: String, key: String, id: int, owned: bool, element: int, level: int) -> void:
	var doc := tree(role); var host: Control = hosts[role]; var slot: Control = card_slots.get(key)
	if slot == null:
		var child := address(doc,1,key,[]); var placement := Node2D.new(); placement.transform = child.xf
		host.add_child(placement); host.move_child(placement,0); slot = Control.new(); slot.mouse_filter = MOUSE_FILTER_IGNORE
		placement.add_child(slot); card_slots[key] = slot
	if not cards.paint(skin,slot,doc,id,owned,element,level): fault(str(skin.issues.get("cards",key)))


func pet_plate() -> void:
	var host: Control = hosts.pet_plate
	if host.get_child_count() == 0:
		var id := int(skin.bundle.modules.units.leaf_roots.pet_plate)
		var tex := skin.bundle.scene_leaf("units",{"leaves":[id]},id)
		if tex == null: fault(Text.text("Missing Units resource: %s")%"pet_plate"); return
		var index: Bundle.DrawData = skin.bundle.indices[skin.bundle.modules.units.leaf_assets]
		var img := Sprite2D.new(); img.centered = false; img.texture = tex; img.transform = index.leaf_transform(str(id))
		var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		img.material = mat; img.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; host.add_child(img)
	host.show()


func hit(key: String, role: String, path: String, caption: String) -> void:
	var doc := tree(role); var child := address(doc,frames[role],path,poses[role]); var module: String = SHARED[role][0] if SHARED.has(role) else "units"
	if child.is_empty(): fault(Text.text("Missing Units resource: %s")%(role+"."+path)); return
	var local := skin.bundle.hit_rect(doc,{"symbolId":child.id,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}},child.frame,[],module)
	if not local.has_area(): fault(Text.text("Missing Units resource: %s")%(role+"."+path)); return
	var xf: Transform2D = hosts[role].get_transform()*child.xf
	if not (xf*local).intersects(Rect2(Vector2.ZERO,SIZE)): return
	var b: Button = hits.get(key)
	if b == null:
		var registration := Node2D.new(); targets.add_child(registration)
		b = Button.new(); b.name = key; Clips.hitbox(b); b.focus_mode = Control.FOCUS_NONE
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.pressed.connect(func(): action.emit(key)); registration.add_child(b); hits[key] = b
	b.get_parent().transform = xf; targets.move_child(b.get_parent(),-1)
	b.position = local.position; b.size = local.size; b.accessibility_name = caption; b.show()


func _exit_tree() -> void:
	cards.entries.clear(); skin.clear()
