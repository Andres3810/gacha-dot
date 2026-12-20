extends "res://tests/home_bundle_persistence_gdext.gd"

const Arcade = preload("res://minigames/arcade_screen.gd")
const GAMES := [preload("res://minigames/mascot_whack.tscn"), preload("res://minigames/lemo_yuni_dance.tscn"), preload("res://minigames/usagi_vs_neko.tscn")]
const COLORS := [Color("b223cb"), Color("13c489"), Color("c98417"), Color("2a79d2")]
const DT := 1.0 / 32
var core: Dictionary
var native_pixels: Dictionary[int, Image] = {}


func fixture() -> bool:
	if not super(): return false
	core = manifest.duplicate(true)
	var index := {"schemaVersion": 1, "swfSha256": HASH, "assets": {}, "unsupported": {}}
	for i in 4:
		var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(COLORS[i])
		var name := "ink%d.png" % i
		if not check(img.save_png(folder.path_join("art").path_join(name)) == OK, "PNG temporal"): return false
		index.assets[str(700 + i)] = {"type": "shape", "png": name, "width": 32, "height": 32, "offset_x": 0, "offset_y": 0}
	index.assets["30335"] = index.assets["702"]
	var mask := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	mask.fill(Color8(0, 0, 0, 2))
	if not check(mask.save_png(folder.path_join("art/mask.png")) == OK, "Máscara geométrica"): return false
	index.assets["30287"] = index.assets["700"].duplicate()
	index.assets["30287"].png = "mask.png"
	var module := {"timelines": {}, "leaf_assets": "art/arcade.json", "leaf_roots": {"whack_usagi_backplate": 30335}}
	for role: String in Bundle.MINIGAMES:
		var id: int = Bundle.MINIGAMES[role]
		var p := Fixture.placed(1, 700)
		var n := 1
		var child := 0
		var states := []
		var labels := {}
		match role:
			"whack_hole":
				n = 84
				labels = {3: "popup", 75: "duck"}
				child = 30350
				for id_leaf in [703, 700, 702, 700, 701, 700]: states.append([Fixture.placed(1, id_leaf)])
			"left_dancer", "right_dancer", "left_panel", "right_panel":
				n = 5
				labels = {1: "idle", 2: "right", 3: "left", 4: "up", 5: "down"}
			"cue":
				child = 30248
				for dir in [0,1,2,3, 0,3,2,1]:
					var point := Fixture.placed(2, 701)
					var pos: Vector2 = Vector2(12,12) + 10 * [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT][dir]
					point.matrix.merge({"tx": pos.x, "ty": pos.y, "a": 0.25, "d": 0.25}, true)
					states.append([Fixture.placed(1, 700), point])
			"usagi_back": p.matrix.merge({"tx": 550, "ty": 20}, true)
			"usagi_ground": p.matrix.merge({"tx": 1120, "ty": 250}, true)
			"usagi_front": p.matrix.merge({"tx": 1950, "ty": 300}, true)
			"usagi_target":
				n = 34
				p.matrix.merge({"tx": -16, "ty": -16}, true)
		var frames := []
		for frame in range(1, n + 1):
			var place := p.duplicate(true)
			if role == "whack_hole":
				var coverage := Fixture.placed(2, 30287)
				coverage.clipDepth = 5
				var occupant := Fixture.placed(3, child)
				occupant.colorTransform.multipliers[3] = 1 if frame == 9 else 0
				frames.append([Fixture.placed(1, 700), coverage, occupant]); continue
			if role == "cue":
				place = Fixture.placed(9, child)
			elif role == "usagi_target":
				place.symbolId = {3: 701, 13: 702, 23: 703}.get(frame, 700)
			elif n > 1: place.symbolId = 700 + (frame - 1) % 4
			frames.append([place])
		var root_timeline := Fixture.timeline(id, frames)
		for frame: int in labels: root_timeline.frames[frame - 1].labels = [labels[frame]]
		var timelines := [root_timeline]
		if child:
			var inner := Fixture.timeline(child, states)
			timelines.append(inner)
		module.timelines[role] = "%d.json" % id
		if not tree(module.timelines[role], id, timelines): return false
	manifest.modules.minigames = module
	manifest.modules.memory_match = {"leaf_assets": module.leaf_assets, "timelines": {"board": "cards.json"}, "clip_map": "recipes.json"}
	var front := Fixture.placed(2, 702)
	front.matrix.a = 0.5
	var recipe := {"swfSha256": HASH, "timelines": "cards.json", "clips": {"back": {"root": 30525, "frame": 1}, "front": {"root": 30525, "frame": 2}}}
	return tree("cards.json", 30525, [Fixture.timeline(30525, [[Fixture.placed(1, 703)], [Fixture.placed(1, 701), front]])]) and json("recipes.json", recipe) and json(module.leaf_assets, index) and json("bundle.json", manifest)


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 2: await RenderingServer.frame_post_draw


