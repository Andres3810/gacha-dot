extends SceneTree

const UI = preload("res://home/home.gd")
const HOME = preload("res://home/home.tscn")
const Fixture = preload("res://tests/gdext_parity.gd")
const Bundle = preload("res://common/bundle.gd")
const Store = preload("res://common/local_store.gd")
const Navigation = preload("res://hub/navigation.gd")
const HASH := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
var temp: DirAccess
var folder: String
var private_dir: String
var failures := 0
var manifest := {"schema_version": 1, "source_swf_sha256": HASH, "scale": 1, "modules": {
	"character": {"leaf_assets": "art/index.json", "timelines": {"actor": "actor.json"}},
	"backgrounds": {"leaf_assets": "art/index.json", "timelines": {"backdrop": "back.json", "base": "base.json", "foreground": "front.json"}}}}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func json(name: String, value: Dictionary) -> bool:
	var error := Store.write_text(folder.path_join(name), JSON.stringify(value))
	return check(error.is_empty(), error)


func tree(name: String, id: int, timelines: Array) -> bool:
	return json(name, {"schemaVersion": 2, "swfSha256": HASH, "rootSymbolId": id, "timelines": timelines})


func fixture() -> bool:
	if not check(temp.make_dir("art") == OK, "Crear carpeta del índice"):
		return false
	var assets := {}
	for row: Array in [[60, 20, Color.RED, -10], [61, 20, Color.YELLOW, -10], [100, 40, Color.BLUE, 0], [101, 12, Color.GREEN, 16]]:
		var image := Image.create_empty(row[1], 24 if row[0] == 100 else 12, false, Image.FORMAT_RGBA8)
		image.fill(row[2])
		var png := "%d.png" % row[0]
		if not check(image.save_png(folder.path_join("art").path_join(png)) == OK, "Crear PNG sintético"):
			return false
		assets[str(row[0])] = {"type": "shape", "png": png, "width": row[1], "height": image.get_height(), "offset_x": row[3], "offset_y": {100: 414, 101: 425}.get(row[0], 0)}
	var shifted := Fixture.placed(1, 4, "body")
	shifted.matrix.tx = 2
	var actor := [Fixture.timeline(24343, [[Fixture.placed(1, 2, "char")]]), Fixture.timeline(2, [[Fixture.placed(1, 3, "char")]]),
		Fixture.timeline(3, [[Fixture.placed(1, 4, "body")], [shifted]]), Fixture.timeline(4, [[Fixture.placed(1, 5, "shirt")]]),
		Fixture.timeline(5, [[Fixture.placed(1, 60)], [Fixture.placed(1, 61)], [Fixture.placed(1, 61, "c1")]])]
	var outside := Fixture.placed(1, 101)
	outside.matrix.tx = 100
	return json("art/index.json", {"schemaVersion": 1, "swfSha256": HASH, "assets": assets, "unsupported": {}}) and tree("actor.json", 24343, actor) and tree("back.json", 25165, [Fixture.timeline(25165, [[Fixture.placed(1, 100)]])]) and tree("base.json", 24708, [Fixture.timeline(24708, [[], [Fixture.placed(1, 100)]])]) and tree("front.json", 25649, [Fixture.timeline(25649, [[outside], [Fixture.placed(1, 25648, "fgx")]]), Fixture.timeline(25648, [[Fixture.placed(1, 101)]])]) and json("bundle.json", manifest)


