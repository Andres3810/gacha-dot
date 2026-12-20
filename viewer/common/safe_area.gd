extends Node

const IOS = preload("res://common/ios_policy.gd")
const STAGE := Vector2(900, 500)
const FORM := Vector2(1180, 760)
static var display_area := DisplayServer.get_display_safe_area
static var keyboard_height := keyboard_pixels

var screen: Control
var design: Vector2
var fixed := false
var form: Control
var last := Rect2()


static func keyboard_pixels() -> int:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): return 0
	return DisplayServer.virtual_keyboard_get_height()


# Screen pixels include the window origin. Both occlusions end at the bottom
# of the window, so intersect them before converting to logical coordinates.
static func visible(viewport: Viewport, editing := false) -> Rect2:
	var window := viewport.get_window()
	var bounds := Rect2(window.position, window.size)
	var pixels := Rect2(display_area.call())
	if not pixels.has_area() or not bounds.has_area(): return Rect2()
	pixels = pixels.intersection(bounds)
	if editing:
		bounds.size.y -= maxf(0, keyboard_height.call())
		if not bounds.has_area(): return Rect2()
		pixels = pixels.intersection(bounds)
	# Viewport.get_screen_transform() maps to the window's client pixels.
	pixels.position -= bounds.position
	var xf := viewport.get_screen_transform()
	if not pixels.has_area() or is_zero_approx(xf.determinant()): return Rect2()
	return (xf.affine_inverse() * pixels).intersection(viewport.get_visible_rect())


# Fit the scene root, not its descendants. Native forms get enough logical
# space for their minimum sizes; their children still see the full safe aspect.
static func mount(control: Control, minimum := Vector2.ZERO, fixed_size := false, fallback: Control = null) -> void:
	if not IOS.enabled or control.has_node("SafeArea"): return
	var monitor := new()
	monitor.name = "SafeArea"
	monitor.screen = control
	monitor.design = minimum
	monitor.fixed = fixed_size
	monitor.form = fallback
	if fallback:
		fallback.visibility_changed.connect(monitor.refit)
		fallback.minimum_size_changed.connect(monitor.refit)
	monitor.process_mode = Node.PROCESS_MODE_ALWAYS
	control.add_child(monitor, false, Node.INTERNAL_MODE_BACK)
	control.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	control.get_viewport().size_changed.connect(monitor.refresh)
	monitor.refresh()


func _process(_delta: float) -> void:
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_inside_tree(): refresh()


func refit() -> void:
	last = Rect2()
	if is_inside_tree(): refresh()


func refresh() -> void:
	var room := visible(get_viewport())
	var parent := screen.get_parent() as CanvasItem
	var xf := parent.get_global_transform_with_canvas() if parent else screen.get_canvas_transform()
	if not room.has_area() or is_zero_approx(xf.determinant()):
		screen.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		return
	if screen.get_parent() is Window:
		for popup: Window in get_viewport().get_embedded_subwindows():
			if popup.visible and (popup is PopupMenu or popup is ConfirmationDialog):
				var limit := Vector2i(room.size.floor())
				if popup.size.x > limit.x or popup.size.y > limit.y: popup.size = popup.size.min(limit)
				var point := popup.position.clamp(Vector2i(room.position.ceil()), Vector2i(room.end.floor()) - popup.size)
				if popup.position != point: popup.position = point
	room = xf.affine_inverse() * room
	if screen.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED:
		screen.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	if last.is_equal_approx(room): return
	last = room
	var extent := design
	if form and form.visible: extent = FORM.max(form.get_combined_minimum_size() + Vector2(32, 32))
	var k := minf(room.size.x / extent.x, room.size.y / extent.y) if extent.x > 0 else 1.0
	screen.scale = Vector2.ONE * k
	screen.size = design if fixed else room.size / k
	screen.position = room.get_center() - screen.size * k / 2


static func action(parent: Node, caption: String, callback: Callable, bounds := Rect2()) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)
	if bounds.has_area():
		button.position = bounds.position
		button.size = bounds.size
	return button
