extends "res://tests/character_inline_gdext.gd"


func inventory() -> Dictionary:
	var obj := Store.Entities.initial(false,3); obj.modelo = 21
	var pet := Store.Entities.initial(true,2); pet.modelo = 4
	return {Store.Entities.OBJECT:{3:obj},Store.Entities.PET:{2:pet}}


func child(mode: String) -> void:
	var home := new_home(); current_scene = home
	var lang := root.get_node("I18n")
	lang.prefs_path = folder.path_join("language.json")
	if mode == "read":
		lang.restore()
		check(lang.language == "es", "Window close flushed the pending language before exit")
		var expected := FileAccess.get_file_as_string(folder.path_join("expected"))
		check(not expected.is_empty() and home.session.export_save_payload().payload == expected,"Fresh process restored the complete ten-slot payload")
		var reference: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
		check(reference.import_save_payload(expected).ok,"Load independent reference")
		for i in 10:
			var fields: Dictionary = home.session.get_all_fields(i).fields
			check(fields.size() == 445 and fields == reference.get_all_fields(i).fields,"All fields in slot %d after restart" % i)
		var state: Dictionary = home.session.get_scene_state()
		check(home.session.get_active_slot() == 7 and state.mode == "legacy" and state.background == 2 and state.foreground == 1,"Restored active slot, mode and scenery")
		var records: Dictionary = home.session.get_meta(Store.Entities.META,{})
		check(records == inventory(),"All pet and object metadata survived")
		home.free(); await process_frame
		if not failures: print("Reopened OK")
		quit(1 if failures else 0); return
	if mode == "protect":
		check(home.store.protected_save,"Refuse to overwrite corrupt inventory")
		var corrupt := FileAccess.get_file_as_bytes(home.store.save_path)
		check(home.session.set_field(0,0,"Pending").ok,"Edit while the save is protected")
		home.mark_slots_dirty(); home.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(FileAccess.get_file_as_bytes(home.store.save_path) == corrupt,"Pause must preserve the original corrupt bytes")
		if failures: home.free(); quit(1); return
		root.close_requested.emit(); return
	home.select_folder(folder,false)
	home.open_editor(EDITOR,0,"",108); await scene_changed
	var ui = current_scene
	ui.bundle.texts = Bundle.TextBank.new()
	ui.bundle.texts.entries[702] = {"tag":"DefineEditText","id":702,"bounds":[-35,-2,85,26],"font_height":16,"font_id":null,"color":[255,255,255,255],"initial_text":null,"html":false,"word_wrap":false,"multiline":false,"align":"left","indent":0,"left_margin":0,"right_margin":0,"leading":0}
	for i in 10: check(ui.session.set_field(i,4,"Creator%d"%i).ok,"Set distinctive slot")
	ui.select_slot(7)
	ui.panel_go(100); ui.panel_controls.selected_object = 3; ui.panel_go(103); ui.panel_controls.set_entity("modelo",21)
	ui.panel_go(94); ui.panel_controls.press(94,4); ui.panel_controls.set_entity("modelo",4)
	ui.panel_go(82); check(ui.panel_write([97],2),"Write effect in editor")
	ui.panel_go(108); check(ui.panel_write([3],"Close\nTest"),"Write Profile biography")
	check(ui.session.set_compat_mode("legacy").ok and ui.session.set_background(2).ok and ui.session.set_foreground(1).ok,"Distinct scene metadata")
	var reference: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(reference.import_save_payload(ui.session.export_save_payload().payload).ok and reference.set_field(7,0,"Draft").ok,"Reference including the final draft")
	check(Store.write_text(folder.path_join("expected"),reference.export_save_payload().payload).is_empty(),"Record expected bytes for reader")
	ui.panel_redraw(); await settle()
	if open_field(ui) == null: ui.free(); quit(1); return
	type_text("Draft")
	check(ui.values.displayName != "Draft","Draft not yet accepted before window close")
	if failures: ui.free(); quit(1); return
	lang.choose("es")
	if mode == "pause":
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		# Parent kills this child without allowing a clean SceneTree shutdown.
		check(Store.write_text(folder.path_join("paused"),"ready").is_empty(),"Signal completed pause")
		OS.delay_msec(15000) # No more frames or debounce timeouts after the pause.
		quit(1)
	else:
		if mode == "back": ui.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		else: root.close_requested.emit()
		await create_timer(0.5).timeout
		check(false,"Close/back request did not exit"); quit(1)


func paused_process(args: PackedStringArray) -> bool:
	var pid := OS.create_process(OS.get_executable_path(),args)
	if not check(pid > 0,"Launch isolated pause process"): return false
	var marker := folder.path_join("paused")
	var until := Time.get_ticks_msec()+30000
	while OS.is_process_running(pid) and not FileAccess.file_exists(marker) and Time.get_ticks_msec() < until:
		await create_timer(0.05).timeout
	var ready := FileAccess.file_exists(marker) and OS.is_process_running(pid)
	if OS.is_process_running(pid): check(OS.kill(pid) == OK,"Terminate only this test's child process")
	until = Time.get_ticks_msec()+2000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < until: await process_frame
	return check(ready and not OS.is_process_running(pid),"Pause completed and child terminated before reopening")


func exercise() -> void:
	for mode in ["pause","read","back","read","write","read","protect"]:
		var corrupt := ""
		var path := private_dir.path_join("slots.dat")
		if mode in ["pause","back","write"]:
			for old: String in [path,folder.path_join("language.json"),folder.path_join("expected")]:
				if FileAccess.file_exists(old): check(DirAccess.remove_absolute(old) == OK,"Independent process fixture")
		if mode == "protect":
			var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			envelope.inventory.objetos["3"]["modelo"] = 0
			corrupt = JSON.stringify(envelope)
			check(Store.write_text(path,corrupt).is_empty(),"Damage inventory only; native slots remain valid")
		var args := PackedStringArray(["--path",ProjectSettings.globalize_path("res://")])
		if DisplayServer.get_name() == "headless": args.append("--headless")
		else: args.append_array(["--rendering-method","gl_compatibility","--rendering-driver",RenderingServer.get_current_rendering_driver_name(),"--audio-driver","Dummy"])
		args.append_array(["--script",get_script().resource_path,"--quit-after","600","--","--close-child",mode,folder,private_dir])
		if mode == "pause":
			if not await paused_process(args): return
			continue
		var output := []
		var status := OS.execute(OS.get_executable_path(),args,output,true)
		var text := "".join(output)
		if not check(status == 0 and not "ERROR:" in text and not "WARNING:" in text and (mode != "read" or "Reopened OK" in text),mode+": "+text): return
		if mode == "protect": check(FileAccess.get_file_as_string(path) == corrupt,"Window close preserves corrupt bytes")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 4 and args[0] == "--close-child":
		Navigation.load_native_if_present()
		folder = args[2]; private_dir = args[3]
		await child(args[1]); return
	await super()
