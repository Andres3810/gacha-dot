extends "res://tests/customizer_gdext.gd"

var external_bundle := ""
const STOPPED := {"backHairAnimation": 0, "frontHairAnimation": 0, "wingAnimation": 0,
	"capeAnimation": 0, "tailAnimation": 0, "blinkSpeedStep": 0}


func fixture() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--external-bundle":
		external_bundle = args[1]
		return true
	if not super(): return false
	var frames := []
	for n in range(1, 51):
		var leaf := Fixture.placed(1, 61 if n > 1 else 60)
		leaf.matrix.tx = n % 5
		frames.append([leaf])
	var wings := Fixture.timeline(6, frames)
	wings.frames[1].labels = ["ani1"]
	var eye := [Fixture.placed(1, 10, "eye1"), Fixture.placed(2, 61, "blinkx")]
	var pose := [Fixture.placed(1, 6, "wings"), Fixture.placed(2, 7, "head")]
	return tree("actor.json", 24343, [Fixture.timeline(24343, [[Fixture.placed(1, 2, "char")]]),
		Fixture.timeline(2, [[Fixture.placed(1, 3, "char")]]), Fixture.timeline(3, [pose, pose]), wings,
		Fixture.timeline(7, [[Fixture.placed(1, 8, "head")]]), Fixture.timeline(8, [[Fixture.placed(1, 9, "eye1")]]),
		Fixture.timeline(9, [eye]), Fixture.timeline(10, [[Fixture.placed(1, 60)]])])


func edit_preview(ui, fields: Dictionary) -> void:
	check(ui.session.set_fields(0, fields).ok, "Editar campos de la prueba")
	check(ui.session.reset_animation(25).ok, "Restablecer semilla")
	ui.render_layers()
	ui.set_process(false) # Inyectar el delta exacto en el mismo acumulador de las pantallas.
	ui.animation_time = 0.0


func actor_pixels(ui) -> PackedByteArray:
	if DisplayServer.get_name() == "headless": return PackedByteArray()
	for i in 3: await RenderingServer.frame_post_draw
	return ui.stage.views[1].view.get_texture().get_image().get_data()


func pixel_delta(a: PackedByteArray, b: PackedByteArray) -> int:
	if a.is_empty(): return 0
	if not check(a.size() == b.size(), "Dimensiones de framebuffer estables"): return 0
	var count := 0
	for i in range(0, a.size(), 4):
		if a.decode_u32(i) != b.decode_u32(i): count += 1
	return count


