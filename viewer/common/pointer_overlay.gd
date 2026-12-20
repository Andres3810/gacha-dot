extends CanvasLayer

const SafeArea = preload("res://common/safe_area.gd")
const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const STAGE := Vector2(900, 500)
const FPS := 24.0
const STOP := 11

class Flash extends Control:
	var skin := Clips.new()
	var frame := 0
	var elapsed := 0.0

	func paint(next: int) -> bool:
		frame = next
		return skin.screen_layer(self, "click", frame, [], {}, "arcade_play")

	func _exit_tree() -> void:
		skin.clear()


var plane: Control


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	plane = Control.new()
	plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plane.size = STAGE
	add_child(plane)
	set_process(false)
	fit()
	get_viewport().size_changed.connect(fit)
	get_tree().scene_changed.connect(scene_changed)


func fit() -> void:
	if SafeArea.IOS.enabled:
		SafeArea.mount(plane, STAGE, true)
		return
	var rect := get_viewport().get_visible_rect()
	var k := minf(rect.size.x / STAGE.x, rect.size.y / STAGE.y)
	plane.scale = Vector2.ONE * k
	plane.position = rect.position + (rect.size - STAGE * k) / 2


func active_bundle() -> Bundle:
	var scene := get_tree().current_scene
	if scene == null or scene.get("mapx") == 34: return null
	return scene.get("bundle") as Bundle


func scene_changed() -> void:
	# _input runs in reverse tree order, even when a modal consumes the press before GUI delivery.
	get_parent().move_child(self, -1)
	var source := active_bundle()
	for flash: Flash in plane.get_children():
		if flash.skin.bundle != source: flash.free()
	set_process(plane.get_child_count() != 0)


func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed or event.canceled: return
	elif event is InputEventScreenTouch:
		if not event.pressed or event.canceled: return
	else: return
	if not get_viewport().get_visible_rect().has_point(event.position): return
	var source := active_bundle()
	if source == null: return
	var tree := source.audited_tree("arcade_play", "click", Bundle.ARCADE_PLAY)
	if tree.get("frames", {}).get(Bundle.ARCADE_PLAY.click) != STOP: return
	var flash := Flash.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.position = plane.get_global_transform_with_canvas().affine_inverse() * Vector2(event.position)
	plane.add_child(flash)
	flash.skin.bind(source)
	if not flash.paint(1):
		flash.free()
		return
	set_process(true)


func _process(delta: float) -> void:
	# change_scene_to_node briefly leaves current_scene null during a bundle hand-off.
	var source := active_bundle()
	for flash: Flash in plane.get_children():
		flash.elapsed += delta
		var next := 1 + floori(flash.elapsed * FPS)
		if next >= STOP or (get_tree().current_scene != null and flash.skin.bundle != source):
			flash.free()
		elif next != flash.frame and not flash.paint(next):
			flash.free()
	set_process(plane.get_child_count() != 0)
