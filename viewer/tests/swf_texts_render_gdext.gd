extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Stage = preload("res://scripts/stage.gd")
const Clips = preload("res://common/ui_clips.gd")
const Scene = preload("res://scenes/draw_list_view.tscn")
const FontFixture = preload("res://tests/fonts_theme_gdext.gd")
var failures := 0


func check(ok: bool, why: String) -> void:
	if not ok: failures += 1; push_error(why)


func _initialize() -> void: run.call_deferred()


func command(id: int, x: float, y: float, z: int) -> Dictionary:
	return {"symbol_id":id,"z":z,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":x,"ty":y},"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]},"masks":[]}


func compare_pixels(stage: Stage, data: Bundle.DrawData) -> void:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var img := stage.view.get_texture().get_image()
	var hits := [0,0,0]
	for y in img.get_height():
		for x in img.get_width():
			var px := img.get_pixel(x,y)
			if px.a < 0.1: continue
			var slot := 0 if px.r > maxf(px.g, px.b) else (1 if px.g > px.b else 2)
			var cmd: Dictionary = data.items[slot]
			var b: Array = data.text_bank.entries[cmd.symbol_id].bounds
			var world := stage.view.canvas_transform * Bundle.placement_matrix(cmd)
			var local := world.affine_inverse() * (Vector2(x,y)+Vector2(0.5,0.5))
			if not Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1]).grow(0.75).has_point(local):
				check(false,"Ink outside authored box: %s" % local); return
			hits[slot] += 1
	check(hits.all(func(n): return n >= 6),"All three tags must paint inside their own transformed boxes: %s" % [hits])
	var origin: Vector2 = stage.view.canvas_transform * Vector2(15,14)
	check(img.get_pixelv(Vector2i(origin)).r > 0.8,"Static baseline, text matrix and negative registration")
	var covered: Vector2 = stage.view.canvas_transform * Vector2(22,14)
	check(img.get_pixelv(Vector2i(covered)).g > 0.8,"DrawList Z: later glyph covers earlier glyph")


func run() -> void:
	await process_frame
	var initial := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var stage: Stage = Scene.instantiate(); root.add_child(stage); stage.size = Vector2(128,64)
	stage.shared_bounds = Rect2(0,0,128,64); stage.view.transparent_bg = true
	var source := Bundle.new(); source.texts = Bundle.TextBank.new(); source.fonts = Bundle.FontBank.new()
	var font := FontFile.new(); font.data = FontFixture.block_font(800); source.fonts.by_id[1] = font
	var data := Bundle.DrawData.new(); data.text_bank = source.texts; data.font_bank = source.fonts
	var run1 := {"text":"AA","font_id":1,"font_height":12,"color":[255,0,0,255],"x_offset":0,"y_offset":12,"glyphs":[[1,9],[1,9]]}
	var first := {"tag":"DefineText","id":1,"bounds":[-1,-2,31,15],"text_matrix":[1,0,0,1,3,0],"runs":[run1]}
	var second := first.duplicate(true); second.id = 2; second.tag = "DefineText2"; second.runs[0].color = [0,255,0,255]
	var edit := {"id":3,"tag":"DefineEditText","bounds":[0,0,28,18],"font_id":1,"font_height":12,"color":[0,0,255,255],"align":"center","initial_text":"A",
		"variable_name":"test","left_margin":0,"right_margin":0,"indent":0,"leading":0,"read_only":true,"html":false,"multiline":false,"word_wrap":false}
	source.texts.entries = {1:first,2:second,3:edit}
	var a := command(1,10,9,0); var b := command(2,18,9,1); var e := command(3,98,28,2)
	e.matrix.a = 0; e.matrix.b = -1; e.matrix.c = 1; e.matrix.d = 0
	data.items = [a,b,e]; stage.display(data); await process_frame
	if DisplayServer.get_name() != "headless": await compare_pixels(stage,data)
	var clip := Clips.new(); clip.bind(source)
	var root_p := {"instanceName":"slot1","symbolId":7,"visible":true,"matrix":a.matrix.duplicate()}
	var root_q := root_p.duplicate(true); root_q.instanceName = "slot2"; root_q.matrix = b.matrix
	var child := {"instanceName":"namex","symbolId":3,"visible":true,"matrix":command(0,0,0,0).matrix}
	var tree := {"root":8,"layout":{8:[root_p,root_q],7:[child]}}
	data.items = [command(3,10,9,0),command(3,18,9,1)]
	check(clip.place_text({"slot2.namex":"Second","slot1.namex":"First"},tree,1,data).is_empty() and data.items[0].text_value=="First" and data.items[1].text_value=="Second","Reused symbol does not share dynamic values")
	e.text_value = "Options"; data.items = [e]; TranslationServer.set_locale("es"); stage.display(data)
	check(stage.sprites[0].layout.get_child(0).text == "Options", "User value is not translated")
	e.erase("text_value"); edit.initial_text = "Options"; stage.display(data)
	check(stage.sprites[0].layout.get_child(0).text == "Opciones", "Fixed editable caption follows locale")
	var leaf: WeakRef = weakref(stage.sprites[0])
	TranslationServer.set_locale("en"); await process_frame; await process_frame
	check(stage.sprites[0] == leaf.get_ref() and stage.sprites[0].layout.get_child(0).text == "Options", "English restored in place after the tree notification, without redisplay")
	data.text_bank = null; stage.display(data); check(not stage.has_bounds,"Without the module no fake sprite is added")
	clip.clear(); stage.free(); await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(initial==0 and after==0,"Text nodes retained after clear")
	print("SWF text: %d failures, %d -> %d" % [failures,initial,after]); quit(1 if failures else 0)
