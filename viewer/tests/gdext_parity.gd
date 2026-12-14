extends SceneTree

const Viewer = preload("res://scripts/main.gd")
const MAIN = preload("res://scenes/main.tscn")
const CLI := "res://../engine/target/debug/chara-cli.exe"

var failures := 0
var temp: DirAccess
var folder: String
var timelines: String
var offline_file: String


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func write_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return check(file != null and file.store_string(text), "No se pudo escribir " + path)


static func placed(depth: int, id: int, member: Variant = null) -> Dictionary:
	return {"depth": depth, "symbolId": id, "instanceName": member, "clipDepth": null,
		"visible": null, "ratio": null, "isImage": false,
		"matrix": {"a": 1, "b": 0, "c": 0, "d": 1, "tx": 0, "ty": 0},
		"colorTransform": {"multipliers": [1, 1, 1, 1], "offsets": [0, 0, 0, 0]}}


static func timeline(id: int, snapshots: Array) -> Dictionary:
	var frames := []
	for children: Array in snapshots:
		frames.append({"number": frames.size() + 1, "labels": [], "placements": children})
	return {"symbolId": id, "className": null, "frames": frames}


static func synthetic_tree() -> Dictionary:
	var mask := placed(1, 9)
	mask.clipDepth = 2
	var leaf := placed(2, 61)
	leaf.isImage = true
	leaf.matrix = {"a": -1.123456789012345, "b": 0.25, "c": -0.625, "d": 2, "tx": 7.125, "ty": -3.5}
	leaf.colorTransform = {"multipliers": [0.75, 0.125, 1, 0.812345678901234], "offsets": [-4, 2.75, 9, 1.25]}
	var body := placed(1, 4, "body")
	var head := placed(2, 7, "head")
	return {"schemaVersion": 2, "swfSha256": "a".repeat(64), "rootSymbolId": 1, "timelines": [
		timeline(1, [[placed(1, 2, "char")]]), timeline(2, [[placed(1, 3, "char")]]),
		timeline(3, [[body, head, placed(3, 80)], [body, head, placed(3, 81)]]),
		timeline(4, [[placed(1, 5, "shirt")]]), timeline(5, [[placed(1, 60)], [placed(1, 6, "c1")]]),
		timeline(6, [[mask, leaf]]), timeline(7, [[placed(1, 8, "head")]]),
		timeline(8, [[placed(1, 71)], [placed(1, 72)], [placed(1, 73)]]),
		timeline(9, [[placed(1, 91), placed(2, 92)]])]}


static func synthetic_code() -> String:
	var tokens := PackedStringArray()
	for i in 445:
		tokens.append("1" if i < 279 else "FFFFFF")
	tokens[0] = "Synthetic"
	tokens[3] = "A  B"
	tokens[16] = "2" # Pose
	tokens[20] = "3" # Head order in strict, pet shadow in legacy
	tokens[43] = "2" # Shirt
	tokens[346] = "F0B088"
	return "|".join(tokens)


func make_leaves() -> bool:
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	if not check(image.save_png(folder.path_join("leaf.png")) == OK, "PNG de prueba"):
		return false
	var assets := {}
	for id in [60, 61, 71, 72, 73, 80, 81, 91, 92]:
		assets[str(id)] = {"type": "bitmap" if id == 61 else "shape", "png": "leaf.png",
			"offset_x": 0, "offset_y": 0, "width": 1, "height": 1}
	return write_text(folder.path_join("leaf-assets.json"), JSON.stringify({"schemaVersion": 1,
		"swfSha256": "a".repeat(64), "assets": assets, "unsupported": {}}))


func cli_reference(flags: Array) -> Dictionary:
	var args := PackedStringArray(["compose", timelines, "--format", "json"])
	args.append_array(PackedStringArray(flags))
	var output := []
	var exit_code := OS.execute(ProjectSettings.globalize_path(CLI), args, output)
	if not check(exit_code == 0, "chara-cli: código %d (compilar primero el CLI debug)" % exit_code):
		return {}
	var json := JSON.new()
	if not check(json.parse("".join(output)) == OK and json.data is Dictionary, "stdout del CLI no es DrawList JSON"):
		return {}
	return json.data


# Los tipos de Variant y los bits de cada float cuentan; el orden de las claves no.
func compare(actual: Variant, expected: Variant, at: String) -> void:
	if not check(typeof(actual) == typeof(expected), at + ": distinto tipo"):
		return
	if expected is Dictionary:
		if not check(actual.size() == expected.size() and actual.has_all(expected.keys()), at + ": distintas claves"):
			return
		for key: String in expected:
			compare(actual[key], expected[key], at + "." + key)
	elif expected is Array:
		if not check(actual.size() == expected.size(), at + ": distinta longitud"):
			return
		for i in expected.size():
			compare(actual[i], expected[i], "%s[%d]" % [at, i])
	else:
		check(var_to_bytes(actual) == var_to_bytes(expected), "%s: %s != %s" % [at, actual, expected])