func verify_screen(ui) -> void:
	var actor = ui.stage.views[1]
	var settings := STOPPED.duplicate()
	settings.merge({"blinkSpeedStep": 6, "eye1Id": 1, "eye2Id": 1, "showFace": 1, "expressionPresetId": 1}, true)
	edit_preview(ui, settings)
	var phases := []
	for hz: int in [60,240]:
		get_root().get_node("I18n").apply_fps(60 if hz == 60 else 0)
		edit_preview(ui,settings)
		for i in hz: ui._process((1.0+0.5/24.0)/hz)
		phases.append(actor.batch.items.duplicate(true))
	check(phases[0] == phases[1],"Same blink phase after 24 ticks at different render caps")
	edit_preview(ui, settings)
	var refs := [weakref(ui.stage.views[0].batch), weakref(ui.stage.views[2].batch)]
	var open = actor.batch
	var pixels_open := await actor_pixels(ui)
	ui._process(ui.ANIMATION_STEP * 22)
	check(open == actor.batch, "No recomponer durante los 22 ticks de reposo")
	ui._process(ui.ANIMATION_STEP)
	var closed = actor.batch
	check(closed != open and closed.items != open.items, "Cierre visible en el DrawList")
	var blink_diff := pixel_delta(pixels_open, await actor_pixels(ui))
	ui._process(ui.ANIMATION_STEP)
	check(closed == actor.batch, "Sin escritura adicional en contador 1")
	ui._process(ui.ANIMATION_STEP)
	check(actor.batch.items == open.items, "Reapertura sin desplazar el frame de expresión")
	check(pixel_delta(pixels_open, await actor_pixels(ui)) == 0, "Píxeles idénticos tras reabrir")
	check(refs[0].get_ref() == ui.stage.views[0].batch and refs[1].get_ref() == ui.stage.views[2].batch, "El reloj no recompone el escenario")
	settings = STOPPED.duplicate()
	settings.merge({"wingAnimation": 1, "wing1Id": 1, "showFace": 2}, true)
	edit_preview(ui, settings)
	var initial = actor.batch
	ui._process(ui.ANIMATION_STEP)
	var start_items: Array = actor.batch.items
	var start_pixels := await actor_pixels(ui)
	var first_sprite := weakref(actor.sprites[0]) as WeakRef
	var animation_diff := 0
	var moved := false
	var costs := PackedInt64Array()
	for n in range(1, 48):
		var begin := Time.get_ticks_usec()
		ui._process(ui.ANIMATION_STEP)
		costs.append(Time.get_ticks_usec() - begin)
		if n == 1 and external_bundle.is_empty(): check(first_sprite.get_ref() == actor.sprites[0], "Reutilizar sprite al mover la misma hoja")
		if actor.batch.items != start_items and not moved:
			animation_diff = pixel_delta(start_pixels, await actor_pixels(ui))
			moved = start_pixels.is_empty() or animation_diff > 0
	check(moved, "Movimiento dentro de ani1")
	ui._process(ui.ANIMATION_STEP)
	check(actor.batch.items == start_items, "El frame 50 retorna al destino 2")
	if not pixels_open.is_empty():
		check(blink_diff > 0 and animation_diff > 0, "Cambio real en framebuffer del actor")
		costs.sort()
		print("%s: píxeles distintos blink=%d, ani1=%d; actualización CPU p50/p95: %.2f/%.2f ms" % [ui.name, blink_diff, animation_diff, costs[23] / 1000.0, costs[44] / 1000.0])
	ui.get_node("%PauseAnimation").button_pressed = true
	check(not ui.is_processing() and not ui.session.advance_animation_ticks(12).changed, "Pausa en UI y Rust")
	ui.session.reset_animation(25)
	ui.render_layers()
	check(actor.batch.items == initial.items, "Reset recupera imagen estática")
	var saved = actor.batch
	ui.get_node("%PauseAnimation").button_pressed = false
	for i in 120:
		await process_frame
		if saved != actor.batch: break
	check(ui.is_processing() and saved != actor.batch, "El reloj real reanuda la animación")
	ui.get_node("%PauseAnimation").button_pressed = true
	var home := ui is UI
	if home: ui.get_node("%Options").pressed.emit()
	for resolution in [Vector2i(1180, 760), Vector2i(1280, 720)]:
		root.size = resolution
		for i in 5: await process_frame
		var button: Control = ui.get_node("%PauseAnimation")
		var parent_rect: Rect2 = button.get_parent().get_global_rect()
		check(button.is_visible_in_tree() and Rect2(Vector2.ZERO, resolution).encloses(parent_rect) and parent_rect.grow(0.001).encloses(button.get_global_rect()), "Pausa recortada: %s %s %s vs %s" % [ui.name,resolution,parent_rect,button.get_global_rect()])
		for sibling in button.get_parent().get_children():
			if sibling is Control and sibling != button and sibling.visible:
				check(not button.get_global_rect().intersects(sibling.get_global_rect()), "Control de pausa superpuesto: " + str(resolution))
	await check_layout(ui, ["%PauseAnimation", "%Save", "%OptionsPanel" if home else "%Toolbar"])
	if home: ui.get_node("%Options").pressed.emit()


