extends "res://tests/home_plane_gdext.gd"

const Catalog = preload("res://home/news_catalog.gd")
const DOCUMENT := "res://tests/fixtures/news.json"
const Language = preload("res://common/i18n.gd")
var language: Language
var witness_presses := 0


func test_reader() -> void:
	var reader := Catalog.new()
	reader.read()
	check(FileAccess.file_exists(reader.path) and reader.issue.is_empty(), "Catálogo distribuido legible y bilingüe (también puede estar vacío)")
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK and "data/news.json" in cfg.get_value("preset.0", "include_filter", "").split(","), "El preset incluye el JSON crudo")
	reader.path = DOCUMENT
	reader.read()
	check(reader.entries.map(func(row): return row.id) == ["amber", "violet", "first-id"], "Orden civil descendente y desempate por id")
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(DOCUMENT))
	reader.path = folder.path_join("catalog.json")
	for date: String in ["2000-02-29", "0001-01-01", "9999-12-31", "2026-04-30"]:
		var row: Dictionary = raw[0].duplicate(true)
		row.date = date
		check(Store.write_text(reader.path, JSON.stringify([row])).is_empty(), "Crear noticia de calendario")
		reader.read()
		check(reader.issue.is_empty() and reader.entries.size() == 1, "Fecha gregoriana válida: " + date)
	var broken: Array = [["{", "JSON:"], ["{}", "JSON:"], ["[null]", "[0].id"], [JSON.stringify(raw + [raw[1]]), "[3].id"]]
	for date: Variant in ["2026-02-29", "1900-02-29", "2024-04-31", "2026-00-01", "2026-12-00", "0000-10-10", "2026-1-01", "2026-01-09Z", 1]:
		var row: Dictionary = raw[0].duplicate(true)
		row.date = date
		broken.append([JSON.stringify([raw[1], row]), "[1].date"])
	for field: String in ["tag", "title", "summary", "body"]:
		for lang: String in ["en", "es"]:
			var row: Dictionary = raw[0].duplicate(true)
			row[lang][field] = "  " if lang == "en" else null
			broken.append([JSON.stringify([row]), "[0]." + lang + "." + field])
	for bad: Array in broken:
		check(Store.write_text(reader.path, bad[0]).is_empty(), "Crear fixture inválido")
		reader.read()
		check(reader.entries.is_empty() and reader.issue.begins_with(bad[1]), "Diagnóstico sin resultados parciales: " + reader.issue)
	check(DirAccess.remove_absolute(reader.path) == OK, "Eliminar fixture de lectura")
	reader.read()
	check(reader.entries.is_empty() and reader.issue.is_empty() and not FileAccess.file_exists(reader.path), "Ausente no crea archivos ni diagnóstico")


func press_key(key: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)


func add_witness(home: Control) -> Button:
	var b := Button.new()
	b.name = "NewsWitness"
	b.position = Vector2(4, 4)
	b.size = Vector2(40, 25)
	b.pressed.connect(func(): witness_presses += 1)
	home.add_child(b)
	return b


func ink(label: Label) -> int:
	return text_ink(root.get_texture().get_image(), label).get_area()


