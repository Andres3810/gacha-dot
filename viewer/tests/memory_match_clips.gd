extends SceneTree

const UI = preload("res://minigames/memory_match.gd")
const SCENE = preload("res://minigames/memory_match.tscn")
const HASH := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

var failures := 0
var temp: DirAccess


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func write_json(name: String, data: Dictionary) -> bool:
	var file := FileAccess.open(temp.get_current_dir().path_join(name), FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(data))


func place(depth: int, id: int, x := 0, y := 0) -> Dictionary:
	return {"depth": depth, "symbolId": id, "instanceName": null, "visible": null, "ratio": null, "isImage": false,
		"clipDepth": null, "matrix": {"a": 1, "b": 0, "c": 0, "d": 1, "tx": x, "ty": y},
		"colorTransform": {"multipliers": [1,1,1,1], "offsets": [0,0,0,0]}}


func timeline(id: int, layers: Array) -> Dictionary:
	var frames := []
	for placements: Array in layers:
		frames.append({"number": frames.size() + 1, "placements": placements, "labels": []})
	return {"symbolId": id, "className": null, "frames": frames}


func fixture() -> bool:
	var assets := {}
	for row: Array in [[90, 20, 12, Color.BLUE, 0], [61, 8, 8, Color.RED, 0], [62, 4, 8, Color.WHITE, 0],
			[71, 20, 12, Color.GREEN, -2], [72, 8, 8, Color.WHITE, 0]]:
		var png := "%d.png" % row[0]
		var image := Image.create_empty(row[1] * 2, row[2] * 2, false, Image.FORMAT_RGBA8)
		image.fill(row[3])
		if image.save_png(temp.get_current_dir().path_join(png)) != OK:
			return false
		assets[str(row[0])] = {"type": "shape", "width": row[1], "height": row[2], "offset_x": row[4], "offset_y": 0, "png": png}
	var mask := place(2, 62, 10, 2)
	mask.clipDepth = 4
	var tinted := place(4, 72, 10, 2)
	tinted.colorTransform.multipliers = [1,1,0,1]
	var tree := {"schemaVersion": 2, "swfSha256": HASH, "rootSymbolId": 12, "timelines": [
		timeline(12, [[place(1, 90), mask, place(4, 61, 8, 2)], [place(1, 11, 3, -2)]]),
		timeline(11, [[place(1, 90), place(4, 61, 2, 2)], [place(1, 71, 2), tinted], [place(1, 71), place(4, 89)]])]}
	return write_json("timelines-v2.json", tree) and write_json("leaf-assets.json", {"schemaVersion": 1, "scale": 2,
		"swfSha256": HASH, "assets": assets, "unsupported": {}}) and write_json("memory-match-map.json", {
		"clips": {"back": {"root": 12, "frame": 1}, "front": {"root": 12, "frame": 2, "face_depth_path": [1]}}})


func bridge(engine: RefCounted) -> void:
	var back: Dictionary = engine.call(&"compose_clip", 12, 1, [])
	var front: Dictionary = engine.call(&"compose_clip", 12, 2, [{"path": [1], "frame": 2}])
	if not check(back.ok and front.ok, "El puente debe aceptar raíz y ruta de profundidades válidas"):
		return
	var ids := func(cmd): return int(cmd.symbol_id)
	check(back.draw_list.schemaVersion == 1 and back.draw_list.swfSha256 == HASH and back.draw_list.items.map(ids) == [90, 61]
		and back.draw_list.masks.size() == 1 and back.draw_list.masks[0].map(ids) == [62] and back.draw_list.items[1].masks.size() == 1
		and back.draw_list.items[1].masks[0] == 0, "Dorso v1: dos capas en Z y máscara separada")
	check(front.draw_list.items.map(ids) == [71, 72] and front.draw_list.items[1].z == 1 and front.draw_list.items[1].matrix.tx == 13
		and front.draw_list.items[1].matrix.ty == 0 and front.draw_list.draw_calls == 2 and front.draw_list.warnings.is_empty(), "Cara con override en frame 2: ambas hojas y matriz mundo")
	for args: Array in [[999, []], [90, []], [65536, []], [12, [1]], [12, [{"path": [0], "frame": 1}]],
			[12, [{"path": [1.5], "frame": 2}]], [12, [{"path": [], "frame": 2}]], [12, [{"path": [1], "frame": "2"}]],
			[12, [{"path": [1], "frame": 1}, {"path": [1], "frame": 2}]]]:
		var reply: Dictionary = engine.call(&"compose_clip", args[0], 2, args[1])
		check(not reply.ok and not str(reply.get("error", "")).is_empty(), "Rechazar entrada inválida %s" % str(args))
	var clamped: Dictionary = engine.call(&"compose_clip", 12, 8, [{"path": [9], "frame": 2}])
	check(clamped.ok and clamped.draw_list.warnings.size() == 2, "El puente conserva avisos de clamp y ruta sin coincidencia")
	for args: Array in [[12.5, 1, []], [12, 2.5, []], [12, 2, {}]]:
		var bad: Dictionary = engine.callv(&"compose_clip", args)
		check(not bad.ok and not str(bad.get("error", "")).is_empty(), "Rechazar sin coerción %s" % str(args))


