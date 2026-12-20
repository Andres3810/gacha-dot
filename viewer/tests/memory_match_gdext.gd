extends SceneTree

const UI = preload("res://minigames/memory_match.gd")
const SCENE := preload("res://minigames/memory_match.tscn")
const FIRST := [17,18,23,31,17,12,18,2,31,25,8,12,25,2,8,23]
const SECOND := [123,130,124,131,133,117,117,131,130,126,140,124,133,140,123,126]
const CAP := 99_999_999
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func rejected(reply: Dictionary) -> bool:
	return reply.get("ok") == false and not str(reply.get("error", "")).is_empty()


func session() -> RefCounted:
	return ClassDB.instantiate(&"MemoryMatchSession")


func pulse(g: RefCounted, name: String, count := 1) -> Dictionary:
	var s: Dictionary = g.call(&"snapshot")
	for i in count:
		var reply: Dictionary = g.call(&"pulse", name)
		if not check(reply.ok, "Pulso %s: %s" % [name, reply.get("error")]):
			return {}
		s = reply.snapshot
	return s


func ready(g: RefCounted) -> void:
	pulse(g, "ready")
	pulse(g, "preview", 61)


func ids(s: Dictionary) -> Array:
	return s.cards.map(func(c: Dictionary): return c.face_id)


func pairs(s: Dictionary) -> Array:
	var found := {}
	var result := []
	for card: Dictionary in s.cards:
		if found.has(card.face_id):
			result.append([found[card.face_id], card.index])
		else:
			found[card.face_id] = card.index
	return result


func credit(g: RefCounted, pair: Array) -> Dictionary:
	var s: Dictionary = g.call(&"press", pair[0]).snapshot
	var score: int = s.score
	s = g.call(&"press", pair[1]).snapshot
	check(s.cards[pair[0]].matched and s.cards[pair[1]].matched and s.score == score, "Marcar no puntúa")
	check(pulse(g, "check").score == score, "El primer pulso de comprobación no puntúa")
	return pulse(g, "check")


func finish_board(g: RefCounted) -> Dictionary:
	var s: Dictionary = g.call(&"snapshot")
	for pair: Array in pairs(s):
		s = credit(g, pair)
	return s


func seeded_and_timeout() -> bool:
	var g := session()
	var s: Dictionary = g.call(&"start", "easy").snapshot
	check(s == session().call(&"start", "easy", 472).snapshot and s.card_count == 8 and s.hard_bank == null, "Easy reproducible con semilla por defecto 472")
	s = g.call(&"start", "hard", 472, 7).snapshot
	if not check(s.hard_bank == 1 and s.card_count == 16 and ids(s) == FIRST, "M17: primer reparto físico de Hard 16"):
		return false
	check(rejected(g.call(&"press", -1)) and rejected(g.call(&"press", 16)) and s == g.call(&"snapshot"), "Índices activos base cero, rechazo atómico")
	ready(g)
	g.call(&"press", 0)
	g.call(&"press", 1)
	s = pulse(g, "check", 12)
	check(not s.pick_enabled and s.cards[0].revealed and s.cards[1].revealed, "Fallo aún abierto en el pulso 12")
	s = pulse(g, "check")
	check(s.pick_enabled and not s.cards[0].revealed and not s.cards[1].revealed and s.lives == 3 and s.score == 0, "El fallo tapa y no resta vida")
	s = credit(g, [3, 8])
	check(s.score == 1 and s.cards[3].face_id == 31 and s.credited_pairs == 1, "M17: un punto por el par 31")
	pulse(g, "clock", 399)
	g.call(&"press", 0)
	g.call(&"press", 4)
	s = pulse(g, "clock")
	check(s.lives == 3 and s.time_left == 0, "Llegar a cero no pierde vida")
	pulse(g, "check")
	pulse(g, "clock")
	s = pulse(g, "check")
	check(s.lives == 2 and s.score == 1 and s.cards[0].matched and not s.callbacks.check, "El vencimiento cancela el segundo punto")
	s = pulse(g, "loss", 39)
	check(s.hard_bank == 1 and s.phase_left == 1 and not s.cards[0].revealed, "Sin reparto hasta L40; tapar no borra la marca")
	s = pulse(g, "loss")
	check(s.hard_bank == 4 and ids(s) == SECOND and s.stage == 7 and s.time_left == 400 and s.score == 1 and s.credited_pairs == 0, "M17: segundo reparto sin resembrar y sin perder el punto")
	for lives in [1, 0]:
		pulse(g, "preview", 61)
		s = pulse(g, "clock", 401)
		check(s.lives == lives and s.score == 1, "Una vida por reloj vencido")
		if lives > 0:
			pulse(g, "loss", 40)
	return check(s.finished and s.end_reason == "out_of_lives" and not s.callbacks.loss and s.result_frame == 2, "Tercera pérdida: fin sin otro reparto")