func refs_for(game: Arcade) -> Array:
	var refs := [weakref(game), weakref(game.skin), weakref(game.bundle)]
	if game.session != null: refs.append(weakref(game.session))
	for engine in game.skin.engines.values(): refs.append(weakref(engine))
	for view in game.skin.views.values(): refs.append(weakref(view))
	for data in game.skin.frames.values(): refs.append(weakref(data))
	for index in game.bundle.indices.values():
		for texture in index.textures.values(): refs.append(weakref(texture))
	return refs


func pixel(game: Arcade, host: Control, id: int, i: int) -> void:
	var view = game.skin.views.get(host)
	if not check(view != null and view.has_bounds and view.batch.items.any(func(cmd): return cmd.symbol_id == id), "Clip/override en " + str(host.get_path())): return
	if DisplayServer.get_name() == "headless": return
	var point := Vector2i((view.get_global_transform_with_canvas() * view.view.canvas_transform * view.bounds.get_center()).floor())
	var color: Color = COLORS[id - 700]
	var img := root.get_texture().get_image()
	if check(Rect2i(Vector2i.ZERO, img.get_size()).has_point(point), "Muestra fuera de pantalla: " + str(point)):
		check(img.get_pixelv(point).is_equal_approx(color) and not native_pixels[i].get_pixelv(point).is_equal_approx(color), "Framebuffer en %s: %s (esperado %s)" % [host.name, img.get_pixelv(point).to_html(), color.to_html()])


func plate_pixel(game: Arcade, i: int) -> void:
	var plate_view: TextureRect = game.get_node("%Plate")
	check(plate_view.texture == game.bundle.indices["art/arcade.json"].textures["30335"], "La placa usa el índice compartido")
	if DisplayServer.get_name() != "headless":
		var at := Vector2i(plate_view.get_global_rect().position.ceil()) + Vector2i(2, 2)
		check(root.get_texture().get_image().get_pixelv(at).is_equal_approx(COLORS[2]) and not native_pixels[i].get_pixelv(at).is_equal_approx(COLORS[2]), "Píxel de la placa sin timeline ficticia")


func whack(game) -> void:
	check(game.holes.size() == 14 and game.get_node("%Plate").texture != null, "Catorce zonas y placa compartida")
	await settle()
	plate_pixel(game, 0)
	pixel(game, game.get_node("%HudArt"), 700, 0)
	var seen := {}
	for tick in 200:
		var s: Dictionary = game.session.snapshot()
		var points: int = s.score
		var lives: int = s.lives
		for h: Dictionary in s.holes:
			var button: Button = game.holes[h.id - 1]
			var host: Control = button.get_node("Art")
			check(button.get_global_rect().encloses(host.get_global_rect()) and button.get_node("Counter").text.contains(str(h.ticks_left) + " ticks"), "Arte y contador del hueco %d" % h.id)
			if not seen.has(h.kind):
				await settle()
				pixel(game, host, {"empty": 700, "duck": 701, "mascot_b": 702, "mascot_a": 703}[h.kind], 0)
				seen[h.kind] = true
			if h.kind != "empty":
				button.button_down.emit()
				if h.kind == "duck": lives -= 1
				else: points += 1
		game._process(DT)
		var next: Dictionary = game.session.snapshot()
		if not check(next.score == points and next.lives == lives, "Resolver el hueco elegido una sola vez"): break
		if seen.size() == 4 or next.finished: break
	check(seen.size() == 4, "Píxeles de las dos mascotas, pato y vacío")


