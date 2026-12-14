extends "res://tests/home_bundle_persistence_gdext.gd"

const Combat = preload("res://combat/combat.gd")
const SCENE = preload("res://combat/combat.tscn")
const ROOTS := {"arena": 30608, "enemy": 30877, "party": 30901, "hud": 30931}
const LEAF := {"arena": 100, "enemy": 60, "party": 61, "hud": 101}
const INK := {100: Color.BLUE, 60: Color.RED, 61: Color.YELLOW, 101: Color.GREEN}
const SIZES := [Vector2i(1180, 760), Vector2i(1280, 720)]
var core: Dictionary
var native_pixels: Dictionary[Vector2i, Image] = {}


func fixture() -> bool:
	if not super(): return false
	core = manifest.duplicate(true)
	var index := "art/index.json"
	core.modules.ui = {"leaf_assets": index, "timelines": {"slots": "slots.json"}}
	core.modules.memory_match = {"leaf_assets": index, "timelines": {"board": "cards.json"}, "clip_map": "cards-map.json"}
	if not tree("slots.json", 25837, [Fixture.timeline(25837, [[Fixture.placed(1, 60)]])]): return false
	if not tree("cards.json", 30526, [Fixture.timeline(30526, [[Fixture.placed(1, 61)]])]): return false
	if not json("cards-map.json", {"swfSha256": HASH, "timelines": "cards.json", "clips": {"back": {"root": 30526, "frame": 1}, "front": {"root": 30526}}}): return false
	manifest = core.duplicate(true)
	var module := {"leaf_assets": index, "timelines": {}}
	for role: String in ROOTS:
		var id: int = ROOTS[role]
		var frames := [[Fixture.placed(1, LEAF[role])]]
		if role == "arena":
			for i in 20: frames.append([])
			frames.append([Fixture.placed(1, 61)])
		var path := "layer-%d.json" % module.timelines.size()
		module.timelines[role] = path
		if not tree(path, id, [Fixture.timeline(id, frames)]): return false
	manifest.modules.combat = module
	return json("bundle.json", manifest)


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 2: await RenderingServer.frame_post_draw


func click(button: Button) -> bool:
	if not check(not button.disabled and button.is_visible_in_tree(), "Control no disponible: " + button.name): return false
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
		return true
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = button.get_global_rect().get_center()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
	return true


func layout(game: Combat) -> void:
	var area := Rect2(Vector2.ZERO, root.size)
	var art: Control = game.get_node("%StageArt")
	var boxes: Array[Rect2] = []
	for n: Control in game.find_children("*", "Control", true, false):
		if not n.is_visible_in_tree() or art.is_ancestor_of(n): continue
		if n is Button or n is LineEdit or n is Label or n is RichTextLabel:
			var box := n.get_global_rect()
			check(area.grow(1).encloses(box), "%s recortado en %s: %s" % [n.name, root.size, box])
			if n is Button or n is LineEdit:
				check(box.has_area() and (not art.visible or not art.get_global_rect().intersects(box)), "Arte sobre control: " + n.name)
				for other in boxes: check(not other.intersects(box), "Controles superpuestos: " + n.name)
				boxes.append(box)
	for b: Button in game.allies + game.enemies:
		if b.is_visible_in_tree():
			var ink := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font"))
			check(ink.x + b.get_theme_stylebox("normal").get_minimum_size().x <= b.size.x, "Fila truncada: " + b.text)


func combat_pixels(game: Combat, secret := false) -> void:
	var image: Image
	if DisplayServer.get_name() != "headless": image = root.get_texture().get_image()
	for role: String in ROOTS:
		var host: Control = game.get_node("%StageArt").get_node(role)
		var view = game.skin.views.get(host)
		var id: int = 61 if secret and role == "arena" else LEAF[role]
		if not check(view != null and view.batch.items.size() == 1 and view.batch.items[0].symbol_id == id, "DrawList de " + role): continue
		check(view.sprites[0].texture == game.bundle.indices["art/index.json"].textures[str(id)], "Caché compartido: " + role)
		if secret and role == "enemy":
			check(not host.is_visible_in_tree(), "El cuerpo 101 sin hijos no tiene retrato sustituto")
		elif image != null:
			var p := Vector2i((view.get_global_transform_with_canvas() * view.view.canvas_transform * view.bounds.get_center()).floor())
			check(image.get_pixelv(p).is_equal_approx(INK[id]) and not native_pixels[root.size].get_pixelv(p).is_equal_approx(INK[id]), "Píxel final de %s en %s" % [role, root.size])