func bonus_and_residuals() -> bool:
	var g := session()
	for i in 5:
		g.call(&"start", "easy", 472)
		ready(g)
		pulse(g, "clock", 300 - [60, 120, 180, 240, 241][i])
		var s := finish_board(g)
		check(s.last_time_bonus == i + 1 and s.score == 4 + i + 1 and s.stage == 2 and s.phase_left == 50, "Bono estricto %d" % (i + 1))
	g.call(&"open_exit")
	var s: Dictionary = g.call(&"confirm_exit").snapshot
	check(s.callbacks.stage_interval and s.finished and s.lives == 0, "Confirmar deja el intervalo de etapa registrado")
	pulse(g, "stage_interval", 50)
	s = pulse(g, "preview")
	check(s.phase_left == 60 and s.callbacks.preview and not s.preview_enabled and s.time_left == 300, "El intervalo reparte incluso tras confirmar")
	s = g.call(&"start", "easy", 472).snapshot
	var pair: Array = pairs(s)[0]
	ready(g)
	g.call(&"open_exit")
	check(pulse(g, "clock").time_left == 299 and g.call(&"dismiss_exit").snapshot.pick_enabled, "El diálogo no pausa ni cierra la elección")
	g.call(&"press", pair[0])
	g.call(&"open_exit")
	s = g.call(&"confirm_exit").snapshot
	check(s.first == pair[0] and s.pick_enabled and s.cards[pair[0]].revealed and not s.callbacks.clock, "Confirmar conserva la primera elección")
	g.call(&"press", pair[1])
	s = pulse(g, "check", 2)
	return check(s.score == 1 and s.reward.bits == 3 and s.time_left == 299 and not s.settled, "M14: comprobación residual anterior al cobro")


func replays() -> bool:
	var g := session()
	var deal := {"hard_bank": 7, "faces": g.call(&"bank_faces", "hard", 7).faces, "destinations": range(1, 17)}
	var keys := PackedInt32Array()
	keys.resize(18)
	keys.fill(252)
	deal.keys = keys
	var start: Dictionary = g.call(&"start_with_deal", "hard", 472, 7, deal)
	if not check(start.ok, "Aplicar replay: %s" % start.get("error")):
		return false
	var s: Dictionary = start.snapshot
	check(s.cards[0].requested_id == 217 and s.cards[0].face_id == 252, "Pedidos y claves de replay son distintos")
	var invalid := deal.duplicate(true)
	invalid.destinations[0] = 2
	check(rejected(g.call(&"start_with_deal", "hard", 472, 7, invalid)) and rejected(g.call(&"pulse_with_deal", "preview", deal)) and s == g.call(&"snapshot"), "Replay inválido o fuera de reparto no muta la sesión")
	ready(g)
	s = credit(g, [0, 2])
	check(s.score == 1 and s.cards[0].display_id == 252 and s.cards[2].requested_id == 218, "Se elige y compara la lectura, no el pedido")
	pulse(g, "clock", 401)
	pulse(g, "loss", 39)
	s = g.call(&"pulse_with_deal", "loss", deal).snapshot
	check(s.hard_bank == 7 and s.cards[0].display_id == 217, "L40 acepta replay y reinicia el giro")
	pulse(g, "preview", 61)
	pulse(g, "clock", 401)
	s = pulse(g, "loss", 40)
	return check(ids(s) == FIRST and s.hard_bank == 1, "Dos replays no consumen SplitMix64")


func pay(g: RefCounted, new_record: bool) -> Dictionary:
	g.call(&"confirm_exit")
	var wallet: Dictionary = g.call(&"snapshot").wallet
	for i in 34:
		g.call(&"advance_results")
	check(g.call(&"snapshot").result_frame == 36 and rejected(g.call(&"settle_into")), "No cobrar en 36")
	var s: Dictionary = g.call(&"advance_results").snapshot
	check(s.result_frame == 37 and s.wallet == wallet and not s.settled and g.call(&"snapshot") == s, "Consultar el 37 no cobra")
	var paid: Dictionary = g.call(&"settle_into")
	if not check(paid.ok and paid.new_record == new_record, "Un guardado, récord sólo al superarlo"):
		return {}
	check(rejected(g.call(&"settle_into")) and g.call(&"snapshot") == paid.snapshot, "Otro cobro en 37 no modifica saldos")
	return paid.snapshot.wallet


