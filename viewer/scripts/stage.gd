extends Control

const DrawData = preload("res://scripts/draw_data.gd")
const TINT = preload("res://shaders/color_transform.gdshader")
const TextLeaf = preload("res://scripts/swf_text.gd")
const TEXT_TINT = preload("res://shaders/text_color.gdshader")
const LIGHT := Color("dadce0")
const DARK := Color("25282d")

@export var inspector := false
var view: SubViewport
var layers: Node2D
var overlay: Control

var batch: DrawData
var sprites: Array[Sprite2D] = []
var enabled: Array[bool] = []
var mask_views := {}
var mask_issues := {}
var apply_masks := true
var leaf_filter := Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
var origin_visible := true
var background := 0
var selected := -1
var bounds := Rect2()
var has_bounds := false
var shared_bounds := Rect2()
var stretch_to_bounds := false
var home_masks := false
var view_center := Vector2.ZERO
var view_zoom := Vector2.ONE


func _ready() -> void:
	view = $Container/View
	layers = $Container/View/Layers
	overlay = $Overlay
	$Container.texture = view.get_texture()
	view.canvas_item_default_texture_filter = leaf_filter
	set_notify_transform(true)
	resized.connect(resize_target)
	if DrawData.IOS.enabled:
		visibility_changed.connect(resize_target)
		DrawData.IOS.watch(self)
	resize_target()
	if inspector:
		overlay.draw.connect(draw_overlay)
	else:
		overlay.hide()


func _notification(what: int) -> void:
	if view == null: return
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready(): resize_target()
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		invalidate()
		for vp: SubViewport in mask_views.values(): vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func invalidate() -> void:
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_ink(target: Sprite2D, key: StringName, value: Variant) -> void:
	if target.material.get_shader_parameter(key) == value: return
	target.material.set_shader_parameter(key,value)
	var surface := target.get_viewport() as SubViewport
	if surface != view: surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	invalidate()


func ios_trim() -> void:
	if is_inside_tree() and not is_visible_in_tree(): resize_target()


func ios_extent(pixels: Vector2i) -> Vector2i:
	var policy := DrawData.IOS
	var extent := pixels if is_visible_in_tree() else Vector2i(2,2)
	var count := 1 + mask_views.size()
	if not policy.targets.charge(view, policy.rgba(extent,false) * count, 160 * policy.MIB):
		policy.refusals += 1
		if not has_node("MemoryNotice"):
			var retry := Button.new()
			retry.name = "MemoryNotice"
			retry.text = tr(policy.PRESSURE)
			retry.pressed.connect(resize_target.call_deferred)
			add_child(retry)
		$Container.hide()
		policy.targets.charge(view, 16 * count, 160 * policy.MIB)
		return Vector2i(2,2)
	if has_node("MemoryNotice"):
		$MemoryNotice.free()
		$Container.show()
	return extent


func resize_target() -> void:
	var xf := get_screen_transform()
	var pixels := Vector2i((size * Vector2(xf.x.length(), xf.y.length())).round()).max(Vector2i(2, 2))
	if DrawData.IOS.enabled: pixels = ios_extent(pixels)
	var logical := Vector2i(size.round()).max(Vector2i.ONE)
	if view.size == pixels and view.size_2d_override == logical: return
	view.size_2d_override = logical
	view.size = pixels
	invalidate()
	if inspector: sync_view()
	else: fit()


func clear_batch() -> void:
	for child in layers.get_children():
		child.free()
	for vp: SubViewport in mask_views.values():
		vp.free()
	mask_views.clear()
	# May run after detachment: no screen transform is available during teardown.
	if DrawData.IOS.enabled and view:
		DrawData.IOS.targets.charge(view, DrawData.IOS.rgba(view.size,false), 160 * DrawData.IOS.MIB)
	mask_issues.clear()
	sprites.clear()
	enabled.clear()
	selected = -1
	has_bounds = false
	batch = null
	invalidate()
	if inspector: overlay.queue_redraw()


func display(data: DrawData) -> void:
	clear_batch()
	batch = data
	for cmd: Dictionary in data.items:
		var sprite := make_sprite(cmd)
		sprites.append(sprite)
		enabled.append(true)
		if sprite == null:
			continue
		layers.add_child(sprite)
		sprite.visibility_changed.connect(invalidate)
		var box := sprite.transform * Rect2(Vector2.ZERO, framing_size(cmd))
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
		if cmd.masks.size() == 1 or (home_masks and cmd.masks.size() <= 3):
			for index in cmd.masks: prepare_mask(int(index))
	refresh_masks()
	fit()