func refs_for(game: Combat) -> Array:
	var refs := [weakref(game), weakref(game.bundle), weakref(game.skin)]
	if game.session != null: refs.append(weakref(game.session))
	for group: Array in [game.skin.views.values(), game.skin.engines.values(), game.skin.frames.values(), game.allies, game.enemies]:
		for item in group: refs.append(weakref(item))
	for index in game.bundle.indices.values():
		for texture in index.textures.values(): refs.append(weakref(texture))
	return refs


func released(refs: Array) -> void:
	check(refs.all(func(w): return w.get_ref() == null) and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "Liberar escena, sesiones, vistas, botones, lotes y caché")


func play(game: Combat, clips: bool) -> void:
	await settle()
	if not check(game.session != null and game.board.phase == "menu", "Demo inicializada"): return
	check(game.get_node("%Mode").item_count == 5, "Cinco modos disponibles")
	if not clips: check(game.skin.views.is_empty() and game.bundle.indices.is_empty() and not game.get_node("%StageArt").visible, "Respaldo sin importar árboles de otros módulos")
	click(game.get_node("%SelectStage"))
	click(game.get_node("%Start"))
	await settle()
	click(game.get_node("%Step"))
	click(game.get_node("%Step"))
	await settle()
	if not check(game.next_event == "dispatch", "Onda preparada con entrada abierta"): return
	click(game.enemies[1])
	check(game.board.battle.marked_enemy == 2 and game.get_node("%HUD").text.contains("MP"), "Objetivo y HUD nativos")
	for resolution: Vector2i in SIZES:
		root.size = resolution
		await settle()
		layout(game)
		check(not game.get_node("%Debug").visible and not game.get_node("%HUD").text.contains("<null>") and not game.get_node("%HUD").text.contains("{"), "Presentación de la onda")
		if clips: combat_pixels(game)
		elif DisplayServer.get_name() != "headless": native_pixels[resolution] = root.get_texture().get_image()
		if clips:
			check(game.get_node("%StageArt").size.x > resolution.x * 0.53, "La arena ocupa el lienzo principal")
			if DisplayServer.get_name() == "headless": game.get_node("%DebugToggle").button_pressed = true
			else: click(game.get_node("%DebugToggle"))
			await settle()
			check(game.get_node("%Row").is_visible_in_tree() and game.get_node("%MP").is_visible_in_tree(), "Cajón de herramientas abierto")
			layout(game)
			game.get_node("%DebugToggle").button_pressed = false
			await settle()
	if not clips: return
	for i in 160:
		if game.board.battle.wave == 2: break
		game.get_node("%Wait" if game.next_event == "side_delay_tick" else "%Step").pressed.emit()
	check(game.board.battle.wave == 2 and game.skin.engines.size() == 4 and game.skin.frames.size() == 4, "Cambio de onda sin duplicar los motores ni los lotes")
	for action in ["Step", "Exit", "Yes", "Step", "Settle", "Home"]:
		var button: Button = game.get_node("%" + action)
		if not check(not button.disabled, "Salida de la segunda onda: " + action): return
		button.pressed.emit()
	for mode in [3, 4]:
		var picker: OptionButton = game.get_node("%Mode")
		picker.select(mode)
		picker.item_selected.emit(mode)
		game.get_node("%SelectStage").pressed.emit()
	game.get_node("%Start").pressed.emit()
	game.get_node("%Step").pressed.emit()
	await settle()
	if check(game.board.prepared != null and game.board.prepared.background == 22 and game.board.prepared.body_children == 0, "Secreto en caliente: petición explícita de arena 22"):
		combat_pixels(game, true)


