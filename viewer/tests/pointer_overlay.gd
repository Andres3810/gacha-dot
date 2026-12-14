extends "res://tests/customizer_plane_gdext.gd"

const Pointer = preload("res://common/pointer_overlay.gd")
const Economy = preload("res://tests/economy_fixture.gd")
var pointer: Pointer
var external := ""
var refs: Array[WeakRef] = []


func fixture() -> bool:
	if not super(): return false
	var frames := []
	for i in 10: frames.append([put(1, 700 + i % 2, null, -12, -8)])
	frames.append([])
	manifest.modules.arcade_play = {"leaf_assets":"ui-index.json", "timelines":{"click":"click.json"}}
	return tree("click.json", 24492, [Fixture.timeline(24492, frames)]) and json("bundle.json", manifest)


func mouse(point: Vector2, pressed: bool, which := MOUSE_BUTTON_LEFT, device := 0) -> void:
	var e := InputEventMouseButton.new()
	e.position = point; e.global_position = point; e.button_index = which; e.pressed = pressed; e.device = device
	root.push_input(e, true)


func motion(point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = point; e.global_position = point
	root.push_input(e, true)


func click_control(control: Control) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(), "Control de puntero no visible"): return false
	var point := control.get_global_transform_with_canvas() * (control.size / 2)
	motion(point)
	var hit := root.gui_get_hovered_control()
	if not check(hit == control or (hit != null and control.is_ancestor_of(hit)), "Hit-test %s → %s" % [control.name, hit]): return false
	var count := pointer.plane.get_child_count()
	mouse(point, true)
	var flash = pointer.plane.get_child(-1) if pointer.plane.get_child_count() > count else null
	var seen := check(flash != null and flash.frame == 1 and flash.global_position.distance_to(point) < 0.1, "El down llegó al overlay en " + str(point))
	mouse(point, false)
	return seen


func navigate_to(path: String) -> bool:
	for i in 20:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path: return true
	return check(false, "No se abrió " + path)


func difference(a: Image, b: Image, box: Rect2i) -> Rect2i:
	var changed := Rect2i()
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if a.get_pixel(x,y) == b.get_pixel(x,y): continue
			var px := Rect2i(x,y,1,1)
			changed = changed.merge(px) if changed.has_area() else px
	return changed


func frames_at(point: Vector2, scale_factor: float, at_edge: bool) -> void:
	var gl := DisplayServer.get_name() != "headless"
	motion(point)
	await settle()
	mouse(point, true); mouse(point, false)
	if not check(pointer.plane.get_child_count() == 1, "Un destello para el down"): return
	var flash = pointer.plane.get_child(0)
	check(flash.frame == 1 and flash.skin.bundle == current_scene.bundle and flash.global_position.distance_to(point) < 0.1, "Frame inicial del bundle activo en el registro pulsado")
	var view = flash.skin.views[flash]
	var release := [weakref(flash), weakref(view), weakref(flash.skin)]
	var bare: Image
	if gl:
		# El down también cambia el foco. Comparar el mismo estado de GUI con/sin esta capa.
		pointer.set_process(false); flash.hide()
		await settle(); bare = root.get_texture().get_image(); flash.show()
	var prior: Image
	var changed_frames := 0
	var sample := Rect2i(Vector2i((point - Vector2.ONE * 66 * scale_factor).floor()), Vector2i.ONE * ceili(132 * scale_factor)).intersection(Rect2i(Vector2i.ZERO, root.size))
	for f in range(1, 11):
		# Congelar únicamente el reloj entre lecturas del framebuffer; la entrada sí atraviesa el viewport.
		pointer.set_process(false)
		var leaf := 700 + (f-1) % 2 if external.is_empty() else 24481 + f
		if not check(flash.frame == f and view.batch.items.size() == 1 and view.batch.items[0].symbol_id == leaf, "Hoja física del frame %d" % f): return
		if gl:
			await settle()
			var image := root.get_texture().get_image()
			var ink := difference(bare, image, sample)
			var entry: Dictionary = view.batch.assets[str(leaf)]
			var offset := Vector2(entry.offset_x, entry.offset_y) if not external.is_empty() else Vector2(-12,-8)
			var expected := Rect2(point + offset * scale_factor, Vector2(ceilf(entry.width), ceilf(entry.height)) * scale_factor)
			check(ink.has_area() and expected.grow(3).encloses(Rect2(ink)), "Píxeles sobre el control, con registro del frame %d: %s vs %s" % [f, ink, expected])
			if at_edge: check(not pointer.plane.get_global_rect().encloses(Rect2(ink)), "Píxeles del destello en la banda exterior")
			var crop := image.get_region(sample)
			if prior != null and prior.get_data() != crop.get_data(): changed_frames += 1
			prior = crop
		if f == 4:
			motion(point + Vector2(3,0)); motion(point); mouse(point, false); mouse(point, true, MOUSE_BUTTON_RIGHT); mouse(point, false, MOUSE_BUTTON_RIGHT)
			check(pointer.plane.get_child_count() == 1 and flash.frame == 4 and flash.global_position.distance_to(point) < 0.1, "Mover, soltar o botón secundario no crean ni mueven el efecto")
		pointer._process(1.0 / 24.0 + 0.000001)
	check(not pointer.is_processing() and release.all(func(ref): return ref.get_ref() == null), "Frame vacío detenido sin vista ni skin retenidas")
	if gl:
		await settle()
		check(changed_frames == 9 and not difference(bare,root.get_texture().get_image(),sample).has_area(), "Diez intervalos animados y restitución del framebuffer al detenerse")
		print("Framebuffer: 10 frames + parada, ", root.size, ", borde=", at_edge)


