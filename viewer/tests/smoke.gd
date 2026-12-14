extends SceneTree

const DrawData = preload("res://scripts/draw_data.gd")
const MAIN = preload("res://scenes/main.tscn")
const Viewer = preload("res://scripts/main.gd")

var failures := 0
var temporary: DirAccess


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func write_json(name: String, value: Dictionary) -> void:
	var f := FileAccess.open(temporary.get_current_dir().path_join(name), FileAccess.WRITE)
	check(f != null and f.store_string(JSON.stringify(value)), "escribir fixture " + name)


func command(z: int, id: int, tx: int, ty: int, refs: Array) -> Dictionary:
	return {"z": z, "symbol_id": id, "is_image": false, "visible": true, "masks": refs,
		"matrix": {"a": 1, "b": 0, "c": 0, "d": 1, "tx": tx, "ty": ty},
		"color_transform": {"multipliers": [1, 1, 1, 1], "offsets": [0, 0, 0, 0]}}


func pixel(image: Image, canvas: Transform2D, world: Vector2, hex: String) -> void:
	var p := Vector2i((canvas * world).floor())
	var actual := image.get_pixelv(p).to_html()
	check(actual == hex, "Píxel mundo %s: %s, esperado %s" % [world, actual, hex])


func run() -> void:
	temporary = DirAccess.create_temp("drawlist-viewer-")
	if temporary == null:
		push_error("No se pudo crear el lote temporal.")
		quit(1)
		return
	var folder := temporary.get_current_dir()
	check(temporary.make_dir("leaves") == OK, "crear directorio de hojas")
	var img := Image.create_empty(4, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color8(64, 96, 128))
	img.set_pixel(3, 2, Color8(79, 250, 89, 0))
	check(img.save_png(folder.path_join("leaves/1.png")) == OK, "escribir PNG sintético")
	img.fill(Color8(255, 255, 255, 128))
	check(img.save_png(folder.path_join("leaves/4.png")) == OK, "escribir cobertura sintética")
	var entry := {"type": "shape", "png": "leaves/1.png", "offset_x": -1.5, "offset_y": 0.5, "width": 3.2, "height": 2.25}
	var half := entry.duplicate()
	half.png = "leaves/4.png"
	var manifest := {"schemaVersion": 1, "swfSha256": "a".repeat(64), "assets": {"1": entry, "4": half}, "unsupported": {"2": "DefineEditText"}}
	write_json("leaf-assets.json", manifest)
	var back := command(0, 1, 10, 10, [])
	back.matrix = {"a": -2, "b": 0.5, "c": 1, "d": 3, "tx": 10, "ty": 10}
	var eye := command(1, 1, 11, 11, [0])
	eye.color_transform = {"multipliers": [0.5, 0.5, 0.25, 1], "offsets": [23, 14, 31, 0]}
	var mask := command(0, 1, 13, 10, [])
	var other := command(2, 1, 25, 15, [])
	other.color_transform = {"multipliers": [1, 1, 1, 0.5], "offsets": [-255, 8, 255, 0]}
	var items := [back, eye, other, command(3, 2, 0, 0, []), command(4, 3, 0, 0, []),
		command(5, 1, 22, 5, [1]), command(6, 1, 22, 5, [0, 1]), command(7, 1, -10, 3, [0])]
	var draw := {"schemaVersion": 1, "swfSha256": "b".repeat(64), "parameters": {"pose": 1, "shirt": 1},
		"items": items, "masks": [[mask, command(1, 4, -10, 3, [])], [command(0, 1, 22, 5, [0])]],
		"warnings": ["aviso sintético"], "draw_calls": items.size()}
	write_json("drawlist.json", draw)
	var path := folder.path_join("drawlist.json")
	var main: Viewer = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	main.fields.folder.text = folder
	main.fields.draw.text = path
	main.reload_batch()
	var stage := main.stage
	if stage.batch == null:
		push_error(main.status.text)
		quit(1)
		return
	check(main.status.text.contains("swfSha256") and main.diagnostics.text.contains("aviso sintético"), "avisos visibles")
	check(stage.batch.missing.has("3") and not stage.batch.missing.has("2"), "IDs ausentes y no soportados separados")
	check(stage.batch.textures.size() == 2 and stage.sprites[0].texture == stage.sprites[2].texture, "caché por definición")
	var sprite := stage.sprites[0]
	check(sprite.get_rect() == Rect2(0, 0, 4, 3), "rectángulo nativo sin centrado")
	check(sprite.transform * Vector2(1, 2) == Vector2(13.5, 17.25), "offset antes de reflexión y sesgo")
	check(not stage.sprites[5].visible and not stage.sprites[6].visible, "no simular recortes complejos")
	main.set_masks(false)
	check(stage.sprites[5].visible and stage.sprites[6].visible, "inspeccionar las colocaciones sin recorte")
	main.set_masks(true)
	check(main.tree.get_root().get_child_count() == items.size(), "una fila por colocación en Z")
	main.tree.get_root().get_child(1).select(0)
	check(stage.selected == 1 and main.detail.text.contains("not exported"), "selección sin inventar etiquetas")
	if DisplayServer.get_name() != "headless":
		stage.view_center = Vector2(17, 13)
		stage.view_zoom = Vector2(4, 4)
		stage.sync_view()
		for _i in 3:
			await RenderingServer.frame_post_draw
		var image := stage.view.get_texture().get_image()
		var canvas := stage.view.canvas_transform
		pixel(image, canvas, Vector2(12, 12), "373e3fff") # Frente teñido dentro de la máscara.
		pixel(image, canvas, Vector2(10, 12), "406080ff") # Mismo ítem fuera de la máscara: se ve el fondo.
		pixel(image, canvas, Vector2(27, 18), "00000000")
		pixel(image, canvas, Vector2(-10, 4), "20304080") # Segunda hoja del grupo: cobertura parcial.
		var screen := stage.get_global_transform_with_canvas() * canvas
		var actual := root.get_texture().get_image().get_pixelv(Vector2i((screen * Vector2(24, 16)).floor()))
		var expected := stage.DARK.blend(Color8(0, 104, 255, 128))
		check(abs(actual.r8 - expected.r8) <= 1 and abs(actual.g8 - expected.g8) <= 1 and abs(actual.b8 - expected.b8) <= 1,
			"Alfa al 50%% sobre fondo oscuro: %s, esperado %s" % [actual.to_html(), expected.to_html()])
		main.set_masks(false)
		await RenderingServer.frame_post_draw
		pixel(stage.view.get_texture().get_image(), canvas, Vector2(10, 12), "373e3fff")
		stage.enabled[1] = false
		stage.update_item(1)
		await RenderingServer.frame_post_draw
		pixel(stage.view.get_texture().get_image(), canvas, Vector2(12, 12), "406080ff")
		print("Framebuffer Compatibility comprobado")
	for bad in ["../outside.png", "C:/outside.png", "/outside.png", "leaves/../1.png", "leaves\\1.png", "user://1.png"]:
		entry.png = bad
		write_json("leaf-assets.json", manifest)
		var reader := DrawData.new()
		check(not reader.load_batch(folder, path) and reader.error.contains("PNG path"), "rechazar ruta " + bad)
	entry.png = "leaves/1.png"
	main.set_masks(true)
	half.png = "leaves/ausente.png"
	write_json("leaf-assets.json", manifest)
	main.reload_batch()
	check(stage.batch != null and stage.batch.missing.has("4") and not stage.sprites[1].visible and main.diagnostics.text.contains("incomplete mask geometry"), "PNG ausente en máscara: no mostrar un recorte parcial")
	half.png = "leaves/4.png"
	write_json("leaf-assets.json", manifest)
	eye.masks = [draw.masks.size()]
	write_json("drawlist.json", draw)
	main.reload_batch()
	check(stage.batch == null and main.status.text.contains("mask index"), "recarga inválida sin imagen obsoleta")
	print("Smoke sintético: %d fallo(s)" % failures)
	temporary = null
	quit(1 if failures else 0)
