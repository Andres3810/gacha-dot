extends "res://tests/customizer_gdext.gd"
# Idioma de la interfaz (6.9a): inglés por defecto aunque el sistema esté en otro idioma,
# cambio en vivo desde Opciones con eventos de puntero, persistencia en un proceso nuevo,
# archivos vecinos intactos y catálogo español completo.
# Con DLL: sin argumentos. En una copia sin DLL: -- --without-dll.

const Language = preload("res://common/i18n.gd")
const Spanish = preload("res://common/i18n_es.gd")
const Economy = preload("res://tests/economy_fixture.gd")
const REOPEN := "--check-saved-language"
const CHILD_OK := "I18n reopened OK"
const SCREENS := ["res://hub/hub.tscn", "res://scenes/main.tscn", "res://customizer/customizer.tscn",
	"res://minigames/mascot_whack.tscn", "res://minigames/lemo_yuni_dance.tscn", "res://minigames/memory_match.tscn",
	"res://minigames/usagi_vs_neko.tscn", "res://combat/combat.tscn"]
const TEXTS := ["text", "placeholder_text", "tooltip_text", "title", "dialog_text", "accessibility_name", "accessibility_description"]
const NAV := ["%Customizer", "%Scenery", "%Gacha", "%Units", "%Combat", "%Minigames", "%Options"]
const NAV_EN := ["Edit", "Studio", "Gacha", "Slots", "Battle", "Mini Games", "Options"]
const NAV_ES := ["Editar", "Estudio", "Gacha", "Slots", "Combate", "Minijuegos", "Opciones"]
# Nombres propios, marcas y códigos que se escriben igual en los dos idiomas.
const SAME := ["Gacha Dot", "Gacha", "Slots", "Hub", "Home", "Mascot Whack!", "Lemo & Yuni Dance!", "Memory Match",
	"Usagi vs. Neko", "Lemo  ·  WASD", "LOW", "MEDIUM", "Strict", "Legacy", "DrawList JSON", "Timelines v2", "Nearest"]
# Fuentes con español legítimo: el catálogo y los términos de spec/ que sirven de clave.
const SPANISH_SOURCES := ["res://common/i18n_es.gd", "res://units/spanish.gd", "res://customizer/control_table.gd", "res://customizer/control_labels.gd"]
const SPANISH_LITERALS := ["Español"]

var language: Language
var audio: Node
var letters := RegEx.create_from_string("[A-Za-z]{2,}")
var accents := RegEx.create_from_string("[áéíóúñüÁÉÍÓÚÑÜ¿¡]")
var marker := RegEx.create_from_string("%[-+0-9.]*[a-zA-Z%]")
var color := RegEx.create_from_string("^#[0-9A-Fa-f]{6}$")


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 2: await RenderingServer.frame_post_draw


