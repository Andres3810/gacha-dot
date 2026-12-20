extends SceneTree

const DrawData = preload("res://scripts/draw_data.gd")
const Viewer = preload("res://scripts/main.gd")
const Stage = preload("res://scripts/stage.gd")
const MAIN = preload("res://scenes/main.tscn")

var failures := 0
var temp: DirAccess


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func command(z: int, id: int) -> Dictionary:
	return {"z": z, "symbol_id": id, "is_image": id == 2, "visible": true, "masks": [],
		"matrix": {"a": -1.25, "b": 0.5, "c": 0.25, "d": 1.5, "tx": 7, "ty": 3},
		"color_transform": {"multipliers": [0.5, 0.5, 0.25, 1], "offsets": [23, 14, 31, 0]}}


func window_detail() -> void:
	var plane := Control.new()
	root.add_child(plane)
	var stage: Stage = preload("res://scenes/draw_list_view.tscn").instantiate()
	stage.size = Vector2(32, 16)
	plane.add_child(stage)
	stage.shared_bounds = Rect2(Vector2.ZERO, stage.size)
	var cmd := command(0, 1)
	cmd.matrix = {"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}
	cmd.color_transform = {"multipliers":[1,1,1,1],"offsets":[0,0,0,0]}
	cmd.masks = [0]
	for d: int in [1,2]:
		var data := DrawData.new()
		data.raster_scale = d
		data.assets = {"1":{"type":"shape","width":32,"height":16,"offset_x":0,"offset_y":0}, "2":{"type":"bitmap","width":16,"height":16,"offset_x":0,"offset_y":0}}
		var image := Image.create_empty(32*d,16*d,false,Image.FORMAT_RGBA8)
		image.fill(Color(0.5,0.5,0.5))
		if d == 2:
			for x in image.get_width(): image.fill_rect(Rect2i(x,0,1,32),Color.WHITE if x%2 == 0 else Color.BLACK)
		image.generate_mipmaps()
		var mask := Image.create_empty(16,16,false,Image.FORMAT_RGBA8); mask.fill(Color.WHITE)
		data.textures = {"1":ImageTexture.create_from_image(image),"2":ImageTexture.create_from_image(mask)}
		var mask_cmd := cmd.duplicate(true); mask_cmd.symbol_id = 2; mask_cmd.masks = []
		data.items = [cmd]; data.masks = [[mask_cmd]]
		stage.display(data)
		for k: float in [1180.0/900,1280.0/900,768.0/500,2.0,1920.0/900]:
			plane.scale = Vector2.ONE * k
			await process_frame; await process_frame
			var extent := Vector2i((stage.size*k).round())
			check(stage.view.size == extent and stage.mask_views[0].size == extent,"Physical clip and mask extent %s" % extent)
			check(stage.view.canvas_transform.is_equal_approx(Transform2D.IDENTITY),"Camera must preserve nominal registration")
			if DisplayServer.get_name() == "headless" or k != 2.0: continue
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var contrast := absf(frame.get_pixel(10,12).r - frame.get_pixel(11,12).r)
			check(contrast > 0.85 if d == 2 else contrast < 0.02,"One-device-pixel stripes: %dx contrast %.3f" % [d,contrast])
			check(stage.view.get_texture().get_image().get_pixel(40,12).a == 0,"Native bitmap mask stops at nominal x=16")
			for i in 4:
				stage.fit(); await RenderingServer.frame_post_draw
				for target: SubViewport in [stage.view,stage.mask_views[0]]:
					check(RenderingServer.viewport_get_update_mode(target.get_viewport_rid()) == RenderingServer.VIEWPORT_UPDATE_DISABLED,"Quiet clip or mask drew again")
			stage.sprites[0].hide()
			check(RenderingServer.viewport_get_update_mode(stage.view.get_viewport_rid()) == RenderingServer.VIEWPORT_UPDATE_ONCE,"Leaf visibility must invalidate exactly once")
			await RenderingServer.frame_post_draw
			check(stage.view.get_texture().get_image().get_used_rect().size == Vector2i.ZERO,"Cached pixels remained after hiding the only leaf")
			stage.sprites[0].show()
	plane.free()


func run() -> void:
	await window_detail()
	temp = DirAccess.create_temp("viewer-hidpi-")
	if not check(temp != null, "Crear lote temporal"):
		quit(1)
		return
	var folder := temp.get_current_dir()
	var manifest := {"schemaVersion": 1, "unsupported": {}, "assets": {
		"1": {"type": "shape", "png": "shape.png", "width": 4, "height": 2, "offset_x": -1.25, "offset_y": 0.5},
		"2": {"type": "bitmap", "png": "bitmap.png", "width": 2, "height": 1, "offset_x": 0, "offset_y": 0},
		"3": {"type": "shape", "png": "mask.png", "width": 4.3, "height": 2.25, "offset_x": -1.25, "offset_y": 0.5}}}
	var bitmap := Image.create_empty(2, 1, false, Image.FORMAT_RGBA8)
	bitmap.fill(Color.WHITE)
	check(bitmap.save_png(folder.path_join("bitmap.png")) == OK, "Guardar bitmap nativo")
	var leaf := command(0, 1)
	leaf.masks = [0]
	var native := command(1, 2)
	native.matrix.tx = -7
	var fractional := command(2, 3)
	fractional.matrix.tx = 21
	var draw := {"schemaVersion": 1, "draw_calls": 3, "parameters": {"pose": 1, "shirt": 1},
		"warnings": [], "items": [leaf, native, fractional], "masks": [[command(0, 3)]]}
	var main: Viewer = MAIN.instantiate()
	root.add_child(main)
	await process_frame
	var stage := main.stage
	var baseline := PackedVector2Array()
	for d in [1, 2]:
		var image := Image.create_empty(4*d, 2*d, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		image.fill_rect(Rect2i(0, 0, 2*d, 2*d), Color8(64, 96, 128))
		check(image.save_png(folder.path_join("shape.png")) == OK, "Guardar forma")
		var mask_image := Image.create_empty(ceili(4.3*d), ceili(2.25*d), false, Image.FORMAT_RGBA8)
		mask_image.fill(Color.WHITE)
		check(mask_image.save_png(folder.path_join("mask.png")) == OK, "Guardar máscara")
		if d == 2:
			manifest.scale = 2.0 # El primer lote es v1 anterior, sin scale.
		var index := FileAccess.open(folder.path_join("leaf-assets.json"), FileAccess.WRITE)
		if not check(index != null and index.store_string(JSON.stringify(manifest)), "Guardar índice"):
			quit(1)
			return
		index.close()
		var batch := DrawData.new()
		if not check(batch.load_draw_list(folder, draw) and batch.missing.is_empty(), "%s %s" % [batch.error, batch.missing]):
			quit(1)
			return
		stage.display(batch)
		var sprite := stage.sprites[0]
		var mask_view: SubViewport = stage.mask_views[0]
		var mask: Sprite2D = mask_view.get_child(0)
		var screen := stage.view.canvas_transform
		var xf := screen * sprite.transform
		var size := sprite.texture.get_size()
		var points := PackedVector2Array([xf.origin, xf * Vector2(size.x, 0), xf * size, xf * Vector2(0, size.y),
			screen * stage.sprites[1].transform * Vector2(2, 1), mask_view.canvas_transform * mask.transform * Vector2(d, d)])
		if d == 1:
			baseline = points
		else:
			for i in points.size():
				check(points[i].is_equal_approx(baseline[i]), "Registro de pantalla %d: %s vs %s" % [i, points[i], baseline[i]])
		var loaded := sprite.texture.get_image()
		check(size == Vector2(4*d, 2*d) and loaded.has_mipmaps(), "Textura HiDPI con mipmaps")
		var texel := loaded.get_pixel(0, 0)
		var mul: Vector4 = sprite.material.get_shader_parameter("color_mul")
		var add: Vector4 = sprite.material.get_shader_parameter("color_add")
		var rgba := Vector4(texel.r8, texel.g8, texel.b8, texel.a8) * mul + add
		check(rgba == Vector4(55, 62, 63, 255), "Vector opaco de la textura y los uniformes: %s" % rgba)
		stage.set_nearest(true)
		check(mask_view.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
			and mask_view.canvas_item_default_texture_filter == stage.view.canvas_item_default_texture_filter, "Nearest en arte y máscaras")
		stage.set_nearest(false)
		check(mask_view.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			and mask_view.canvas_item_default_texture_filter == stage.view.canvas_item_default_texture_filter, "Lineal en arte y máscaras")
		if DisplayServer.get_name() != "headless":
			for _i in 3:
				await RenderingServer.frame_post_draw
			var frame := stage.view.get_texture().get_image()
			var opaque := frame.get_pixelv(Vector2i((xf * Vector2(d, d)).floor()))
			check(opaque.to_argb32() == 0xFF373E3F, "ColorTransform %dx: %s" % [d, opaque.to_html()])
			var edge := frame.get_pixelv(Vector2i((xf * Vector2(2*d, d)).floor()))
			check(edge.a > 0.3 and edge.a < 0.7 and absf(edge.r8 - 55*edge.a) <= 1
				and absf(edge.g8 - 62*edge.a) <= 1 and absf(edge.b8 - 63*edge.a) <= 1, "Borde filtrado oscuro: " + edge.to_html())
			print("Framebuffer %dx: ARGB 0x%08X, borde RGBA %s" % [d, opaque.to_argb32(), edge.to_html()])
			stage.set_nearest(true)
			await RenderingServer.frame_post_draw
			var nearest := stage.view.get_texture().get_image().get_pixelv(Vector2i((xf * Vector2(2*d, d)).floor()))
			check(nearest.a8 == 0 or nearest.a8 == 255, "Nearest debe cambiar el borde sin recargar")
			stage.set_nearest(false)
	if DisplayServer.get_name() == "headless":
		print("Headless/dummy: vector opaco comprobado sin framebuffer; usar --audio-driver Dummy para medir el shader.")
	print("HiDPI 1x/2x, registro de pantalla, bitmap, máscara y filtros: %d fallo(s)" % failures)
	temp = null
	quit(1 if failures else 0)
