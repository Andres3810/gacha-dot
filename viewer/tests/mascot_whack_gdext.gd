extends SceneTree

const EXTENSION := "res://native/chara.gdextension"
const SCENE := preload("res://minigames/mascot_whack.tscn")
const UI := preload("res://minigames/mascot_whack.gd")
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


func valid(s: Dictionary, d: String, tick: int) -> bool:
	if not check(s.get("difficulty") == d and s.get("seed") == SEED and s.get("tick") == tick
			and s.get("lives") is int and s.get("score") is int and s.get("pace") is int
			and s.get("finished") is bool and s.get("settled") == false and s.has("end_reason")
			and s.get("state") == ("finished" if s.finished else ("preparing" if tick == 0 else "playing"))
			and s.end_reason == ("out_of_lives" if s.finished else null), "Cabecera del snapshot en tick %d" % tick):
		return false
	@warning_ignore("integer_division")
	var reward := {"bits": s.score * (1 if d == "easy" else 2), "gems": int(s.score) / 20}
	if not check(s.get("reward") == reward and s.get("holes") is Array and s.holes.size() == 14, "Premio o tablero incorrectos"):
		return false
	for i in 14:
		var h: Variant = s.holes[i]
		if not check(h is Dictionary and h.get("id") == i + 1 and h.get("ticks_left") is int
				and h.ticks_left > 0 and h.get("kind") in ["empty", "duck", "mascot_a" if i < 7 else "mascot_b"], "Hueco %d" % (i + 1)):
			return false
	return true


func play(d: String) -> void:
	var game: RefCounted = ClassDB.instantiate(&"MascotWhackSession")
	var replay: RefCounted = ClassDB.instantiate(&"MascotWhackSession")
	check(rejected(game.call(&"snapshot")) and rejected(game.call(&"step", PackedInt32Array())), "Sesión sin iniciar")
	var random_start: Dictionary = game.call(&"start", d, 0)
	if not check(random_start.get("ok") == true and random_start.snapshot.seed > 0
			and random_start == replay.call(&"start", d, random_start.snapshot.seed), "La semilla automática permite reproducir el inicio"):
		return
	var start: Dictionary = game.call(&"start", d, SEED)
	if not check(start.get("ok") == true and start.get("snapshot") is Dictionary and start == replay.call(&"start", d, SEED), "Inicio reproducible"):
		return
	var s: Dictionary = start.snapshot
	if not valid(s, d, 0) or not check(s.score == 0 and s.lives == 5, "Marcadores iniciales"):
		return
	check(rejected(game.call(&"settle_into", 0, 0, 0)) and rejected(game.call(&"enter_home")), "No cobrar antes del fin")
	check(rejected(game.call(&"start", "normal", SEED)), "Dificultad inválida")
	var checked_hits := false
	for tick in range(1, 1001):
		var hits := PackedInt32Array()
		if s.score < 20:
			for h: Dictionary in s.holes:
				if h.kind in ["mascot_a", "mascot_b"]:
					hits.append(h.id)
		if not checked_hits and not hits.is_empty():
			for bad in [0, 15]:
				check(rejected(game.call(&"step", PackedInt32Array([hits[0], bad]))) and game.call(&"snapshot") == s, "Lote inválido atómico: %d" % bad)
			# No entregar el golpe válido del lote rechazado ni en el tick siguiente.
			hits.clear()
			checked_hits = true
		var reply: Dictionary = game.call(&"step", hits)
		if not check(reply.get("ok") == true and reply.get("snapshot") is Dictionary
				and reply == replay.call(&"step", hits) and reply.snapshot == game.call(&"snapshot"), "Replay divergente en tick %d" % tick):
			return
		s = reply.snapshot
		if not valid(s, d, tick):
			return
		if s.finished:
			break
	if not check(checked_hits and s.finished and s.lives <= 0 and s.score >= 20, "Fin natural con premio no nulo"):
		return
	check([s.tick, s.score] == ([318, 22] if d == "easy" else [322, 24]), "Secuencia SplitMix64 para semilla 472")
	check(game.call(&"step", PackedInt32Array([14])).get("snapshot") == s, "Tick después del fin")
	check(rejected(game.call(&"settle_into", 0, 9223372036854775807, 0)), "Desborde sin consumir el resultado")
	var tie: Dictionary = game.call(&"settle_into", s.score, CAP - 1, CAP)
	check(tie == {"ok": true, "best_score": s.score, "new_record": false, "bits": CAP - 1 + s.reward.bits,
		"gems": CAP + s.reward.gems}, "El empate cobra antes del tope")
	check(game.call(&"enter_home") == {"ok": true, "bits": CAP, "gems": CAP}, "Tope sólo al entrar a inicio")
	check(tie.bits > CAP and tie.gems > CAP and game.call(&"snapshot").settled and rejected(game.call(&"settle_into", 0, 0, 0)), "Sin cobro doble ni tope retroactivo")
	var win: Dictionary = replay.call(&"settle_into", s.score - 1, 4_294_967_296, -4)
	check(win == {"ok": true, "best_score": s.score, "new_record": true, "bits": 4_294_967_296 + s.reward.bits,
		"gems": -4 + s.reward.gems}, "Superar el récord; sin coerción a i32")
	check(replay.call(&"enter_home") == {"ok": true, "bits": CAP, "gems": 0}, "Límite inferior al entrar a inicio")
	print("%s seed=%d tick=%d score=%d premio=(%d,%d) empate=(%d,%d) récord=%d" % [d, SEED, s.tick, s.score,
		s.reward.bits, s.reward.gems, tie.bits, tie.gems, win.best_score])