func validate() -> void:
	var path := folder.path_join("bundle.json")
	var g: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	for invalid in ["../actor.json", "a//b.json", "a\\b.json", "nul.json", "con/foo.json", "res://x.json", "absent.json", 3]:
		var bad := manifest.duplicate(true)
		bad.modules.character.timelines.actor = invalid
		json("bundle.json", bad)
		var b := Bundle.new()
		check(not b.open(folder, g) and not b.error.is_empty(), "Rechazar ruta " + str(invalid))
	for mutation: Dictionary in [{"schema_version": 2}, {"schema_version": {}}, {"extra": true}, {"scale": 2}, {"scale": 1.5}, {"source_swf_sha256": "b".repeat(64)}, {"modules": {}}, {"modules": {"other": {}}}]:
		var bad := manifest.duplicate(true)
		bad.merge(mutation, true)
		json("bundle.json", bad)
		check(not Bundle.new().open(folder, g), "Rechazar manifiesto " + str(mutation.keys()))
	var partial := manifest.duplicate(true)
	partial.modules.erase("backgrounds")
	json("bundle.json", partial)
	var partial_bundle := Bundle.new()
	check(partial_bundle.open(folder, g) and not partial_bundle.home_issue().is_empty(), "Bundle parcial válido pero insuficiente para Home")
	var other := manifest.duplicate(true)
	other.modules.ui = {"timelines": {"slots": "other.json"}, "leaf_assets": "art/index.json"}
	json("bundle.json", other)
	json("other.json", {"schemaVersion": 1})
	check(not Bundle.new().open(folder, g), "Validar árboles incluso fuera de Home")
	tree("other.json", 21, [Fixture.timeline(21, [[Fixture.placed(1, 99)]])])
	check(not Bundle.new().open(folder, g), "Validar cierre de hojas también en un módulo opcional")
	tree("other.json", 21, [Fixture.timeline(21, [[Fixture.placed(1, 60)]])])
	check(Bundle.new().open(folder, g), "Módulo opcional válido")
	check(Store.write_text(path, "{").is_empty() and not Bundle.new().open(folder, g), "JSON corrupto")
	check(DirAccess.remove_absolute(path) == OK and not Bundle.new().open(folder, g), "Manifiesto ausente")
	json("bundle.json", manifest)
	check(temp.rename("art/61.png", "art/absent") == OK and not Bundle.new().open(folder, g), "PNG aún no visible ausente")
	check(temp.rename("art/absent", "art/61.png") == OK, "Restaurar PNG")


func new_home() -> UI:
	var home: UI = HOME.instantiate()
	home.bundle.config_path = private_dir.path_join("config.json")
	home.store.save_path = private_dir.path_join("slots.dat")
	root.add_child(home)
	return home


