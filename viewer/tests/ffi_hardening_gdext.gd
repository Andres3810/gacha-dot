extends SceneTree

const DEMO = preload("res://combat/demo.gd")
const MAX_INT := 9223372036854775807
const MIN_INT := -MAX_INT - 1
const EXT := "res://native/chara.gdextension"

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, context: String) -> bool:
	if not ok:
		failures += 1
		push_error(context)
	return ok


func rejected(result: Variant, context: String) -> void:
	check(result is Dictionary and result.get("ok") == false and result.get("error") is String
		and not result.error.is_empty(), "Falta rechazo explícito: " + context)


func cold(g: RefCounted, calls: Dictionary) -> void:
	for method: String in calls:
		rejected(g.callv(method, calls[method]), g.get_class() + "." + method)


func chara() -> bool:
	var g: Variant = ClassDB.instantiate(&"CharaEngine")
	var editor: Variant = ClassDB.instantiate(&"CharaEditorSession")
	for invalid: Variant in [null, [], {}, 1, editor, g]:
		rejected(editor.compose_slot_bar(invalid), "barra sin árbol o receptor válido")
	cold(g, {"compose_offline": [""], "compose_manual": [{}], "compose_clip": [1, 1, []]})
	var tmp := DirAccess.create_temp("chara-ffi-")
	if not check(tmp != null, "Temporal de timelines"):
		return false
	var path := tmp.get_current_dir().path_join("tree.json")
	rejected(g.load_timelines(path), "ruta inexistente")
	var doc := {"schemaVersion": 2, "swfSha256": "a".repeat(64), "rootSymbolId": 1,
		"timelines": [{"symbolId": 1, "className": null, "frames": [{"number": 1, "labels": [], "placements": []}]}]}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not check(f != null and f.store_string(JSON.stringify(doc)), "Escribir timeline sintética"):
		return false
	f.close()
	if not check(g.load_timelines(path).ok, "Carga de control"):
		return false
	for text: String in ["", "   ", "\uFEFF", "{", "x".repeat(16384)]:
		rejected(g.compose_offline(text), "código malformado")
		f = FileAccess.open(path, FileAccess.WRITE)
		if not check(f != null and f.store_string(text), "Escribir JSON malformado"):
			return false
		f.close()
		rejected(g.load_timelines(path), "JSON malformado")
	for value: Variant in [null, [], "1"]:
		rejected(g.compose_manual(value), "options no es Dictionary")
	for value: Variant in [null, [], "1", MIN_INT, MAX_INT, NAN, INF, -INF]:
		rejected(g.compose_manual({"pose": value}), "pose no representable")
	for id: Variant in [-1, 0, MIN_INT, MAX_INT, 65536, null, "1"]:
		rejected(g.compose_clip(id, 1, []), "ID de clip")
	for entry: Variant in [null, [], {}, {"path": []}, {"path": [], "frame": 1},
			{"path": [MIN_INT], "frame": 1}, {"path": [1], "frame": "1"}]:
		rejected(g.compose_clip(1, 1, [entry]), "override inválido")
	for frame: int in [MIN_INT, MAX_INT]:
		var r: Dictionary = g.compose_clip(1, frame, [])
		check(r.ok and not r.draw_list.warnings.is_empty(), "Clamp del frame firmado")
	return check(g.is_timelines_loaded() and g.compose_manual({}).ok and g.compose_clip(1, 1, []).ok,
		"Las cargas rechazadas reemplazaron un árbol válido")


func whack() -> bool:
	var g: Variant = ClassDB.instantiate(&"MascotWhackSession")
	cold(g, {"step": [PackedInt32Array()], "snapshot": [], "settle_into": [0, 0, 0], "enter_home": []})
	rejected(g.start("   ", MIN_INT), "dificultad")
	var initial: Dictionary = g.start("easy", MAX_INT).snapshot
	rejected(g.settle_into(0, MAX_INT, MIN_INT), "cobro anticipado")
	var hits := PackedInt32Array()
	hits.resize(8192)
	hits.fill(1)
	for invalid in [-2147483648, -1, 15, 2147483647]:
		hits[-1] = invalid
		rejected(g.step(hits), "última entrada del lote")
	check(g.snapshot() == initial, "Whack consumió tick o golpe tras un error")
	for i in 2000:
		var r: Dictionary = g.step(PackedInt32Array())
		if not check(r.ok, "Whack no pudo continuar"):
			return false
		if r.snapshot.finished: break
	check(g.settle_into(MAX_INT, MIN_INT, 0).ok, "Whack: primer cobro")
	rejected(g.settle_into(0, 0, 0), "Whack: doble cobro")
	var home: Dictionary = g.enter_home()
	return check(home.ok and home == g.enter_home(), "Whack: inicio idempotente")


