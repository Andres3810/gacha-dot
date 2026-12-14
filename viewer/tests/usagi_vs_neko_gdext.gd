extends SceneTree

const UI = preload("res://minigames/usagi_vs_neko.gd")
const SCENE := preload("res://minigames/usagi_vs_neko.tscn")
const FIRST := [1159, 996, 1269, 1530, 1168, 1241, 783, 1612, 1225, 883]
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
	return ClassDB.instantiate(&"UsagiVsNekoSession")


func advance(g: RefCounted, name: String, n := 1) -> Dictionary:
	var s: Dictionary = g.call(&"snapshot")
	for i in n:
		var reply: Dictionary = g.call(&"advance_results") if name == "results" else g.call(&"pulse", name)
		if not check(reply.ok, "Avanzar %s: %s" % [name, reply.get("error")]):
			return {}
		s = reply.snapshot
	return s


func seeded(mode: String, quality: String) -> bool:
	var g := session()
	var replay := session()
	var s: Dictionary = g.call(&"start", mode, quality, 472).snapshot
	if not check(s == replay.call(&"start", mode, quality).snapshot and s.seed == 472 and s.quality == quality and s.difficulty == mode, "Inicio reproducible"):
		return false
	check(s.runners.map(func(r: Dictionary): return r.world_x) == FIRST, "Diez X de SplitMix64 después de 30 muestras")
	check(s.runners[1].spawn_left == (50 if mode == "easy" else 20), "Escalonamiento propio de la dificultad")
	check(rejected(g.call(&"start", mode, "HIGH")) and rejected(g.call(&"start", "other", quality)) and rejected(g.call(&"input", "unknown")) and rejected(g.call(&"pulse", "unknown")) and s == g.call(&"snapshot"), "Opciones inválidas no mutan el tablero")
	for game: RefCounted in [g, replay]:
		check(advance(game, "tick") == s and game.call(&"input", "fire").snapshot == s, "Puerta inicial cerrada")
		game.call(&"input", "key_right")
		advance(game, "ready")
		game.call(&"input", "boost")
		var step := advance(game, "tick")
		check(step.pan == "right" and step.boost_left == 19 and is_equal_approx(step.camera_x, -1003.95) and is_equal_approx(step.back_x - s.back_x, -9.25) and is_equal_approx(step.front_x - s.front_x, -74), "Primer paso potenciado: tres planos independientes")
		game.call(&"input", "release_left")
	s = advance(g, "tick", 132)
	if not check(s == advance(replay, "tick", 132) and s.tick == 133 and s.threat == 130 and s.lives == 3 and s.play_enabled, "Trazas sembradas completas hasta el umbral"):
		return false
	s = advance(g, "tick")
	check(s.tick == 134 and s.threat == 131 and s.threat_scale > 1.0 and s.popup_frame == 3 and s.lives == 3 and not s.play_enabled and not s.tick_registered, "131 suspende sin daño")
	check(advance(g, "tick") == s and g.call(&"input", "fire").snapshot == s and rejected(g.call(&"settle_into")), "La suspensión no entrega un tick ni permite cobrar")
	for remaining in [2, 1, 0]:
		s = advance(g, "popup", 33)
		check(s.popup_frame == 36 and s.lives == remaining + 1, "El aviso no quita vida en 36")
		s = advance(g, "popup")
		check(s.popup_frame == 37 and s.lives == remaining and not s.tick_registered and not s.settled and rejected(g.call(&"settle_into")), "P37 quita exactamente una vida; no es R37")
		s = advance(g, "popup", 13)
		check(s.popup_frame == 50 and not s.tick_registered and s.lives == remaining, "Sin rearme adelantado")
		s = advance(g, "popup")
		if remaining > 0:
			check(s.tick_registered and s.play_enabled and s.threat == 0, "P51 rearma una vida")
			s = advance(g, "tick", 134)
	return check(s.finished and s.end_reason == "out_of_lives" and s.tick == 402 and s.result_frame == 2 and not s.tick_registered, "Tres vidas, 402 pulsos activos y un resultado pendiente")


