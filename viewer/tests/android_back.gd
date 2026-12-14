extends SceneTree

const Back = preload("res://common/android_back.gd")
const Inline = preload("res://common/inline_field.gd")
var failures := 0
var saved := ""


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)


func run() -> void:
	quit_on_go_back = false
	var scene := Control.new(); root.add_child(scene); current_scene = scene
	var handler := Back.new(); root.add_child(handler)
	var inline := Inline.begin(scene,Rect2(0,0,120,30),"",false,16,func(_ok, text): saved = text)
	inline.input.text = "Draft"
	root.go_back_requested.emit()
	check(saved == "Draft" and handler.confirmation == null,"Back commits the focused field before navigation")
	await process_frame
	root.go_back_requested.emit()
	check(is_instance_valid(handler.confirmation) and handler.confirmation.visible,"Back at root asks before quitting")
	root.go_back_requested.emit()
	check(not handler.confirmation.visible and current_scene == scene,"Back cancels exit without leaving the scene")
	handler.free(); scene.free(); await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0,"Back handlers leaked nodes")
	print("ANDROID_BACK failures=",failures)
	quit(1 if failures else 0)
