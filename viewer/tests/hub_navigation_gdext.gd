extends SceneTree

const Parity = preload("res://tests/gdext_parity.gd")
const HUB := "res://hub/hub.tscn"
const HOME := "res://home/home.tscn"
const TITLE := "res://title/title.tscn"
const CUSTOMIZER := "res://customizer/customizer.tscn"
const ROUTES := {
	"Home": HOME,
	"Character Inspector": "res://scenes/main.tscn",
	"Mascot Whack!": "res://minigames/mascot_whack.tscn",
	"Lemo & Yuni Dance!": "res://minigames/lemo_yuni_dance.tscn",
	"Memory Match": "res://minigames/memory_match.tscn",
	"Usagi vs. Neko": "res://minigames/usagi_vs_neko.tscn",
	"Battle": "res://combat/combat.tscn",
}
const DONE := "Hub OK"
var quit_frame := -1
var native_start := false
var isolated: DirAccess


func _initialize() -> void:
	if "--scene" in OS.get_cmdline_args():
		isolated = DirAccess.create_temp("home-navigation-")
		node_added.connect(isolate)
		exercise.call_deferred()
	else:
		run.call_deferred()


func isolate(node: Node) -> void:
	if "bundle" in node:
		node.bundle.config_path = isolated.get_current_dir().path_join("config.json")
	if node.scene_file_path == TITLE:
		root.get_node("I18n").prefs_path = isolated.get_current_dir().path_join("ui.json")
		node.store.save_path = isolated.get_current_dir().path_join("slots.dat")
	if node.scene_file_path == HOME:
		node.store.save_path = isolated.get_current_dir().path_join("slots.dat")


func _finalize() -> void:
	if quit_frame >= 0 and get_frame() <= quit_frame + 2:
		print("%s (%s; %s)" % [DONE, DisplayServer.get_name(), "bypass CLI" if native_start else "sin flags"])


func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
	return ok


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func on_scene(path: String) -> bool:
	for i in 12:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			return true
	return check(false, "No se llegó a " + path)


func click(button: Button) -> bool:
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "Botón no disponible: %s" % button):
		return false
	button.pressed.emit()
	return true


func back(scene: WeakRef, session: WeakRef = null) -> bool:
	if current_scene.scene_file_path == HOME and not click(current_scene.get_node("%Options")):
		return false
	if not click(current_scene.get_node_or_null("%BackToHub")) or not await on_scene(HUB):
		return false
	return check(current_scene.is_visible_in_tree(), "Hub oculto al volver") and check(scene.get_ref() == null, "Escena retenida") and check(session == null or session.get_ref() == null, "Sesión retenida")


func start_game(title: String) -> bool:
	if title == "Battle" and not click(current_scene.get_node_or_null("%SelectStage")):
		return false
	if not click(current_scene.get_node_or_null("%Start")):
		return false
	if title == "Battle":
		return click(current_scene.get_node_or_null("%Step")) and check(current_scene.board.prepared != null, "Combate sin preparar")
	return check(current_scene.is_processing() and current_scene.session.snapshot().has("seed"), title + ": partida sin iniciar")


# No dejar una referencia fuerte temporal en la pila de una corrutina suspendida.
func session_ref(property: StringName) -> WeakRef:
	var value: RefCounted = current_scene.get(property)
	return weakref(value) if value != null else null


func home_games() -> bool:
	var before_editor := orphans()
	var home_ref := weakref(current_scene) as WeakRef
	if not click(current_scene.get_node("%Customizer")) or not await on_scene(CUSTOMIZER) or not check(home_ref.get_ref() == null, "Home retenida en Personalizador"):
		return false
	var customizer := weakref(current_scene) as WeakRef
	if not click(current_scene.get_node("%BackHome")) or not await on_scene(HOME) or not check(customizer.get_ref() == null and orphans() == 0, "Personalizador retenido al volver"):
		return false
	print("Home -> Personalizador -> Home: %d -> %d" % [before_editor, orphans()])
	if not click(current_scene.get_node("%Customizer")) or not await on_scene(CUSTOMIZER):
		return false
	if not await back(weakref(current_scene), session_ref(&"session")) or not check(orphans() == 0, "Personalizador retenido en Hub"):
		return false
	print("Home -> Personalizador -> Hub: %d -> %d" % [before_editor, orphans()])
	for button: Button in current_scene.get_node("%Modes").get_children():
		if button.text == "Home":
			if not click(button) or not await on_scene(HOME): return false
			break
	for i in 5:
		var before := orphans()
		var home := weakref(current_scene) as WeakRef
		var editor := session_ref(&"session")
		var game: Button = current_scene.get_node("%Combat")
		var title := "Battle"
		if i < 4:
			if not click(current_scene.get_node("%Minigames")): return false
			game = current_scene.get_node("%Games").get_child(i)
			title = game.text
		if not click(game) or not await on_scene(ROUTES[title]) or not check(home.get_ref() == null and editor.get_ref() == null, "Home retenida"):
			return false
		var scene := weakref(current_scene) as WeakRef
		var session := session_ref(&"session")
		if not start_game(title) or not click(current_scene.get_node("%BackToHub")) or not await on_scene(HOME):
			return false
		if i < 4:
			var menu = current_scene.get_node("%GamePanel")
			if not check(menu.visible, "Volver al selector de juegos"): return false
			menu.close()
		var after := orphans()
		print("Home -> %s -> Home: %d -> %d" % [title, before, after])
		if not check(before == 0 and after == 0 and scene.get_ref() == null and session.get_ref() == null, title + ": viaje desde Home"):
			return false
	return true


