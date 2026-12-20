extends "res://tests/home_bundle_persistence_gdext.gd"

const TITLE = preload("res://title/title.tscn")
var expected := PackedStringArray()
var external := ""
var captures := ""


func fixture() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--external-bundle"):
		external = args[args.find("--external-bundle")+1]
		var reader := Bundle.DrawData.new()
		var doc := reader.read_object(external.path_join("bundle.json"))
		var module: Dictionary = doc.get("modules",{}).get("presets",{})
		if not check(module.has("index"),"Bundle lacks presets"): return false
		var validator := Bundle.new(); validator.folder = external
		if not check(validator.check_document(module.index),validator.error): return false
		expected = PackedStringArray(reader.read_object(external.path_join(module.index)).get("slots",[]))
		if args.has("--capture-dir"):
			captures = args[args.find("--capture-dir")+1].replace("\\","/").simplify_path()
			var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
			if not check(not app.is_empty() and captures.begins_with(app+"/") and DirAccess.dir_exists_absolute(captures),"Private existing capture directory required"): return false
		return check(expected.size() == 10,"Ten first-run slots")
	if not super(): return false
	var seed: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var fields: PackedStringArray = seed.export_save_payload().payload.get_slice("¦",1).trim_prefix("0||").split("|")
	for i in 10:
		fields[0] = "Fixture %d" % (i+1)
		fields[43] = "2"
		fields[346] = "0x%06X" % (0x101010 + i * 0x101010)
		expected.append("|".join(fields))
	return true


func draw() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func check_slots(screen) -> void:
	var records: PackedStringArray = screen.session.export_save_payload().payload.split("¦")
	for i in 10:
		check(records[i+1] == "0||" + expected[i],"First-run payload mismatch at slot %d" % (i+1))


func actors(home: UI) -> void:
	home.pause_animation(true)
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = extent
		for lang: String in ["en","es"]:
			root.get_node("I18n").apply(lang); await draw()
			var copies := {}
			var defaults: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
			var actor := home.bundle.tree_for("actor")
			# Use a separate DrawList, but exactly the same rasterizer and camera as the live slot.
			check(defaults.load_timelines("actor",actor.path).ok and home.stage.display_actor(home.bundle,defaults).is_empty(),"Raw assignment reference")
			await draw()
			var viewport := home.stage.views[1].view
			var raw := viewport.get_texture().get_image().get_data()
			for i in 10:
				home.select_slot(i); await draw()
				var image := viewport.get_texture().get_image()
				var data := image.get_data()
				check(image.get_used_rect().has_area() and data != raw,"Actor has ink distinct from raw defaults: slot %d" % (i+1))
				var digest := HashingContext.new(); digest.start(HashingContext.HASH_SHA256); digest.update(data)
				var key := digest.finish().hex_encode()
				check(not copies.has(key),"Duplicate actor pixels at slot %d" % (i+1)); copies[key] = true
				var caption: Label = home.get_node("%Slots").get_child(i).get_node("Caption")
				check(caption.text == expected[i].get_slice("|",0),"Home slot caption %d" % (i+1))
				if i == 0 and not captures.is_empty():
					check(root.get_texture().get_image().save_png(captures.path_join("home-%d-%s.png" % [extent.x,lang])) == OK,"Home capture")
			print("First-run actor framebuffer %dx%d %s: %d distinct" % [extent.x,extent.y,lang,copies.size()])


func exercise() -> void:
	var path := folder if external.is_empty() else external
	var save_path := private_dir.path_join("slots.dat")
	var home: UI
	if external.is_empty():
		home = new_home(); home.select_folder(folder,false)
		var raw: String = home.session.export_save_payload().payload
		check(home.bundle.initial_slots.is_empty() and not FileAccess.file_exists(save_path),"Older v1 stays at assignment defaults without writing")
		manifest.modules.presets = {"index":"initial.json"}
		json("bundle.json",manifest)
		var doc := {"schema_version":1,"source_swf_sha256":HASH,"slots":Array(expected)}
		var bad := doc.duplicate(true); bad.slots[9] = expected[9].trim_suffix("2") + "!"
		json("initial.json",bad); home.select_folder(folder,false)
		check(home.bundle.initial_slots.is_empty() and home.session.export_save_payload().payload == raw,"Malformed tenth record cannot install nine slots")
		json("initial.json",doc)
		home.open_options(); home.get_node("Folder").dir_selected.emit(folder)
		check_slots(home)
		check(home.get_node("%Slots").get_child(9).get_node("Caption").text == "Fixture 10","Options immediately updates slot captions")
		home.select_slot(3); check(home.session.set_field(3,0,"Private edit").ok,"Local edit")
		home.free(); var saved := FileAccess.get_file_as_bytes(save_path)
		home = new_home(); check(home.session.get_field(3,0).value == "Private edit","Existing slot wins on restart")
		home.free(); check(FileAccess.get_file_as_bytes(save_path) == saved,"Existing save bytes changed")
		check(Store.write_text(save_path,"invalid").is_empty(),"Corrupt fixture")
		home = new_home(); check(home.store.protected_save and home.session.export_save_payload().payload == raw,"A corrupt file never opts into presets")
		home.free(); check(FileAccess.get_file_as_string(save_path) == "invalid","Corrupt save was replaced")
		check(DirAccess.remove_absolute(save_path) == OK and DirAccess.remove_absolute(private_dir.path_join("config.json")) == OK,"Reset isolated fixture")
		home = new_home(); check(home.session.set_field(1,0,"Unsaved edit").ok,"Edit before selecting bundle")
		home.select_folder(folder,false); check(home.session.get_field(1,0).value == "Unsaved edit","Unsaved work wins over presets")
		home.free(); check(DirAccess.remove_absolute(save_path) == OK,"Reset slots before Welcome")
		home = new_home(); check(Store.write_text(save_path,"late save").is_empty(),"Create late slot file")
		home.select_folder(folder,false); check(home.store.protected_save and home.bundle.modules.is_empty(),"File created during setup prevents seed")
		home.free(); check(FileAccess.get_file_as_string(save_path) == "late save" and DirAccess.remove_absolute(save_path) == OK,"Late save bytes intact")
	var title = TITLE.instantiate(); title.store.save_path = save_path
	title.bundle.config_path = private_dir.path_join("config.json")
	root.add_child(title); current_scene = title
	check(title.get_node("%Welcome").visible and not FileAccess.file_exists(save_path),"Clean Welcome")
	title.get_node("Folder").dir_selected.emit(path)
	if not check(title.bundle.folder == path and title.issue.is_empty(),"Welcome: "+title.issue): title.free(); return
	check_slots(title); title.finish_welcome(); title.enter_home(); await scene_changed; await draw()
	home = current_scene; check_slots(home)
	if not external.is_empty() and DisplayServer.get_name() != "headless": await actors(home)
	var refs := [weakref(home),weakref(home.session),weakref(home.bundle)]; home.free(); await draw()
	check(refs.all(func(ref): return ref.get_ref() == null),"Release first-run session and bundle")
