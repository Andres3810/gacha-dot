extends CanvasLayer

const SafeArea = preload("res://common/safe_area.gd")

var field: Control
var panel := PanelContainer.new()
var dock := 0
var area := Rect2()
var preferred: Vector2
var previous: WeakRef
var input: Control


# Keep the input in the field's lifetime and focus scope, but outside every
# ancestor's clip and scale (including mirrored Studio panels).
func mount(host: Control, extent: Vector2) -> void:
	layer = 90 if field else 80
	preferred = extent
	host.add_child(self)
	var focus := get_viewport().gui_get_focus_owner()
	if focus and not (focus is LineEdit or focus is TextEdit): previous = weakref(focus)
	var blocker := Control.new()
	add_child(blocker)
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if field: blocker.gui_input.connect(outside)
	add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1a2540")
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.minimum_size_changed.connect(invalidate)
	host.visibility_changed.connect(sync_visibility)


func open(owner_field: Control) -> void:
	field = owner_field
	var edit: Control = field.input
	input = edit
	mount(field, Vector2(460, 177 if edit is TextEdit else 105))
	var column := VBoxContainer.new()
	panel.add_child(column)
	edit.virtual_keyboard_show_on_focus = true
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", 20)
	edit.add_theme_color_override("font_color", Color.WHITE)
	edit.add_theme_color_override("caret_color", Color.WHITE)
	edit.add_theme_constant_override("line_spacing", 2)
	column.add_child(edit)
	var row := HBoxContainer.new()
	column.add_child(row)
	for key: String in ["Move", "Cancel", "Done"]:
		var callback: Callable = move if key == "Move" else field.finish.bind(key == "Done")
		var button := SafeArea.action(row, key, callback)
		button.name = key
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
	layout()


func invalidate() -> void:
	area = Rect2()


func sync_visibility() -> void:
	visible = get_parent().is_visible_in_tree() and not is_queued_for_deletion()


func outside(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		field.finish(true)


func move() -> void:
	dock = -1 if panel.get_global_rect().get_center().y >= area.get_center().y else 1
	area = Rect2()
	layout()


func _process(_delta: float) -> void:
	layout()


func layout() -> void:
	var room := SafeArea.visible(get_viewport(), true)
	if not room.has_area():
		panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		return
	if panel.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED:
		panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	if room.is_equal_approx(area): return
	area = room
	panel.size = preferred.max(panel.get_combined_minimum_size())
	var k := minf(room.size.x / 640, minf(room.size.x / panel.size.x, room.size.y / panel.size.y))
	panel.scale = Vector2.ONE * k
	var extent := panel.size * k
	var center := field.get_global_transform_with_canvas() * (field.size * 0.5) if field else room.get_center()
	panel.position = (center - extent / 2).clamp(room.position, room.end - extent)
	if dock != 0: panel.position.y = room.position.y if dock < 0 else room.end.y - extent.y
	if input is TextEdit: input.adjust_viewport_to_caret.call_deferred()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN] and SafeArea.IOS.accepts(what) and is_inside_tree():
		area = Rect2()
		if visible and input and (not field or not field.finished): input.grab_focus.call_deferred()


func dismiss() -> void:
	hide()
	var focus: Control = previous.get_ref() if previous else null
	if is_instance_valid(focus) and focus.is_visible_in_tree() and not get_viewport().gui_get_focus_owner():
		focus.grab_focus()