func dance() -> bool:
	var g: Variant = ClassDB.instantiate(&"LemoYuniDanceSession")
	cold(g, {"step": [], "press": ["left", 1], "snapshot": [], "confirm_exit": [],
		"retry": [], "settle_into": [0, 0, 0], "enter_home": []})
	var before: Dictionary = g.start("hard", MAX_INT).snapshot
	for n in [MIN_INT, -1, 0, 5, MAX_INT]:
		rejected(g.press("left", n), "dirección")
	rejected(g.press("\uFEFF", 1), "lado")
	rejected(g.retry(), "Dance: retry prematuro")
	rejected(g.settle_into(0, 0, 0), "Dance: cobro prematuro")
	check(g.snapshot() == before and g.step().ok and g.confirm_exit().ok, "Dance no recuperó la partida")
	for i in 35: g.step()
	check(g.settle_into(0, 0, 0).ok, "Dance: cobro en 37")
	rejected(g.settle_into(0, 0, 0), "Dance: doble cobro")
	var home: Dictionary = g.enter_home()
	return check(home.ok and home == g.enter_home() and g.retry().ok, "Dance: inicio y retry")


func memory() -> bool:
	var g: Variant = ClassDB.instantiate(&"MemoryMatchSession")
	cold(g, {"press": [0], "snapshot": [], "pulse": ["clock"], "retry": [], "advance_results": [],
		"open_exit": [], "confirm_exit": [], "settle_into": [], "enter_home": []})
	check(g.wallet().ok and g.load_arcade("\uFEFF", "NaN|Inf| |").ok, "Carga lógica previa")
	var before: Dictionary = g.start("easy", MIN_INT, MAX_INT).snapshot
	for index in [MIN_INT, -1, before.card_count, MAX_INT]:
		rejected(g.press(index), "índice de carta")
	for deal: Dictionary in [{"keys": []}, {"faces": null, "destinations": []},
			{"faces": ["1"], "destinations": []}, {"faces": range(8192), "destinations": []}]:
		rejected(g.start_with_deal("easy", 1, 1, deal), "reparto inválido")
	rejected(g.start("easy", 1, MIN_INT), "etapa negativa")
	rejected(g.settle_into(), "Memory: cobro prematuro")
	check(g.snapshot() == before, "Memory descartó el reparto activo")
	g.pulse("ready")
	for i in 61: g.pulse("preview")
	var first := {}
	for card: Dictionary in before.cards:
		if not first.has(card.face_id):
			first[card.face_id] = card.index
			continue
		g.press(first[card.face_id])
		g.press(card.index)
		g.pulse("check")
		var pending: Dictionary = g.snapshot()
		if pending.credited_pairs + 1 == before.card_count / 2:
			rejected(g.pulse("check"), "etapa siguiente no representable")
			check(g.snapshot() == pending, "El desborde consumió el último par")
		else:
			check(g.pulse("check").ok, "Par válido")
	check(g.confirm_exit().ok, "Memory: salir tras el límite de etapa")
	for i in 35: g.advance_results()
	check(g.settle_into().ok, "Memory: cobro en 37")
	rejected(g.settle_into(), "Memory: doble cobro")
	check(g.enter_home().ok, "Memory: inicio")
	rejected(g.enter_home(), "Memory: sesión terminada")
	return check(g.start("easy").snapshot.stage == 1, "Memory: nuevo inicio")


