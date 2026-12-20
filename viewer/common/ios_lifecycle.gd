extends RefCounted

const IOS = preload("res://common/ios_policy.gd")
const Store = preload("res://common/local_store.gd")
const Economy = preload("res://common/profile_economy.gd")

var generation := 0
var interrupted := false
var unfocused := false
var suspended := false
var was_paused := false
var input_disabled := false
var failure := ""
var conflict := false
var notice: CanvasLayer


func handle(audio: Node, what: int) -> void:
	var tree := audio.get_tree()
	var coordinator := audio == tree.root.get_node_or_null("ViewerAudio")
	var trim := false
	match what:
		Node.NOTIFICATION_APPLICATION_FOCUS_OUT: unfocused = true
		Node.NOTIFICATION_APPLICATION_PAUSED:
			trim = not suspended
			suspended = true
		Node.NOTIFICATION_APPLICATION_FOCUS_IN: unfocused = false
		Node.NOTIFICATION_APPLICATION_RESUMED: suspended = false
		Node.NOTIFICATION_OS_MEMORY_WARNING:
			if coordinator:
				if not interrupted: checkpoint(audio)
				IOS.trim()
				if not interrupted: show_notice(audio)
			return
		_: return
	if suspended or unfocused:
		if not interrupted:
			interrupted = true
			generation += 1
			audio.interrupt_music()
			if coordinator:
				was_paused = tree.paused
				input_disabled = tree.root.gui_disable_input
				tree.root.gui_disable_input = true
				tree.paused = true
				checkpoint(audio)
		if trim and coordinator: IOS.trim()
	elif interrupted:
		if coordinator:
			revalidate(audio)
			for owner in tree.get_nodes_in_group(&"ios_documents"):
				if owner.has_method("ios_resume"): owner.ios_resume()
			if tree.current_scene is CanvasItem and tree.current_scene.is_visible_in_tree():
				tree.current_scene.queue_redraw()
			tree.paused = was_paused
			tree.root.gui_disable_input = input_disabled
		interrupted = false
		audio.resume_music()
		show_notice(audio)


# Submit once, then attempt every independent commit, even after a veto or a
# locked file. A nested Animator is a separate document just like a standalone one.
func checkpoint(audio: Node) -> void:
	var tree := audio.get_tree()
	failure = ""
	var screen := tree.current_scene
	if screen and screen.has_method("finish_inline_fields"):
		if not screen.finish_inline_fields(): failure = "Could not finish the current edit."
	else:
		for field in tree.get_nodes_in_group(&"editor_inline_field"):
			if is_instance_valid(field) and field.is_visible_in_tree() and not field.finish(true):
				failure = "Could not finish the current edit."
	for owner in tree.get_nodes_in_group(&"ios_documents"):
		if not owner.ios_checkpoint(): failure = "Could not save changes."
	if not tree.root.get_node("I18n").flush_pending(): failure = "Could not save settings."
	if not audio.flush_levels(): failure = "Could not save settings."


func revalidate(audio: Node) -> void:
	var tree := audio.get_tree()
	var lang := tree.root.get_node("I18n")
	conflict = not lang.revision.matches(lang.prefs_path) or not audio.revision.matches(audio.prefs_path) or not audio.media_current()
	for owner in tree.get_nodes_in_group(&"ios_documents"):
		if not owner.ios_revision_ok(): conflict = true
	# Receipts are synchronous transactions, never commands to replay on return.
	if tree.has_meta(Economy.ACTIVE):
		var wallet: Economy = tree.get_meta(Economy.ACTIVE)
		if not wallet.sandbox_mode and not wallet.revision.matches(wallet.path): conflict = true


func retry(audio: Node) -> void:
	if interrupted: return
	checkpoint(audio)
	revalidate(audio)
	show_notice(audio)


func dismiss() -> void:
	if is_instance_valid(notice):
		notice.hide()
		if notice.is_inside_tree(): notice.queue_free()
		else: notice.free()
		notice = null


func close(audio: Node) -> void:
	if interrupted: return
	audio.pending_music.clear() # Decline automatic playback, not future user actions.
	dismiss()


func mount(audio: Node) -> void:
	if not is_instance_valid(notice) or notice.is_inside_tree(): return
	if is_instance_valid(audio) and audio.is_inside_tree() and not interrupted: audio.add_child(notice)
	else: dismiss()


func show_notice(audio: Node) -> void:
	dismiss()
	if interrupted or (failure.is_empty() and not conflict and audio.pending_music.is_empty()): return
	notice = CanvasLayer.new()
	notice.layer = 110
	# Notification propagation locks the autoload's child list. Only the UI
	# waits until it unlocks; no checkpoint or cancellation depends on a frame.
	mount.call_deferred(audio)
	var panel := PanelContainer.new()
	notice.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	panel.add_child(box)
	if conflict or not failure.is_empty():
		var label := Label.new()
		label.custom_minimum_size.x = 260
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = Store.CONFLICT if conflict else failure
		box.add_child(label)
		button(box,"Retry",retry.bind(audio))
	if not audio.pending_music.is_empty(): button(box,"Resume audio",audio.manual_resume)
	button(box,"Close",close.bind(audio))


func button(box: Control, caption: String, action: Callable) -> void:
	var control := Button.new()
	control.text = caption
	control.focus_mode = Control.FOCUS_NONE
	control.custom_minimum_size.y = 44
	control.pressed.connect(action)
	box.add_child(control)