func economy() -> bool:
	var g := session()
	var tokens := PackedStringArray()
	tokens.resize(150)
	tokens[139] = "77"
	tokens[149] = "11"
	g.call(&"load_arcade", "|".join(tokens), "99999999|100000002|100000003|99999980")
	g.call(&"start", "hard", 472)
	ready(g)
	var s := finish_board(g)
	check(s.score == 11 and s.reward == {"bits": 44, "gems": 2}, "Hard: seis pares, bono 5, premio 44/2")
	var wallet := pay(g, false)
	check(wallet == {"records": {"easy": 77, "hard": 11}, "bits": 100000024, "gems": 100000001, "gold": 100000002, "tickets": 100000003}, "M05: el empate paga sin escribir récord ni aplicar tope")
	s = g.call(&"retry").snapshot
	check(s.difficulty == "hard" and s.stage == 1 and s.score == 0 and s.lives == 3 and s.wallet == wallet and not s.settled, "Reintentar mantiene los cuatro saldos sin tope")
	ready(g)
	finish_board(g)
	pulse(g, "stage_interval", 50)
	s = pulse(g, "preview", 61)
	credit(g, pairs(s)[0])
	wallet = pay(g, true)
	check(wallet.records == {"hard": 12, "easy": 77} and wallet.bits == 100000072 and wallet.gems == 100000003, "Superar el récord sólo cambia el de Hard")
	var home: Dictionary = g.call(&"enter_home")
	return check(home.ok and home.bits == CAP and home.gold == CAP and home.gems == CAP and home.tickets == CAP and g.call(&"start", "easy").snapshot.wallet.records == wallet.records, "Sólo Inicio limita los cuatro saldos y conserva ambos récords")


func write_json(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(data))


func temp_assets(folder: String) -> bool:
	var image := Image.create_empty(8, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.GREEN)
	if image.save_png(folder.path_join("face.png")) != OK:
		return false
	image.fill(Color.BLUE)
	if image.save_png(folder.path_join("back.png")) != OK:
		return false
	var back := {"type": "bitmap", "png": "back.png", "width": 8, "height": 4, "offset_x": 0, "offset_y": 0}
	var hash_value := "a".repeat(64)
	return write_json(folder.path_join("leaf-assets.json"), {"schemaVersion": 1, "scale": 2, "swfSha256": hash_value, "unsupported": {}, "assets": {
		"1200": {"type": "shape", "png": "face.png", "width": 4, "height": 2, "offset_x": -2, "offset_y": 1}, "1201": back, "18": back}}) and write_json(
		folder.path_join("memory-match-map.json"), {"swfSha256": hash_value, "faces": {"17": 1200, "18": 9000}, "back": 1201})


