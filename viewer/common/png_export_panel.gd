extends Control

signal caption_drawn(value: String)

const Exporter = preload("res://common/png_sequence_exporter.gd")
const Layer = preload("res://animator/region_layer.gd")
const Stage = preload("res://studio/studio_stage.gd")
const Inline = preload("res://common/inline_field.gd")
var source
var studio := false
var fps := 24
var factor := 1
var duration := 1.0
var editing_duration := false
var transparent := true
var parent_dir := "user://exports"
var job: Exporter
var stage: Stage
var actor: Layer
var ticks := 0
var progress_count := 0
var total := 0
var status := ""
var result := ""
var hits := {}


func configure(screen: Control, scene: bool) -> void:
	source = screen; studio = scene; size = Vector2(900,500); mouse_filter = MOUSE_FILTER_STOP
	duration = source.stage.clip_duration() if studio else source.clip.duration_sec
	if not studio: fps = source.clip.fps_hint
	if Exporter.Output.IOS.enabled:
		parent_dir = Exporter.Output.Files.EXPORTS
		if Exporter.Output.incomplete_count(): status = tr("Incomplete exports end in .partial.")


func plate(key: String, rect: Rect2, text: String) -> void:
	if caption_drawn.has_connections(): caption_drawn.emit(text)
	draw_rect(rect,Color("303b60") if studio else Color("323232")); draw_rect(rect,Color("70e2ef") if studio else Color("666666"),false,1)
	var font := get_theme_default_font()
	if source.bundle.fonts: font=source.bundle.fonts.fonts.get("label",font)
	draw_string(font,rect.position+Vector2(4,rect.size.y/2+5),text,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x-8,16)
	if key!="": hits[key]=rect


func _draw() -> void:
	hits.clear(); draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,0.65))
	draw_rect(Rect2(210,78,480,342),Color("1c2540") if studio else Color("242424"))
	plate("",Rect2(224,91,452,38),tr("PNG sequence"))
	if job:
		plate("",Rect2(244,203,412,35),tr("Exporting %d/%d...")%[progress_count,total]); plate("close",Rect2(352,311,196,38),tr("Cancel")); return
	if result!="":
		plate("",Rect2(224,172,452,32),tr("Export complete")); plate("",Rect2(224,211,452,32),result if Exporter.Output.IOS.enabled else tr("Saved to your export folder.")); plate("close",Rect2(352,311,196,38),tr("Close")); return
	plate("fps",Rect2(224,145,205,34),"%d FPS"%fps)
	var extent := Vector2i(900,500) if studio else Vector2i(1000,1000)
	plate("factor",Rect2(436,145,240,34),"%d × %d"%[extent.x*factor,extent.y*factor])
	plate("duration",Rect2(224,189,205,34),"" if editing_duration else tr("Duration")+": %s s"%duration)
	plate("bg" if studio else "",Rect2(436,189,240,34),tr("Transparent") if transparent else tr("Scene background"))
	if Exporter.Output.IOS.enabled:
		var count := ceili(duration*fps)
		var mib := ceili(Exporter.Output.estimate(extent*factor,count)/1048576.0)
		plate("",Rect2(224,233,452,33),tr("Files → Gacha Dot → exports"))
		plate("",Rect2(224,273,452,30),tr("%d frames · allow %d MiB") % [count,mib])
		if status!="": plate("",Rect2(224,310,452,36),status)
	else:
		plate("folder",Rect2(224,233,452,33),tr("Destination")+": "+(tr("Default folder") if parent_dir=="user://exports" else tr("Selected folder")))
		if status!="": plate("",Rect2(224,281,452,49),status)
	plate("close",Rect2(224,360,204,36),tr("Cancel")); plate("begin",Rect2(436,360,240,36),tr("Export PNG"))


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT: return
	accept_event()
	for key: String in hits:
		if not hits[key].has_point(event.position): continue
		match key:
			"fps": fps = [24,30,60][([24,30,60].find(fps)+1)%3]
			"factor": factor = 3-factor
			"bg": transparent = not transparent
			"duration": editing_duration=true; Inline.begin(self,hits[key],str(duration),false,16,set_duration)
			"folder":
				if Exporter.Output.IOS.enabled: return
				var err := DisplayServer.file_dialog_show(tr("Destination"),ProjectSettings.globalize_path(parent_dir),"",false,DisplayServer.FILE_DIALOG_MODE_OPEN_DIR,PackedStringArray(),folder_chosen)
				if err!=OK: status = preload("res://common/player_message.gd").problem(error_string(err),"Could not open the file picker.")
			"begin": start_export()
			"close": dismiss()
		queue_redraw(); return


