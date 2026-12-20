extends "res://tests/home_bundle_persistence_gdext.gd"

const EDITOR := "res://customizer/customizer.tscn"


func go(button: Button, destination: String) -> bool:
	button.pressed.emit()
	for _i in 15:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == destination:
			return true
	return check(false, "No se abrió " + destination)


func find_field(key: String) -> bool:
	var search: LineEdit = current_scene.get_node("%Search")
	search.text = key
	search.text_changed.emit(key)
	return check(current_scene.selected >= 0 and current_scene.catalog[current_scene.selected].name == key, "No se encontró " + key)


func framebuffer_actor() -> String:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var actor = current_scene.stage.views[1]
	var point: Vector2 = actor.get_global_transform_with_canvas() * actor.view.canvas_transform * actor.bounds.get_center()
	return root.get_texture().get_image().get_pixelv(Vector2i(point.floor())).to_html(false)


func inspect_editor() -> void:
	var ui = current_scene
	await check_layout(ui, ["%Toolbar", "%Panels", "%Fields", "%SaveStatus"])
	var tabs: TabBar = ui.get_node("%Categories")
	var fields: ItemList = ui.get_node("%Fields")
	var seen := {}
	for i in tabs.tab_count:
		tabs.current_tab = i
		check(fields.item_count > 0, "Categoría vacía " + tabs.get_tab_title(i))
		for j in fields.item_count:
			var index: int = fields.get_item_metadata(j)
			check(not seen.has(index), "Campo duplicado: %d" % index)
			seen[index] = true
	check(seen.size() == 445, "Catálogo accesible desde las seis pestañas")
	ui.get_node("%Scenery").button_pressed = false
	check(not ui.stage.views[0].visible and ui.stage.views[1].visible and not ui.stage.views[2].visible, "Sólo personaje")
	ui.get_node("%Scenery").button_pressed = true
	if not find_field("poseId"): return
	check(ui.get_node("%Number").max_value == ui.catalog[16].max and not ui.get_node("%PaletteScroll").visible, "Rango nativo y feedback no RGB")
	var previous: Dictionary = ui.stage.views[1].batch.items[0].matrix
	ui.get_node("%Next").pressed.emit()
	check(ui.stage.views[1].batch.parameters.pose == 2 and ui.stage.views[1].batch.items[0].matrix != previous, "La pose cambió la colocación real")
	if not find_field("shirtId"): return
	ui.get_node("%Number").value = 3
	check(ui.stage.views[1].batch.items[0].symbol_id == 61, "Cambio de hoja de camisa")
	if not find_field("shirtRgb1"): return
	var grid: GridContainer = ui.get_node("%Palette")
	var colors: PackedStringArray = ui.session.get_ui_palette().ui
	check(grid.get_child_count() == 336 and grid.is_visible_in_tree(), "Paleta de 336 botones visibles mediante scroll")
	var before: Dictionary = ui.stage.views[1].batch.items[0].color_transform
	var gl := DisplayServer.get_name() != "headless"
	var pixel := ""
	if gl: pixel = await framebuffer_actor()
	var swatch := colors.find("F0B088")
	grid.get_child(swatch).pressed.emit()
	var rgb := "0x" + colors[swatch]
	check(ui.values.shirtRgb1 == rgb and ui.get_node("%ColorPreview").color == Color(colors[swatch]), "Muestra y campo RGB actualizados")
	check(before != ui.stage.views[1].batch.items[0].color_transform, "Cambió el tinte del DrawList")
	if gl:
		var after := await framebuffer_actor()
		check(pixel != after and after != "0000ff", "Pintar debe cambiar el framebuffer del personaje, no sólo la UI")
		print("Personalizador RGB: %s -> %s" % [pixel, after])
	ui.get_node("%Panels").current_tab = 1
	await check_layout(ui, ["%Toolbar", "%ExportText", "%ImportText", "%Apply", "%SaveStatus"])
	var edited: Dictionary = ui.values.duplicate()
	var code: String = ui.get_node("%ExportText").text
	check(ui.get_node("%ExportText").editable == false and code == ui.session.export_offline_code(2).code, "Exportación en vivo del slot editado")
	ui.get_node("%Slots").get_child(3).pressed.emit()
	ui.get_node("%ImportText").text = code
	ui.get_node("%Mask").select(1)
	ui.get_node("%Apply").pressed.emit()
	check(ui.values.shirtId == 3 and ui.values.shirtRgb1 == rgb and ui.values.poseId == 1, "Pegado parcial de ropa sin pose")
	ui.get_node("%Slots").get_child(4).pressed.emit()
	ui.get_node("%Mask").select(0)
	ui.get_node("%Apply").pressed.emit()
	check(ui.values == edited and ui.get_node("%ExportText").text == code and ui.stage.views[1].batch.parameters.pose == 2, "Importación completa, incluida la vista previa")
	var payload: String = ui.session.export_save_payload().payload
	var tokens := code.split("|")
	tokens[444] = colors[264]
	ui.get_node("%Mode").select(1)
	for invalid in ["malformado", "|".join(tokens)]:
		ui.get_node("%ImportText").text = invalid
		ui.get_node("%Apply").pressed.emit()
		check(ui.get_node("%SaveStatus").text.begins_with("Import rejected:") and ui.session.export_save_payload().payload == payload, "Importación inválida sin mutaciones, incluso en la política")
	tokens = code.split("|")
	tokens[43] = "3.5"
	ui.get_node("%ImportText").text = "|".join(tokens)
	ui.get_node("%Apply").pressed.emit()
	check(ui.session.get_scene_state().mode == "legacy" and ui.values.shirtId == 3, "Importación legacy")
	ui.get_node("%Save").pressed.emit()
	check(FileAccess.get_file_as_string(ui.store.save_path) == ui.session.export_save_payload().payload, "Guardar explícito")