func play_scene() -> void:
	var temp := DirAccess.create_temp("whack-wallet-")
	var profile := preload("res://tests/economy_fixture.gd").install(self, temp.get_current_dir())
	var initial_bits: int = profile.data.bits; var initial_gems: int = profile.data.gems
	var ui: UI = SCENE.instantiate()
	ui.tick_hz = 32 # Fracciones de tick representables exactamente.
	ui.seed = SEED
	root.add_child(ui)
	ui.get_node("%Start").pressed.emit()
	if not check(ui.playing and ui.holes.size() == 14, "Botón Iniciar y tablero jugable"):
		ui.free()
		return
	var dt := 1.0 / ui.tick_hz
	ui._process(dt / 2)
	check(ui.session.call(&"snapshot").tick == 0, "No avanzar medio tick")
	ui._process(2 * dt)
	check(ui.session.call(&"snapshot").tick == 2, "Procesar ticks enteros acumulados")
	ui._process(dt / 2)
	check(ui.session.call(&"snapshot").tick == 3, "Conservar el resto fraccionario")
	ui.holes[0].button_down.emit()
	ui.get_node("%Start").pressed.emit()
	check(ui.session.call(&"snapshot").tick == 0 and ui.pending_hits.is_empty() and ui.bits == initial_bits, "Reiniciar descarta el tick pendiente, sin pagar")
	for i in 1000:
		var s: Dictionary = ui.session.call(&"snapshot")
		if s.finished:
			break
		if s.score < 20:
			for h: Dictionary in s.holes:
				if h.kind in ["mascot_a", "mascot_b"]:
					ui.holes[h.id - 1].button_down.emit()
		ui._process(dt)
	var end: Dictionary = ui.session.call(&"snapshot")
	check(end.finished and not end.settled and ui.result_frame == 2, "El fin natural abre resultados, no liquida")
	ui._process(34 * dt)
	ui.get_node("%Start").pressed.emit()
	check(ui.result_frame == 36 and ui.session.call(&"snapshot") == end and not FileAccess.file_exists(profile.path)
		and ui.bits == initial_bits and ui.gems == initial_gems and ui.records.easy == 0, "No abonar ni reiniciar antes de 37")
	ui._process(dt)
	end = ui.session.call(&"snapshot")
	var paid_bits: int = initial_bits+end.reward.bits; var paid_gems: int = initial_gems+end.reward.gems
	check(profile.restore().is_empty() and profile.data.bits == paid_bits and profile.data.gems == paid_gems and profile.data.records.whack.easy == end.score, "Whack: recibo y récord en disco")
	check(ui.result_frame == 37 and end.finished and end.settled and end.score >= 20 and ui.get_node("%Result").visible
		and ui.bits == paid_bits and ui.gems == paid_gems and ui.records.easy == end.score, "UI: tablero, liquidación y panel final")
	ui._process(12 * dt)
	check(ui.result_frame == 44 and not ui.is_processing() and ui.bits == paid_bits and profile.data.bits == paid_bits, "Sin segundo cobro tras 37 ni avance más allá de 44")
	ui.get_node("%Start").pressed.emit()
	check(ui.result_frame == 0 and ui.playing and ui.session.call(&"snapshot").score == 0 and ui.records.easy == end.score
		and profile.data.gems == paid_gems and ui.bits == paid_bits, "Reintentar conserva sólo saldo y récord")
	ui.confirm_plane_exit()
	ui._process(36 * dt)
	ui.get_node("%Home").pressed.emit()
	ui.difficulty.select(1)
	ui.get_node("%Start").pressed.emit()
	var next: Dictionary = ui.session.call(&"snapshot")
	check(next.difficulty == "hard" and next.tick == 0 and not next.settled and not ui.get_node("%Result").visible
		and ui.records.hard == 0 and ui.records.easy == end.score and ui.bits == paid_bits, "Reinicio: récords independientes y saldo de sesión")
	ui.free()


func run() -> void:
	var status := GDExtensionManager.load_extension(EXTENSION)
	if check(status in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED]
			and ClassDB.can_instantiate(&"MascotWhackSession"), "MascotWhackSession no disponible"):
		play("easy")
		play("hard")
		play_scene()
	print("Mascot Whack! gdext + escena: %d fallo(s)" % failures)
	quit(0 if failures == 0 else 1)