func exercise() -> void:
	var home := new_home()
	current_scene = home
	check(not home.is_processing() and home.get_node("%PauseAnimation").disabled, "Reposo sin bundle")
	home.select_folder(folder if external_bundle.is_empty() else external_bundle, false)
	if not check(home.stage.views[1].batch != null, "Cargar el bundle para la prueba de animación"):
		home.free(); return
	var refs := [weakref(home), weakref(home.session), weakref(home.stage.views[1]), weakref(home.stage.views[1].sprites[0].texture)]
	for invalid in [-1, 65536, 0.5, true, [], {}]:
		check(not home.session.advance_animation_ticks(invalid).ok, "Validar ticks en FFI")
	for invalid in [19, 50, "25", [], null]: check(not home.session.reset_animation(invalid).ok, "Validar semilla en FFI")
	check(not home.session.set_animation_paused(1).ok, "Validar tipo de pausa")
	await verify_screen(home)
	home.session.reset_animation(25)
	var static_draw: Dictionary = home.session.compose_character(0).draw_list
	home.session.set_animation_paused(false)
	home.session.advance_animation_ticks(14)
	home.select_slot(1)
	home.select_slot(0)
	check(home.session.compose_character(0).draw_list == static_draw, "Cambiar de slot elimina la fase del anterior")
	home.session.advance_animation_ticks(14)
	check(home.session.set_field(0, "wingAnimation", 2).ok, "Cambiar selección de animación")
	var changed_selection: Dictionary = home.session.compose_character(0).draw_list
	home.session.reset_animation(25)
	check(home.session.compose_character(0).draw_list == changed_selection, "Selector nuevo empieza en tick cero")
	home.session.set_field(0, "wingAnimation", 1)
	home.session.advance_animation_ticks(14)
	home.session.set_animation_paused(true)
	home.render_layers()
	var saved: Array = home.stage.views[1].batch.items
	check(home.session.compose_character(0).draw_list != static_draw, "Transferir una fase distinta de tick cero")
	if await go(home.get_node("%Customizer"), EDITOR):
		var ui = current_scene
		refs.append(weakref(ui))
		check(ui.session == refs[1].get_ref() and ui.get_node("%PauseAnimation").button_pressed and ui.stage.views[1].batch.items == saved, "Continuidad de fase y pausa al entrar")
		ui.get_node("%PauseAnimation").button_pressed = false
		await verify_screen(ui)
		ui.select_slot(1)
		ui.select_slot(0)
		check(ui.session.set_field(0, "poseId", 2).ok, "Cambio de pose")
		var pose: Dictionary = ui.session.compose_character(0).draw_list
		ui.session.set_animation_paused(false)
		ui.session.advance_animation_ticks(14)
		var code: String = ui.session.export_offline_code(0).code
		check(ui.session.import_offline_code(0, code, "full", 1).ok and ui.session.compose_character(0).draw_list.items == pose.items, "Importar sin fase residual")
		ui.session.set_animation_paused(true)
		if await go(ui.get_node("%BackHome"), Navigation.HOME):
			check(not current_scene.is_processing() and current_scene.get_node("%PauseAnimation").button_pressed, "Pausa al volver a Home")
	current_scene.free()
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Liberar las dos escenas, sesión, vista y textura")


func run() -> void:
	if not "--without-dll" in OS.get_cmdline_user_args():
		await super(); return
	temp = DirAccess.create_temp("animation-no-dll-")
	private_dir = temp.get_current_dir()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	current_scene = new_home()
	var refs := []
	for editor in [false, true]:
		if editor and not await go(current_scene.get_node("%Customizer"), EDITOR): break
		refs.append(weakref(current_scene.stage))
		check(current_scene.session == null and current_scene.get_node("%PauseAnimation").disabled and not current_scene.is_processing(), "Sin DLL, sin reloj ni control activo")
	current_scene.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0 and refs.all(func(w): return w.get_ref() == null), "Liberación sin DLL")
	temp = null
	print("Animación sin DLL: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
