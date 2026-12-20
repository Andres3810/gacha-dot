extends Control

const TextLeaf = preload("res://scripts/swf_text.gd")
const Bundle = preload("res://common/bundle.gd")
const IOS = preload("res://common/ios_policy.gd")
const TouchEditor = preload("res://common/ios_editor.gd")

var touch: TouchEditor

var input: Control
var completed: Callable
var original: String
var finished := false
var backing: CanvasItem
var restore_visible := false
var detached: Callable


static func transparent(edit: Control) -> void:
	var style := StyleBoxEmpty.new()
	for side in [SIDE_LEFT,SIDE_RIGHT]: style.set_content_margin(side,2)
	for state in ["normal","focus","read_only"]: edit.add_theme_stylebox_override(state,style)
	if edit is TextEdit:
		edit.add_theme_color_override("background_color",Color.TRANSPARENT)
		edit.add_theme_color_override("current_line_color",Color.TRANSPARENT)
		for scroll: ScrollBar in [edit.get_v_scroll_bar(),edit.get_h_scroll_bar()]:
			for state in ["scroll","scroll_focus","grabber","grabber_highlight","grabber_pressed"]: scroll.add_theme_stylebox_override(state,StyleBoxEmpty.new())


static func presented(view, at: Dictionary) -> CanvasItem:
	for sprite in view.sprites:
		if sprite is TextLeaf and sprite.row.id == at.id and Bundle.placement_matrix(sprite.command).is_equal_approx(at.xf): return sprite
	return null


# Derive ink, alignment and type size from this placement, not from the surrounding button.
static func begin_leaf(parent: Control, rect: Rect2, value: String, multiline: bool, leaf: TextLeaf, callback: Callable, on_detach := Callable()) -> Control:
	if leaf == null or not rect.has_area(): return null
	var k := rect.size.y / leaf.box.size.y
	var px := roundi(k * float(leaf.command.get("font_height",leaf.row.font_height)))
	return begin(parent,rect,value,multiline,px,callback,leaf,on_detach)


static func begin(parent: Control, rect: Rect2, value: String, multiline: bool, font_size: int, callback: Callable, painted: CanvasItem = null, on_detach := Callable()) -> Control:
	var field := new()
	field.name = "InlineField"
	field.position = rect.position
	field.size = rect.size
	field.clip_contents = true
	field.original = value
	field.completed = callback
	parent.add_child(field)
	field.add_to_group(&"editor_inline_field")
	field.bind_backing(painted)
	var edit: Variant
	if multiline:
		edit = TextEdit.new()
		edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	else:
		edit = LineEdit.new()
		edit.expand_to_text_length = false
		edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.input = edit
	field.detached = on_detach
	edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	edit.context_menu_enabled = false
	edit.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	transparent(edit)
	var font: Font = parent.get_node("/root/ViewerFonts").font("body")
	var ink := Color.WHITE
	if painted is TextLeaf:
		font = painted.field_font()
		ink = painted.color_for(painted.row.color)
		if edit is LineEdit:
			edit.alignment = {"left":HORIZONTAL_ALIGNMENT_LEFT,"right":HORIZONTAL_ALIGNMENT_RIGHT,"center":HORIZONTAL_ALIGNMENT_CENTER,"justify":HORIZONTAL_ALIGNMENT_LEFT}[painted.row.align]
		else:
			edit.add_theme_constant_override("line_spacing",roundi(painted.row.leading * rect.size.y / painted.box.size.y))
		var placement: Dictionary = painted.command.color_transform
		for i in 4: ink[i] = clampf(ink[i]*placement.multipliers[i] + placement.offsets[i]/255.0,0,1)
	if font != null: edit.add_theme_font_override("font", font)
	edit.add_theme_font_size_override("font_size", maxi(1,font_size))
	edit.add_theme_color_override("font_color", ink)
	edit.add_theme_color_override("caret_color", ink)
	edit.add_theme_color_override("font_selected_color", Color.WHITE)
	edit.add_theme_color_override("selection_color", Color("4d689c"))
	edit.text = value
	if IOS.enabled:
		field.touch = TouchEditor.new()
		field.touch.open(field)
		edit.grab_focus()
		edit.select_all()
		return field
	field.add_child(edit)
	if OS.has_feature("android"): edit.virtual_keyboard_show_on_focus = true
	# LineEdit reserves space for its font and optional icons even in a short SWF box.
	var minimum: Vector2 = edit.get_combined_minimum_size()
	var k := minf(1.0,minf(rect.size.x/maxf(1,minimum.x),rect.size.y/maxf(1,minimum.y)))
	edit.scale = Vector2.ONE*k
	edit.size = rect.size/k
	edit.grab_focus()
	edit.select_all()
	edit.focus_exited.connect(field.check_focus.call_deferred)
	return field


func bind_backing(painted: CanvasItem) -> void:
	if is_instance_valid(backing) and backing != painted: backing.visible = restore_visible
	if painted != null:
		if not is_instance_valid(backing) or backing != painted: restore_visible = painted.visible
		painted.hide()
	backing = painted


func _input(event: InputEvent) -> void:
	if finished or not is_visible_in_tree(): return
	if event is InputEventKey and event.pressed:
		if touch and (input.has_ime_text() or (input is TextEdit and event.keycode in [KEY_ENTER,KEY_KP_ENTER])): return
		if event.keycode == KEY_ESCAPE or (event.keycode in [KEY_ENTER,KEY_KP_ENTER] and not (input is TextEdit and event.shift_pressed)):
			get_viewport().set_input_as_handled()
			finish(event.keycode != KEY_ESCAPE)
	elif not touch and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not Rect2(Vector2.ZERO,size).has_point(get_global_transform_with_canvas().affine_inverse() * event.position):
			if not finish(true): get_viewport().set_input_as_handled()


func check_focus() -> void:
	if is_inside_tree() and is_visible_in_tree() and not input.has_focus(): finish(true)


func _shortcut_input(event: InputEvent) -> void:
	if not finished and input.has_focus() and event is InputEventKey: get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	bind_backing(null)
	if not finished and detached.is_valid() and input.text != original: detached.call(input.text)


func finish(accepted: bool) -> bool:
	if finished: return true
	if accepted and touch and input.has_ime_text(): return false
	finished = true # A successful submit can synchronously replace the entire control layer.
	var value: String = input.get("text") if accepted else original
	if accepted and value != original and completed.is_valid():
		var result: Variant = completed.call(true,value)
		if result is bool and not result:
			finished = false
			input.grab_focus()
			return false
	elif completed.is_valid(): completed.call(accepted,value)
	completed = Callable()
	bind_backing(null)
	if touch and is_inside_tree(): touch.dismiss()
	hide()
	queue_free()
	return true
