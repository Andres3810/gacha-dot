extends Control

const LocalStore = preload("res://common/local_store.gd")
const PlayerMessage = preload("res://common/player_message.gd")

var store := LocalStore.new()
var session: RefCounted
var save_delay: Timer
var prior_auto_quit := true
var prior_go_back := true
var flushing := false


func _ready() -> void:
	if LocalStore.IOS.enabled: add_to_group(&"ios_documents")
	save_delay = Timer.new()
	save_delay.one_shot = true
	save_delay.ignore_time_scale = true
	save_delay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(save_delay)
	save_delay.timeout.connect(save.bind(false))
	prior_auto_quit = get_tree().auto_accept_quit
	prior_go_back = get_tree().quit_on_go_back
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	get_tree().root.close_requested.connect(close_window)


func save_status(message: String) -> void:
	if has_node("%SaveStatus"): get_node("%SaveStatus").text = message


func accept_seeded_session(next: RefCounted, original: String, has_reserve_template: bool) -> void:
	session = next
	if store.migrated_slots and has_reserve_template:
		var inventory: Dictionary = session.get_meta(LocalStore.Entities.META,{})
		if LocalStore.encode(original,inventory) == store.last_payload:
			# Loading old data is not an edit. The first real edit persists the upgraded format.
			store.last_payload = LocalStore.encode(session.export_save_payload().payload,inventory)
			store.migrated_slots = false
	if store.new_profile and session.export_save_payload().payload != store.last_payload: mark_slots_dirty()


func mark_slots_dirty() -> void:
	store.dirty = true
	save_status(LocalStore.PROTECTED_NOTICE if store.protected_save else "Unsaved changes.")
	if not store.protected_save and save_delay.is_inside_tree(): save_delay.start(LocalStore.SAVE_DELAY)


func save(explicit: bool) -> String:
	if session == null: return ""
	save_delay.stop()
	var pending := store.dirty
	var issue := store.save(session, explicit)
	if explicit or pending or not issue.is_empty():
		save_status("Slots saved." if issue.is_empty() else LocalStore.PROTECTED_NOTICE if store.protected_save else PlayerMessage.problem(issue,"Could not save changes."))
	return issue


# Only acknowledge an exchange after the same-volume replacement succeeds.
func transfer_reserve(active: int, reserve: int, scope: String, colors: int) -> String:
	if not finish_inline_fields(): return tr("Could not finish the current edit.")
	if store.protected_save: return tr(LocalStore.PROTECTED_NOTICE)
	var before: Dictionary = session.export_save_payload()
	if not before.ok: return str(before.error)
	var was_dirty := store.dirty
	var result: Dictionary
	if scope == "swap": result = session.swap_reserve(active,reserve)
	else: result = session.copy_reserve(active,reserve,scope,colors)
	if not result.ok: return str(result.error)
	var issue := save(false)
	if not issue.is_empty():
		var rollback: Dictionary = session.import_save_payload(before.payload)
		if not rollback.ok: return issue + " · " + str(rollback.error)
		store.dirty = was_dirty
		if was_dirty and not store.protected_save: save_delay.start(LocalStore.SAVE_DELAY)
	return issue


func finish_inline_fields() -> bool:
	var already_flushing := flushing
	flushing = true
	var ok := true
	for field in get_tree().get_nodes_in_group(&"editor_inline_field"):
		if is_instance_valid(field) and is_ancestor_of(field) and field.is_visible_in_tree() and not field.finish(true):
			ok = false
			if not LocalStore.IOS.enabled: break
	flushing = already_flushing
	return ok


# Interruption commits the last accepted snapshot even if a draft was vetoed.
func ios_checkpoint() -> bool:
	save_delay.stop()
	var issue := save(false)
	return issue.is_empty() or (issue == LocalStore.PROTECTED_NOTICE and not store.dirty)


func ios_revision_ok() -> bool:
	return session == null or store.revision.matches(store.save_path)


# Check the native snapshot at a boundary as well: callers can edit the session directly.
func flush_pending_saves_sync() -> bool:
	if flushing: return true
	flushing = true
	var ok := finish_inline_fields()
	if ok and not store.protected_save and not save(false).is_empty(): ok = false
	flushing = false
	return ok


func close_window() -> void:
	if flush_pending_saves_sync(): get_tree().quit()
	else:
		var status := get_node_or_null("%SaveStatus") as Label
		if status == null: status = get_node_or_null("%Status") as Label
		if status != null and DisplayServer.get_name() != "headless": OS.alert(status.text,tr("Save"))


func _notification(what: int) -> void:
	if not is_node_ready() or save_delay == null: return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST: close_window()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if OS.has_feature("android"): return # Routed once via the root Window signal.
			if flush_pending_saves_sync() and prior_go_back: get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			if not LocalStore.IOS.enabled: flush_pending_saves_sync() # ViewerAudio owns the iOS generation.


func _exit_tree() -> void:
	if save_delay == null: return
	if not flush_pending_saves_sync(): push_warning("Could not flush pending saves on exit.")
	get_tree().root.close_requested.disconnect(close_window)
	get_tree().auto_accept_quit = prior_auto_quit
	get_tree().quit_on_go_back = prior_go_back
