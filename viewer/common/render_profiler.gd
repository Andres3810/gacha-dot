extends CanvasLayer

const PanelView = preload("res://common/profiler_panel.gd")
const INTERVAL_US := 250000
const GRAPH_US := 50000
var panel := PanelView.new()
var detailed := false
var last_frame := 0
var next_stats := 0
var next_plot := 0
@onready var prefs := get_node("/root/I18n")


func _ready() -> void:
	layer = 101
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	add_child(panel)
	if OS.has_feature("mobile"): set_process_input(false)


func _input(event: InputEvent) -> void:
	if visible and event is InputEventMouseMotion:
		uncover_pointer(event.position)
		return
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode not in [KEY_F5, KEY_F2]: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	if event.keycode == KEY_F5:
		visible = not visible
		set_process(visible)
		if visible:
			panel.graph.reset()
			last_frame = 0
	elif not visible: return
	elif event.shift_pressed: prefs.rotate_profiler()
	else: detailed = not detailed
	if visible:
		panel.arrange(detailed, prefs.profiler_corner)
		uncover_pointer(get_viewport().get_mouse_position())
		refresh(Time.get_ticks_usec())
	get_viewport().set_input_as_handled()


func uncover_pointer(point: Vector2) -> void:
	# A full monitor cannot fit in every scene's gutter. Reveal controls under the pointer.
	var alpha := 0.08 if panel.get_global_rect().has_point(point) else 1.0
	if panel.modulate.a != alpha: panel.modulate.a = alpha


func refresh(now: int) -> void:
	panel.refresh()
	next_stats = now + INTERVAL_US


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if last_frame: panel.graph.record((now - last_frame) / 1000.0)
	last_frame = now
	if now >= next_stats: refresh(now)
	if detailed and now >= next_plot:
		panel.graph.queue_redraw()
		next_plot = now + GRAPH_US