func framing_size(cmd: Dictionary) -> Vector2:
	if cmd.has("mod_resource"): return batch.texture_for(cmd).get_size()
	var row := text_entry(cmd)
	if not row.is_empty(): return Vector2(row.bounds[2]-row.bounds[0], row.bounds[3]-row.bounds[1])
	var entry: Dictionary = batch.assets[str(int(cmd.symbol_id))]
	# El redondeo del PNG cambia con la densidad; el encuadre conserva la caja 1x.
	return Vector2(ceilf(entry.width), ceilf(entry.height)) * batch.density(entry)


func display_animation(data: DrawData) -> void:
	# Con las mismas hojas en Z, actualizar sólo colocaciones y tintes. Una topología
	# diferente (incluido blink), o cualquier máscara, vuelve al render completo.
	if batch == null or not data.masks.is_empty() or not batch.masks.is_empty() or data.items.size() != sprites.size():
		display(data)
		return
	for i in sprites.size():
		if sprites[i] == null or sprites[i] is TextLeaf or not same_leaf(data,data.items[i],batch,batch.items[i]):
			display(data)
			return
	var previous := batch
	batch = data
	has_bounds = false
	var changed := false
	for i in sprites.size():
		var sprite := sprites[i]
		var cmd: Dictionary = data.items[i]
		if cmd.matrix != previous.items[i].matrix:
			place_sprite(sprite, cmd, DrawData.leaf_key(cmd))
			changed = true
		if cmd.color_transform != previous.items[i].color_transform:
			tint_material(sprite.material, cmd)
			changed = true
		var box := sprite.transform * Rect2(Vector2.ZERO, framing_size(cmd))
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
	if changed: invalidate()


static func same_leaf(data: DrawData, cmd: Dictionary, previous: DrawData, old: Dictionary) -> bool:
	if cmd.symbol_id != old.symbol_id: return false
	if cmd.has("mod_resource"):
		return cmd.mod_resource == old.get("mod_resource") and data.texture_for(cmd) == previous.texture_for(old)
	return not old.has("mod_resource")


func display_combat(data: DrawData) -> void:
	if batch == null:
		display(data); return
	var previous := batch
	var available := {}
	for i in range(sprites.size()-1,-1,-1):
		if sprites[i] != null: available.get_or_add(previous.items[i].get("mod_resource",previous.items[i].symbol_id),[]).append([sprites[i],previous.items[i]])
	batch = data
	var needed := {}
	for cmd: Dictionary in data.items:
		if cmd.masks.size() <= 3:
			for index in cmd.masks: needed[int(index)] = true
	var old_count := mask_views.size()
	for index: int in mask_views.keys():
		if not needed.has(index) or previous.masks[index] != data.masks[index]:
			mask_views[index].free(); mask_views.erase(index)
	if DrawData.IOS.enabled and old_count != mask_views.size(): resize_target()
	mask_issues.clear()
	for index: int in needed: prepare_mask(index)
	sprites.resize(data.items.size()); enabled.resize(sprites.size())
	var z := 0
	for i in data.items.size():
		var cmd: Dictionary = data.items[i]; var pool: Array = available.get(cmd.get("mod_resource",cmd.symbol_id),[])
		var sprite: Sprite2D; var old: Dictionary
		if not pool.is_empty():
			var pair: Array = pool.pop_back(); sprite = pair[0]; old = pair[1]
			if not same_leaf(data,cmd,previous,old) or (sprite is TextLeaf and cmd.get("text_value") != old.get("text_value")):
				sprite.free(); sprite = null
		if sprite == null:
			sprite = make_sprite(cmd)
			if sprite != null:
				layers.add_child(sprite)
				sprite.visibility_changed.connect(invalidate)
		sprites[i] = sprite; enabled[i] = true
		if sprite == null: continue
		if sprite.get_index() != z: layers.move_child(sprite,z)
		z += 1
		if not old.is_empty() and cmd != old:
			if cmd.matrix != old.matrix: move_leaf(i,command_matrix(cmd.matrix))
			if cmd.color_transform != old.color_transform: tint_material(sprite.material,cmd)
		if not cmd.masks.is_empty() or not old.get("masks",[]).is_empty(): update_item(i)
	for pool: Array in available.values():
		for pair: Array in pool: pair[0].free()
	refresh_combat_bounds()


static func command_matrix(m: Dictionary) -> Transform2D:
	return Transform2D(Vector2(m.a,m.b),Vector2(m.c,m.d),Vector2(m.tx,m.ty))


