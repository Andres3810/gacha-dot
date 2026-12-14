extends "res://tests/character_inline_gdext.gd"

class CountingStore extends Store:
	var writes := 0
	var last_write_ms := 0

	func write_payload(payload: String) -> String:
		var issue := super(payload)
		if issue.is_empty():
			writes += 1
			last_write_ms = Time.get_ticks_msec()
		return issue


func check_disk(ui, message: String) -> void:
	var store := Store.new()
	store.save_path = ui.store.save_path
	var restored: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(FileAccess.file_exists(store.save_path) and store.restore(restored).is_empty() and restored.export_save_payload().payload == ui.session.export_save_payload().payload and restored.get_meta(Store.Entities.META,{}) == ui.session.get_meta(Store.Entities.META,{}),message)


func exercise() -> void:
	var store := CountingStore.new()
	store.save_path = private_dir.path_join("slots.dat")
	var home: UI = HOME.instantiate()
	home.store = store
	home.bundle.config_path = folder.path_join("selected.json")
	root.add_child(home); current_scene = home
	home.select_folder(folder,false)
	home.open_editor(EDITOR,0,"",108); await scene_changed
	var ui = current_scene
	ui.bundle.texts = Bundle.TextBank.new()
	ui.bundle.texts.entries[702] = {"tag":"DefineEditText","id":702,"bounds":[-35,-2,85,26],"font_height":16,"font_id":null,"color":[255,255,255,255],"initial_text":null,"html":false,"word_wrap":false,"multiline":false,"align":"left","indent":0,"left_margin":0,"right_margin":0,"leading":0}
	ui.panel_redraw(); await settle()
	var neighbors := {}
	for filename in ["profile_economy.json","audio_preferences.json","ui_preferences.json"]:
		var path := folder.path_join(filename)
		check(Store.write_text(path,'{"sentinel":true}').is_empty(),"Neighbor fixture")
		neighbors[path] = FileAccess.get_sha256(path)
	root.get_node("I18n").prefs_path = folder.path_join("ui_preferences.json")
	root.get_node("ViewerAudio").prefs_path = folder.path_join("audio_preferences.json")
	UI.ProfileEconomy.for_tree(self).path = folder.path_join("profile_economy.json")
	ui.panel_go(94); ui.panel_go(97); ui.panel_controls.entity()
	ui.panel_go(103); ui.panel_controls.entity(); ui.panel_go(108)
	ui.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(store.writes == 0 and not ui.session.has_meta(Store.Entities.META),"Drawing and inspecting sparse inventory does not dirty a fresh profile")
	ui.panel_write([0],ui.values.displayName)
	ui.select_slot(0)
	check(not store.dirty and ui.save_delay.is_stopped() and store.writes == 0,"Identical values and active slot do not schedule or write a save")
	var original: String = ui.values.biography
	ui.panel_write([3],"temporary"); ui.panel_write([3],original)
	await create_timer(1.05).timeout
	check(not store.dirty and store.writes == 0,"Changing back before timeout writes nothing")
	var started := Time.get_ticks_msec()
	var last_edit := started
	var frames := 0
	while Time.get_ticks_msec()-started < 1100:
		ui.panel_write([3],"drag %d" % frames)
		last_edit = Time.get_ticks_msec()
		await process_frame
		frames += 1
	check(frames >= 3 and store.writes == 0 and store.dirty,"Frames advance during a burst longer than the debounce without disk I/O")
	var remaining := 720-(Time.get_ticks_msec()-last_edit)
	if remaining>0: await create_timer(remaining/1000.0).timeout
	check(store.writes == 0,"Delay restarts from the last edit")
	await create_timer(0.42).timeout
	check(store.writes == 1 and not store.dirty and store.last_write_ms-last_edit >= 780 and store.last_write_ms-last_edit <= 1050,"Exactly one write after idle (ms: %d)" % (store.last_write_ms-last_edit))
	print("Drag: %d frames; first write %d ms after last edit" % [frames,store.last_write_ms-last_edit])
	check_disk(ui,"Debounced payload matches final edit")
	ui.panel_assign({43:2}); ui.select_slot(3)
	check(store.writes == 2,"Slot change saves original and new active index immediately"); check_disk(ui,"Slot boundary")
	var next: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(next.set_fields(0,{0:"Preset",43:3}).ok,"Preset source")
	check(ui.panel_preset(next.export_offline_code(0).code,"full",1) and store.writes == 3,"Preset written before return"); check_disk(ui,"Preset boundary")
	check(next.set_field(0,0,"Imported").ok,"Code source")
	ui.get_node("%ImportText").text = next.export_offline_code(0).code
	check(ui.import_code() and store.writes == 4,"Offline code written before return"); check_disk(ui,"Code boundary")
	ui.import_code(); ui.select_slot(3); ui.save(true)
	check(store.writes == 4,"Identical code, selection and explicit Save do not rewrite")
	for boundary in ["enter","focus","slot","exit"]:
		ui.panel_redraw(); await settle()
		var field := open_field(ui)
		if field == null: ui.free(); return
		field.set("text",boundary)
		var previous := store.writes
		match boundary:
			"enter": key(KEY_ENTER)
			"focus": ui.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"slot": ui.select_slot(4)
			"exit": ui.free()
		var restored: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
		var probe := Store.new(); probe.save_path = store.save_path
		check(probe.restore(restored).is_empty() and restored.get_field(4 if boundary == "exit" else 3,0).value == boundary,"Unsubmitted draft kept in original slot at "+boundary)
		check(store.writes == previous+1,"One replacement at "+boundary)
		if boundary != "exit":
			ui.notification(Node.NOTIFICATION_APPLICATION_PAUSED); ui.flush_pending_saves_sync()
			check(not store.dirty and store.writes == previous+1,"Chained boundaries are idempotent")
	for path: String in neighbors: check(FileAccess.get_sha256(path) == neighbors[path],"Unrelated preference/economy file changed: "+path.get_file())
	var title = preload("res://title/title.tscn").instantiate()
	title.store = store; title.bundle.config_path = folder.path_join("selected.json")
	root.add_child(title); current_scene = title
	var previous := store.writes
	var prefs := root.get_node("I18n")
	prefs.choose("es" if prefs.language == "en" else "en")
	check(prefs.dirty,"Language change must still be pending")
	check(title.flush_pending_saves_sync() and store.writes == previous and prefs.dirty,"Clean OC flush must not save UI preferences")
	check(title.session.set_field(4,0,"Title").ok,"Pending slot on Title")
	title.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(store.writes == previous+1 and prefs.dirty,"Title pause saves the pending slot, not the language"); check_disk(title,"Title snapshot")
	for path: String in neighbors: check(FileAccess.get_sha256(path) == neighbors[path],"Slot flush changed unrelated file: "+path.get_file())
	prefs.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not prefs.dirty and JSON.parse_string(FileAccess.get_file_as_string(prefs.prefs_path)).language == prefs.language and store.writes == previous+1,"Preferences handle their own pause independently")
	title.free()
	check(store.writes == previous+1,"Title teardown is idempotent")
	store_edges()