func interaction(home: UI, nominal: bool) -> void:
	var button: Button = home.plane.controls.bannerbt if nominal else home.get_node("NewsFallback/Headline")
	var arrow: Button = home.plane.controls.newsrightbt if nominal else home.get_node("NewsFallback/Next")
	var title: Label = button.get_node("Lines/Title")
	var date: Label = button.get_node("Lines/Date")
	var lead: Dictionary = home.news.entries[0]
	var witness := add_witness(home)
	await settle()
	check(home.stage.nominal == nominal and home.get_node("NewsFallback").visible != nominal, "Sólo el banner correspondiente al plano")
	check(title.is_visible_in_tree() and title.text == lead.en.title and date.text == Catalog.date_caption(lead.date,"en") and not arrow.disabled, "Titular y fecha EN")
	check(not button.get_global_rect().intersects(arrow.get_global_rect()) and not date.get_global_rect().intersects(title.get_global_rect()), "Título y fecha separados de la flecha")
	if nominal:
		check(not button.get_global_rect().intersects(home.get_node("Plane/Heading").get_global_rect()), "El titular no es el encabezado de personalización")
		var drawn = home.skin.views[home.plane.hosts.news_banner]
		var masked := 0
		for i in drawn.batch.items.size():
			if drawn.batch.items[i].masks.is_empty(): continue
			masked += 1
			check(not drawn.sprites[i].visible, "Contenido incrustado oculto")
		check(drawn.sprites[0].visible and masked == 2, "Máscara del carrusel separada de la tableta: %d" % masked)
	if DisplayServer.get_name() != "headless": check(ink(title) > 0 and ink(date) > 0, "Titular y fecha producen tinta en el framebuffer")
	click_at(button.get_global_rect().get_center())
	await settle()
	var panel := home.get_node_or_null("NewsPanel")
	if not check(panel != null, "Clic en titular abre noticias: %s en %s, foco %s" % [button.get_global_rect(), root.size, root.gui_get_focus_owner()]): return
	var topics: ItemList = panel.get_node("%Topics")
	check(panel.selected == 0 and topics.has_focus() and topics.item_count == 3 and panel.get_node("%Headline").text == title.text, "El titular abre la primera noticia con foco")
	for lang: String in ["es", "en"]:
		language.apply(lang); await settle()
		var article: Label = panel.get_node("%Headline")
		var scroll_box: ScrollContainer = panel.get_node("%Scroll")
		check(title.text == lead[lang].title and article.text == title.text and panel.get_node("%Body").text == lead[lang].body, "El lector muestra la noticia editada completa en " + lang)
		check(button.get_global_rect().grow(1).encloses(title.get_global_rect()) and article.size.x <= scroll_box.size.x + 1 and article.get_line_count() > 1, "Titular contenido en Home y completo en varias líneas en el lector")
	var before := witness_presses
	press_key(KEY_TAB, true)
	check(panel.get_node("%Close").has_focus(), "Shift+Tab no escapa del lector")
	press_key(KEY_TAB)
	check(topics.has_focus(), "Tab vuelve a la lista")
	press_key(KEY_DOWN)
	check(panel.selected == 1 and panel.get_node("%Headline").text == "Violet ink", "La lista responde a flechas")
	click_at(topics.global_position + topics.get_item_rect(2).get_center())
	check(panel.selected == 2 and panel.get_node("%Meta").text.contains("02/29/2024"), "Selección por clic con fecha propia")
	click_at(panel.get_node("%Language").get_global_rect().get_center())
	await settle()
	check(panel.selected == 2 and panel.get_node("%Headline").text == "Día bisiesto" and topics.get_item_text(1) == "Tinta violeta", "Idioma en vivo conserva la selección y traduce la lista")
	check(panel.get_node("%Meta").text == "29/02/2024  ·  Nota" and panel.get_node("%Summary").text == "Entrada anterior" and panel.get_node("%Body").text == "Febrero tiene un día más.", "Fecha civil, etiqueta, resumen y cuerpo ES")
	check(title.text == lead.es.title and date.text == Catalog.date_caption(lead.date,"es") and home.get_node("%Language").selected == 1, "Cambiar la selección no cambia el titular, sólo su idioma")
	click_at(witness.get_global_rect().get_center())
	await settle()
	check(not home.has_node("NewsPanel") and button.has_focus() and witness_presses == before, "Clic exterior consumido, foco restaurado")
	click_at(arrow.get_global_rect().get_center())
	await settle()
	panel = home.get_node_or_null("NewsPanel")
	if not check(panel != null, "Clic en flecha abre el detalle"): return
	check(panel.selected == 1 and panel.get_node("%Headline").text == "Tinta violeta" and title.text == lead.es.title, "Flecha abre la segunda sin cambiar Home")
	var scroll: ScrollContainer = panel.get_node("%Scroll")
	press_key(KEY_TAB)
	press_key(KEY_PAGEDOWN)
	check(scroll.has_focus() and scroll.scroll_vertical > 0, "Desplazar el cuerpo largo con teclado")
	var depth := scroll.scroll_vertical
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = scroll.get_global_rect().get_center()
	wheel.pressed = true
	root.push_input(wheel, true)
	check(scroll.scroll_vertical < depth, "Desplazar el cuerpo con la rueda")
	var weak_panel: WeakRef = weakref(panel)
	press_key(KEY_ESCAPE)
	await settle()
	check(weak_panel.get_ref() == null and arrow.has_focus() and witness_presses == before, "Escape libera el lector, restaura el foco y no activa el testigo")
	click_at(witness.get_global_rect().get_center())
	check(witness_presses == before + 1, "Sin el modal, el mismo clic sí activa el testigo")
	language.apply("en")
	witness.free()