func pixels(button: Button, points: Array, colors: Array, side: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var values := PackedStringArray()
	for i in points.size():
		var pos := button.get_global_transform_with_canvas() * (button.size * Vector2(points[i], 0.5))
		var actual := image.get_pixelv(Vector2i(pos.floor())).to_html(false)
		values.append(actual)
		check(actual == colors[i], "%s, x=%s: %s esperado %s" % [side, points[i], actual, colors[i]])
	print("Framebuffer %s RGB: %s" % [side, ", ".join(values)])


func run() -> void:
	temp = DirAccess.create_temp("memory-compound-")
	if not check(temp != null and fixture(), "Crear lote sintético temporal"):
		quit(1)
		return
	var ui: UI = SCENE.instantiate()
	root.add_child(ui)
	if not check(ui.session != null and ui.configure_assets(["--assets", temp.get_current_dir()]), "Cargar lote compuesto: " + ui.get_node("%HUD").text):
		quit(1)
		return
	bridge(ui.assets.engine)
	var faces: Array = Array(ui.session.call(&"bank_faces", "easy").faces)
	faces.reverse() # La primera carta pide un frame distinto del que se relee al pulsar.
	var keys := PackedInt32Array()
	keys.resize(18)
	keys.fill(2)
	keys[1] = 3
	var start: Dictionary = ui.session.call(&"start_with_deal", "easy", 472, 1, {"faces": faces, "keys": keys, "destinations": range(1, 9)})
	if not check(start.ok, "Iniciar replay: %s" % start.get("error", "")):
		quit(1)
		return
	ui.begin(start)
	ui.set_process(false)
	await process_frame
	var first := ui.buttons[0]
	if not check(first.text.is_empty() and first.has_node("DrawListView") and ui.assets.frames.size() == 1, "Todas las cartas comparten un dorso: " + first.accessibility_description):
		quit(1)
		return
	var view = first.get_node("DrawListView")
	var sprite = view.sprites[0]
	ui.draw_board()
	check(sprite == view.sprites[0], "Redibujar el tablero no reconstruye el frame")
	await pixels(first, [0.2, 0.45, 0.6], ["0000ff", "0000ff", "ff0000"], "dorso")
	ui.session.call(&"pulse", "ready")
	for _i in 61:
		ui.session.call(&"pulse", "preview")
	ui.press(0)
	check(ui.board.cards[0].display_id == 2 and ui.board.cards[0].requested_id != 2 and first.text.is_empty(), "Girar al frame físico releído")
	await pixels(first, [0.2, 0.65], ["00ff00", "ffff00"], "cara")
	ui.press(1)
	check(ui.buttons[1].text == "3" and ui.buttons[1].accessibility_description == "Some artwork is unavailable." and not ui.buttons[1].get_node("DrawListView").visible,
		"Hoja ausente: ID y diagnóstico sin restos del dorso")
	check(first.text.is_empty() and view.visible, "La hoja ausente no invalida las otras cartas")
	if check(write_json("memory-match-map.json", {"clips": {"back": {"root": 999, "frame": 1}, "front": {"root": 11}}})
			and ui.configure_assets(["--assets", temp.get_current_dir()]), "Recargar con selector directo y sin cubierta válida"):
		check(first.text.is_empty() and view.batch.items[0].symbol_id == 71 and ui.buttons[2].text == "?"
			and ui.buttons[2].accessibility_description == "Some artwork is unavailable.", "El selector directo usa display_id y una raíz ausente sólo afecta al dorso")
	if check(write_json("memory-match-map.json", {"clips": {"back": {"root": 12, "frame": 1}, "front": {"root": 12, "face_depth_path": [0]}}})
			and ui.configure_assets(["--assets", temp.get_current_dir()]), "Un error del lote no deshabilita la partida"):
		check(first.text == "2" and not first.has_node("DrawListView") and ui.get_node("%Assets").text == "Card artwork unavailable. Match the numbers instead." and ui.assets.status.contains("face_depth_path"), "Friendly fallback keeps the technical cause in diagnostics")
	ui.free()
	temp = null
	print("Memory Match multicapa: %d fallo(s)" % failures)
	quit(1 if failures else 0)