func round_trip(title: String, button: Button) -> bool:
	var before := orphans()
	var hub := weakref(current_scene) as WeakRef
	if not click(button) or not await on_scene(ROUTES[title]) or not check(hub.get_ref() == null, "Hub retenido"):
		return false
	var scene := weakref(current_scene) as WeakRef
	var session: WeakRef
	if title == "Character Inspector":
		if not check(not current_scene.fields.is_empty() and current_scene.native_engine == null, "Falta el Inspector JSON"):
			return false
	elif title == "Home":
		if not await home_games():
			return false
		scene = weakref(current_scene)
		session = session_ref(&"session")
	else:
		session = session_ref(&"session")
		if not check(session != null, title + ": sin sesión") or not start_game(title):
			return false
	if not await back(scene, session):
		return false
	var after := orphans()
	print("Hub -> %s -> Hub: %d -> %d" % [title, before, after])
	return check(before == 0 and after == 0, title + ": nodos huérfanos")


func exercise() -> void:
	native_start = not OS.get_cmdline_user_args().is_empty()
	root.size = Vector2i(1280, 720) if native_start else Vector2i(1180, 760)
	if native_start:
		if not await on_scene(ROUTES["Character Inspector"]) or not check(current_scene.stage.batch != null and current_scene.stage.batch.items.size() == 3, "El bypass no compuso el lote nativo"):
			quit(1)
			return
		var engine := session_ref(&"native_engine")
		if not check(engine != null, "Inspector sin motor nativo") or not await back(weakref(current_scene), engine):
			quit(1)
			return
	else:
		if not await on_scene(TITLE) or not click(current_scene.get_node("%Continue")) or not click(current_scene.get_node("%Start")):
			quit(1)
			return
		if not await on_scene(HOME) or not await back(weakref(current_scene), session_ref(&"session")) or not check(orphans() == 0, "Home inicial retenida"):
			quit(1)
			return
	if not await on_scene(HUB) or not check(current_scene.is_visible_in_tree() and current_scene.get_node("%Status").text == "Ready to play.", "Hub sin menú o sin DLL"):
		quit(1)
		return
	var probe := Node.new()
	var detected := orphans() == 1
	probe.free()
	if not check(detected and orphans() == 0, "Monitor de huérfanos inactivo o línea de base distinta de cero"):
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not check(RenderingServer.get_current_rendering_method() == "gl_compatibility" and not root.get_texture().get_image().is_empty(), "Falta el framebuffer OpenGL"):
			quit(1)
			return
	for title: String in ROUTES:
		var modes := current_scene.get_node("%Modes")
		var chosen: Button
		for button: Button in modes.get_children():
			if button.text == title:
				chosen = button
		if not check(modes.get_child_count() == ROUTES.size(), "Cantidad de destinos incorrecta") or not await round_trip(title, chosen):
			quit(1)
			return
	quit_frame = get_frame()
	if not click(current_scene.get_node_or_null("%Quit")):
		quit(1)


func write_json(path: String, value: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return check(file != null and file.store_string(JSON.stringify(value)), "No se pudo escribir " + path)


func run() -> void:
	var entry: String = ProjectSettings.get_setting("application/run/main_scene")
	var temp := DirAccess.create_temp("hub-navigation-")
	if not check(entry == TITLE and temp != null, "Escena principal incorrecta o sin temporal"):
		quit(1)
		return
	var folder := temp.get_current_dir()
	var timelines := folder.path_join("timelines.json")
	if not write_json(timelines, Parity.synthetic_tree()) or not write_json(folder.path_join("leaf-assets.json"), {"schemaVersion": 1, "assets": {}, "unsupported": {}}):
		quit(1)
		return
	# --script solo sustituye la escena. Ejecutarla en hijos permite auditar también su apagado.
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--verbose", "--quit-after", "240", "--scene", entry,
		"--script", get_script().resource_path, "--log-file", folder.path_join("child.log")])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	else:
		args.append_array(["--rendering-method", "gl_compatibility", "--rendering-driver", RenderingServer.get_current_rendering_driver_name(), "--audio-driver", "Dummy"])
	for native in [false, true]:
		if native:
			args.append_array(["--", "--compat", "strict", "--leaves", folder, "--offline-code", Parity.synthetic_code(), "--timelines", timelines])
		var output := []
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		var log := "".join(output)
		if not check(code == 0 and log.contains(DONE), "Navegación incompleta (%d):\n%s" % [code, log]):
			quit(1)
			return
		for line in log.split("\n"):
			var lower := line.to_lower()
			if lower.contains("error:") or lower.contains("warning:") or lower.contains("panic") or lower.contains("leaked"):
				push_error("Diagnóstico del proceso: " + line)
				quit(1)
				return
			if line.begins_with("Hub ->") or line.begins_with("Home ->") or line.begins_with(DONE):
				print(line.strip_edges())
	quit(0)
