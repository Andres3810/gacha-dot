extends "res://tests/customizer_gdext.gd"

const ROLES := {"top_bar": 25541, "slots": 25837, "navigation": 25905, "customizer": 28001, "background_picker": 28303, "palette": 28343}
const INK := Color("aa33cc")
const ALT := Color("18bb87")
const HOME_HOSTS := ["%TopBar", "%SlotRack", "%NavBar"]
const EDITOR_HOSTS := ["%Campos", "%SlotRack", "%PaletteFrame"]


func fixture() -> bool:
	if not super(): return false
	var index := {"schemaVersion": 1, "swfSha256": HASH, "assets": {}, "unsupported": {"702": "DefineEditText"}}
	for id in [700, 701]:
		var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(INK if id == 700 else ALT)
		var file := "%d.png" % id
		if not check(img.save_png(folder.path_join(file)) == OK, "PNG de UI sintético"): return false
		index.assets[str(id)] = {"type": "shape", "png": file, "width": 32, "height": 32, "offset_x": 0, "offset_y": 0}
	manifest.modules.ui = {"leaf_assets": "ui-index.json", "timelines": {}}
	for id in [25843, 25874, 25878]:
		index.assets[str(id)] = index.assets["700" if id == 25843 or id == 25878 else "701"]
	index.assets["28312"] = index.assets["700"]
	for role: String in ROLES:
		var id: int = ROLES[role]
		var selector: int = {"slots": 25836, "navigation": 25886, "palette": 28330}.get(role, 0)
		var count: int = {"customizer": 108, "background_picker": 3, "palette": 2}.get(role, 1)
		var frames := []
		for frame in range(1, count + 1):
			var children := [Fixture.placed(1, 701 if role == "customizer" and frame == 6 else 700), Fixture.placed(2, 702)]
			if role == "palette": children.append(Fixture.placed(3, 28312))
			if role == "navigation":
				var base := Fixture.placed(3, 25843)
				base.matrix.merge({"a": 1007.5/32, "d": 93.0/32, "tx": -501, "ty": -40}, true)
				children.append(base)
				for i in 7:
					var icon := Fixture.placed(i + 4, 25878 if i == 2 else (25874 if i == 3 else 701))
					icon.matrix.merge({"a": 0.5, "d": 0.5, "tx": -389 + i*126.2, "ty": -16}, true)
					children.append(icon)
			if selector: children.append(Fixture.placed(17, selector))
			frames.append(children)
		var timelines := [Fixture.timeline(id, frames)]
		if selector:
			var states := []
			var n: int = {25836: 11, 25886: 8, 28330: 337}[selector]
			for i in n:
				states.append([Fixture.placed(1, 701 if i == 1 else 700)])
			timelines.append(Fixture.timeline(selector, states))
		var path := "%s.json" % role
		manifest.modules.ui.timelines[role] = path
		if not tree(path, id, timelines): return false
	return json("ui-index.json", index) and json("bundle.json", manifest)


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 2: await RenderingServer.frame_post_draw