func gestures(home: UI) -> void:
	var p: Vector2 = home.plane.get_global_transform_with_canvas() * Vector2(430,250)
	mouse(p,true); mouse(p,false)
	pointer._process(3.1 / 24)
	mouse(p+Vector2(100,0),true); mouse(p+Vector2(100,0),false)
	var touch := InputEventScreenTouch.new()
	for i in [0, 2]:
		touch.index = i; touch.position = p + Vector2(i*70,110); touch.pressed = true
		root.push_input(touch,true)
		mouse(touch.position,true,MOUSE_BUTTON_LEFT,InputEvent.DEVICE_ID_EMULATION)
		mouse(touch.position,false,MOUSE_BUTTON_LEFT,InputEvent.DEVICE_ID_EMULATION)
	for i in [2,0]:
		touch.index = i; touch.pressed = false; root.push_input(touch,true)
	touch.pressed = true; touch.device = InputEvent.DEVICE_ID_EMULATION; root.push_input(touch,true)
	if not check(pointer.plane.get_child_count() == 4,"Dos clics y dos dedos: cuatro instancias, ninguna emulada"): return
	var positions := [p,p+Vector2(100,0),p+Vector2(0,110),p+Vector2(140,110)]
	var released := []
	for flash in pointer.plane.get_children():
		check(flash.frame == (4 if flash.get_index() == 0 else 1) and flash.global_position.distance_to(positions[flash.get_index()]) < 0.1,"Registros y relojes independientes")
		released.append(weakref(flash)); released.append(weakref(flash.skin.views[flash])); released.append(weakref(flash.skin))
	pointer._process(7.1 / 24)
	check(pointer.plane.get_child_count() == 3 and released[0].get_ref() == null,"Sólo expira el más antiguo")
	await create_timer(0.5).timeout
	check(not pointer.is_processing() and released.all(func(ref): return ref.get_ref() == null),"El reloj libera todos los destellos restantes sin otro input")


func visible_over_gui(flash: Control) -> void:
	if DisplayServer.get_name() == "headless": return
	var others := pointer.plane.get_children()
	pointer.set_process(false)
	for other in others: other.hide()
	await settle()
	var bare := root.get_texture().get_image()
	flash.show(); await settle()
	var at := Vector2i(flash.global_position)
	var roi := Rect2i(at - Vector2i(70,70), Vector2i(140,140)).intersection(Rect2i(Vector2i.ZERO,root.size))
	check(difference(bare,root.get_texture().get_image(),roi).has_area(), "Destello visible sobre los controles de " + current_scene.name)
	for other in others: other.show()
	pointer.set_process(true)