func dance(game) -> void:
	var stage: Control = game.get_node("%StageArt")
	game._process(51 * DT)
	check(game.board.state == "preparing" and not stage.get_node("LeftCue").visible, "El aviso no revela las notas")
	game._process(DT)
	check(game.board.state == "demo" and game.board.cue_position == 0, "A54 abre demo, no respuesta")
	game._process(DT)
	await settle()
	pixel(game, stage.get_node("RightDancer"), 702, 1)
	game._process(DT * game.board.phase_left)
	check(not stage.get_node("LeftCue").visible and game.panels.left.visible, "Cambio de demo a respuesta")
	var clock: int = game.board.response_left
	game.controls.left.get_child(2).button_down.emit()
	await settle()
	check(game.board.score == 1 and game.board.left.cursor == 2 and game.board.right.cursor == 1 and game.board.response_left == clock, "Un cursor avanza, el reloj no")
	pixel(game, game.panels.left, 700, 1)
	game.controls.right.get_child(0).button_down.emit()
	check(game.board.lives == 4 and game.board.score == 1, "Fallo por el otro panel")
	game._process(DT)
	check(game.board.state == "interval", "El cierre espera al pulso")
	await direction_keys(game)


func direction_keys(game) -> void:
	var seen := {}
	var vectors := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	for seed_value in 32:
		game.begin(game.session.start("easy", seed_value)); game.set_process(false)
		game._process(53 * DT)
		await settle()
		var keys := []
		var img := root.get_texture().get_image() if DisplayServer.get_name() != "headless" else null
		for side: String in ["left", "right"]:
			var host: Control = game.get_node("%StageArt").get_node(side.capitalize() + "Cue")
			var view = game.skin.views[host]
			var xf: Transform2D = view.get_global_transform_with_canvas() * view.view.canvas_transform
			var visible_dir := -1
			for d in 4:
				var point: Vector2 = xf * Vector2(16,16) + vectors[d] * 10 * xf.x.length()
				if img != null and img.get_pixelv(Vector2i(point)).is_equal_approx(COLORS[1]): visible_dir = d
			var expected: int = game.board[side].targets[0] - 1
			if img != null and not check(visible_dir == expected, "Punta visible de %s: %d, esperada %d" % [side, visible_dir, expected]): return
			seen[side + str(expected)] = true
			keys.append(([KEY_W, KEY_D, KEY_S, KEY_A] if side == "left" else [KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT])[visible_dir if img != null else expected])
		game._process(game.board.phase_left * DT)
		for key in keys:
			var event := InputEventKey.new(); event.keycode = key; event.pressed = true
			root.push_input(event, true)
		if not check(game.board.score == 2 and game.board.lives == 5, "Ambas teclas de la demostración puntúan"): return
		if seen.size() == 8: break
	check(seen.size() == 8, "Cuatro direcciones de cada lado")


func usagi(game) -> void:
	var words := PackedInt64Array()
	words.resize(40)
	for i in 3: words[30 + i] = -0x5380000000000000
	game.begin(game.session.start_with_tape("easy", "MEDIUM", 472, words))
	game.set_process(false)
	game._process(57 * DT)
	await settle()
	var host: Control = game.runners[0]
	plate_pixel(game, 2)
	var r: Dictionary = game.board.runners[0]
	check(game.board.tick == 5 and host.visible and r.visible and host.position == Vector2(r.x, r.y) and host.position == Vector2(391, 293), "Registro publicado del corredor, sin cámara doble")
	pixel(game, host, 703, 2)
	game.get_node("%Fire").button_down.emit()
	await settle()
	check(game.board.score == 3 and game.board.ammo == 19 and not game.runners[1].visible, "Impacto de borde: tres puntos sin revelar blancos ocultos")
	pixel(game, host, 701, 2)
	game.send("key_right")
	game._process(DT)
	await settle()
	for layer: String in ["back", "ground", "front"]:
		var plane: Control = game.get_node("%Art").get_node(layer.capitalize())
		check(plane.position.is_equal_approx(Vector2(game.board[layer + "_x"], 80)), "Registro del plano " + layer)
		pixel(game, plane, 700, 2)


func direct(i: int, mode: String) -> void:
	var game = GAMES[i].instantiate()
	game.bundle.config_path = private_dir.path_join("config.json")
	game.tick_hz = 32
	if i < 2: game.seed = 472
	root.add_child(game)
	if mode == "sin DLL":
		check(game.session == null and game.get_node("%Start").disabled and game.get_node("%HUD").text == "This mini game is unavailable." and not game.get_node("%BackToHub").disabled, "Sin DLL: aviso y navegación")
	else:
		game.get_node("%Start").pressed.emit()
		game.set_process(false)
		if mode == "clips":
			if check(game.skin.bundle != null and not game.skin.views.is_empty(), "Arranque directo con clips"):
				match i:
					0: await whack(game)
					1: await dance(game)
					2: await usagi(game)
		else:
			game._process(DT)
			check(game.session.snapshot().score == 0 and game.skin.views.is_empty() and not game.get_node("%Start").disabled, "Respaldo jugable: " + mode)
			await settle()
			if DisplayServer.get_name() != "headless": native_pixels[i] = root.get_texture().get_image()
	var refs := refs_for(game)
	game.free()
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null) and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "%s: liberación en %s" % [GAMES[i].resource_path, mode])