func check_controls(screen: Control, editor: bool) -> void:
	var area := Rect2(Vector2.ZERO, root.size)
	var targets := ["%SlotRack", "%Stage"]
	targets.append_array(["%Toolbar", "%Choose", "%Save", "%BundleStatus", "%SaveStatus", "%BackHome", "%BackToHub", "%Panels", "%Categories", "%Fields"] if editor else ["%TopBar", "%Actions"])
	for path: String in targets:
		var node: Control = screen.get_node(path)
		if path in ["%Panels", "%Categories", "%Fields"] and screen.session == null: continue
		check(node.is_visible_in_tree() and node.size.x > 0 and node.size.y > 0 and area.grow(1).encloses(node.get_global_rect()), "%s recortado a %s: %s" % [path, root.size, node.get_global_rect()])
	var buttons: Array = screen.get_node("%Slots").get_children()
	var boxes := []
	for b: Button in buttons:
		var box := b.get_global_rect()
		var caption: String = b.get_node("Caption").text
		check(area.encloses(box) and box.size.x >= 60 and box.size.y >= 34 and not caption.is_empty(), "Sin superficie o etiqueta: " + caption)
		var badge: Label = b.get_node("Badge")
		var label: Label = b.get_node("Caption")
		check(badge.text == str(b.get_index()) and badge.get_rect().end.x < b.size.x * 0.3 and badge.get_rect().end.y < b.size.y * 0.3, "Índice sobre la cara")
		check(label.position.y >= b.size.y * 0.74 and label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and box.encloses(label.get_global_rect()), "Nombre fuera de su franja")
		for other: Rect2 in boxes: check(not box.intersects(other), "Botones superpuestos: " + b.text)
		boxes.append(box)
	var choose: Button = screen.get_node("%Choose")
	check(not choose.disabled and choose.mouse_filter != Control.MOUSE_FILTER_IGNORE, "Selector de carpeta inaccesible")
	if not editor: await check_home_controls(screen)
	if editor and screen.session != null:
		var tabs: TabBar = screen.get_node("%Categories")
		check(not tabs.get_offset_buttons_visible(), "Categorías recortadas a " + str(root.size))
		if screen.get_node("%PaletteScroll").visible:
			var grid: GridContainer = screen.get_node("%Palette")
			var scroller: ScrollContainer = screen.get_node("%PaletteScroll")
			check(grid.get_child_count() == 336 and grid.get_global_rect().end.x <= scroller.get_global_rect().end.x, "Paleta recortada horizontalmente")
			for i in [0, 335]:
				var swatch: Button = grid.get_child(i)
				scroller.ensure_control_visible(swatch)
				await settle()
				check(scroller.get_global_rect().grow(1).encloses(swatch.get_global_rect()), "Muestra %d: %s fuera de %s" % [i, swatch.get_global_rect(), scroller.get_global_rect()])


func click_at(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func check_home_controls(home: UI) -> void:
	var area := Rect2(Vector2.ZERO, root.size)
	var stage := home.stage
	var loaded := not home.bundle.modules.is_empty()
	var nav: Control = home.get_node("%NavBar")
	var actions := home.get_node("%Actions").get_children()
	var titles := ["Edit", "Studio", "Gacha", "Slots", "Battle", "Mini Games", "Options"]
	check(stage.clip_contents and stage.get_node("Frame").get_global_rect().is_equal_approx(area), "El escenario no cubre " + str(root.size))
	check(home.get_node("%FirstChoose").is_visible_in_tree() == not loaded, "Primer acceso al bundle")
	check(actions.size() == titles.size(), "Siete zonas de navegación")
	for i in actions.size():
		var button: Button = actions[i]
		var label: Label = button.get_node("Caption")
		var box := button.get_global_rect()
		# Centros del registro de 25905; el dibujo acaba antes de y=0.52.
		var center := nav.position + nav.size * Vector2((120 + 126.2*i)/1007.5, 32.0/93)
		check(button.is_visible_in_tree() and not button.disabled and nav.get_global_rect().encloses(box) and box.has_point(center), "Hitbox de " + titles[i])
		check(label.text == titles[i] and box.encloses(label.get_global_rect()) and label.global_position.y >= nav.position.y + 0.52 * nav.size.y, "Rótulo sobre " + titles[i])
		if loaded and DisplayServer.get_name() != "headless":
			var color := root.get_texture().get_image().get_pixelv(Vector2i(center))
			check(color.is_equal_approx(INK if i == 3 else ALT), "Ícono en la columna equivocada: " + titles[i])
	check(not home.get_node("%Choose").is_visible_in_tree() and not home.get_node("%BundleStatus").is_visible_in_tree(), "Opciones sueltas sobre el escenario")
	click_at(actions[2].get_global_rect().get_center())
	var missing := "Select game data that includes Gacha." if Navigation.can_use(&"GachaSession") else "Gacha is unavailable."
	check(home.get_node("%Toast").visible and home.get_node("%Toast").text == home.tr(missing), "Gacha sin datos no compra ni abandona Home")
	for visible_again in [false, true]:
		click_at(actions[3].get_global_rect().get_center())
		check(home.get_node("%SlotRack").visible == visible_again, "Alternar unidades")
	if home.session != null:
		click_at(actions[1].get_global_rect().get_center())
		check(home.get_node("%Background").is_visible_in_tree() and home.get_node("%Foreground").is_visible_in_tree(), "Cámara no abrió Escenario")
		var popover: Rect2 = home.get_node("%ScenePanel").get_global_rect()
		check(area.grow(-4).encloses(popover) and not popover.intersects(home.get_node("%SlotRack").get_global_rect()), "Escenario pisa los slots o el borde")
	if loaded:
		set_frame(home.get_node("%Background"), 2)
		check(home.session.get_scene_state().base_frame == 2, "Cambiar base desde la cámara")
		set_frame(home.get_node("%Background"), 1)
	click_at(actions[5].get_global_rect().get_center())
	var games := home.get_node("%Games").get_children()
	check(not home.get_node("%ScenePanel").visible and games.size() == 4, "Cambio de panel a Minijuegos")
	await settle()
	for i in games.size():
		check(games[i].is_visible_in_tree() and area.encloses(games[i].get_global_rect()) and games[i].text == Navigation.GAMES.keys()[i], "Acceso a minijuego %d" % i)
	check(home.get_node("%GamePanel").get_global_rect().is_equal_approx(area), "Mini Games ocupa todo el viewport")
	home.get_node("%GamePanel").close()
	click_at(actions[6].get_global_rect().get_center())
	await settle()
	for path: String in ["%Choose", "%Clear", "%Save", "%BackToHub", "%BundleStatus", "%SaveStatus"]:
		var control: Control = home.get_node(path)
		check(control.is_visible_in_tree() and area.encloses(control.get_global_rect()), "Opción inaccesible: " + path)
	if loaded:
		click_at(home.get_node("%Save").get_global_rect().get_center())
		check(FileAccess.get_file_as_string(home.store.save_path) == home.session.export_save_payload().payload, "Guardar desde el engranaje")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	check(not home.get_node("%Popovers").visible, "Escape no cerró Opciones")


func first_free_pixel(host: Control) -> Vector2i:
	return Vector2i(host.global_position.ceil()) + Vector2i(2, 2)


func sample(host: Control) -> Color:
	return root.get_texture().get_image().get_pixelv(first_free_pixel(host))


func verify_host(screen, path: String, rgb: Color, refs: Array) -> void:
	var host: Control = screen.get_node(path)
	var view = screen.skin.views.get(host)
	if not check(view != null and view.has_bounds, "Falta clip en " + path): return
	check(view.batch.textures.has("700") and view.batch.unsupported.has("702"), "Índice UI independiente con texto no rasterizado")
	refs.append(weakref(view))
	refs.append(weakref(view.batch.textures["700"]))
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == "gl_compatibility", "Backend de píxeles incorrecto")
		var img: Image = view.view.get_texture().get_image()
		check(not img.is_empty() and img.get_pixelv(img.get_size() / 2).is_equal_approx(rgb), "Píxel del clip: " + path)