func states(home: UI) -> void:
	var first: Button = home.get_node("NewsFallback/Headline")
	var next: Button = home.get_node("NewsFallback/Next")
	var one := JSON.stringify([home.news.entries[0]])
	home.news.path = folder.path_join("states.json")
	for data: Variant in [one, "[]", "{", null]:
		if data == null: check(DirAccess.remove_absolute(home.news.path) == OK, "Preparar ausencia")
		else: check(Store.write_text(home.news.path, data).is_empty(), "Preparar estado del panel")
		home.news.read()
		home.refresh_skin()
		await settle()
		check(next.disabled and next.accessibility_name.is_empty(), "Con una o ninguna no se anuncia una segunda noticia")
		click_at(next.get_global_rect().get_center())
		check(not home.has_node("NewsPanel"), "Flecha deshabilitada no abre")
		click_at(first.get_global_rect().get_center())
		var panel := home.get_node_or_null("NewsPanel")
		if not check(panel != null, "El lector abre incluso sin noticias"): return
		if data == one: check(panel.selected == 0 and panel.get_node("%Headline").text == home.news.entries[0].en.title, "Con una entrada se puede leer")
		else:
			var notice: Label = panel.get_node("%Notice")
			check(panel.selected == -1 and notice.is_visible_in_tree() and not panel.get_node("%Topics").is_visible_in_tree(), "Estado vacío sin lista")
			check(notice.text.begins_with("Invalid news catalog: JSON:") if data == "{" else notice.text == "No local news yet.", "Diagnóstico distinto de vacío: " + notice.text)
		click_at(panel.get_node("%Close").get_global_rect().get_center())
		await settle()
		check(not home.has_node("NewsPanel") and first.has_focus(), "Botón cerrar accesible")


func cycle(nominal: bool) -> void:
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	root.size = Vector2i(1280, 720) if nominal else Vector2i(1180, 760)
	var home: UI = HOME.instantiate()
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(DOCUMENT))
	for lang: String in ["en", "es"]:
		raw[1][lang].body = (raw[1][lang].body + "\n").repeat(100)
		raw[2][lang].title = (raw[2][lang].title + " ").repeat(18).strip_edges()
		raw[2][lang].body += " · " + str(Time.get_ticks_usec())
	home.news.path = folder.path_join("test-news.json")
	check(Store.write_text(home.news.path, JSON.stringify(raw)).is_empty(), "Fixture bilingüe con cuerpo largo")
	home.store.save_path = private_dir.path_join("slots.dat")
	home.bundle.config_path = private_dir.path_join("home.json")
	root.add_child(home)
	if nominal: home.select_folder(folder, false)
	await interaction(home, nominal)
	if not nominal: await states(home)
	var refs := [weakref(home), weakref(home.news), weakref(home.bundle)]
	home.free()
	await settle()
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(refs.all(func(w): return w.get_ref() == null) and before == 0 and after == 0, "Home y catálogo liberados")
	print("News %s: %d -> %d huérfanos" % ["nominal" if nominal else "fallback", before, after])


func run() -> void:
	set_meta(Navigation.FROM_MENU, true)
	var dir := DirAccess.open("user://")
	folder = dir.get_current_dir().path_join("news-qa-%d" % Time.get_ticks_usec())
	check(DirAccess.make_dir_absolute(folder) == OK, "Crear carpeta de fixtures")
	temp = DirAccess.open(folder)
	private_dir = folder.path_join("settings")
	check(DirAccess.make_dir_absolute(private_dir) == OK, "Crear preferencias aisladas")
	language = root.get_node("I18n")
	language.prefs_path = private_dir.path_join("language.json")
	Navigation.load_native_if_present()
	var native := Navigation.can_use(&"CharaEditorSession")
	check(native != ("--without-dll" in OS.get_cmdline_user_args()), "Modo de prueba explícito con/sin DLL")
	preload("res://tests/economy_fixture.gd").install(self, private_dir)
	test_reader()
	await cycle(false)
	if native and fixture(): await cycle(true)
	temp = null
	remove_meta(UI.ProfileEconomy.ACTIVE)
	remove_fixture(folder)
	check(not DirAccess.dir_exists_absolute(folder), "Fixtures eliminados")
	print("News (%s): %d fallo(s)" % [DisplayServer.get_name(), failures])
	quit(1 if failures else 0)


func remove_fixture(path: String) -> void:
	for child in DirAccess.get_directories_at(path): remove_fixture(path.path_join(child))
	for file in DirAccess.get_files_at(path): check(DirAccess.remove_absolute(path.path_join(file)) == OK, "Eliminar archivo de prueba")
	check(DirAccess.remove_absolute(path) == OK, "Eliminar directorio de prueba")