func reload_across_popup() -> bool:
	var g := session()
	g.call(&"start", "easy", "MEDIUM")
	advance(g, "ready")
	# Disparar antes de publicar los clips garantiza un fallo, incluso con corredores ocultos.
	var s: Dictionary = g.call(&"input", "fire").snapshot
	check(s.ammo == 19 and s.score == 0 and g.call(&"input", "fire").snapshot == s, "Tiro rechazado por enfriamiento no gasta otra bala")
	advance(g, "tick", 122)
	s = g.call(&"input", "reload").snapshot
	check(s.reload_left == 74 and s.reload_visible and s.ammo == 19, "Inicio de recarga manual")
	s = advance(g, "tick")
	check(s.reload_left == 72 and is_equal_approx(s.reload_scale, 73.0 / 74.0), "Primer pulso: barra 73/74, cuenta 72")
	s = advance(g, "tick", 11)
	check(s.reload_left == 50 and s.threat == 131 and advance(g, "tick", 50) == s, "12 pulsos activos; 50 pulsos sin listener no recargan")
	advance(g, "popup", 48)
	s = advance(g, "tick", 24)
	check(s.reload_left == 2 and s.ammo == 19 and s.reload_visible and g.call(&"input", "fire").snapshot == s, "El pulso activo 36 no llena ni permite disparar")
	s = advance(g, "tick")
	return check(s.reload_left == 0 and s.ammo == 20 and not s.reload_visible and s.lives == 2, "Sólo el pulso activo 37 completa la recarga")


# Tras 30 muestras provisionales/de espera llegan las diez X iniciales reales.
func tape(n: int, word: int) -> PackedInt64Array:
	var words := PackedInt64Array()
	words.resize(40)
	for i in n:
		words[30 + i] = word
	return words


func collision(quality: String) -> bool:
	var g := session()
	# 690/1024 -> X lógica 1358. El setter trunca (1358 - 966.95) a 7820 twips.
	g.call(&"start_with_tape", "easy", quality, 472, tape(3, -0x5380000000000000))
	advance(g, "ready")
	var before := advance(g, "tick", 5)
	check(before.runners[0].visible and not before.runners[1].visible and not before.runners[2].visible and before.runners[0].world_x == 1358 and before.runners[0].x == 391.0, "Un corredor visible y dos ocultos sobre el mismo borde")
	var medium := quality == "MEDIUM"
	for visible: bool in [false, true]:
		check(g.call(&"probe_aim", 7806, 2975, false, visible, true).hit == medium and g.call(&"probe_aim", 7830, 2971, false, visible, true).hit != medium, "U18: en las dos esquinas se invierte la decisión de calidad")
		check(not g.call(&"probe_aim", 9000, 5860, false, visible, false).hit and g.call(&"probe_aim", 9000, 5860, true, visible, true).hit, "U20: forma ausente no equivale a forma oculta")
	check(g.call(&"snapshot") == before, "La sonda no modifica el tablero")
	var s: Dictionary = g.call(&"input", "fire").snapshot
	var hits := PackedInt32Array([1, 2, 3]) if medium else PackedInt32Array()
	check(s.tick == 5 and s.ammo == 19 and s.shot_wait == 7 and s.score == hits.size() and s.last_shot == {"tick": 5, "hits": hits}, "Un cartucho: 3 puntos MEDIUM / 0 LOW sin inyectar colisiones")
	if medium:
		check(s.runners[0].pose == "death" and not s.runners[1].visible and s.runners[1].death_left == 10 and s.threat == 0 and s.reward == {"bits": 9, "gems": 0}, "Un impacto oculto puntúa sin mostrar el corredor")
	check(g.call(&"input", "fire").snapshot == s, "No hay segundo disparo entre pulsos")
	g.call(&"input", "confirm_exit")
	s = advance(g, "results", 36)
	return check(s.result_frame == 38 and not s.settled and rejected(g.call(&"settle_into")) and g.call(&"snapshot").wallet.bits == 0, "Pasar R37 sin consumirlo no paga ni permite cobrar tarde")