func exercise() -> void:
	var home := new_home()
	current_scene = home
	var gl := DisplayServer.get_name() != "headless"
	var refs := [weakref(home), weakref(home.skin)]
	for panel in home.get_node("%Popovers").get_children(): refs.append(weakref(panel))
	for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		await settle()
		await check_controls(home, false)
		var bare := sample(home.get_node("%TopBar")) if gl else Color.BLACK
		home.select_folder(folder, false)
		await settle()
		await check_controls(home, false)
		for path: String in HOME_HOSTS: verify_host(home, path, INK, refs)
		if gl: check(sample(home.get_node("%TopBar")).is_equal_approx(INK) and not bare.is_equal_approx(INK), "El cromado de Home no llega al framebuffer final")
		home.get_node("%Slots").get_child(1).pressed.emit()
		await settle()
		verify_host(home, "%SlotRack", ALT, refs)
		home.get_node("%Slots").get_child(0).pressed.emit()
		if resolution.x == 1180: home.clear_folder()
	for engine: RefCounted in home.skin.engines.values(): refs.append(weakref(engine))
	refs.append(weakref(home.session))
	if not await go(home.get_node("%Customizer"), EDITOR): return
	var ui = current_scene
	refs.append(weakref(ui))
	refs.append(weakref(ui.skin))
	for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		ui.get_node("%Categories").current_tab = 0
		if not find_field("shirtRgb1"): return
		await settle()
		await check_controls(ui, true)
		check(ui.stage.get_node("Frame").get_global_rect().grow(1).encloses(ui.stage.get_global_rect()), "El escenario no llena la abertura del marco")
		check(not ui.skin.views.has(ui.get_node("%Preview")), "28303 no pertenece al preview, ni siquiera en un bundle anterior")
		for path: String in EDITOR_HOSTS: verify_host(ui, path, INK, refs)
		var grid: GridContainer = ui.get_node("%Palette")
		ui.get_node("%PaletteScroll").ensure_control_visible(grid.get_child(0))
		await settle()
		var image: Image = root.get_texture().get_image() if gl else null
		for i in grid.columns:
			var point := grid.get_child(i).get_global_rect().get_center() as Vector2
			var rgb: String = ui.colors[i].to_lower()
			if gl: check(image.get_pixelv(Vector2i(point)).to_html(false) == rgb, "RGB visible en columna %d" % (i + 1))
			click_at(point)
			check(ui.session.get_field(ui.active, ui.selected).value.to_lower() == "0x" + rgb, "RGB aplicado en columna %d" % (i + 1))
		if gl: check(sample(ui.get_node("%Campos")).is_equal_approx(INK), "Panel del editor ausente en el framebuffer final")
		var swatch: Button = ui.get_node("%Palette").get_child(1)
		swatch.pressed.emit()
		await settle()
		verify_host(ui, "%PaletteFrame", ALT, refs)
		ui.get_node("%Palette").get_child(0).pressed.emit()
		ui.get_node("%Categories").current_tab = 1
		await settle()
		verify_host(ui, "%Campos", ALT, refs)
		if gl: check(sample(ui.get_node("%Campos")).is_equal_approx(ALT), "El cambio de categoría no llegó a pantalla")
	for engine: RefCounted in ui.skin.engines.values(): refs.append(weakref(engine))
	if not await go(ui.get_node("%BackHome"), Navigation.HOME): return
	# Un bundle funcional puede omitir sólo un rol: no retirar el arte de los otros.
	manifest.modules.ui.timelines.erase("slots")
	json("bundle.json", manifest)
	current_scene.select_folder(folder, false)
	check(current_scene.skin.views.size() == 2 and not current_scene.get_node("%Slots").get_child(0).flat and current_scene.get_node("%BundleStatus").text.contains("Some artwork is unavailable."), "Respaldo por rol ausente")
	current_scene.clear_folder()
	check(current_scene.skin.views.is_empty() and not current_scene.get_node("%Customizer").flat and not current_scene.get_node("%Save").flat, "Limpiar cromado sin dejar botones transparentes")
	if not await go(current_scene.get_node("%Customizer"), EDITOR): return
	for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		await settle()
		await check_controls(current_scene, true)
		if gl: check(not sample(current_scene.get_node("%Campos")).is_equal_approx(ALT), "Framebuffer sin bundle")
	current_scene.free()
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Escena, clip, textura, caché o sesión de UI retenidos")