func parity(reply: Dictionary, expected: Dictionary, context: String) -> void:
	if check(reply.get("ok") == true and reply.get("draw_list") is Dictionary, "%s: %s" % [context, reply.get("error")]):
		compare(reply.draw_list, expected, context)


func rejected(reply: Dictionary, reason: String) -> void:
	check(reply.get("ok") == false and reply.get("error") is String and reply.error.contains(reason)
		and not reply.has("draw_list"), "Se esperaba un error explícito: " + reason)


func run() -> void:
	temp = DirAccess.create_temp("chara-gdext-parity-")
	if not check(temp != null, "Directorio temporal"):
		quit(1)
		return
	folder = temp.get_current_dir()
	timelines = folder.path_join("synthetic timelines.json")
	offline_file = folder.path_join("synthetic code.txt")
	var code := synthetic_code()
	var wrapped := " \r\n\uFEFF\t" + code + " \r\n"
	if not write_text(timelines, JSON.stringify(synthetic_tree(), "", true, true)) or not write_text(offline_file, wrapped) or not make_leaves():
		quit(1)
		return
	var legacy := cli_reference(["--offline-file", offline_file])
	var strict := cli_reference(["--offline-file", offline_file, "--compat", "strict"])
	var manual := cli_reference(["--code", code, "--pose", "1", "--shirt", "1"])
	if failures or not check(legacy.draw_calls == 3 and legacy.masks.size() == 1 and legacy.masks[0].size() == 2
		and legacy.items[0].is_image and legacy.items[0].masks == [0.0] and legacy.items[0].symbol_id == 61
		and legacy.items[1].symbol_id == 71 and strict.items[1].symbol_id == 73 and manual.items[0].symbol_id == 60,
		"La fixture debe ejercitar selectores, compat, bitmaps y geometría de máscara"):
		quit(1)
		return
	var native_args := PackedStringArray(["--timelines", timelines, "--leaves", folder, "--offline-file", offline_file])
	var launch := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit", "--"])
	launch.append_array(native_args)
	var output := []
	var exit_code := OS.execute(OS.get_executable_path(), launch, output, true)
	var log := "".join(output)
	check(exit_code == 0 and log.contains("gdext: Pose 2") and log.contains("Shirt 2") and log.contains("3 draw calls")
		and log.contains("Missing textures: 0") and not log.contains("ERROR:") and not log.contains("leaked"), "Arranque nativo: " + log)
	var main: Viewer = MAIN.instantiate()
	root.add_child(main)
	if not check(main.open_native(native_args), main.status.text):
		quit(1)
		return
	check(main.stage.sprites.size() == 3 and main.stage.sprites[0] != null and main.stage.mask_status(0) == "applied", "El visor no mostró la salida nativa con sus PNG y máscara")
	if not check(main.open_native(["--timelines", timelines, "--leaves", folder, "--offline-code", wrapped, "--compat", "strict"]), main.status.text):
		quit(1)
		return
	compare(main.stage.batch.items, strict.items, "visor strict")
	var engine: RefCounted = ClassDB.instantiate(&"CharaEngine")
	check(not engine.call(&"is_timelines_loaded"), "Motor nuevo con timelines cargadas")
	rejected(engine.call(&"compose_offline", wrapped), "timelines not loaded")
	rejected(engine.call(&"load_timelines", offline_file), offline_file.get_file())
	check(not engine.call(&"is_timelines_loaded"), "Carga fallida alteró el estado inicial")
	var loaded: Dictionary = engine.call(&"load_timelines", timelines)
	if not check(loaded.get("ok") == true and engine.call(&"is_timelines_loaded"), "Carga v2: %s" % loaded):
		quit(1)
		return
	check(temp.remove(timelines) == OK, "Retirar el JSON para comprobar el caché")
	rejected(engine.call(&"load_timelines", timelines), timelines.get_file())
	rejected(engine.call(&"compose_offline", wrapped, "other"), "strict or legacy")
	rejected(engine.call(&"compose_offline", "corrupt", "legacy"), "token count")
	rejected(engine.call(&"compose_offline_file", timelines, "strict"), timelines.get_file())
	rejected(engine.call(&"compose_manual", {"pose": 1.5}), "signed 32-bit integer")
	rejected(engine.call(&"compose_manual", {"shirt": 2147483648}), "signed 32-bit integer")
	rejected(engine.call(&"compose_manual", {"other": 0}), "unknown manual option")
	parity(engine.call(&"compose_offline", wrapped, ""), legacy, "texto default")
	parity(engine.call(&"compose_offline_file", offline_file), legacy, "archivo default")
	parity(engine.call(&"compose_offline_file", offline_file, "strict"), strict, "archivo strict")
	parity(engine.call(&"compose_manual", {"code": code, "pose": 1, "shirt": 1}), manual, "manual con overrides")
	check(main.reload_native(), "Recarga nativa sin archivo de timelines")
	print("Paridad CLI/DLL: %d ítems, %d grupo de máscara, legacy/strict y manual; %d fallo(s)" % [legacy.draw_calls, legacy.masks.size(), failures])
	temp = null
	quit(1 if failures else 0)