func tour(path: String) -> bool:
	var home := new_home(); current_scene = home
	await settle()
	var card: Button = home.get_node("%Minigames")
	mouse(card.get_global_rect().get_center(), true); mouse(card.get_global_rect().get_center(), false)
	check(pointer.plane.get_child_count() == 0, "Sin bundle: sin sustituto ni captura de input")
	if home.get_node("%GamePanel").visible: home.get_node("%GamePanel").close()
	home.select_folder(path, false)
	if not check(home.stage.nominal and home.plane.controls.has("cbodybt"), "Home: plano activo y bundle válido: " + home.get_node("%BundleStatus").text): return false
	var bundle_ref: WeakRef = weakref(home.bundle)
	refs.append(bundle_ref); refs.append(weakref(home.session)); refs.append(weakref(home))
	home.pause_animation(true)
	for resolution: Vector2i in [Vector2i(1180,760), Vector2i(1280,720)]:
		root.size = resolution; await settle()
		var xf: Transform2D = home.plane.get_global_transform_with_canvas()
		check(pointer.plane.get_global_transform_with_canvas().is_equal_approx(xf), "Plano 900 × 500 coincide con Home")
		var edge := resolution.x == 1180
		root.get_node("I18n").choose_fps(60 if edge else 0)
		var point := Vector2(resolution.x/2.0, 18) if edge else xf * Vector2(465,240)
		await frames_at(point, xf.x.length(), edge)
		if failures: return false
	await gestures(home)
	if not click_control(home.plane.controls.cbodybt): return false
	var handoff: WeakRef = weakref(pointer.plane.get_child(-1))
	pointer.set_process(false)
	if not await navigate_to(EDITOR): return false
	check(handoff.get_ref() != null and handoff.get_ref().skin.bundle == current_scene.bundle, "La transición con el mismo bundle no corta el destello")
	await settle()
	var editor = current_scene
	refs.append(weakref(editor))
	check(editor.panel_frame == 6 and editor.bundle == bundle_ref.get_ref() and refs[2].get_ref() == null, "Home → Cuerpo conserva bundle y libera Home")
	if not click_control(editor.plane.buttons.rightbt): return false
	check(editor.active == 1, "La flecha del Personalizador cambia de slot bajo el destello")
	await visible_over_gui(pointer.plane.get_child(-1))
	var close_point: Vector2 = editor.plane.hosts.customizer.get_global_transform_with_canvas() * Vector2(65.5,-148.5)
	click_at(close_point)
	if not await navigate_to(Navigation.HOME): return false
	await settle(); home = current_scene
	if not click_control(home.get_node("%Minigames")): return false
	await settle()
	if not click_control(home.get_node("%Games").get_child(Navigation.GAMES.keys().find("Mascot Whack!"))): return false
	if not await navigate_to(Navigation.GAMES["Mascot Whack!"][0]): return false
	await settle()
	var game = current_scene
	refs.append(weakref(game)); refs.append(weakref(game.session))
	check(game.bundle == bundle_ref.get_ref(), "El juego recibe el mismo bundle")
	var start: Control = game.get_node("%Start")
	if not start.is_visible_in_tree(): start = game.plane.hits.get("startgamebt:startx")
	if not click_control(start): return false
	check(game.playing, "El receptor de la partida arranca el juego")
	game.set_process(false)
	var target: Control = game.holes[0] if game.holes[0].is_visible_in_tree() else game.plane.hits.get("bunnybt1:bunnybt1")
	if not click_control(target): return false
	check(game.pending_hits == PackedInt32Array([1]), "Un down llega una vez al receptor de la partida")
	var flash = pointer.plane.get_child(-1)
	await visible_over_gui(flash)
	refs.append(weakref(flash)); refs.append(weakref(flash.skin))
	var ref_view: WeakRef = weakref(flash.skin.views[flash]); refs.append(ref_view)
	var clip = ref_view.get_ref()
	refs.append(weakref(clip.batch)); refs.append(weakref(clip.sprites[0].texture))
	refs.append(weakref(flash.skin.engines.values()[0]))
	var plain := Control.new()
	if not check(change_scene_to_node(plain) == OK,"Retirar escena con destello activo"): return false
	await scene_changed; await settle()
	return check(ref_view.get_ref() == null and not pointer.is_processing() and pointer.plane.get_child_count() == 0, "Cambio a escena sin bundle libera el overlay sin otro clic")


func without_dll() -> bool:
	var home := new_home(); current_scene = home
	refs.append(weakref(home)); refs.append(weakref(home.bundle))
	await settle()
	var menu: Button = home.get_node("%Minigames")
	var at := menu.get_global_rect().get_center(); motion(at); click_at(at)
	var opened: bool = home.get_node("%GamePanel").is_visible_in_tree()
	return check(opened and pointer.plane.get_child_count() == 0 and not pointer.is_processing(), "Sin DLL: la GUI recibe el clic sin arte ni reloj")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var no_dll := args.size() == 3 and args[2] == "--without-dll"
	if not check((no_dll or args.size() in [2,4]) and args[0] == "--test-dir", "Usar --test-dir <directorio vacío aislado> [--external-bundle <bundle> | --without-dll]"): quit(1); return
	private_dir = args[1].replace("\\","/").simplify_path()
	temp = DirAccess.open(private_dir)
	var profile := OS.get_user_data_dir().simplify_path()
	if not check(private_dir.is_absolute_path() and temp != null and temp.get_files().is_empty() and temp.get_directories().is_empty() and not private_dir.begins_with(profile+"/") and private_dir != profile, "Se necesita un directorio de pruebas vacío distinto del perfil"): quit(1); return
	if args.size() == 4:
		if not check(args[2] == "--external-bundle" and FileAccess.file_exists(args[3].path_join("bundle.json")), "Bundle externo ilegible"): quit(1); return
		external = args[3]
	folder = private_dir
	set_meta(Navigation.FROM_MENU,true)
	Economy.install(self, private_dir)
	root.get_node("I18n").prefs_path = private_dir.path_join("language.json")
	root.get_node("ViewerAudio").prefs_path = private_dir.path_join("audio.json")
	Navigation.load_native_if_present()
	pointer = root.get_node("ViewerPointer")
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if check(Navigation.can_use(&"CharaEngine") != no_dll, "Configuración de DLL distinta de la indicada"):
		if no_dll: check(await without_dll() == true, "Respaldo incompleto")
		elif not external.is_empty() or fixture(): check(await tour(folder if external.is_empty() else external) == true, "Recorrido incompleto")
	if current_scene != null: current_scene.free()
	await settle()
	for ref in refs: check(ref.get_ref() == null, "Referencia retenida: " + str(ref.get_ref()))
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0, "Nodos huérfanos tras el recorrido")
	var variant := "sin DLL" if no_dll else ("sintético" if external.is_empty() else "externo")
	print("Pointer overlay (%s, %s): %d fallos, %d → %d huérfanos" % [DisplayServer.get_name(), variant, failures, before, after])
	quit(1 if failures else 0)