func pay(g: RefCounted, new_record: bool) -> Dictionary:
	var s: Dictionary = g.call(&"input", "confirm_exit").snapshot
	var wallet: Dictionary = s.wallet
	check(s.result_frame == 2 and not s.settled and rejected(g.call(&"retry")) and rejected(g.call(&"enter_home")), "El fin no paga ni navega solo")
	s = advance(g, "results", 34)
	check(s.result_frame == 36 and s.wallet == wallet and rejected(g.call(&"settle_into")), "Sin cobro en R36")
	s = advance(g, "results")
	check(s.result_frame == 37 and not s.settled and s == g.call(&"snapshot") and s.wallet == wallet, "Ni llegar a R37 ni consultar el snapshot pagan")
	var paid: Dictionary = g.call(&"settle_into")
	if not check(paid.ok and paid.new_record == new_record and paid.snapshot.settled, "Guardar en R37, sólo récord estrictamente mayor"):
		return {}
	check(rejected(g.call(&"settle_into")) and g.call(&"snapshot") == paid.snapshot, "Sin segundo abono en R37")
	s = advance(g, "results", 8)
	check(s.result_frame == 44 and rejected(g.call(&"settle_into")) and s.wallet == paid.snapshot.wallet, "El clip se detiene en 44 sin otro cobro")
	return s.wallet


func economy() -> bool:
	var g := session()
	var tokens := PackedStringArray()
	tokens.resize(149)
	tokens[138] = "77"
	tokens[148] = "5"
	g.call(&"load_arcade", "|".join(tokens), "99999999|100000002|100000003|99999990")
	# 3/4 -> X=1450. El reintento consume las siguientes 40 muestras sin resembrar.
	var words := tape(5, -0x4000000000000000)
	words.resize(50) # Un mensaje y un icono por cada uno de los primeros cinco aciertos.
	words.append_array(tape(6, -0x4000000000000000))
	g.call(&"start_with_tape", "hard", "MEDIUM", 472, words)
	for count in [5, 6]:
		advance(g, "ready")
		advance(g, "tick")
		var s: Dictionary = g.call(&"input", "fire").snapshot
		check(s.score == count and s.reward == {"bits": 5 * count, "gems": 1} and s.wallet.bits == (99_999_990 if count == 5 else 100_000_015), "La previsión del tiro no es saldo")
		var w := pay(g, count == 6)
		if not check(w == {"bits": 100_000_015 if count == 5 else 100_000_045, "gems": 100_000_000 if count == 5 else 100_000_001,
			"gold": 100_000_002, "tickets": 100_000_003, "records": {"easy": 77, "hard": count}}, "Empate y superación: cuatro saldos íntegros, dos récords independientes"):
			return false
		if count == 5:
			s = g.call(&"retry").snapshot
			check(s.wallet == w and s.difficulty == "hard" and s.quality == "MEDIUM" and s.lives == 3 and s.ammo == 20 and s.score == 0 and s.last_shot == null and not s.settled, "Reintentar no limita saldos; reinicia sólo el tablero")
	var home: Dictionary = g.call(&"enter_home")
	return check(home.ok and [home.bits, home.gems, home.gold, home.tickets] == [CAP, CAP, CAP, CAP] and home.records == {"easy": 77, "hard": 6} and g.call(&"wallet") == home, "Sólo Inicio limita los cuatro saldos")


