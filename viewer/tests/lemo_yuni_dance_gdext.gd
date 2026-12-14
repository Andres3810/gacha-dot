extends SceneTree

const SCENE := preload("res://minigames/lemo_yuni_dance.tscn")
const UI := preload("res://minigames/lemo_yuni_dance.gd")
const SEED := 472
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
	return reply.get("ok") == false and reply.get("error") is String and not reply.error.is_empty()


func advance(game: RefCounted, ticks: int) -> Dictionary:
	var s: Dictionary = game.call(&"snapshot")
	for i in ticks:
		var reply: Dictionary = game.call(&"step")
		if not check(reply.get("ok") == true, "No se pudo avanzar: " + str(reply)):
			return {}
		s = reply.snapshot
	return s


func play(d: String) -> void:
	var game: RefCounted = ClassDB.instantiate(&"LemoYuniDanceSession")
	var replay: RefCounted = ClassDB.instantiate(&"LemoYuniDanceSession")
	var start: Dictionary = game.call(&"start", d, SEED)
	if not check(start.get("ok") == true and start == replay.call(&"start", d, SEED), "Inicio con semilla fija"):
		return
	var early: Dictionary = game.call(&"press", "left", 1)
	check(early.snapshot.left.last == 1 and early.snapshot.left.cursor == 1 and early.snapshot.score == 0, "El aviso no encola la nota")
	check(rejected(game.call(&"press", "middle", 1)) and rejected(game.call(&"press", "right", 5)) and game.call(&"snapshot") == early.snapshot, "Entrada inválida sin mutación")
	check(rejected(game.call(&"enter_home")) and rejected(game.call(&"settle_into", 0, 0, 0)), "No hay pago ni inicio antes de resultados")
	check(advance(game, 51).state == "preparing", "El aviso todavía no llegó a 54")
	var s := advance(game, 1)
	var reference := advance(replay, 52)
	var score := 0
	var rounds := 5 if d == "easy" else 2
	for r in range(1, rounds + 1):
		if not check(s.state == "demo" and s.round == r and s.cue_position == 0, "Nueva demostración"):
			return
		var n: int = s.notes_per_side
		if r == 1:
			check(s.left.targets == reference.left.targets and s.right.targets == reference.right.targets, "Notas reproducibles")
			check(s.left.targets == PackedInt32Array([3] if d == "easy" else [3, 4, 3]) and s.right.targets == PackedInt32Array([4] if d == "easy" else [4, 1, 4]), "Secuencias independientes para semilla 472")
			check((n == 1 and s.response_limit == 198) if d == "easy" else (n in [2, 3] and s.response_limit == 98), "Primera ronda por dificultad")
		s = advance(game, 1)
		check(s.cue_position == 1, "Primer par en el primer pulso propio de demo")
		s = advance(game, s.phase_left)
		if not check(s.state == "response" and s.left.cursor == 1 and s.right.cursor == 1 and s.response_left == s.response_limit, "Apertura sin descontar respuesta"):
			return
		if r == 1:
			s = advance(game, s.response_left - 1)
		var tick: int = s.tick
		var clock: int = s.response_left
		for i in n:
			for side: String in ["right", "left"]:
				var other := "right" if side == "left" else "left"
				var other_pad: Dictionary = s[other]
				var reply: Dictionary = game.call(&"press", side, s[side].targets[i])
				score += 1
				s = game.call(&"snapshot")
				if not check(reply.get("snapshot") == s and s.score == score and s[side].cursor == i + 2 and s[side].marks[i] == 2
						and s[other] == other_pad and s.tick == tick and s.response_left == clock, "Cada pulsación consume sólo su nota, antes de step"):
					return
		s = advance(game, 1)
		check(s.state == "interval" and s.phase_left == 30 and s.lives == 7, "Completar al vencer: 2 - 0 pendientes = +2 vidas, un intervalo")
		if r < rounds:
			s = advance(game, 30)
	var end: Dictionary = game.call(&"confirm_exit").snapshot
	check(score == 12, "Puntaje reproducible con semilla 472")
	check(end.finished and end.end_reason == "confirmed_exit" and end.result_frame == 2 and end.tick == s.tick, "Fin inmediato, sin pago")
	s = advance(game, 34)
	check(s.result_frame == 36 and not s.settled and rejected(game.call(&"settle_into", 0, 0, 0)), "Frame 36 aún no paga")
	s = advance(game, 1)
	if not check(s.result_frame == 37 and s == game.call(&"snapshot") and not s.settled and rejected(game.call(&"enter_home")), "Consultar el 37 no cobra"):
		return
	@warning_ignore("integer_division")
	var reward := {"bits": score * (3 if d == "easy" else 4), "gems": score / (10 if d == "easy" else 5)}
	check(s.reward == reward and reward.gems > 0, "Tarifa del baile")
	check(rejected(game.call(&"settle_into", score, 9223372036854775807, 0)), "El desborde no consume el resultado")
	var tie := d == "easy"
	var paid: Dictionary = game.call(&"settle_into", score if tie else score - 1, CAP - 1, CAP)
	if not check(paid == {"ok": true, "new_record": not tie, "best_score": score, "bits": CAP - 1 + reward.bits,
			"gems": CAP + reward.gems}, "Empate/superación con saldos completos"):
		return
	check(rejected(game.call(&"settle_into", 0, 0, 0)) and game.call(&"snapshot").settled, "Sin segundo pago en el propio 37")
	var stopped := advance(game, 7)
	check(stopped.result_frame == 44 and advance(game, 1) == stopped, "Detención del clip en 44")
	check(game.call(&"enter_home") == {"ok": true, "bits": CAP, "gems": CAP} and paid.bits > CAP and paid.gems > CAP, "Sólo inicio aplica el tope")
	replay.call(&"confirm_exit")
	check(advance(replay, 36).result_frame == 38 and rejected(replay.call(&"settle_into", 0, 0, 0)), "Tampoco cobrar después de 37 si no se entregó")
	print("%s seed=%d score=%d premio=(%d,%d) frame=37 %s saldo=(%d,%d) inicio=(%d,%d)" % [d, SEED, score, reward.bits,
		reward.gems, "empate" if tie else "nuevo récord", paid.bits, paid.gems, CAP, CAP])


