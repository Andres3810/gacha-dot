extends Node

signal progress(done: int, total: int)
signal finished(folder: String, error: String, cancelled: bool)

const Output = preload("res://common/ios_png.gd")
var output: Output
var viewport: SubViewport
var world: Node2D
var worker: Thread
var sampler: Callable
var folder := ""
var manifest := {}
var index := 0
var padding := 4
var cancelled := false
var generated := PackedStringArray()


func begin(parent_dir: String, label: String, extent: Vector2i, factor: int, fps: int, duration: float, transparent: bool, setup: Callable, sample: Callable) -> String:
	if viewport or not is_inside_tree(): return tr("Exporter is not ready.")
	if DisplayServer.get_name()=="headless": return tr("PNG export requires a graphical display.")
	if fps not in [24,30,60] or factor not in [1,2] or extent not in [Vector2i(900,500),Vector2i(1000,1000)] or not is_finite(duration) or duration<=0 or duration>600: return tr("Invalid export settings.")
	var count := ceili(duration*fps)
	if Output.IOS.enabled:
		output = Output.new()
		var problem := output.acquire(extent*factor,count,"studio" if extent.x == 900 else "actor")
		if not problem.is_empty(): output = null; return problem
		folder = output.folder
	else:
		var dir := DirAccess.open(parent_dir)
		if parent_dir=="user://exports" and not dir:
			var err := DirAccess.make_dir_recursive_absolute(parent_dir)
			if err!=OK: return error_string(err)
			dir = DirAccess.open(parent_dir)
		if not dir: return error_string(DirAccess.get_open_error())
		var stamp := Time.get_datetime_string_from_system().replace(":","-")
		var child := "%s_%s_%s"%[label.validate_filename().left(48),stamp,Crypto.new().generate_random_bytes(4).hex_encode()]
		var err := dir.make_dir(child)
		if err!=OK: return error_string(err)
		folder = parent_dir.path_join(child)
	index = 0; cancelled = false
	padding = maxi(4,str(count).length())
	manifest = {"fps":fps,"frame_count":count,"duration_sec":duration,"width":extent.x*factor,"height":extent.y*factor,"transparent_bg":transparent}
	viewport = SubViewport.new(); viewport.disable_3d = true; viewport.world_2d = World2D.new(); viewport.transparent_bg = transparent
	if output and not Output.IOS.targets.charge(viewport,Output.IOS.rgba(extent*factor,false),160 * Output.IOS.MIB):
		return release(tr(Output.IOS.PRESSURE),true)
	viewport.size = extent*factor; viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport); world = Node2D.new(); world.scale = Vector2.ONE*factor; viewport.add_child(world)
	sampler = sample
	var issue: String = setup.call(world)
	if issue!="": return release(issue,true)
	progress.emit(0,count)
	if viewport: schedule_frame()
	return ""


func schedule_frame() -> void:
	if output and not output.has_space(manifest.frame_count-index): complete(tr(Output.SPACE_ERROR)); return
	var issue: String = sampler.call(float(index)/manifest.fps)
	if issue!="": complete(issue); return
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(read_frame,CONNECT_ONE_SHOT)


func read_frame() -> void:
	if cancelled: complete(""); return
	var image := viewport.get_texture().get_image()
	if not image or image.get_size()!=viewport.size: complete(tr("Could not read the export frame.")); return
	var path := folder.path_join("frame_%s.png"%str(index+1).pad_zeros(padding)); generated.append(path)
	worker = Thread.new()
	var err := worker.start(write_frame.bind(image,path,manifest.transparent_bg,output))
	if err!=OK: worker = null; complete(error_string(err))


static func straight_alpha(image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	# Canvas blending accumulates associated RGB. PNG editors expect straight RGBA.
	var bytes := image.get_data()
	for a in range(3,bytes.size(),4):
		var alpha := int(bytes[a])
		if alpha==0 or alpha==255: continue
		for c in range(a-3,a): bytes[c] = mini(255,roundi(float(bytes[c])*255/alpha))
	image.set_data(image.get_width(),image.get_height(),false,Image.FORMAT_RGBA8,bytes)


static func write_frame(image: Image, path: String, transparent: bool, destination: Output = null) -> Error:
	if transparent: straight_alpha(image)
	if destination: return destination.write(path,image.save_png_to_buffer())
	return image.save_png(path)


func _process(_delta: float) -> void:
	if not worker or worker.is_alive(): return
	var err: int = worker.wait_to_finish(); worker = null
	if err!=OK or cancelled: complete(error_string(err) if err!=OK else ""); return
	index += 1; progress.emit(index,manifest.frame_count)
	if not viewport: return
	if cancelled: complete(""); return
	if index==manifest.frame_count:
		if output:
			err = output.commit(manifest); folder = output.folder
			complete("" if err == OK else error_string(err)); return
		var path := folder.path_join("export_manifest.json"); generated.append(path)
		complete(preload("res://common/local_store.gd").write_text(path,JSON.stringify(manifest,"\t")))
	else: schedule_frame()


func _notification(what: int) -> void:
	if output and viewport and Output.IOS.accepts(what) and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_OS_MEMORY_WARNING]: cancel()


func cancel() -> void:
	cancelled = true
	if output and viewport: complete("")


func release(issue: String, discard: bool) -> String:
	if RenderingServer.frame_post_draw.is_connected(read_frame): RenderingServer.frame_post_draw.disconnect(read_frame)
	if worker:
		var err: int = worker.wait_to_finish(); worker = null
		if err!=OK: issue += " "+error_string(err)
	if viewport:
		# System notifications can lock the exporter's child list. Stop all work
		# synchronously, but let SceneTree unlink the viewport after propagation.
		if output and viewport.is_inside_tree():
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			viewport.queue_free()
		else: viewport.free()
		viewport = null; world = null
	sampler = Callable()
	if output:
		output.release(discard); output = null
	elif discard:
		for path in generated:
			if FileAccess.file_exists(path):
				var err := DirAccess.remove_absolute(path)
				if err!=OK: issue += " "+error_string(err)
		var err := DirAccess.remove_absolute(folder)
		if err!=OK: issue += " "+error_string(err)
	generated.clear(); return issue.strip_edges()


func complete(issue: String) -> void:
	issue = release(issue,cancelled or issue!="")
	finished.emit(folder,issue,cancelled)


func _exit_tree() -> void:
	if viewport:
		var issue := release("",true)
		if issue!="": push_error(issue)