func key(ui: UI, code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = down
	ui.get_viewport().push_input(e, true)


func play_scene(ui: UI) -> bool:
	var temp := DirAccess.create_temp("usagi-wallet-")
	var profile := preload("res://tests/economy_fixture.gd").install(self, temp.get_current_dir())
	profile.data.gold = 777
	profile.data.records.usagi.easy = 21
	ui.tick_hz = 32
	root.add_child(ui)
	ui.get_node("%Difficulty").select(1)
	ui.get_node("%Quality").select(0)
	ui.get_node("%Seed").text = "no"
	ui.get_node("%Start").pressed.emit()
	check(ui.board.is_empty(), "Una semilla inválida no inicia la escena")
	ui.get_node("%Seed").text = "473"
	ui.get_node("%Start").pressed.emit()
	if not check(ui.board.seed == 473 and ui.board.quality == "LOW" and ui.board.difficulty == "hard", "Selectores y semilla de la escena"):
		return false
	var dt := 1.0 / ui.tick_hz
	ui._process(51.5 * dt)
	key(ui, KEY_D, true)
	ui._process(dt)
	check(ui.board.tick == 0 and ui.board.play_enabled, "A54 no consume T1")
	ui._process(0.5 * dt)
	check(ui.board.tick == 1 and is_equal_approx(ui.board.camera_x, -984.95), "Teclado y resto fraccionario")
	key(ui, KEY_A, false)
	ui.get_node("%Left").button_down.emit()
	ui._process(dt)
	ui.get_node("%Left").button_up.emit()
	key(ui, KEY_SPACE, true)
	ui.get_node("%Reload").button_down.emit()
	check(ui.board.pan == "none" and is_equal_approx(ui.board.camera_x, -966.95) and ui.board.reload_left == 74 and ui.board.ammo == 19 and ui.flash_left > 0, "Botones y teclado llegan sin gastar otro pulso")
	ui.set_process(false)
	# Dejar dibujar el tiro con un corredor visible sin depender del delta del renderer.
	ui._process(3 * dt)
	await process_frame
	await process_frame
	ui._process(34 * dt)
	check(ui.board.ammo == 20 and ui.board.reload_left == 0 and ui.flash_left == 0, "La escena completa los 37 pulsos")
	ui._process(95 * dt)
	check(ui.board.popup_frame == 3 and ui.board.lives == 3, "La escena inicia el aviso en el umbral")
	ui._process(34 * dt)
	check(ui.board.popup_frame == 37 and ui.board.lives == 2, "El aviso rival no paga")
	ui.get_node("%Finish").pressed.emit()
	ui.get_node("%Yes").pressed.emit()
	ui._process(34 * dt)
	check(ui.board.result_frame == 36 and ui.get_node("%Home").disabled and not ui.board.settled, "Botones de resultado bloqueados antes del cobro")
	ui._process(8 * dt)
	check(ui.board.result_frame == 44 and ui.board.settled and not ui.get_node("%Retry").disabled, "La escena no salta R37 con un delta largo")
	var w: Dictionary = ui.board.wallet
	check(FileAccess.file_exists(profile.path) and profile.restore().is_empty() and profile.data.records.usagi == w.records and profile.data.bits == w.bits and profile.data.gold == 777 and w.records.easy == 21, "Usagi: sólo se acreditan su premio y récord tras R37")
	ui.get_node("%Retry").pressed.emit()
	check(ui.board.ready_pending and ui.board.difficulty == "hard" and ui.board.quality == "LOW" and ui.board.wallet == w, "Botón de reintento")
	ui.get_node("%Finish").pressed.emit()
	ui.get_node("%Yes").pressed.emit()
	ui._process(35 * dt)
	ui.get_node("%Home").pressed.emit()
	return check(ui.board.is_empty() and ui.get_node("%Start").visible and ui.session.call(&"wallet").bits == w.bits, "Botón de inicio devuelve a la ficha")


func run() -> void:
	var loaded := GDExtensionManager.load_extension(UI.EXTENSION)
	if check(loaded in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] and ClassDB.can_instantiate(&"UsagiVsNekoSession"), "Puente de Usagi no disponible"):
		check(seeded("easy", "LOW"), "Completar Easy")
		check(seeded("hard", "MEDIUM"), "Completar Hard")
		check(reload_across_popup(), "Completar recarga interrumpida")
		for quality: String in ["LOW", "MEDIUM"]:
			check(collision(quality), "Completar colisión " + quality)
		check(economy(), "Completar cobro y navegación")
		var ui: UI = SCENE.instantiate()
		check(await play_scene(ui), "Completar ciclo de escena")
		ui.free()
	print("Usagi vs. Neko gdext + escena: %d fallo(s)" % failures)
	quit(0 if failures == 0 else 1)