func click_at(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func isolate(node: Node) -> void:
	if "bundle" in node and node.bundle != null: node.bundle.config_path = private_dir.path_join("config.json")
	if "store" in node and node.store != null: node.store.save_path = private_dir.path_join("slots.dat")


func files(dir: String, extension: String, out: PackedStringArray) -> void:
	for name in DirAccess.get_directories_at(dir):
		if not name.begins_with(".") and name not in ["tests", "native"]: files(dir.path_join(name), extension, out)
	for name in DirAccess.get_files_at(dir):
		if name.get_extension() == extension: out.append(dir.path_join(name))


# Literales de cadena de una línea de GDScript, sin sus comentarios.
func literals(line: String) -> PackedStringArray:
	var found := PackedStringArray()
	var i := 0
	while i < line.length():
		var c := line[i]
		if c == "#": break
		if c == "\"" or c == "'":
			var end := i + 1
			while end < line.length() and line[end] != c:
				end += 2 if line[end] == "\\" else 1
			found.append(line.substr(i + 1, end - i - 1))
			i = end
		i += 1
	return found


# Un texto con palabras que no sea un nombre propio ni un código de color.
func wording(text: String) -> bool:
	return letters.search(text) != null and not SAME.has(text) and color.search(text) == null


func markers(text: String) -> PackedStringArray:
	var found := PackedStringArray()
	for hit in marker.search_all(text): found.append(hit.get_string())
	return found


# Catálogo: toda clave fija de escenas y scripts tiene español, con los mismos marcadores
# de formato, y no queda texto español fuera del catálogo.
func check_catalog() -> void:
	var messages := Spanish.MESSAGES.duplicate()
	messages.merge(preload("res://units/spanish.gd").MESSAGES)
	for key: String in messages:
		var value: Variant = messages[key]
		check(value is String and not value.is_empty() and markers(key) == markers(value), "Entrada del catálogo sin texto o con otros marcadores: " + key)
	var scenes := PackedStringArray()
	files("res://", "tscn", scenes)
	var property := RegEx.create_from_string("(?m)^(?:%s) = \"((?:[^\"\\\\]|\\\\.)*)\"$" % "|".join(TEXTS))
	var fixed := 0
	for path in scenes:
		for hit in property.search_all(FileAccess.get_file_as_string(path).replace("\r", "")):
			var text: Variant = str_to_var("\"" + hit.get_string(1) + "\"")
			fixed += 1
			check(text is String and (messages.has(text) or not wording(text)), "%s: texto de escena sin español: %s" % [path, hit.get_string(1)])
	var scripts := PackedStringArray()
	files("res://", "gd", scripts)
	# Los términos de spec/ que la tabla generada usa como clave no son texto de interfaz.
	var terms := PackedStringArray()
	for line in FileAccess.get_file_as_string("res://customizer/control_table.gd").split("\n"): terms.append_array(literals(line))
	var call := RegEx.create_from_string("\\b(?:tr|atr|T)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	var composed := 0
	for path in scripts:
		var source := FileAccess.get_file_as_string(path).replace("\r", "")
		for hit in call.search_all(source):
			var text: Variant = str_to_var("\"" + hit.get_string(1) + "\"")
			composed += 1
			check(text is String and messages.has(text), "%s: tr() sin español: %s" % [path, hit.get_string(1)])
		if path in SPANISH_SOURCES: continue
		for line in source.split("\n"):
			for text in literals(line):
				if accents.search(text) == null or text in SPANISH_LITERALS: continue
				var term := text.strip_edges()
				check(Array(terms).any(func(known: String): return known.begins_with(term)), "%s: texto español fuera del catálogo: %s" % [path, text])
	check(scenes.size() >= 10 and scripts.size() >= 30 and fixed >= 100 and composed >= 200, "Inventario de fuentes incompleto: %d escenas, %d scripts, %d fijos, %d compuestos" % [scenes.size(), scripts.size(), fixed, composed])
	print("Catálogo: %d mensajes; %d textos de %d escenas y %d llamadas de %d scripts con español" % [messages.size(), fixed, scenes.size(), composed, scripts.size()])


# Textos tal como los traduce cada nodo, por ruta. Los de traducción desactivada son datos
# del usuario o nombres de idioma y se anotan aparte.
func shown(node: Node, path: String, out: Dictionary, user: Dictionary) -> void:
	# Diálogo de archivos del motor; en Windows se usa el del sistema.
	if node is FileDialog: return
	var rows := {}
	for name: String in TEXTS:
		# El contenido de un campo de texto lo escribe el usuario; su texto de ayuda no.
		if name == "text" and (node is LineEdit or node is TextEdit): continue
		if name in node and node.get(name) is String: rows[name] = node.get(name)
	if node is OptionButton or node is PopupMenu or node is ItemList:
		for i in node.item_count: rows["item%d" % i] = node.get_item_text(i)
	if node is TabBar:
		for i in node.tab_count: rows["tab%d" % i] = node.get_tab_title(i)
	for name: String in rows:
		if rows[name].is_empty(): continue
		if node.can_auto_translate(): out[path + ":" + name] = node.atr(rows[name])
		else: user[path + ":" + name] = rows[name]
	for child in node.get_children(true):
		# Los nombres automáticos cambian entre instancias; la posición no.
		var step := str(child.name) if not str(child.name).begins_with("@") else "%s#%d" % [child.get_class(), child.get_index(true)]
		shown(child, path + "/" + step, out, user)


func texts(node: Node) -> Array:
	var out := {}
	var user := {}
	shown(node, "", out, user)
	return [out, user]


func untranslated(en: Dictionary, es: Dictionary, where: String) -> void:
	check(en.size() >= 3 and en.keys() == es.keys(), "%s: los dos idiomas no muestran los mismos controles" % where)
	for key: String in en:
		var text: String = en[key]
		if es.get(key) != text or not wording(text) or Spanish.MESSAGES.get(text) == text: continue
		check(false, "%s sin traducir: %s = %s" % [where, key, text])


func screen_texts(path: String) -> Array:
	var node: Node = load(path).instantiate()
	root.add_child(node)
	for i in 3: await process_frame
	var found := texts(node)
	node.free()
	await process_frame
	return found


func screens() -> void:
	for path: String in SCREENS:
		var before := orphans()
		language.apply("en")
		var en: Array = await screen_texts(path)
		language.apply("es")
		var es: Array = await screen_texts(path)
		untranslated(en[0], es[0], path)
		check(en[1] == es[1], "%s: un dato del usuario cambió con el idioma" % path)
		check(before == 0 and orphans() == 0, "%s: huérfanos al cambiar de idioma" % path)
	language.apply("en")


func caption(home: UI, path: String) -> Label:
	return home.get_node(path).get_node("Caption")


func shown_nav(home: UI) -> Array:
	return NAV.map(func(path: String): return caption(home, path).atr(caption(home, path).text))


func nav_pixels(home: UI) -> PackedByteArray:
	if DisplayServer.get_name() == "headless": return PackedByteArray()
	# Ni el foco ni el hover del último clic forman parte del cambio de idioma.
	root.gui_release_focus()
	var move := InputEventMouseMotion.new()
	move.position = Vector2(1, 1)
	move.global_position = move.position
	root.push_input(move, true)
	await settle()
	return root.get_texture().get_image().get_region(Rect2i(home.get_node("%NavBar").get_global_rect())).get_data()


func options_layout(home: UI) -> void:
	var panel: Control = home.get_node("%OptionsPanel")
	for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		await settle()
		var area := Rect2(Vector2.ZERO, resolution)
		var rect := panel.get_global_rect()
		check(panel.is_visible_in_tree() and area.grow(0.01).encloses(rect) and panel.get_node("Routes").get_global_rect().end.y <= home.options_navigation.buttons.home.get_global_rect().position.y, "Options controls stay above their own navigation at %s: %s" % [resolution, rect])
		var cards := []
		for column: Control in [panel.get_node("Settings"), panel.get_node("Library"), panel.get_node("Routes")]:
			var card := column.get_global_rect()
			check(rect.encloses(card) and cards.all(func(r: Rect2): return not r.intersects(card)), "Opciones recortadas o solapadas en %s: %s" % [resolution,column.name])
			cards.append(card)
		var selector: OptionButton = home.get_node("%Language")
		var label: Label = selector.get_parent().get_child(0)
		check(selector.is_visible_in_tree() and selector.size.x >= 100 and not label.get_global_rect().intersects(selector.get_global_rect()), "Selector de idioma sin sitio en %s" % resolution)
		for path: String in ["%MuteBGM", "%BGM", "%MuteSFX", "%SFX", "%PauseAnimation"]:
			var control: Control = home.get_node(path)
			check(control.is_visible_in_tree() and rect.encloses(control.get_global_rect()), "Idioma, audio y animación juntos en Opciones: " + path)


# Elige un idioma como lo haría el jugador: clic en el selector y clic en la fila del menú.
func choose_language(home: UI, code: String) -> bool:
	var selector: OptionButton = home.get_node("%Language")
	var index: int = Language.LANGUAGES.keys().find(code)
	click_at(selector.get_global_rect().get_center())
	var popup := selector.get_popup()
	await settle()
	if not check(popup.visible and popup.item_count == Language.LANGUAGES.size(), "El selector de idioma no abrió su menú"): return false
	# El menú descarta las pulsaciones inmediatas a su apertura.
	await create_timer(0.5).timeout
	var panel := popup.get_theme_stylebox("panel")
	var top := panel.get_margin(SIDE_TOP)
	var rows := popup.size.y - top - panel.get_margin(SIDE_BOTTOM)
	click_at(Vector2(popup.position) + Vector2(popup.size.x / 2.0, top + rows * (index + 0.5) / popup.item_count))
	await settle()
	if language.dirty: await language.preference_result
	return check(not popup.visible and selector.selected == index, "El clic no eligió %s" % Language.LANGUAGES[code])


func neighbors() -> Dictionary:
	var found := {}
	for name in DirAccess.get_files_at(private_dir):
		if name != "ui_preferences.json": found[name] = FileAccess.get_sha256(private_dir.path_join(name))
	return found


func reopen(code: String) -> bool:
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--quit-after", "240"])
	if DisplayServer.get_name() == "headless": args.append("--headless")
	else: args.append_array(["--rendering-method", "gl_compatibility", "--rendering-driver", RenderingServer.get_current_rendering_driver_name(), "--audio-driver", "Dummy"])
	args.append_array(["--script", get_script().resource_path, "--", REOPEN, language.prefs_path, code])
	var output := []
	var status := OS.execute(OS.get_executable_path(), args, output, true)
	var log := "".join(output)
	for line in log.split("\n"):
		var lower := line.to_lower()
		if lower.contains("error") or lower.contains("warning") or lower.contains("leaked"):
			return check(false, "Diagnóstico del proceso nuevo: " + line)
	return check(status == 0 and log.contains(CHILD_OK), "Reinicio en un proceso nuevo (%d): %s" % [status, log])


# Proceso nuevo: sólo lee el archivo que dejó el anterior.
func reopened(path: String, code: String) -> void:
	check(language.language == "en" and TranslationServer.get_locale() == "en", "Un arnés no lee la preferencia real del usuario")
	language.prefs_path = path
	var saved := FileAccess.get_file_as_string(path)
	language.restore()
	check(language.language == code and TranslationServer.get_locale() == code and language.preference_issue.is_empty(), "Idioma restaurado en un proceso nuevo")
	check(Engine.max_fps == 240 and language.fps_limit == 240 and language.welcome_seen, "Frame cap and welcome state restored in fresh process")
	var hud = root.get_node("RenderProfiler")
	var open := InputEventKey.new(); open.keycode = KEY_F5; open.pressed = true; root.push_input(open,true)
	check(language.profiler_corner == 1 and hud.panel.anchor_right == 1 and hud.panel.anchor_bottom == 1, "Restored HUD opens at bottom right in fresh process")
	root.push_input(open,true)
	var home := new_home()
	await settle()
	check(shown_nav(home) == (NAV_ES if code == "es" else NAV_EN), "Home del proceso nuevo en otro idioma: %s" % [shown_nav(home)])
	check(home.get_node("%Language").selected == Language.LANGUAGES.keys().find(code), "Selector desalineado al reiniciar")
	check(home.get_node("%MuteBGM").text.begins_with("Música" if code == "es" else "Music"), "Texto compuesto del proceso nuevo")
	home.free()
	await process_frame
	check(FileAccess.get_file_as_string(path) == saved, "Abrir no reescribe la preferencia")
	if failures == 0: print(CHILD_OK)


func live_switch(native: bool) -> void:
	var prefs := language.prefs_path
	var home := new_home()
	if native:
		home.select_folder(folder)
		home.get_node("%Options").pressed.emit()
		home.get_node("%Save").pressed.emit()
		home.close_panel()
	else:
		check(Store.write_text(private_dir.path_join("slots.dat"), "centinela").is_empty(), "Centinela de slots")
	home.get_node("%BGM").value = 37
	home.free()
	await process_frame
	# Una Home recién abierta desde los archivos, igual a la que se comparará después.
	home = new_home()
	current_scene = home
	root.size = Vector2i(1180, 760)
	await settle()
	var refs := [weakref(home), weakref(home.get_node("%Language")), weakref(home.get_node("%Language").get_popup())]
	check(not FileAccess.file_exists(prefs), "El arranque no crea el archivo de idioma")
	check(shown_nav(home) == NAV_EN and NAV.map(func(p: String): return caption(home, p).text) == NAV_EN, "Barra inferior en inglés: %s" % [shown_nav(home)])
	check(home.get_node("%MuteBGM").text == "Music 37% · Mute", "Texto compuesto en inglés: " + home.get_node("%MuteBGM").text)
	if native: check(home.get_node("%BundleStatus").text.begins_with("Active slot "), "Estado de personaje en inglés")
	else: check(home.get_node("%BundleStatus").text == "Character editing is unavailable.", "Aviso sin DLL en inglés")
	var before := neighbors()
	check(before.has("audio_preferences.json") and before.has("profile_economy.json") and before.has("slots.dat") and (not native or before.has("config.json")), "Archivos vecinos presentes: %s" % [before.keys()])
	click_at(home.get_node("%Options").get_global_rect().get_center())
	await options_layout(home)
	root.size = Vector2i(1180, 760)
	await settle()
	var selector: OptionButton = home.get_node("%Language")
	var label: Label = selector.get_parent().get_child(0)
	check(label.atr(label.text) == "Language" and selector.item_count == 2 and selector.get_item_text(0) == "English" and selector.get_item_text(1) == "Español" and selector.selected == 0, "Selector Language: English / Español")
	var english := texts(home)
	var english_pixels := await nav_pixels(home)
	var width: float = caption(home, "%Minigames").get_minimum_size().x
	if not await choose_language(home, "es"): return
	check(language.language == "es" and TranslationServer.get_locale() == "es" and FileAccess.get_file_as_string(prefs) == "{\"language\":\"es\"}", "Español elegido y guardado: " + FileAccess.get_file_as_string(prefs))
	check(shown_nav(home) == NAV_ES and label.atr(label.text) == "Idioma", "Barra inferior en español sin reiniciar: %s" % [shown_nav(home)])
	check(caption(home, "%Minigames").get_minimum_size().x != width, "Los botones no se volvieron a medir con el texto nuevo")
	check(home.get_node("%MuteBGM").text == "Música 37% · Silenciar", "Texto compuesto en español: " + home.get_node("%MuteBGM").text)
	if native: check(home.get_node("%BundleStatus").text.begins_with("Casilla activa "), "Estado de personaje en español")
	else: check(home.get_node("%BundleStatus").text == "La edición de personajes no está disponible.", "Aviso sin DLL en español")
	check(home.get_node("%OptionsPanel").visible and selector.get_item_text(0) == "English", "Opciones sigue abierta y los nombres de idioma no se traducen")
	var spanish := texts(home)
	untranslated(english[0], spanish[0], "Home")
	check(english[1].keys() == spanish[1].keys(), "Datos del usuario estables al cambiar de idioma")
	var spanish_pixels := await nav_pixels(home)
	if not english_pixels.is_empty(): check(spanish_pixels != english_pixels, "El framebuffer no cambió con el idioma")
	check(neighbors() == before, "El idioma tocó slots, audio, economía o el bundle recordado")
	check(Array(DirAccess.get_files_at(private_dir)).count("ui_preferences.json") == 1 and DirAccess.get_files_at(private_dir).size() == before.size() + 1, "Escritura atómica sin temporales: %s" % [DirAccess.get_files_at(private_dir)])
	language.choose_fps(240)
	check(language.persist(true), "Remember welcome before rotating the HUD")
	var hud = root.get_node("RenderProfiler")
	# Exercise the real chord while Options contains no focused text editor.
	root.gui_release_focus()
	for code in [KEY_F5, KEY_F2, KEY_F5]:
		var e := InputEventKey.new(); e.keycode = code; e.pressed = true; e.shift_pressed = code == KEY_F2; root.push_input(e,true)
	check(not hud.visible and language.profiler_corner == 1 and neighbors() == before, "Rotating atomically changes only UI preferences")
	if not reopen("es"): return
	for i in 3: language.rotate_profiler()
	check(language.persist(false), "Restore initial welcome state")
	language.choose_fps(60)
	# La misma pantalla, abierta de cero en español, muestra exactamente lo mismo.
	home.free()
	await process_frame
	home = new_home()
	current_scene = home
	await settle()
	refs.append(weakref(home))
	click_at(home.get_node("%Options").get_global_rect().get_center())
	await settle()
	check(texts(home) == spanish, "Cambiar en vivo no equivale a abrir en español")
	if not await choose_language(home, "en"): return
	check(language.language == "en" and TranslationServer.get_locale() == "en" and FileAccess.get_file_as_string(prefs) == "{\"language\":\"en\"}", "Vuelta al inglés guardada")
	check(texts(home) == english and caption(home, "%Minigames").get_minimum_size().x == width, "La vuelta al inglés no restauró todos los textos")
	if not english_pixels.is_empty(): check(await nav_pixels(home) == english_pixels, "La vuelta al inglés no restauró el framebuffer")
	check(neighbors() == before, "La vuelta al inglés tocó archivos vecinos")
	home.free()
	current_scene = null
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Home o su selector de idioma retenidos")


# Preferencia ilegible o ajena: inglés, aviso y archivo intacto.
func damaged() -> void:
	var prefs := language.prefs_path
	for bad: String in ["{", "[]", "{\"language\":\"fr\"}", "{\"language\":3}", "{\"language\":\"es\",\"extra\":1}"]:
		language.apply("es")
		check(Store.write_text(prefs, bad).is_empty(), "Preparar preferencia dañada")
		language.restore()
		check(language.language == "en" and TranslationServer.get_locale() == "en" and not language.preference_issue.is_empty() and FileAccess.get_file_as_string(prefs) == bad, "Preferencia dañada sin inglés, sin aviso o sobrescrita: " + bad)
	var bad_corner := '{"language":"es","fps_limit":90,"welcome_seen":true,"profiler_corner":"center"}'
	check(Store.write_text(prefs, bad_corner).is_empty(), "Prepare invalid corner only")
	language.restore()
	check(language.profiler_corner == 0 and not language.preference_issue.is_empty() and language.language == "es" and language.fps_limit == 90 and language.welcome_seen and FileAccess.get_file_as_string(prefs) == bad_corner, "Invalid corner does not reset unrelated preferences or rewrite the file")
	check(DirAccess.remove_absolute(prefs) == OK, "Quitar la preferencia")
	language.apply("es")
	language.restore()
	check(language.language == "en" and language.preference_issue.is_empty() and not FileAccess.file_exists(prefs), "Sin archivo: inglés, sin aviso y sin crearlo")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	Navigation.load_native_if_present()
	var native := Navigation.can_use(&"CharaEditorSession") and Navigation.can_use(&"CharaEngine")
	# Las escenas del recorrido no son arranques CLI; los argumentos pertenecen a la prueba.
	set_meta(Navigation.FROM_MENU, true)
	language = root.get_node("I18n")
	audio = root.get_node("ViewerAudio")
	temp = DirAccess.create_temp("viewer-i18n-")
	if not check(temp != null, "Temporal requerido"):
		quit(1); return
	folder = temp.get_current_dir()
	private_dir = folder.path_join("perfil")
	check(DirAccess.make_dir_absolute(private_dir) == OK, "Perfil aislado")
	var before := orphans()
	var audio_path: String = audio.prefs_path
	audio.prefs_path = private_dir.path_join("audio_preferences.json")
	check(Store.write_text(private_dir.path_join("profile_economy.json"), JSON.stringify(Economy.Profile.initial())).is_empty(), "Perfil económico aislado")
	Economy.install(self, private_dir)
	node_added.connect(isolate)
	if args.size() == 3 and args[0] == REOPEN:
		await reopened(args[1], args[2])
	elif check(native != ("--without-dll" in args), "Ejecutar normalmente con DLL, o -- --without-dll en una copia sin ella"):
		check(Language.DEFAULT == "en" and Language.LANGUAGES.keys() == ["en", "es"] and language.language == "en" and TranslationServer.get_locale() == "en", "Arranque en inglés con el sistema en " + OS.get_locale())
		check(language.prefs_path == "user://ui_preferences.json", "Archivo propio de preferencias de interfaz")
		language.prefs_path = private_dir.path_join("ui_preferences.json")
		check_catalog()
		if not native or fixture():
			await live_switch(native)
			damaged()
			await screens()
	if current_scene != null: current_scene.free()
	language.apply("en")
	audio.prefs_path = audio_path
	node_added.disconnect(isolate)
	remove_meta(Economy.Profile.ACTIVE)
	for i in 3: await process_frame
	var after := orphans()
	check(before == 0 and after == 0, "Huérfanos al cerrar la prueba de idioma")
	temp = null
	check(not DirAccess.dir_exists_absolute(folder), "Temporal sin limpiar")
	if args.size() != 3:
		print("Idioma (%s, %s, sistema %s): %d fallo(s), %d -> %d huérfanos" % [DisplayServer.get_name(), "DLL" if native else "sin DLL", OS.get_locale(), failures, before, after])
	quit(1 if failures else 0)