func set_duration(accepted: bool, text: String) -> bool:
	if not accepted: editing_duration=false; queue_redraw(); return true
	var n := text.to_float()
	if not text.is_valid_float() or not is_finite(n) or n<=0 or n>600: status = tr("Duration must be in (0, 600] seconds."); queue_redraw(); return false
	duration = n; editing_duration=false; status = ""; queue_redraw(); return true


func folder_chosen(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if Exporter.Output.IOS.enabled: parent_dir = Exporter.Output.Files.EXPORTS; return
	if not ok or paths.size() != 1: return
	if OS.has_feature("android") and (not paths[0].is_absolute_path() or not DirAccess.dir_exists_absolute(paths[0])):
		status = tr("Android cannot write a PNG sequence here. Choose an accessible folder or use the default.")
	else:
		parent_dir = paths[0]; status = ""
	queue_redraw()


func setup_world(world: Node2D) -> String:
	if studio:
		stage = Stage.new(); stage.export_pass = true; world.add_child(stage)
		var issue := stage.setup(source.bundle,source.session,source.state)
		if issue!="": return issue
		if transparent:
			for layer: CanvasItem in [stage.base,stage.back,stage.photo,stage.front]: layer.hide()
		return stage.set_clean(true)
	actor = Layer.new(); actor.cache_runs = false; world.add_child(actor)
	var issue := sample_frame(0)
	if issue!="": return issue
	var r: Dictionary = source.session.get_anim_part_anchors(source.slot,0)
	if not r.ok: return str(r.error)
	if r.anchors.has("root"):
		var b: Array = r.anchors.root.box; var rect := Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
		actor.scale = Vector2.ONE*900/maxf(1,maxf(rect.size.x,rect.size.y)); actor.position = Vector2(500,500)-rect.get_center()*actor.scale
	return ""


func sample_frame(seconds: float) -> String:
	if studio:
		var now := floori(seconds*24)
		var issue := stage.advance(now-ticks); ticks = now
		return stage.sample_scene(seconds) if issue=="" else issue
	return actor.sample(source.bundle,source.session,source.actor.geometry,source.slot,seconds,source.clip.get("custom_regions",[]))


func start_export() -> void:
	if job: return
	ticks = 0; status = ""; job = Exporter.new(); add_child(job)
	job.progress.connect(func(done: int, count: int): progress_count = done; total = count; queue_redraw())
	job.finished.connect(completed)
	var issue := job.begin(parent_dir,"studio" if studio else str(source.clip.id),Vector2i(900,500) if studio else Vector2i(1000,1000),factor,fps,duration,transparent,setup_world,sample_frame)
	if issue!="": completed("",issue,false)
	queue_redraw()


func completed(folder: String, issue: String, cancelled: bool) -> void:
	job.queue_free(); job = null; stage = null; actor = null
	status = preload("res://common/player_message.gd").problem(issue,"Could not export this sequence.") if issue!="" else tr("Export cancelled.") if cancelled else ""
	if Exporter.Output.IOS.enabled and issue == tr(Exporter.Output.SPACE_ERROR): status = issue
	if issue=="" and not cancelled: result = folder.trim_prefix("user://") if Exporter.Output.IOS.enabled else folder
	queue_redraw()


func dismiss() -> void:
	if job: job.cancel()
	else: hide(); queue_free()