func run() -> void:
	if not "--without-dll" in OS.get_cmdline_user_args():
		await super()
		return
	temp = DirAccess.create_temp("ui-fallback-")
	private_dir = temp.get_current_dir()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var home := new_home()
	current_scene = home
	var refs := [weakref(home), weakref(home.skin)]
	for panel in home.get_node("%Popovers").get_children(): refs.append(weakref(panel))
	for editor in [false, true]:
		if editor and not await go(home.get_node("%Customizer"), EDITOR): break
		refs.append(weakref(current_scene))
		check(current_scene.session == null and current_scene.skin.views.is_empty() and current_scene.get_node("%BundleStatus").text == "Character editing is unavailable.", "Respaldo explícito sin DLL")
		for resolution: Vector2i in [Vector2i(1180, 760), Vector2i(1280, 720)]:
			root.size = resolution
			await settle()
			await check_controls(current_scene, editor)
		if not editor:
			click_at(home.get_node("%Minigames").get_global_rect().get_center())
			await settle()
			click_at(home.get_node("%Games").get_child(0).get_global_rect().get_center())
			check(home.get_node("%GamePanel").notice.text.ends_with(" is unavailable."), "Aviso de minijuego no disponible")
			home.get_node("%GamePanel").close()
			click_at(home.get_node("%Options").get_global_rect().get_center())
			await settle()
			click_at(home.get_node("%Clear").get_global_rect().get_center())
			click_at(Vector2(2, 2))
		var chooser: FileDialog = current_scene.get_node("Folder")
		chooser.use_native_dialog = false
		current_scene.get_node("%Choose" if editor else "%FirstChoose").pressed.emit()
		check(chooser.visible, "Elegir carpeta no abrió el diálogo")
		chooser.hide()
	if current_scene != null: current_scene.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0 and refs.all(func(w): return w.get_ref() == null), "Liberación sin DLL")
	check(DirAccess.get_files_at(private_dir).is_empty(), "Escritura sin DLL")
	temp = null
	check(not DirAccess.dir_exists_absolute(private_dir), "Temporal sin limpiar")
	print("UI sin DLL: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