func usagi() -> bool:
	var g: Variant = ClassDB.instantiate(&"UsagiVsNekoSession")
	cold(g, {"input": ["fire"], "snapshot": [], "pulse": ["tick"], "retry": [], "advance_results": [],
		"probe_aim": [0, 0, false, false, true], "settle_into": [], "enter_home": []})
	var tape := PackedInt64Array()
	tape.resize(8192)
	tape.fill(MIN_INT)
	tape[0] = MAX_INT
	var before: Dictionary = g.start_with_tape("hard", "LOW", MIN_INT, tape).snapshot
	rejected(g.input("x".repeat(8192)), "acción desconocida")
	rejected(g.start("easy", "", 1), "calidad desconocida")
	rejected(g.pulse("  "), "pulso desconocido")
	rejected(g.settle_into(), "Usagi: cobro prematuro")
	check(g.snapshot() == before, "Usagi consumió estado")
	for n in [MIN_INT, MAX_INT]:
		var probe: Dictionary = g.probe_aim(n, n, true, true, true)
		check(probe.ok and not probe.hit, "Coordenadas extremas")
	check(g.pulse("ready").ok and g.input("fire").ok and g.input("confirm_exit").ok, "Usagi: uso posterior")
	for i in 35: g.advance_results()
	check(g.settle_into().ok, "Usagi: cobro en 37")
	rejected(g.settle_into(), "Usagi: doble cobro")
	check(g.enter_home().ok, "Usagi: inicio")
	rejected(g.enter_home(), "Usagi: sesión terminada")
	return check(g.start("easy", "MEDIUM").ok, "Usagi: nueva partida")


func combat() -> bool:
	var g: Variant = ClassDB.instantiate(&"CombatSession")
	cold(g, {"snapshot": [], "emit_save": [], "select_stage": ["story", 1, null], "start": [],
		"preview": [], "step": ["prepare", null, []], "retry": [], "settle_into": [], "enter_home": []})
	var image := DEMO.image()
	var units := DEMO.units()
	var initial: Dictionary = g.initialize("strict", image, units, MIN_INT, null).snapshot
	for bad: Variant in [null, [], {}, "1"]:
		rejected(g.initialize("strict", bad, units, 1, null), "imagen inválida")
	for handle: Variant in [g, Callable(g, "snapshot")]:
		image["foreign"] = [{"handle": handle}]
		rejected(g.initialize("strict", image, units, 1, null), "referencia viva en el guardado")
	var looped := []
	looped.append(looped)
	image["foreign"] = looped
	var loop_result: Variant = g.initialize("strict", image, units, 1, null)
	looped.clear()
	rejected(loop_result, "contenedor circular")
	var shared := range(1024)
	var repeated := []
	repeated.resize(65)
	repeated.fill(shared)
	image["foreign"] = repeated
	rejected(g.initialize("strict", image, units, 1, null), "tamaño lógico de la copia")
	image.erase("foreign")
	for stage: Variant in [MIN_INT, -1, MAX_INT, null, "1"]:
		rejected(g.select_stage("story", stage, DEMO.STORY_EXAMPLE), "ID de etapa")
	for row: Variant in [[], {}, {"level": "1", "xp": 10, "waves": []}]:
		rejected(g.select_stage("story", 1, row), "fila inválida")
	for n in [NAN, INF, -INF]:
		var shadow := DEMO.shadow(1)
		shadow.increase[0] = n
		rejected(g.select_stage("shadow", 1, shadow), "modificador no finito")
	rejected(g.settle_into(), "Combate: cobro prematuro")
	check(initial == g.snapshot(), "Perfil o selección mutados al rechazar")
	check(g.select_stage("story", 1, DEMO.STORY_EXAMPLE).ok and g.start().ok, "Combate: inicio válido")
	var before: Dictionary = g.snapshot()
	for tape: Variant in [[], {}, ["1"], [MAX_INT], range(8192)]:
		rejected(g.step("prepare", null, tape), "cinta inválida")
	check(g.snapshot() == before and g.step("prepare", null, null).ok, "Preparación no atómica")
	check(g.confirm_exit(true).ok and g.settle_into().ok, "Combate: liquidación")
	rejected(g.settle_into(), "Combate: doble cobro")
	var home: Dictionary = g.enter_home()
	return check(home.ok and g.enter_home() == home and g.emit_save().ok, "Combate: inicio idempotente")


func run() -> void:
	var load_status := GDExtensionManager.load_extension(EXT)
	if check(load_status in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED], "DLL no disponible"):
		for test: Callable in [chara, whack, dance, memory, usagi, combat]:
			check(test.call() == true, "Caso incompleto: " + test.get_method())
	print("Frontera FFI de 6 clases: %d fallo(s)" % failures)
	quit(1 if failures else 0)
