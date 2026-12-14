extends Node

const Navigation = preload("res://hub/navigation.gd")
var confirmation: ConfirmationDialog


func _ready() -> void:
	get_tree().root.go_back_requested.connect(back)


func back() -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	if not scene or tree.has_meta(Navigation.TRANSITION): return
	if is_instance_valid(confirmation) and confirmation.visible:
		confirmation.hide(); return
	for field in tree.get_nodes_in_group(&"editor_inline_field"):
		if field.is_visible_in_tree() and scene.is_ancestor_of(field):
			field.finish(true); return
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE; escape.pressed = true
	tree.root.push_input(escape, true)
	if tree.root.is_input_handled() or tree.current_scene != scene: return
	match scene.scene_file_path:
		"res://customizer/customizer.tscn": scene.open_editor(Navigation.HOME)
		Navigation.HUB: Navigation.open_destination(tree, Navigation.HOME, false)
		_:
			if not is_instance_valid(confirmation):
				confirmation = ConfirmationDialog.new()
				confirmation.title = tr("Gacha Dot")
				confirmation.dialog_text = tr("Quit Gacha Dot?")
				confirmation.ok_button_text = tr("Quit")
				confirmation.confirmed.connect(confirm_exit)
				add_child(confirmation)
			confirmation.popup_centered()


func confirm_exit() -> void:
	var tree := get_tree()
	if tree.current_scene and tree.current_scene.has_method("flush_pending_saves_sync") and not tree.current_scene.flush_pending_saves_sync(): return
	if get_node("/root/I18n").flush_pending(): tree.quit()