func exercise() -> void:
	var home := new_home()
	current_scene = home
	home.select_folder(folder)
	home.get_node("%Slots").get_child(2).pressed.emit()
	var refs := [weakref(home), weakref(home.session), weakref(home.stage.views[1].sprites[0].texture)]
	if not await go(home.get_node("%Customizer"), EDITOR): return
	check(refs[0].get_ref() == null and current_scene.session == refs[1].get_ref() and current_scene.stage.views[1].sprites[0].texture == refs[2].get_ref(), "Transferir bundle y sesión sin retener Home ni recargar PNG")
	check(current_scene.get_node("%Slots").get_child(2).button_pressed, "Slot activo al entrar")
	refs.append(weakref(current_scene))
	refs.append(weakref(current_scene.get_node("%Palette").get_child(0)))
	await inspect_editor()
	var saved: String = current_scene.session.export_save_payload().payload
	if not await go(current_scene.get_node("%BackHome"), Navigation.HOME): return
	check(refs[3].get_ref() == null and refs[4].get_ref() == null, "Liberar Personalizador y paleta al volver")
	check(current_scene.get_node("%Slots").get_child(4).button_pressed and current_scene.session.get_active_slot() == 4 and current_scene.session.export_save_payload().payload == saved, "Home refleja slot y estado editados")
	var path: String = current_scene.store.save_path
	current_scene.free()
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Liberar definitivamente sesión y texturas")
	var restored: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(restored.import_save_payload(FileAccess.get_file_as_string(path)).ok and restored.export_save_payload().payload == saved, "Restauración física en sesión independiente")
	check(Store.write_text(path, "corrupto").is_empty(), "Preparar archivo protegido")
	home = new_home()
	current_scene = home
	home.clear_folder()
	if not await go(home.get_node("%Customizer"), EDITOR): return
	check(current_scene.get_node("%BundleStatus").text == "Select a game data folder to get started." and current_scene.store.protected_save, "Sin bundle, guardado protegido")
	if find_field("displayName"):
		current_scene.get_node("%TextValue").text = "Sin arte"
		current_scene.get_node("%TextValue").text_changed.emit()
		check(current_scene.values.displayName == "Sin arte" and current_scene.get_node("%ExportText").text.begins_with("Sin arte|"), "Edición y exportación sin bundle")
	if not await go(current_scene.get_node("%BackHome"), Navigation.HOME): return
	check(current_scene.session.get_field(0, 0).value == "Sin arte" and FileAccess.get_file_as_string(path) == "corrupto", "Navegar conserva la edición sin sobrescribir archivo corrupto")
	current_scene.free()


func run() -> void:
	if not "--without-dll" in OS.get_cmdline_user_args():
		await super()
		return
	temp = DirAccess.create_temp("customizer-no-dll-")
	private_dir = temp.get_current_dir()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var home := new_home()
	current_scene = home
	check(home.session == null and home.get_node("%Save").disabled and home.get_node("%Slots").get_child(0).disabled, "Home sin DLL")
	if await go(home.get_node("%Customizer"), EDITOR):
		check(current_scene.session == null and current_scene.get_node("%Save").disabled and not current_scene.get_node("%Panels").visible and current_scene.get_node("%BundleStatus").text == "Character editing is unavailable.", "Editor degradado con aviso")
		await go(current_scene.get_node("%BackToHub"), Navigation.HUB)
	if current_scene != null:
		current_scene.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0 and DirAccess.get_files_at(private_dir).is_empty(), "Sin huérfanos ni guardado sin DLL")
	temp = null
	print("Sin DLL: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