func isolate(node: Node) -> void:
	if node is UI or node is Combat: node.bundle.config_path = private_dir.path_join("config.json")
	if node is UI: node.store.save_path = private_dir.path_join("slots.dat")


func direct(clips: bool) -> void:
	var game: Combat = SCENE.instantiate()
	isolate(game)
	root.add_child(game)
	await play(game, clips)
	var refs := refs_for(game)
	game.free()
	await process_frame
	released(refs)


func travel(home: bool) -> void:
	if home: current_scene = new_home()
	else:
		change_scene_to_file(Navigation.HUB)
		await scene_changed
	await settle()
	var shared: WeakRef
	if home:
		shared = weakref(current_scene.bundle)
		click(current_scene.get_node("%Combat"))
	else:
		for b: Button in current_scene.get_node("%Modes").get_children():
			if b.text == "Battle": click(b); break
	await settle()
	if not check(current_scene is Combat, "Entrar en Combate"): return
	var refs := refs_for(current_scene)
	check(current_scene.skin.views.size() == 4 and (not home or current_scene.bundle == shared.get_ref()), "Home comparte / Hub reabre los cuatro clips")
	click(current_scene.get_node("%BackToHub"))
	await settle()
	check(current_scene.scene_file_path == (Navigation.HOME if home else Navigation.HUB), "Volver al origen")
	if home: check(current_scene.bundle == shared.get_ref() and refs[0].get_ref() == null, "Conservar sólo los recursos del bundle, no Combate")
	else: released(refs)
	current_scene.free()
	if home: released(refs)


func exercise() -> void:
	if DisplayServer.get_name() != "headless": check(RenderingServer.get_current_rendering_method() == "gl_compatibility", "Framebuffer Compatibility requerido")
	var config := Bundle.new()
	config.config_path = private_dir.path_join("config.json")
	await direct(false)
	if not json("bundle.json", core) or not check(config.remember(folder).is_empty(), "Recordar core temporal"): return
	await direct(false)
	var arcade := core.duplicate(true)
	arcade.modules.minigames = {"leaf_assets": "art/index.json", "timelines": {"dance_stage": "dance.json"}}
	if not tree("dance.json", 30190, [Fixture.timeline(30190, [[Fixture.placed(1, 60)]])]) or not json("bundle.json", arcade): return
	await direct(false)
	if not json("bundle.json", manifest): return
	await direct(true)
	node_added.connect(isolate)
	await travel(true)
	await travel(false)
	node_added.disconnect(isolate)
	var bad := manifest.duplicate(true)
	bad.modules.combat.timelines.party = "actor.json"
	if json("bundle.json", bad):
		var game: Combat = SCENE.instantiate()
		isolate(game)
		root.add_child(game)
		check(game.skin.views.size() == 3 and game.get_node("%ArtNotice").text == "Some artwork is unavailable." and not game.get_node("%SelectStage").disabled, "Raíz equivocada: respaldo por rol")
		game.free()
	bad.modules.combat.timelines.party = "../escape.json"
	if json("bundle.json", bad): check(not Bundle.new().open_combat(folder), "Rechazar ruta fuera del bundle")


func run() -> void:
	if not "--without-dll" in OS.get_cmdline_user_args():
		await super()
		return
	temp = DirAccess.create_temp("combat-fallback-")
	private_dir = temp.get_current_dir()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var game: Combat = SCENE.instantiate()
	isolate(game)
	root.add_child(game)
	current_scene = game
	await settle()
	check(game.session == null and game.get_node("%Notice").text == "Battle is unavailable." and game.skin.views.is_empty(), "Aviso sin DLL")
	for b: Button in game.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree(): check(b.disabled == (b != game.get_node("%BackToHub")), "Disponibilidad sin DLL: " + b.name)
	var refs := refs_for(game)
	click(game.get_node("%BackToHub"))
	await settle()
	check(current_scene.scene_file_path == Navigation.HUB, "Sin DLL vuelve al Hub")
	current_scene.free()
	released(refs)
	temp = null
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0 and not DirAccess.dir_exists_absolute(private_dir), "Limpieza sin DLL")
	print("Combate sin DLL: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