func move_leaf(i: int, xf: Transform2D) -> void:
	var sprite := sprites[i]
	if sprite is TextLeaf: sprite.transform = xf * Transform2D(0.0,sprite.box.position)
	elif sprite != null: sprite.transform = xf * batch.leaf_transform(DrawData.leaf_key(batch.items[i]))


func refresh_combat_bounds() -> void:
	has_bounds = false
	for i in sprites.size():
		if sprites[i] == null: continue
		var box := sprites[i].transform * Rect2(Vector2.ZERO,framing_size(batch.items[i]))
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
	invalidate()


func text_entry(cmd: Dictionary) -> Dictionary:
	return batch.text_bank.entries.get(int(cmd.symbol_id), {}) if batch.text_bank != null else {}


func make_sprite(cmd: Dictionary) -> Sprite2D:
	var row := text_entry(cmd)
	if not row.is_empty():
		if row.get("diagnostic") == "inverted_bounds": return null
		var txt := TextLeaf.new()
		var shader := ShaderMaterial.new(); shader.shader = TEXT_TINT
		tint_material(shader,cmd); txt.material = shader
		txt.configure(row,cmd,batch.font_bank,batch.text_role,batch.text_bank.source_hash == preload("res://common/font_bank.gd").SOURCE)
		return txt
	var key := DrawData.leaf_key(cmd)
	var tex := batch.texture_for(cmd)
	if tex == null:
		return null
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	place_sprite(sprite, cmd, key)
	var material := ShaderMaterial.new()
	material.shader = TINT
	tint_material(material, cmd)
	sprite.material = material
	return sprite


func place_sprite(sprite: Sprite2D, cmd: Dictionary, key: String) -> void:
	sprite.transform = command_matrix(cmd.matrix) * batch.leaf_transform(key)


static func tint_material(material: ShaderMaterial, cmd: Dictionary) -> void:
	if cmd.has("mod_resource"): material.set_shader_parameter("straight_alpha",true)
	for pair in [["multipliers", "color_mul"], ["offsets", "color_add"]]:
		var v: Array = cmd.color_transform[pair[0]]
		material.set_shader_parameter(pair[1], Vector4(v[0], v[1], v[2], v[3]))


func set_nearest(on: bool) -> void:
	var next := Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if on else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if leaf_filter == next: return
	leaf_filter = next
	view.canvas_item_default_texture_filter = leaf_filter
	for vp: SubViewport in mask_views.values():
		vp.canvas_item_default_texture_filter = leaf_filter
		if apply_masks: vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	invalidate()


static func mask_limit(data: DrawData) -> String:
	for cmd: Dictionary in data.items:
		if cmd.masks.size() > 1:
			return DrawData.T("Intersecting masks are not supported.")
		for index in cmd.masks:
			for leaf: Dictionary in data.masks[int(index)]:
				if not leaf.masks.is_empty():
					return DrawData.T("Nested masks are not supported.")
	return ""


func prepare_mask(index: int) -> void:
	if mask_views.has(index) or mask_issues.has(index):
		return
	var group: Array = batch.masks[index]
	for cmd: Dictionary in group:
		if not cmd.masks.is_empty():
			mask_issues[index] = "nested mask: NOT VERIFIED"
			return
		if batch.texture_for(cmd) == null and (text_entry(cmd).is_empty() or text_entry(cmd).get("diagnostic") == "inverted_bounds"):
			mask_issues[index] = "incomplete mask geometry"
			return
	# Mismo encuadre que el arte, pero sin compartir su canvas ni su World2D.
	var vp := SubViewport.new()
	if DrawData.IOS.enabled: vp.size = Vector2i(2,2)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.size_2d_override_stretch = true
	vp.canvas_item_default_texture_filter = leaf_filter
	vp.world_2d = World2D.new()
	vp.disable_3d = true
	vp.transparent_bg = true
	view.add_child(vp)
	for cmd: Dictionary in group:
		var sprite := make_sprite(cmd)
		if home_masks and int(cmd.symbol_id) in [25168, 25169, 25170, 25543, 25557, 26726, 27364, 27849, 27871, 28920, 29064, 30799, 30933, 30946, 31114, 31383]:
			sprite.material.set_shader_parameter("geometry_mask", true)
		vp.add_child(sprite)
	mask_views[index] = vp
	if DrawData.IOS.enabled: resize_target()


func mask_status(i: int) -> String:
	var refs: Array = batch.items[i].masks
	if refs.is_empty():
		return "no mask"
	if not apply_masks:
		return "disabled"
	if refs.size() != 1 and not (home_masks and refs.size() <= 3):
		return "intersecting groups: NOT VERIFIED"
	if sprites[i] == null:
		return "no sprite"
	for index in refs:
		if mask_issues.has(int(index)): return mask_issues[int(index)]
	return "applied"