func play_scene(ui: UI, folder: String) -> bool:
	var temp := DirAccess.create_temp("memory-wallet-")
	var profile := preload("res://tests/economy_fixture.gd").install(self, temp.get_current_dir())
	var initial_bits: int = profile.data.bits
	ui.tick_hz = 32
	root.add_child(ui)
	if not folder.is_empty() and not ui.configure_assets(["--assets", folder.path_join("leaf-assets.json")]):
		return false
	ui.difficulty.select(1)
	ui.get_node("%Start").pressed.emit()
	check(ui.buttons.size() == 12, "La ficha Hard abre 12 cartas")
	# Los checkpoints ejercitan geometría y registros sin simular etapas ajenas a esta prueba.
	var layouts := [["easy", 1, [4,4]], ["easy", 4, [4,2,4]], ["easy", 7, [4,4,4]],
		["easy", 10, [4,6,4]], ["hard", 10, [6,6,6]], ["hard", 7, [4,2,4,2,4]]]
	for row: Array in layouts:
		ui.begin(ui.session.call(&"start", row[0], 472, row[1]))
		var ys := {}
		for button in ui.buttons:
			var y := button.position.y
			ys[y] = ys.get(y, 0) + 1
		var levels := ys.keys()
		levels.sort()
		check(levels.map(func(y: float): return ys[y]) == row[2], "Filas reales de la disposición %d" % ui.board.layout)
	var dt := 1.0 / ui.tick_hz
	var first: Button = ui.buttons[0]
	var art: Sprite2D = first.get_child(0)
	var back_transform := art.transform
	if not folder.is_empty():
		if not check(art.texture != null and art.texture.get_image().get_pixel(0, 0) == Color.BLUE, "Dorso por CharacterID 1201"):
			return false
	else:
		check(art.texture == null and first.text == "?", "Sin APK, el dorso no revela la cara")
	ui._process(52.5 * dt)
	check(ui.board.phase_left == 60 and not ui.board.callbacks.ready, "El aviso no consume el primer pulso de previa")
	ui._process(0.5 * dt)
	check(ui.board.phase_left == 59 and ui.board.cards[0].revealed, "Primer barrido con resto fraccionario")
	check(ui.buttons[1].text == "18", "ID ausente: mostrar 18 y no la hoja ajena con CharacterID 18")
	if not folder.is_empty():
		if not check(art.texture != null and art.texture == ui.assets.batch.textures["1200"] and art.texture.get_image().get_pixel(0,0) == Color.GREEN, "Cara 17 → hoja 1200 → PNG verde"):
			return false
		check(art.texture.get_image().has_mipmaps() and art.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS and art.material.shader == ui.assets.TINT, "Filtro, mipmaps y shader compartidos con el inspector")
		check(art.transform.x.is_equal_approx(back_transform.x / 2) and art.transform.origin.is_equal_approx(back_transform * Vector2(-2, 1)), "Offset 1x y división por densidad sólo en la forma")
		if DisplayServer.get_name() != "headless":
			ui.set_process(false)
			await RenderingServer.frame_post_draw
			var point := art.get_global_transform_with_canvas() * (art.texture.get_size() * 0.5)
			var pixel := root.get_texture().get_image().get_pixelv(Vector2i(point.floor()))
			check(pixel.to_argb32() == Color.GREEN.to_argb32(), "La cara verde es visible en el framebuffer Compatibility")
			ui.set_process(true)
	else:
		check(first.text == "17" and art.texture == null, "Fallback de cara con su ID real de banco")
	ui._process(60 * dt)
	first.button_down.emit()
	ui.buttons[4].button_down.emit()
	ui._process(2 * dt)
	check(ui.board.score == 1 and ui.board.time_left == 398, "La escena entrega botones, reloj y comprobación")
	ui.get_node("%Finish").pressed.emit()
	check(ui.get_node("%Confirm").visible, "Confirmación visible")
	ui._process(dt)
	ui.get_node("%Yes").pressed.emit()
	ui._process(34 * dt)
	check(ui.board.result_frame == 36 and ui.board.wallet.bits == initial_bits and ui.get_node("%Home").disabled, "UI: no pagar antes de 37")
	check(not FileAccess.file_exists(profile.path), "Memory: la previsión no crea un guardado")
	ui._process(8 * dt)
	check(profile.restore().is_empty() and profile.data.bits == initial_bits+4 and profile.data.records.memory.hard == 1, "Memory: un abono en disco tras R37")
	check(ui.board.result_frame == 44 and ui.board.wallet.bits == initial_bits+4 and ui.board.settled, "UI: el acumulador atraviesa 37 exactamente una vez")
	ui.get_node("%Retry").pressed.emit()
	check(ui.board.stage == 1 and ui.board.score == 0 and ui.board.wallet.bits == initial_bits+4, "Botón de reintento")
	ui.get_node("%Finish").pressed.emit()
	ui.get_node("%Yes").pressed.emit()
	ui._process(35 * dt)
	ui.get_node("%Home").pressed.emit()
	return check(ui.board.is_empty() and ui.get_node("%Start").visible and ui.session.call(&"wallet").bits == initial_bits+4, "Botón de inicio")


func run() -> void:
	var loaded := GDExtensionManager.load_extension(UI.EXTENSION)
	if check(loaded in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] and ClassDB.can_instantiate(&"MemoryMatchSession"), "Puente de Memory Match no disponible"):
		check(seeded_and_timeout(), "Completar prueba M17 y derrota natural")
		check(bonus_and_residuals(), "Completar prueba de bonos y confirmación")
		check(replays(), "Completar prueba de replays")
		check(economy(), "Completar prueba de economía")
		var temp := DirAccess.create_temp("viewer-memory-match-")
		if check(temp != null and temp_assets(temp.get_current_dir()), "Crear índice, mapa y PNG sintéticos"):
			for folder: String in ["", temp.get_current_dir()]:
				var ui: UI = SCENE.instantiate()
				check(await play_scene(ui, folder), "Completar prueba de escena")
				ui.free()
	print("Memory Match gdext + escena: %d fallo(s)" % failures)
	quit(0 if failures == 0 else 1)