func key_event(ui: UI, code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	ui.get_viewport().push_input(event, true)


func play_scene(ui: UI) -> void:
	var temp := DirAccess.create_temp("dance-wallet-")
	var profile := preload("res://tests/economy_fixture.gd").install(self, temp.get_current_dir())
	profile.data.bits = CAP - 1
	profile.data.gems = CAP
	ui.tick_hz = 32 # La fracción de tick es exacta en binario.
	ui.seed = SEED
	root.add_child(ui)
	ui.difficulty.select(1)
	ui.get_node("%Start").pressed.emit()
	var dt := 1.0 / ui.tick_hz
	ui._process(dt / 2)
	if not check(ui.board.get("tick") == 0, "Inicio y medio tick sin descuento"):
		return
	ui._process(51.5 * dt)
	for r in range(1, 51):
		if not check(ui.board.state == "demo" and ui.board.round == r, "UI: ronda %d" % r):
			return
		ui._process(dt)
		check(ui.sequences.left.text.contains(UI.ARROWS[ui.board.left.targets[0] - 1]) and ui.sequences.right.text.contains(UI.ARROWS[ui.board.right.targets[0] - 1]), "UI: par de demo")
		ui._process(dt * ui.board.phase_left)
		if r == 50:
			break
		if not check(ui.board.state == "response" and ui.sequences.left.text.contains("[?]"), "UI: cursor de respuesta"):
			return
		for side: String in ["left", "right"]:
			for target: int in ui.board[side].targets:
				# Hard 49 carga un tick: dos pendientes dejan las vidas en cinco.
				if r == 49 and ui.board[side].cursor == ui.board.notes_per_side:
					break
				var tick: int = ui.board.tick
				var score: int = ui.board.score
				if (side == "right") == (r % 2 == 1):
					var code: Key = UI.KEYS[side][target - 1]
					key_event(ui, code, true, true)
					key_event(ui, code, false)
					check(ui.board.score == score, "No repetir por eco o liberación")
					key_event(ui, code, true)
				else:
					ui.controls[side].get_child(target - 1).button_down.emit()
				if not check(ui.board.score == score + 1 and ui.board.tick == tick, "UI: teclado y botones inmediatos"):
					return
		ui._process(31 * dt)
	var bar: ProgressBar = ui.get_node("%Bar")
	check(ui.board.state == "response" and ui.board.response_limit == 0 and ui.board.response_left == 0 and bar.value == 0.0, "Hard 50: plazo cero, barra finita")
	ui._process(dt)
	var empty_bar := bar.value
	if not check(ui.board.result_frame == 2 and ui.board.end_reason == "out_of_lives" and ui.board.response_left == -1 and ui.board.lives == -1 and bar.value == 0.0, "Ocho pendientes: 5 + 2 - 8 = -1"):
		return
	ui._process(34 * dt)
	check(ui.get_node("%Result").visible and ui.get_node("%Home").disabled and ui.board.result_frame == 36 and ui.bits == CAP - 1 and ui.records.hard == 0, "Pantalla de resultados sin abono anticipado")
	ui._process(8 * dt)
	var score: int = ui.board.score
	var bits: int = CAP - 1 + ui.board.reward.bits
	var gems: int = CAP + ui.board.reward.gems
	check(profile.restore().is_empty() and profile.data.bits == bits and profile.data.gems == gems and profile.data.records.dance.hard == score, "Dance: liquidación íntegra en disco antes del tope")
	check(ui.bits == bits and ui.gems == gems and ui.records.hard == score and ui.board.settled and not ui.get_node("%Retry").disabled, "El acumulador no salta ni duplica el cobro")
	ui.get_node("%Retry").pressed.emit()
	check(ui.board.state == "preparing" and ui.board.round == 1 and ui.board.difficulty == "hard" and ui.board.score == 0 and ui.board.lives == 5
		and ui.bits == bits and ui.gems == gems and not ui.board.settled, "Reintentar sin tope ni arrastre del tablero")
	ui.get_node("%Finish").pressed.emit()
	ui._process(35 * dt)
	ui.get_node("%Home").pressed.emit()
	check(ui.bits == CAP and ui.gems == CAP and not ui.get_node("%Result").visible and ui.records.easy == 0 and ui.records.hard == score, "UI: inicio limita ambos saldos y conserva récords independientes")
	print("Hard 50: plazo=0 reloj=-1 vidas=-1 barra=%d; reintento sin tope, inicio con tope" % int(empty_bar))


func run() -> void:
	var status := GDExtensionManager.load_extension(UI.EXTENSION)
	if check(status in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] and ClassDB.can_instantiate(&"LemoYuniDanceSession"), "Puente del baile no disponible"):
		play("easy")
		play("hard")
		var ui: UI = SCENE.instantiate()
		play_scene(ui)
		ui.free()
	print("Lemo & Yuni Dance! gdext + escena: %d fallo(s)" % failures)
	quit(0 if failures == 0 else 1)
