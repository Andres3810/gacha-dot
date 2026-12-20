extends Node

signal finished(message: String)

const Exporter = preload("res://common/png_sequence_exporter.gd")
const Clips = preload("res://common/ui_clips.gd")
const SIZE := Vector2i(1000,1000)
const FAILED := "The drawing could not be captured for export."
var output := Exporter.Output.new()
var view: Clips.DrawView
var image: Image
var batches := []
var boxes := []
var index := 0


func begin(views: Array, bounds: Array) -> void:
	if DisplayServer.get_name() == "headless": finish(tr("PNG export requires a graphical display.")); return
	var issue := output.acquire(SIZE,1)
	if not issue.is_empty(): finish(issue); return
	for i in 3:
		if not views[i].batch: finish(tr(FAILED)); return
		batches.append(views[i].batch)
	boxes = bounds
	image = Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	view = Clips.VIEW.instantiate(); add_child(view)
	view.position = Vector2(-2000,-2000); view.size = SIZE
	display_layer()


func display_layer() -> void:
	view.display(batches[index]); view.shared_bounds = boxes[index]; view.fit(); view.invalidate()
	RenderingServer.frame_post_draw.connect(read_layer,CONNECT_ONE_SHOT)


func read_layer() -> void:
	var layer := view.view.get_texture().get_image()
	if not layer or layer.get_size() != SIZE: finish(tr(FAILED)); return
	Exporter.straight_alpha(layer)
	image.blend_rect(layer,Rect2i(Vector2i.ZERO,SIZE),Vector2i.ZERO)
	index += 1
	if index < 3:
		display_layer()
		return
	var path := output.folder.path_join("character_"+Crypto.new().generate_random_bytes(8).hex_encode()+".png")
	var err := output.write(path,image.save_png_to_buffer())
	finish(tr("Image saved.")+" "+path.trim_prefix("user://") if err == OK else tr("Could not save changes."))


func finish(message: String) -> void:
	release(); finished.emit(message); queue_free()


func release() -> void:
	if RenderingServer.frame_post_draw.is_connected(read_layer): RenderingServer.frame_post_draw.disconnect(read_layer)
	if view:
		view.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.queue_free(); view = null
	image = null; batches.clear(); output.release(false)


func _notification(what: int) -> void:
	if view and Exporter.Output.IOS.accepts(what) and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_OS_MEMORY_WARNING]:
		finish(tr("Export cancelled."))


func _exit_tree() -> void:
	release()