func isolate(node: Node) -> void:
	if node is UI or node is Arcade: node.bundle.config_path = private_dir.path_join("config.json")
	if node is UI: node.store.save_path = private_dir.path_join("slots.dat")


func navigation() -> void:
	node_added.connect(isolate)
	var home := new_home()
	current_scene = home
	var editor := weakref(home.session) as WeakRef
	var held := []
	for i in [0, 1, 3, 2, 2]:
		var shared := weakref(current_scene.bundle) as WeakRef
		current_scene.get_node("%Minigames").pressed.emit()
		current_scene.get_node("%Games").get_child(i).pressed.emit()
		await scene_changed
		if not check(current_scene.bundle == shared.get_ref(), "Home transfiere el bundle validado"): break
		var scene_ref := weakref(current_scene) as WeakRef
		var run_ref := weakref(current_scene.session) as WeakRef
		if i == 2:
			await memory_cards(held)
		else:
			if not check(current_scene is Arcade and current_scene.skin.bundle == shared.get_ref(), "Clips desde Home"): break
			held.append_array(refs_for(current_scene))
		current_scene.get_node("%BackToHub").pressed.emit()
		await scene_changed
		check(current_scene is UI and current_scene.bundle == shared.get_ref() and current_scene.session == editor.get_ref(), "Retorno sin recargar Home")
		check(scene_ref.get_ref() == null and run_ref.get_ref() == null, "Liberar escena y partida al volver")
		check(current_scene.get_node("%GamePanel").visible, "Retorno a las cuatro tarjetas")
		current_scene.get_node("%GamePanel").close()
	current_scene.clear_folder()
	check(editor.get_ref() == null and held.all(func(w): return w.get_ref() == null), "Limpiar libera árboles, cartas, PNG y sesión anterior")
	current_scene.free()
	node_added.disconnect(isolate)


func memory_cards(held: Array) -> void:
	var game = current_scene
	game.tick_hz = 32
	game.get_node("%Start").pressed.emit(); game.set_process(false)
	game._process(113 * DT); game.press(0)
	await settle()
	var img := root.get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	check(game.assets == game.bundle.cards and game.assets.frames.size() == 2 and game.buttons.size() == 8, "Ocho cartas con recetas y caché de sesión")
	for i in game.buttons.size():
		var button: Button = game.buttons[i]
		var view = button.get_node_or_null("DrawListView")
		if not check(button.text.is_empty() and view != null and view.has_bounds, "Carta compuesta %d" % i): continue
		if img != null:
			var xf: Transform2D = view.get_global_transform_with_canvas() * view.view.canvas_transform
			for x in [8, 24]:
				var expected: Color = COLORS[3] if i else (COLORS[2] if x == 8 else COLORS[1])
				check(img.get_pixelv(Vector2i(xf * Vector2(x,16))).is_equal_approx(expected), "Framebuffer carta %d x=%d" % [i, x])
	held.append(weakref(game.assets))
	held.append(weakref(game.assets.frames["back:0"]))


func exercise() -> void:
	if DisplayServer.get_name() != "headless": check(RenderingServer.get_current_rendering_method() == "gl_compatibility", "Framebuffer Compatibility requerido")
	var b := Bundle.new()
	b.config_path = private_dir.path_join("config.json")
	for mode: String in ["sin bundle", "core", "clips"]:
		if mode != "sin bundle":
			if not json("bundle.json", core if mode == "core" else manifest) or not check(b.remember(folder).is_empty(), "Recordar bundle temporal"): return
		for i in 3: await direct(i, mode)
	await navigation()
	var bad := manifest.duplicate(true)
	bad.modules.minigames.timelines.whack_hole = "../hole.json"
	json("bundle.json", bad)
	check(not b.open_games(folder) and not b.error.is_empty(), "La carga directa no acepta rutas de escape")


func run() -> void:
	if not "--without-dll" in OS.get_cmdline_user_args():
		await super()
		return
	temp = DirAccess.create_temp("arcade-fallback-")
	private_dir = temp.get_current_dir()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 3: await direct(i, "sin DLL")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	temp = null
	check(before == 0 and after == 0 and not DirAccess.dir_exists_absolute(private_dir), "Limpieza sin DLL")
	print("Arcade sin DLL: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