func pixels(home: UI, actor_rgb: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 3:
		await RenderingServer.frame_post_draw
	var view := home.stage.views[0]
	var xf := view.get_global_transform_with_canvas() * view.view.canvas_transform
	var image := root.get_texture().get_image()
	var values := PackedStringArray()
	for x in [8, 14, 20, 36]:
		values.append(image.get_pixelv(Vector2i((xf * Vector2(x, 431)).floor())).to_html(false))
	check(values == PackedStringArray(["0000ff", actor_rgb, "00ff00", "0000ff"]), "Framebuffer final: %s; actor: %s, caja %s" % [values, home.stage.views[1].batch.items, home.stage.views[1].bounds])
	print("Home RGB: " + ", ".join(values))


func set_frame(selector: OptionButton, id: int) -> void:
	var i := selector.get_item_index(id)
	if check(i >= 0, "Selector sin frame " + str(id)):
		selector.select(i)
		selector.item_selected.emit(i)


func exercise() -> void:
	validate()
	var home := new_home()
	if not check(home.session != null and not home.store.protected_save and home.get_node("%BundleStatus").text == "Select a game data folder to get started.", "Primera partida sin bundle ni archivo: " + home.get_node("%SaveStatus").text):
		home.free(); return
	home.get_node("Folder").dir_selected.emit(folder)
	if not check(home.bundle.folder == folder and home.stage.views[1].batch != null, home.get_node("%BundleStatus").text):
		home.free(); return
	await check_layout(home, ["%TopBar", "%Slots", "%Actions"])
	check(not home.stage.views[0].bounds.intersects(home.stage.views[2].bounds), "Fixture: el primer plano cerrado queda fuera del fondo")
	check(home.bundle.indices.size() == 1 and home.bundle.trees.size() == 4, "Deduplicar índice y registrar cuatro raíces")
	var slots := []
	for i in 10:
		var edit: Dictionary = home.session.call(&"set_fields", i, {"displayName": "Slot %d" % i, "shirtId": 1 + i % 2, "biography": "A\nB %d" % i})
		check(edit.ok, "Editar " + str(i))
		slots.append(home.session.call(&"get_all_fields", i).fields)
	home.get_node("%Scenery").pressed.emit()
	check(home.get_node("%Background").is_visible_in_tree(), "Selector dentro de Escenario")
	set_frame(home.get_node("%Background"), 2)
	check(home.session.call(&"get_scene_state").base_frame == 2, "Selector de la base")
	set_frame(home.get_node("%Background"), 1)
	set_frame(home.get_node("%Foreground"), 1)
	home.get_node("%Scenery").pressed.emit()
	var buttons := home.get_node("%Slots")
	for i in 10:
		var button: Button = buttons.get_child(i)
		button.pressed.emit()
		check(button.button_pressed and button.get_node("Caption").text == "Slot %d" % i and home.get_node("%Title").text == "Slot %d" % i and home.session.call(&"get_active_slot") == i, "Botón de slot %d" % i)
		check(home.stage.views[0].batch.items[0].symbol_id == 100 and home.stage.views[1].batch.items[0].symbol_id == 60 + i % 2 and home.stage.views[2].batch.items[0].symbol_id == 101, "Tres capas del slot %d" % i)
		check(FileAccess.get_file_as_string(home.store.save_path) == home.session.call(&"export_save_payload").payload, "Autosave de slot %d" % i)
		if i in [0, 1]:
			await pixels(home, "f20000" if i == 0 else "f2f200")
	home.get_node("%Options").pressed.emit()
	check(home.get_node("%Save").is_visible_in_tree(), "Guardar dentro de Opciones")
	home.get_node("%Save").pressed.emit()
	check(home.get_node("%SaveStatus").text == "Slots saved.", "Guardado manual")
	check(home.session.call(&"set_field", 9, "biography", "Al salir").ok, "Editar antes de salir")
	slots[9] = home.session.call(&"get_all_fields", 9).fields
	var payload: String = home.session.call(&"export_save_payload").payload
	var refs := [weakref(home), weakref(home.session), weakref(home.stage.views[1].sprites[0].texture)]
	home.free()
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Liberar Home, sesión y textura")
	home = new_home()
	check(home.bundle.folder == folder and home.session.call(&"get_active_slot") == 9 and home.session.call(&"export_save_payload").payload == payload, "Restauración física en una segunda sesión, incluido el cambio al salir")
	for i in 10:
		check(home.session.call(&"get_all_fields", i).fields == slots[i], "445 campos restaurados del slot %d" % i)
	home.get_node("%Options").pressed.emit()
	home.get_node("%Clear").pressed.emit()
	check(home.stage.views[1].batch == null and home.bundle.recalled_folder() == "" and home.session.call(&"get_active_slot") == 9, "Limpiar sólo el bundle")
	var save_path := home.store.save_path
	check(home.bundle.remember(folder.path_join("absent")).is_empty(), "Recordar ruta que ya no existe")
	home.free()
	check(Store.write_text(save_path, "corrupt").is_empty(), "Preparar guardado corrupto")
	home = new_home()
	check(home.store.protected_save and home.get_node("%SaveStatus").text.contains(Store.PROTECTED_NOTICE) and home.get_node("%BundleStatus").text == "Could not load game data. Select another folder.", "Offer recovery without displaying a path or parser diagnostic")
	home.get_node("%Slots").get_child(2).pressed.emit()
	home.free()
	check(FileAccess.get_file_as_string(save_path) == "corrupt", "Ni el slot ni la salida pisan un guardado corrupto")
	home = new_home()
	home.get_node("%Options").pressed.emit()
	home.get_node("%Save").pressed.emit()
	check(not home.store.protected_save and FileAccess.get_file_as_string(save_path) == home.session.call(&"export_save_payload").payload, "Reemplazo explícito del archivo corrupto")
	home.free()


func check_layout(screen: Control, bars: Array) -> void:
	for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		for _frame in 5:
			await process_frame
		var viewport := Rect2(Vector2.ZERO, resolution)
		for path: String in bars:
			var bar: Control = screen.get_node(path)
			check(bar.is_visible_in_tree() and viewport.encloses(bar.get_global_rect()), "%s fuera de %s: %s" % [path, resolution, bar.get_global_rect()])
		var stage = screen.get_node("%Stage")
		var frame: Control = stage.get_node("Frame")
		check(stage.clip_contents and frame.clip_contents and viewport.encloses(frame.get_global_rect()), "Marco recortado dentro del visor")
		var boxes := []
		for v in stage.views:
			boxes.append(v.view.canvas_transform * v.bounds)
		var local := Rect2(Vector2.ZERO, frame.size)
		check(boxes[0].grow(1).encloses(local), "El fondo cubre el marco: %s vs %s" % [boxes[0], local])
		if screen is UI:
			check(frame.get_global_rect().is_equal_approx(viewport), "Home debe llenar el viewport: %s vs %s" % [frame.get_global_rect(), viewport])
			check(is_equal_approx(boxes[0].size.aspect(), stage.views[0].bounds.size.aspect()), "Home no debe deformar el fondo")
			if stage.nominal:
				# La sombra puede tocar la barra; el registro del actor, no sus bounds, fija los pies.
				var foot: Vector2 = stage.views[1].view.canvas_transform * Vector2(0,425)
				var expected: Vector2 = screen.plane.get_transform() * Vector2(stage.actor_x, stage.FEET[stage.zoom_step])
				check(foot.distance_to(expected) <= 1 and (stage.zoom_step != 0 or foot.y < screen.get_node("%NavBar").position.y), "Registro del actor: %s vs %s" % [foot, expected])
			else:
				check(local.grow(1).encloses(boxes[1]) and boxes[1].end.y < screen.get_node("%NavBar").position.y, "Actor recortado o detrás de la navegación: " + str(boxes[1]))
		elif stage.fill_aperture:
			check(is_equal_approx(boxes[0].size.aspect(), stage.views[0].bounds.size.aspect()) and (absf(boxes[0].size.x-local.size.x) <= 1 or absf(boxes[0].size.y-local.size.y) <= 1), "El fondo cubre la abertura sin estirarse ni ampliar de más")
			check(local.grow(1).encloses(boxes[1]), "Actor fuera de la abertura del Personalizador")
		else:
			check(local.grow(1).encloses(boxes[0]), "El Personalizador conserva el fondo completo")
		check(boxes[0].grow(1).encloses(boxes[1]), "Actor dentro del fondo: %s vs %s" % [boxes[1], boxes[0]])


func run() -> void:
	Navigation.load_native_if_present()
	temp = DirAccess.create_temp("home-bundle-")
	if not check(temp != null and Navigation.can_use(&"CharaEditorSession"), "Temporal y DLL requeridos"):
		quit(1); return
	folder = temp.get_current_dir()
	private_dir = "user://".path_join(folder.get_file())
	if not check(DirAccess.make_dir_absolute(private_dir) == OK, "Crear user:// aislado"):
		quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if fixture():
		await exercise()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0, "Huérfanos al cerrar el editor")
	for name in DirAccess.get_files_at(private_dir):
		check(name in ["config.json", "slots.dat"], "Temporal de escritura sobrante")
		check(DirAccess.remove_absolute(private_dir.path_join(name)) == OK, "Limpiar archivo de prueba")
	check(DirAccess.remove_absolute(private_dir) == OK, "Limpiar user:// de prueba")
	temp = null
	check(not DirAccess.dir_exists_absolute(folder), "Liberar carpeta de bundle temporal")
	print("%s: %d fallo(s), %d -> %d huérfanos" % [get_script().resource_path.get_file(), failures, before, after])
	quit(1 if failures else 0)
