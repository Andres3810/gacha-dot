extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Grid = preload("res://gacha/result_grid.gd")
const SIZE := Vector2(900,500)
const ORIGINS := {"backdrop":Vector2(449.05,298.95),"preview":Vector2(123.9,310.45),
	"materials":Vector2(-220,293.05),"banner":Vector2(569.75,234.55),"pages":Vector2(794.6,251.25),
	"options_header_plate":Vector2(712.7,36.8),"heading":Vector2(711.1,35.3),"navigation":Vector2(450.1,466.1),
	"top_bar":Vector2(8,6.5),"rates":Vector2(1000.45,267.25),"retry_plate":Vector2.ZERO,"pull_plate":Vector2.ZERO,
	"results":Vector2(19.25,234.15),"result_actions":Vector2(448.85,457.5),"result_heading":Vector2(450,18),
	"speed":Vector2(1123.3,231.6),"chat":Vector2(1128.05,-21.85),"invocation":Vector2(1065.1,448.15),
	"unit_reveal":Vector2(1169.85,393.95),"skip":Vector2(846.2,25.15),"insufficient":Vector2(1119.5,310.8)}
const SHARED := {"backdrop":["arcade_menu",Bundle.ARCADE_MENU],"options_header_plate":["screens",Bundle.SCREENS],
	"navigation":["ui",Bundle.UI_ROOTS],"top_bar":["ui",Bundle.UI_ROOTS]}
signal action(key: String)
var skin := Clips.new()
var hosts := {}
var hits := {}
var frames := {}
var poses := {}
var grid := Grid.new()
var targets := Control.new()
var status := Label.new()
var issue := ""
var error_field: Clips.DrawView.TextLeaf


func _ready() -> void:
	size = SIZE; clip_contents = true; mouse_filter = MOUSE_FILTER_IGNORE
	for role: String in ORIGINS:
		var host := Control.new(); host.name = role; host.mouse_filter = MOUSE_FILTER_IGNORE
		host.position = ORIGINS[role]; host.hide(); add_child(host); hosts[role] = host
		if role == "options_header_plate": host.scale = Vector2.ONE*(50925.0/65536.0)
	hosts.results.add_child(grid)
	targets.name = "Targets"; targets.size = SIZE; targets.mouse_filter = MOUSE_FILTER_IGNORE; add_child(targets)
	status.name = "Issue"; status.hide(); status.mouse_filter = MOUSE_FILTER_IGNORE; status.position = Vector2(80,62)
	status.size = Vector2(740,48); status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; Clips.caption(status,true); add_child(status)
	get_parent().resized.connect(fit); fit()


func fit() -> void:
	var window: Vector2 = get_parent().size
	scale = Vector2.ONE*minf(window.x/SIZE.x,window.y/SIZE.y); position = (window-SIZE*scale)/2


func reset() -> void:
	for node: Control in hosts.values(): node.hide()
	clear_hits(); status.hide()
	if error_field != null: error_field.hide()


func dispose(role: String) -> void:
	skin.release_view(hosts[role]); frames.erase(role); poses.erase(role)


const PlayerMessage = preload("res://common/player_message.gd")

func problem(message: String) -> void:
	issue = message; status.text = message; status.show()


func transaction_error(message: String) -> void:
	if skin.bundle.texts == null or not skin.bundle.texts.entries.has(29977): problem(message); return
	if error_field != null: error_field.free()
	error_field = Clips.DrawView.TextLeaf.new(); add_child(error_field)
	var field: Dictionary = skin.bundle.texts.entries[29977].duplicate(false)
	field.bounds = [-345,-2,345,36]; field.color = [255,232,188,255]
	error_field.configure(field,{"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":450,"ty":63},"text_value":message,"font_height":22},skin.bundle.fonts,"heading",true)
	for label: Label in error_field.find_children("*","Label",true,false): Clips.caption(label,true)


func tree(role: String) -> Dictionary:
	if SHARED.has(role): return skin.bundle.audited_tree(SHARED[role][0],role,SHARED[role][1])
	return skin.bundle.gacha_tree(role)


func layer(role: String, frame := 1, states := {}, fields := {}, styles := {}, decorate := Callable(), revision := []) -> void:
	var doc := tree(role)
	if doc.is_empty(): return
	var overrides := []
	for address: String in states:
		var child := Clips.resolve_address(doc,frame,address,overrides)
		if not child.is_empty() and states[address] > 0 and states[address] <= doc.frames.get(child.id,0):
			overrides.append({"path":child.path,"frame":int(states[address])})
	var module: String = SHARED[role][0] if SHARED.has(role) else "gacha"
	var host: Control = hosts[role]; frames[role] = frame; poses[role] = overrides
	if skin.screen_layer(host,role,frame,overrides,fields,module,0,styles,decorate,revision): host.show()
	else: problem(PlayerMessage.problem(str(skin.issues.get(role,role)),"Some artwork is unavailable."))


func plate(role: String) -> void:
	var host: Control = hosts[role]
	if host.get_child_count() == 0:
		var id := int(Bundle.GACHA_LEAVES[role]); var index: Bundle.DrawData = skin.bundle.indices[skin.bundle.modules.gacha.leaf_assets]
		var texture := skin.bundle.scene_leaf("gacha",{"leaves":[id]},id)
		if texture == null: problem(PlayerMessage.problem(skin.bundle.error,"Some artwork is unavailable.")); return
		var image := Sprite2D.new(); image.centered = false; image.texture = texture; image.transform = index.leaf_transform(str(id))
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var ink := CanvasItemMaterial.new(); ink.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA; image.material = ink; host.add_child(image)
	host.show()


func clear_hits() -> void:
	for b: Button in hits.values(): b.hide()


func hit(key: String, role: String, address: String, caption: String) -> void:
	var doc := tree(role); var parts := address.split("."); var prefix := ".".join(parts.slice(0,-1))
	var frame: int = frames.get(role,1); var overrides: Array = poses.get(role,[])
	var parent := {"id":doc.get("root",0),"frame":frame,"xf":Transform2D.IDENTITY} if prefix.is_empty() else Clips.resolve_address(doc,frame,prefix,overrides)
	if parent.is_empty(): return
	var last := str(parts[-1]); var module: String = SHARED[role][0] if SHARED.has(role) else "gacha"
	for p: Dictionary in Bundle.placements(doc,parent.id,parent.frame):
		if p.instanceName != last and (not last.is_valid_int() or int(p.depth) != last.to_int()): continue
		var rect: Rect2 = hosts[role].get_transform()*parent.xf*skin.bundle.hit_rect(doc,p,1,[],module)
		button(key,rect,caption); return


func button(key: String, box: Rect2, caption: String, fallback := false) -> void:
	box = box.intersection(Rect2(Vector2.ZERO,SIZE))
	if not box.has_area(): return
	var b: Button = hits.get(key)
	if b == null:
		b = Button.new(); b.name = key; b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if not fallback: Clips.hitbox(b)
		b.pressed.connect(func(): action.emit(key)); targets.add_child(b); hits[key] = b
	if fallback: b.text = caption
	b.position = box.position; b.size = box.size; b.accessibility_name = caption; b.show()
	targets.move_child(b,-1)


func _exit_tree() -> void:
	skin.clear()
