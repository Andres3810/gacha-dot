extends Control

const Graph = preload("res://common/frametime_graph.gd")
const COMPACT := Vector2(230, 28)
const DETAIL := Vector2(284, 293)
const SURFACE := Color("0b0d12d6")
const RULE := Color("50565e")
const INK := Color("edf1f5")
const MUTED := Color("b2bac3")
const NA := "—"
var graph := Graph.new()
var face := FontVariation.new()
var detailed := false
var fps := NA
var avg := NA
var low := NA
var frame := NA
var status := MUTED
var process_time := NA
var render_time := NA
var calls := NA
var objects := NA
var views := NA
var backend := NA
var ram := NA
var vram := NA


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR
	face.base_font = ThemeDB.fallback_font
	face.opentype_features = {"tnum": 1}
	graph.position = Vector2(10, 119)
	graph.size = Vector2(264, 57)
	add_child(graph)


func arrange(detail: bool, corner: int) -> void:
	detailed = detail
	graph.visible = detail
	var extent := DETAIL if detail else COMPACT
	var right := corner < 2
	var bottom := corner == 1 or corner == 2
	var inset := 4 if detail else 1
	set_anchors_and_offsets_preset([PRESET_TOP_RIGHT, PRESET_BOTTOM_RIGHT, PRESET_BOTTOM_LEFT, PRESET_TOP_LEFT][corner])
	offset_left = -extent.x - 6 if right else 6.0
	offset_right = -6.0 if right else extent.x + 6
	offset_top = -extent.y - inset if bottom else float(inset)
	offset_bottom = -float(inset) if bottom else extent.y + inset


func millis(value: float) -> String:
	if value <= 0: return NA
	return "<0.1 ms" if value < 0.1 else "%.1f ms" % value


func memory(monitor: Performance.Monitor) -> String:
	var bytes := Performance.get_monitor(monitor)
	return "%.1f MiB" % (bytes / 1048576.0) if bytes > 0 else NA


func refresh() -> void:
	graph.summarize()
	var latest := graph.samples[(graph.cursor + Graph.CAPACITY - 1) % Graph.CAPACITY] if graph.count else 0.0
	fps = "%.1f" % (1000.0 / latest) if latest > 0 else NA
	avg = "%.1f" % (1000.0 / graph.mean) if graph.count else NA
	low = "%.1f" % graph.low_fps if graph.count else NA
	frame = millis(latest)
	var budget := 1000.0 / (Engine.max_fps if Engine.max_fps else 60)
	status = MUTED if not graph.count else (Graph.FAST if latest <= budget * 1.05 else (Graph.WARM if latest <= budget * 1.5 else Graph.SLOW))
	if detailed:
		var graphical := DisplayServer.get_name() != "headless"
		process_time = millis(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		render_time = millis(RenderingServer.get_frame_setup_time_cpu()) if graphical else NA
		calls = str(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))) if graphical else NA
		objects = str(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))) if graphical else NA
		views = str(get_tree().get_node_count_in_group(&"_viewports"))
		backend = RenderingServer.get_current_rendering_driver_name() if graphical else NA
		ram = memory(Performance.MEMORY_STATIC)
		vram = memory(Performance.RENDER_VIDEO_MEM_USED) if graphical else NA
	queue_redraw()


func text(value: String, x: int, y: int, px: int, color: Color, width := -1) -> void:
	draw_string(face, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_RIGHT if width >= 0 else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func pair(label: String, value: String, x: int, y: int, width := 121, color := INK) -> void:
	text(label, x, y, 12, MUTED)
	text(value, x, y, 13, color, width)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SURFACE)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), RULE, false, 1)
	if detailed:
		for y: int in [42, 195, 261]: draw_line(Vector2(68, y - 4.5), Vector2(274, y - 4.5), RULE)
	draw_labels()


func draw_labels() -> void:
	if not detailed:
		pair("FPS", fps, 9, 19, 73, status)
		pair("1%", low, 96, 19, 61)
		text(frame, 9, 19, 13, INK, int(COMPACT.x) - 18)
		return
	text(tr("RENDER PROFILER"), 10, 20, 13, INK)
	text("%d / %d" % [graph.count, Graph.CAPACITY], 177, 20, 11, MUTED, 97)
	text(tr("TIMING"), 10, 42, 11, MUTED)
	pair("FPS", fps, 10, 64, 121, status); pair("AVG", avg, 151, 64)
	pair("1% LOW", low, 10, 85); pair("FRAME", frame, 151, 85)
	pair("PROC", process_time, 10, 106); pair("RENDER", render_time, 151, 106)
	text(tr("RENDER"), 10, 195, 11, MUTED)
	pair("DRAW", calls, 10, 216); pair("OBJS", objects, 151, 216)
	pair("VIEWS", views, 10, 237); pair("API", backend, 151, 237)
	text(tr("MEMORY"), 10, 261, 11, MUTED)
	pair("RAM", ram, 10, 282); pair("VRAM", vram, 151, 282)