func refresh_masks() -> void:
	for vp: SubViewport in mask_views.values():
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE if apply_masks else SubViewport.UPDATE_DISABLED
	for i in sprites.size():
		update_item(i)


func update_item(i: int) -> void:
	var sprite := sprites[i]
	if sprite == null:
		return
	var refs: Array = batch.items[i].masks
	var clipped := apply_masks and not refs.is_empty()
	var supported := clipped and refs.size() <= (3 if home_masks else 1) and refs.all(func(index): return mask_views.has(int(index)))
	sprite.visible = enabled[i] and (not clipped or supported)
	invalidate()
	sprite.material.set_shader_parameter("use_mask", supported)
	for slot in range(refs.size() if supported else 0,3):
		var key: String = ["mask_coverage","mask_second","mask_third"][slot]
		if sprite.material.get_shader_parameter(key) != null: sprite.material.set_shader_parameter(key,null)
	if supported:
		sprite.material.set_shader_parameter("mask_coverage", mask_views[int(refs[0])].get_texture())
		if refs.size() >= 2: sprite.material.set_shader_parameter("mask_second", mask_views[int(refs[1])].get_texture())
		if refs.size() == 3: sprite.material.set_shader_parameter("mask_third", mask_views[int(refs[2])].get_texture())
		sprite.material.set_shader_parameter("mask_count", refs.size())


func fit() -> void:
	if view == null: return
	var scale_factor := 1.0
	var box := shared_bounds if shared_bounds.has_area() else bounds
	var framed := shared_bounds.has_area() or has_bounds
	view_center = box.get_center() if framed else Vector2.ZERO
	if framed and size.x > 0 and size.y > 0:
		var ratio := size / box.size.max(Vector2.ONE)
		scale_factor = minf(ratio.x, ratio.y) * (1.0 if shared_bounds.has_area() else 0.86)
	view_zoom = Vector2.ONE * (clampf(scale_factor, 0.01, 64.0) if inspector else scale_factor)
	if stretch_to_bounds and box.has_area() and size.x > 0 and size.y > 0:
		view_zoom = size / box.size
	sync_view()


func framing_transform() -> Transform2D:
	return Transform2D(0.0, view_zoom, 0.0, size * 0.5 - view_center * view_zoom)


func sync_view() -> void:
	# Set registration synchronously, including clips created mid-frame. No camera arbitration.
	var xf := framing_transform()
	if view.canvas_transform != xf:
		view.canvas_transform = xf
		invalidate()
	for vp: SubViewport in mask_views.values():
		var resized_mask := vp.size != view.size or vp.size_2d_override != view.size_2d_override
		var moved_mask := vp.canvas_transform != view.canvas_transform
		if resized_mask:
			vp.size_2d_override = view.size_2d_override
			vp.size = view.size
		if moved_mask: vp.canvas_transform = xf
		if apply_masks and (resized_mask or moved_mask):
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			invalidate()
	if inspector: overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
		grab_focus()
		view_center -= event.relative / view_zoom
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		grab_focus()
		var anchor: Vector2 = view.canvas_transform.affine_inverse() * event.position
		var factor := 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
		view_zoom = Vector2.ONE * clampf(view_zoom.x * factor, 0.01, 64.0)
		view_center += anchor - framing_transform().affine_inverse() * event.position
	elif event is InputEventMouseButton and event.pressed:
		grab_focus()
		return
	else:
		return
	sync_view()
	accept_event()


func _draw() -> void:
	if not inspector:
		return
	draw_rect(Rect2(Vector2.ZERO, size), DARK if background == 0 else LIGHT)
	if background == 2:
		for y in range(0, ceili(size.y), 16):
			for x in range(0 if y % 32 == 0 else 16, ceili(size.x), 32):
				draw_rect(Rect2(x, y, 16, 16), Color("acb0b6"))


func draw_overlay() -> void:
	var canvas := view.canvas_transform
	if origin_visible:
		var o := canvas.origin
		overlay.draw_line(o - Vector2(10, 0), o + Vector2(10, 0), Color.CORAL, 2)
		overlay.draw_line(o - Vector2(0, 10), o + Vector2(0, 10), Color.AQUAMARINE, 2)
	if selected >= 0 and sprites[selected] != null:
		var sprite := sprites[selected]
		var xf := canvas * sprite.transform
		var s := framing_size(batch.items[selected])
		overlay.draw_polyline(PackedVector2Array([xf.origin, xf * Vector2(s.x, 0), xf * s,
			xf * Vector2(0, s.y), xf.origin]), Color.GOLD, 2)