func store_edges() -> void:
	var store := CountingStore.new(); store.save_path = folder.path_join("edges.dat")
	var session: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var slots: String = session.export_save_payload().payload
	var json := {"inventory":{Store.Entities.OBJECT:{"3":Store.Entities.initial(false,3)}},"slots":slots,"version":2}
	var formatted := "\n"+JSON.stringify(json,"  ")+"\n"
	check(Store.write_text(store.save_path,formatted).is_empty() and store.restore(session).is_empty(),"Read valid formatted v2 inventory")
	check(store.save(session,false).is_empty() and store.save(session,true).is_empty() and store.writes == 0 and FileAccess.get_file_as_string(store.save_path) == formatted,"Equivalent v2 is never normalized by rewriting it")
	json.inventory[Store.Entities.OBJECT]["3"].modelo = 0
	var broken := JSON.stringify(json)
	check(Store.write_text(store.save_path,broken).is_empty() and not store.restore(session).is_empty(),"Reject damaged metadata")
	check(store.save(session,false) == Store.PROTECTED_NOTICE and FileAccess.get_file_as_string(store.save_path) == broken,"Corrupt bytes survive automatic saves")
	check(store.save(session,true).is_empty() and store.writes == 1 and not store.protected_save,"Only explicit Save may replace damaged metadata")
	var path := store.save_path
	store.save_path = folder.path_join("missing/slots.dat")
	check(session.set_field(1,0,"Retry").ok and not store.save(session,false).is_empty() and store.dirty,"Failed write remains pending")
	store.save_path = path
	check(store.save(session,false).is_empty() and not store.dirty and store.writes == 2,"Retry commits the complete pending state")
