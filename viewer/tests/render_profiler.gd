extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Profiler = preload("res://common/render_profiler.gd")
const PanelView = preload("res://common/profiler_panel.gd")
const Graph = Profiler.PanelView.Graph
const EDITOR := "res://customizer/customizer.tscn"
var failures := 0

class TextProbe extends PanelView:
	var ink := PackedStringArray()
	var last_width := 0
	func text(value: String, _x: int, _y: int, _px: int, _color: Color, width := -1) -> void:
		ink.append(value)
		last_width = width


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)


func key(code: Key, shift := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new(); event.keycode = code; event.pressed = down
		event.shift_pressed = shift
		root.push_input(event,true)


func clocks(hz: int) -> Array:
	var states := []
	for route: Array in Nav.GAMES.values():
		var ui = load(route[0]).instantiate()
		if "seed" in ui: ui.seed = 472
		root.add_child(ui)
		if route[1] == &"CombatSession": ui.get_node("%SelectStage").pressed.emit()
		ui.get_node("%Start").pressed.emit()
		var plane
		if route[1] == &"CombatSession":
			plane = preload("res://combat/combat_plane.gd").new(); plane.screen = ui; plane.stage_frame = 84
		var before: Dictionary = ui.session.snapshot().duplicate(true)
		# Keep the last sample away from a floating-point tick boundary.
		for i in hz*3:
			if plane != null: plane._process((1.0+0.5/24.0)/hz)
			else: ui._process((1.0+0.5/24.0)/hz)
		states.append(ui.session.snapshot().duplicate(true))
		check(before != states.back(),"Clock did not advance: " + route[0])
		if plane != null: plane.free()
		ui.free()
	return states


func statistics() -> void:
	var g := Graph.new()
	g.record(999)
	for i in 118: g.record(5)
	g.record(25); g.record(75); g.summarize()
	check(g.count == 120 and g.cursor == 1 and g.samples[0] == 75, "Ring overwrites oldest sample")
	check(g.shortest == 5 and g.longest == 75 and is_equal_approx(g.mean, 690.0 / 120) and g.low_fps == 20, "Mean, extrema and slowest two frames after wrap")
	g.reset(); g.record(10); g.record(50); g.summarize()
	check(g.mean == 30 and g.low_fps == 20 and g.shortest == 10 and g.longest == 50, "Partial window ignores stale slots")
	g.free()


func plot_pixels(graph: Graph, framebuffer: Image) -> void:
	var crop := Rect2i(graph.get_global_rect()); crop.size.x -= Graph.AXIS_WIDTH
	var image := framebuffer.get_region(crop)
	var columns := 0
	for x in image.get_width():
		for y in image.get_height():
			var c := image.get_pixel(x, y)
			if c.b > 0.60 and c.b - c.r > 0.18:
				columns += 1; break
	check(columns >= image.get_width() * 0.90, "Live trace has colored pixels across the history, not just grid ink: %d/%d" % [columns, image.get_width()])
	for budget: float in Graph.BUDGETS:
		var hits := 0
		var y := roundi(graph.ordinate(budget))
		for x in image.get_width():
			var color := image.get_pixel(x,y)
			if color.b >= Graph.GRID.b - 0.02 and color.g >= Graph.GRID.g - 0.02: hits += 1
		check(hits >= image.get_width() * 0.95, "Missing %.1f ms guide at row %d" % [budget,y])


func check_text(prefs: Node) -> void:
	var probe := TextProbe.new(); root.add_child(probe); probe.hide()
	for locale in ["en", "es"]:
		prefs.apply(locale)
		for detail in [false, true]:
			probe.arrange(detail, 0); probe.refresh(); probe.ink.clear(); probe.draw_labels()
			if detail:
				for ms: float in Graph.BUDGETS + [Graph.CEILING_MS]: probe.ink.append(probe.graph.axis_label(ms))
				for label in ["FPS","AVG","1% LOW","FRAME","PROC","RENDER","DRAW","OBJS","VIEWS","API","RAM","VRAM","8.3 ms","16.7 ms","33.4+ ms", "MEMORIA" if locale == "es" else "MEMORY"]:
					check(probe.ink.has(label), "Missing displayed label: " + str(label))
			else:
				check(probe.ink == PackedStringArray(["FPS",PanelView.NA,"1%",PanelView.NA,PanelView.NA]), "Compact strip before first sample")
				probe.graph.record(125.7); probe.refresh(); probe.draw_labels()
				check(probe.ink[-1] == "125.7 ms" and probe.face.get_string_size(probe.ink[-1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= probe.last_width, "Slow-frame unit clipped in compact mode")
				probe.graph.reset()
			for value in probe.ink:
				for forbidden in ["·", "•", "°"]: check(not forbidden in value, "Decorative separator in HUD: " + value)
	prefs.apply("en"); probe.free()


func check_corner(panel: Control, index: int) -> void:
	var rect := panel.get_global_rect()
	var viewport := root.get_visible_rect().size
	var inset := 1 if rect.size == Profiler.PanelView.COMPACT else 4
	check(is_equal_approx(viewport.x - rect.end.x if index < 2 else rect.position.x, 6) and is_equal_approx(viewport.y - rect.end.y if index in [1, 2] else rect.position.y, inset), "Anchor and inset at corner %d: %s" % [index, rect])


func scene_tour(hud: Profiler) -> void:
	var paths := [Nav.TITLE, Nav.HOME, EDITOR, Nav.HOME]
	for route: Array in Nav.GAMES.values(): paths.append(route[0])
	for path: String in paths:
		var previous := weakref(current_scene) as WeakRef
		if Nav.change_scene(self, path) != OK: check(false, "Cannot open " + path); return
		await scene_changed; await process_frame
		if path == Nav.HOME:
			current_scene.open_arcade_menu()
			check(current_scene.get_node("%GamePanel").visible, "Mini Games menu")
			current_scene.close_arcade_menu()
		check(previous.get_ref() == null and hud.visible and hud.detailed and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Scene release with active profiler: " + path)


func verify_focus(scene: Node, hud: Profiler, prefs: Node) -> void:
	var visible_before := hud.visible; var detail_before := hud.detailed; var corner: int = prefs.profiler_corner
	for field: Control in [LineEdit.new(), TextEdit.new()]:
		var received := []
		field.gui_input.connect(func(e):
			if e is InputEventKey and e.pressed: received.append([e.keycode,e.shift_pressed]))
		scene.add_child(field); field.grab_focus()
		key(KEY_F5); key(KEY_F2); key(KEY_F2, true)
		check(received == [[KEY_F5,false],[KEY_F2,false],[KEY_F2,true]] and root.gui_get_focus_owner() == field, "Inline editor receives all three shortcuts")
		check(hud.visible == visible_before and hud.detailed == detail_before and prefs.profiler_corner == corner, "No profiler action during text editing")
		field.free()


func capture_modes(hud: Profiler, folder: String, tag: String) -> void:
	for mode in ["compact-tr", "detail-tr", "detail-br", "compact-br"]:
		if mode in ["detail-tr", "compact-br"]: key(KEY_F2)
		if mode == "detail-br": key(KEY_F2,true)
		# Keep framebuffer readback/PNG encoding out of the displayed history.
		for i in Graph.CAPACITY + 2: await process_frame
		for attempt in 5:
			var motion := InputEventMouseMotion.new(); motion.position = root.get_visible_rect().get_center(); root.push_input(motion,true)
			await process_frame; await RenderingServer.frame_post_draw
			if hud.panel.modulate.a == 1.0: break
		check(hud.panel.modulate.a == 1.0, "Capture the readout, not the pointer pass-through state")
		check_corner(hud.panel, 1 if mode.ends_with("br") else 0)
		var image := root.get_texture().get_image()
		check(image.get_size() == root.size and image.save_png(folder.path_join(tag + "-" + mode + ".png")) == OK, "Private framebuffer " + tag + mode)
		if hud.detailed: plot_pixels(hud.panel.graph, image)
	for i in 3: key(KEY_F2,true)


func visual_tour(folder: String, bundle: String, locale: String) -> void:
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	folder = folder.replace("\\","/").simplify_path()
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(app.path_join(".gacha-qa")) or not folder.is_absolute_path() or not folder.begins_with(app + "/") or not DirAccess.dir_exists_absolute(folder) or locale not in ["en", "es"]:
		check(false, "Use the isolated matrix with a capture directory and an EN/ES locale"); quit(1); return
	var hud: Profiler = root.get_node("RenderProfiler")
	var prefs = root.get_node("I18n")
	prefs.restore(); prefs.apply(locale)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	set_meta(Nav.FROM_MENU,true)
	change_scene_to_file(Nav.HOME); await scene_changed
	current_scene.select_folder(bundle, false)
	for screen in ["home", "28001"]:
		if screen == "28001":
			current_scene.open_editor(EDITOR,2,"",11); await scene_changed
		if current_scene.bundle.modules.is_empty() or current_scene.bundle.scale_factor != 2 or current_scene.session == null:
			check(false, "A loaded 2x bundle and debug DLL are required"); quit(1); return
		if root.gui_get_focus_owner(): root.gui_release_focus()
		key(KEY_F5)
		await capture_modes(hud,folder,"%s-%d-%s" % [screen,root.size.x,locale])
		key(KEY_F5)
	var released := weakref(current_scene) as WeakRef
	current_scene.free(); await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(released.get_ref() == null and before == 0 and after == 0, "Private tour released editor")
	print("PROFILER failures=%d captures=8 orphans=%d->%d" % [failures,before,after]); quit(1 if failures else 0)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--capture-dir"):
		if args.size() != 6 or args[0] != "--external-bundle" or args[2] != "--language" or args[4] != "--capture-dir":
			check(false, "Expected external bundle, language and capture directory"); quit(1); return
		await visual_tour(args[5], args[1], args[3]); return
	statistics()
	root.size = Vector2i(1180,760)
	var hud: Profiler = root.get_node("RenderProfiler")
	var p := hud.panel
	var prefs = root.get_node("I18n")
	var temp := DirAccess.create_temp("render-controls-")
	prefs.prefs_path = temp.get_current_dir().path_join("ui_preferences.json"); prefs.restore()
	preload("res://tests/economy_fixture.gd").install(self,temp.get_current_dir())
	set_meta(Nav.FROM_MENU,true)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	key(KEY_F2); key(KEY_F2,true); check(not hud.visible and not hud.is_processing() and not FileAccess.file_exists(prefs.prefs_path),"Hidden keys are idle")
	var scene := Control.new(); root.add_child(scene); current_scene = scene
	var weak := weakref(scene) as WeakRef
	verify_focus(scene,hud,prefs)
	key(KEY_F5)
	check(hud.visible and hud.is_processing() and not hud.detailed and p.frame == PanelView.NA and p.size == PanelView.COMPACT,"F5 compact, no stale sample on opening")
	check_corner(p,0); verify_focus(scene,hud,prefs)
	for i in [1,2,3,0]:
		key(KEY_F2,true); check_corner(p,i)
		check(not hud.detailed and prefs.profiler_corner == i, "Shift+F2 rotates without expanding")
	key(KEY_F2)
	for i in Graph.CAPACITY + 4: await process_frame
	var graphical := DisplayServer.get_name() != "headless"
	var backend := RenderingServer.get_current_rendering_driver_name() if graphical else PanelView.NA
	check(hud.detailed and p.backend == backend and p.graph.count == Graph.CAPACITY and p.graph.mean > 0 and p.low.is_valid_float() and p.views.to_int() > 0 and (p.calls.is_valid_int() if graphical else p.calls == PanelView.NA), "Full live history and detailed monitors")
	if DisplayServer.get_name() != "headless":
		var outside := InputEventMouseMotion.new(); outside.position = Vector2(20,20); root.push_input(outside,true)
		await RenderingServer.frame_post_draw
		plot_pixels(p.graph, root.get_texture().get_image())
	var motion := InputEventMouseMotion.new(); motion.position = p.get_global_rect().get_center(); root.push_input(motion,true)
	check(p.modulate.a < 0.1, "Detailed monitor reveals controls beneath pointer")
	motion.position = root.get_visible_rect().get_center(); root.push_input(motion,true)
	check(p.modulate.a == 1.0, "Detailed monitor restored after pointer leaves")
	for node: Control in hud.find_children("*","Control",true,false):
		check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE and node.focus_mode == Control.FOCUS_NONE and node.tooltip_text.is_empty(),"HUD receives input")
	check_text(prefs)
	await scene_tour(hud)
	check(weak.get_ref() == null and hud.visible and hud.detailed,"Scene handoff releases previous scene, not the HUD")
	if root.gui_get_focus_owner(): root.gui_release_focus()
	key(KEY_F2); check(not hud.detailed, "Detailed to compact"); key(KEY_F5)
	var timestamp := hud.last_frame
	var cursor := p.graph.cursor
	var schedule := [hud.next_stats, hud.next_plot]
	var draws := [0]
	var witness := func(): draws[0] += 1
	p.draw.connect(witness); p.graph.draw.connect(witness)
	await create_timer(0.30).timeout
	check(not hud.visible and not hud.is_processing() and hud.last_frame == timestamp and p.graph.cursor == cursor and schedule == [hud.next_stats, hud.next_plot] and draws[0] == 0,"Hidden profiler stopped sampling and drawing")
	p.draw.disconnect(witness); p.graph.draw.disconnect(witness)
	current_scene.free()
	Nav.load_native_if_present()
	if Nav.can_use(&"CharaEngine"):
		prefs.choose_fps(60); var baseline := clocks(60)
		prefs.choose_fps(0); var uncapped := clocks(240)
		for i in baseline.size():
			var difference: Array = baseline[i].keys().filter(func(k): return baseline[i][k] != uncapped[i][k])
			check(difference.is_empty(),"Render cadence changed %s: %s" % [Nav.GAMES.keys()[i],difference])
	var probe := Profiler.new(); root.add_child(probe)
	var label := weakref(probe.panel) as WeakRef; var graph := weakref(probe.panel.graph) as WeakRef
	probe.free(); await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(label.get_ref() == null and graph.get_ref() == null and before == 0 and after == 0,"Profiler retained nodes")
	print("Render profiler / clocks: %d failures, %d -> %d" % [failures,before,after]); quit(1 if failures else 0)
