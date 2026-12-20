extends "res://tests/home_bundle_persistence_gdext.gd"

const IOS = preload("res://common/ios_policy.gd")
const Files = preload("res://common/ios_files.gd")
const Media = preload("res://common/custom_media.gd")
const MediaPage = preload("res://common/media_page.gd")
const ModsPage = preload("res://home/mods_page.gd")
const Exporter = preload("res://common/png_sequence_exporter.gd")
const ExportPanel = preload("res://common/png_export_panel.gd")
const Capture = preload("res://customizer/ios_character_png.gd")
const Output = Exporter.Output
const TITLE = preload("res://title/title.tscn")
const CUSTOMIZER = preload("res://customizer/customizer.tscn")
var refs := {}
var graphical := false


func _initialize() -> void:
	IOS.enabled = true
	IOS.simulate_focus = true
	run.call_deferred()


func watch(obj: Object, label: String) -> void:
	refs[label] = weakref(obj)


func put(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if check(f != null and f.store_buffer(bytes),"Write "+path): f.close()


func picture(color: Color) -> Image:
	var img := Image.create_empty(48,32,false,Image.FORMAT_RGBA8); img.fill(color)
	return img


func game_data() -> void:
	var title = TITLE.instantiate(); root.add_child(title); watch(title,"Title")
	if not check(title.session != null and title.get_node("%Welcome").visible and "GameData" in title.get_node("%Status").text,"Clean shell offers Files setup"): title.free(); return
	title.get_node("%Choose").pressed.emit()
	check(not title.issue.is_empty() and title.bundle.modules.is_empty() and not title.get_node("Folder").visible,"Missing data: no picker, stay at setup")
	folder = Files.DATA; temp = DirAccess.open(folder)
	if not check(temp != null and fixture(),"Create complete synthetic Files bundle"): title.free(); return
	title.get_node("%Choose").pressed.emit()
	var previous: Bundle = title.bundle
	if not check(previous.folder == folder and previous.home_issue() == "" and title.issue == "","Load candidate: "+str(title.issue)): title.free(); return
	var cfg := previous.config_path
	check(Bundle.new().recalled_folder() == folder and JSON.parse_string(FileAccess.get_file_as_string(cfg)).folder == folder,"Persist only sandbox identifier")
	var old: RefCounted = title.session
	check(old.set_fields(0,{"displayName":"Sentinel"}).ok and title.save(true).is_empty(),"Save the current slot")
	var digest := FileAccess.get_sha256(title.store.save_path)
	var partial := manifest.duplicate(true); partial.modules.erase("backgrounds"); json("bundle.json",partial)
	title.get_node("%Choose").pressed.emit()
	check(title.bundle == previous and title.session == old and not title.issue.is_empty() and FileAccess.get_sha256(title.store.save_path) == digest,"Reject incomplete candidate without switching or touching slots")
	json("bundle.json",manifest)
	var stale := ProjectSettings.globalize_path(folder)
	check(not previous.remember(stale).is_empty() and previous.recalled_folder() == folder,"Absolute preference refused")
	check(Store.write_text(cfg,JSON.stringify({"folder":stale})).is_empty() and previous.recalled_folder() == Bundle.built_in() and previous.error != "","Ignore stale container path")
	check(previous.remember(Bundle.EMBEDDED).is_empty() and JSON.parse_string(FileAccess.get_file_as_string(cfg)).folder == "" and FileAccess.file_exists(folder+"/actor.json"),"Built-in clears preference only")
	title.free()
	var home := HOME.instantiate(); root.add_child(home); watch(home,"Home")
	home.get_node("%FirstChoose").pressed.emit()
	check(home.bundle.folder == folder and not home.get_node("Folder").visible and home.session.get_slot_summary(0).displayName == "Sentinel","Home Reload restores slot without a picker")
	previous = home.bundle
	check(temp.rename("art/61.png","art/missing") == OK,"Hide a nonvisible leaf")
	home.get_node("%OptionsPanel").get_node("Art").activate("Choose")
	check(home.bundle == previous and FileAccess.get_sha256(home.store.save_path) == digest,"Rejected local data retains previous selection and saves")
	check(temp.rename("art/missing","art/61.png") == OK,"Restore test leaf")
	home.free()


func mods() -> void:
	var manager = root.get_node("ViewerMods")
	var screen := ModsPage.new(); root.add_child(screen); screen.open(Bundle.new(),false); watch(screen,"Mods")
	screen.buttons.Folder.pressed.emit()
	check("mod.json" in screen.message and DirAccess.dir_exists_absolute("user://mods"),"Show in Files creates the mods root")
	for id: String in ["red","green","duplicate","escape"]:
		var dir := "user://mods/"+id
		check(Files.ensure(dir),"Create mod")
		var entry := {"entry_id":"piece","mode":"override","target_id":1,"category":"hat","image":"../red/hat.png" if id == "escape" else "hat.png","tintable":false}
		var doc := {"schema_version":1,"id":"green" if id == "duplicate" else id,"version":"1","author":"QA","name":id,"entries":[entry]}
		check(Store.write_text(dir+"/mod.json",JSON.stringify(doc)).is_empty(),"Write manifest")
		put(dir+"/hat.png",picture(Color.RED if id == "red" else Color.GREEN).save_png_to_buffer())
	check(manager.rows().is_empty(),"No automatic rescan")
	screen.buttons.Reload.pressed.emit()
	check(manager.rows().filter(func(r): return r.error != "").size() == 3 and manager.set_active("green",true) != "","Reject traversal and both duplicate IDs")
	check(DirAccess.remove_absolute("user://mods/duplicate/mod.json") == OK and manager.reload_mods() == "","Explicit rescan")
	check(manager.set_active("green",true) == "" and manager.set_active("red",true) == "","Enable valid mods")
	var first: String = manager.entry("hat",1).ref
	check(manager.move_mod("red",-1) == "" and manager.entry("hat",1).ref != first,"Reorder active overrides")
	check(manager.set_active("green",false) == "" and manager.entry("hat",1).ref == "red:piece","Disable override")
	var old: Texture2D = manager.texture("red:piece/image")
	if check(old != null,"Mod is admitted"):
		watch(old,"Red mod texture")
		check(old == manager.texture("red:piece/image") and old.get_image().get_pixel(1,1).r8 == 255,"Reuse live mod texture")
		put("user://mods/red/hat.png",picture(Color.BLUE).save_png_to_buffer())
		var gen: int = manager.generation
		check(manager.reload_mods() == "" and manager.generation > gen,"Bump catalog generation on reload")
		var next: Texture2D = manager.texture("red:piece/image")
		check(next != null and next != old and next.get_image().get_pixel(1,1).b8 == 255,"Replace cached texture while previous consumer is live")
		watch(next,"Blue mod texture")
	check(manager.set_active("red",false) == "" and manager.texture("red:piece/image") == null,"Disabled texture is unreachable")
	screen.free()


func images() -> void:
	var media := Media.new(); watch(media,"Media")
	var page := MediaPage.new(); root.add_child(page); page.setup(Bundle.new(),media,true); watch(page,"Library")
	var emitted := []; page.background_selected.connect(func(id: String): emitted.append(id))
	page.buttons.Choose.pressed.emit()
	check(page.importing and page.imports.is_empty() and page.buttons.Import.disabled,"Empty Files picker")
	var path := Files.IMPORTS+"/Photo.PNG"; var img := picture(Color.CORAL); var png := img.save_png_to_buffer()
	put(path,png); put(Files.IMPORTS+"/partial.png.part",png)
	page.buttons.Refresh.pressed.emit(); page.buttons.Staged0.pressed.emit()
	check(page.imports.size() == 1 and page.chosen == "Photo.PNG" and media.backgrounds.is_empty(),"Filter partials; selection alone cannot import")
	page.buttons.Cancel.pressed.emit()
	check(not page.importing and emitted.is_empty() and not FileAccess.file_exists(Media.CONFIG),"Cancel leaves library unchanged")
	page.choose(); page.select_import(0); page.confirm_import()
	var id := Files.digest(png)+".png"
	if not check(page.selected == id and emitted == [id] and Media.managed(id,true),"Select and commit validated SHA-256 background: "+page.message): page.free(); return
	var restored := Media.new(); restored.restore()
	check(restored.backgrounds.get(id) == "Photo.PNG" and not "user://" in FileAccess.get_file_as_string(Media.CONFIG),"Reopen identifiers without retaining paths")
	var texture := Media.bg_texture(id)
	check(texture != null and texture.get_size() == Vector2(48,32) and IOS.leaves.entries.has(texture.get_instance_id()),"Resident photo charged to shared budget")
	watch(texture,"Studio texture")
	var revision := FileAccess.get_sha256(Media.CONFIG)
	page.choose(); page.select_import(0); put(path,picture(Color.BLUE).save_png_to_buffer()); page.confirm_import()
	check(page.message != "" and page.selected == id and emitted == [id],"Reject replacement between selection and import")
	for invalid in [ProjectSettings.globalize_path(path),"user://Imports/../Imports/Photo.PNG","file:///Photo.PNG","user://custom_bgs/"+id]:
		check(media.import_file(invalid).has("error"),"Reject non-staging URL or alias")
	var huge := png.duplicate(); huge[17] = 255
	for bytes in [png.slice(0,-12),huge,PackedByteArray()]:
		put(path,bytes); check(media.import_file(path).has("error"),"Reject incomplete or oversized image")
	check(FileAccess.get_sha256(Media.CONFIG) == revision and page.selected == id,"Invalid files do not change selection or configuration")
	put(Media.BG_DIR+id,picture(Color.BLUE).save_png_to_buffer())
	check(Media.bg_texture(id) == null and Media.bg_image(id) == null and not media.remove_bg(id).is_empty(),"Never use a cached hash after a Files edit or delete a foreign file")
	put(Media.BG_DIR+id,png)
	check(Store.write_text(Media.CONFIG,"{}").is_empty() and not media.remove_bg(id).is_empty() and Media.managed(id,true) and media.backgrounds.has(id),"Deletion rolls back if the library changed")
	check(Store.write_text(Media.CONFIG,JSON.stringify({"version":1,"tracks":media.tracks,"backgrounds":media.backgrounds})).is_empty(),"Restore library revision")
	for ext: String in ["jpg","jpeg","webp"]:
		var other := Files.IMPORTS+"/art."+ext
		put(other,img.save_webp_to_buffer(true) if ext == "webp" else img.save_jpg_to_buffer())
		var imported := media.import_file(other)
		check(imported.has("id") and Media.bg_image(imported.id) != null and media.remove_bg(imported.id) == "","Import and remove "+ext)
	check(media.remove_bg(id) == "" and not FileAccess.file_exists(Media.BG_DIR+id),"Delete original managed image")
	page.free()


func music() -> void:
	var audio = root.get_node("ViewerAudio"); audio.media.restore(); audio.play_context("home","title")
	var page := MediaPage.new(); root.add_child(page); page.setup(Bundle.new(),audio.media,false); watch(page,"Music page")
	var packet := PackedByteArray([255,251,144,0]); packet.resize(417)
	var tone := PackedByteArray()
	for i in 64: tone.append_array(packet)
	var path := Files.IMPORTS+"/Tone.mp3"; put(path,tone)
	page.choose_scope("home"); page.choose(); page.select_import(0); page.confirm_import()
	var id := Files.digest(tone)+".mp3"
	if check(audio.custom_id == id and audio.music.stream is AudioStreamMP3 and audio.media.tracks.home.id == id,"Import scoped MP3 and activate"):
		watch(audio.music.stream,"Custom stream")
		var before := FileAccess.get_sha256(Media.CONFIG)
		put(path,tone.slice(0,-1)); put(Files.IMPORTS+"/bad.ogg",tone)
		check(audio.media.import_file(path,"home").has("error") and audio.media.import_file(Files.IMPORTS+"/bad.ogg","home").has("error") and FileAccess.get_sha256(Media.CONFIG) == before and audio.custom_id == id,"Broken audio cannot replace current track")
		audio.play_context("title","title"); check(audio.custom_id == "","Context fallback")
		audio.play_context("home","title"); check(audio.custom_id == id,"Restore context")
		put(Media.MUSIC_DIR+id,tone.slice(417)); audio.refresh_music()
		check(audio.custom_id == "" and Media.audio_stream(id) == null,"Reject edited but playable audio on reuse")
	page.reset(true); page.free(); audio.clear()


func disk() -> void:
	var writer := Output.new(); watch(writer,"Disk staging")
	var size := Vector2i(1000,1000)
	check(Output.estimate(size*2,36000) > 576000000000,"Worst-case estimate includes reserve and overhead without overflow")
	if not check(writer.acquire(size,1,"test") == "","Reserve writer"): return
	var job := writer.folder
	check(Output.incomplete_count() == 1 and Output.new().acquire(size,1) != "","One writer and distinguishable restart state")
	var path := job+"/frame_0001.png"; var bytes := picture(Color.PINK).save_png_to_buffer()
	check(writer.write(path,bytes) == OK and writer.write(path,bytes) != OK,"Exclusive frame publication")
	put(path,"edited".to_utf8_buffer()); put(job+"/note.txt",bytes)
	writer.release(true)
	check(FileAccess.get_file_as_string(path) == "edited" and FileAccess.file_exists(job+"/note.txt") and Output.incomplete_count() == 1,"Cleanup preserves external edits and unrelated files")
	check(IOS.reserve(96*1048576),"Fill scratch budget")
	check(writer.acquire(size,1) != "" and not Output.busy,"Reject capture without scratch; unlock writer")
	IOS.release(96*1048576)
	var panel := ExportPanel.new(); watch(panel,"Sequence panel"); panel.parent_dir = "user://outside"
	panel.folder_chosen(true,PackedStringArray(["user://Imports"]),0)
	check(panel.parent_dir == Files.EXPORTS,"Ignore stale picker callback")
	panel.free()


func setup_frame(world: Node2D) -> String:
	var rect := ColorRect.new(); rect.size = Vector2(48,32); rect.color = Color(1.0,0.25,0.0,0.5); world.add_child(rect)
	return ""


func sample_frame(_seconds: float) -> String: return ""


func sequence() -> void:
	var job := Exporter.new(); root.add_child(job); watch(job,"Exporter")
	var results := []; job.finished.connect(func(path: String,err: String,cancelled: bool): results.append([path,err,cancelled]))
	var size := Vector2i(900,500)
	for args in [[3,24,1.0],[1,25,1.0],[1,60,601.0],[1,60,NAN]]:
		check(job.begin("user://","test",size,args[0],args[1],args[2],true,setup_frame,sample_frame) != "" and not Output.busy,"Reject invalid settings")
	var issue := job.begin("user://outside","ignored",size,2,24,0.08,true,setup_frame,sample_frame)
	if not graphical:
		check(issue != "" and not job.viewport and not Output.busy,"No headless readback")
		job.free(); return
	if not check(issue == "","Begin 2x sequence: "+issue): job.free(); return
	var ms := Time.get_ticks_msec()
	var partial := job.folder; watch(job.viewport,"2x viewport")
	check(IOS.metrics().targets >= 1800 * 1000 * 4, "Charge the physical 2x export target separately from scratch")
	check(partial.begins_with(Files.EXPORTS+"/") and partial.ends_with(".partial"),"Fixed destination")
	for i in 500:
		if not job.viewport: break
		check(not FileAccess.file_exists(partial+"/export_manifest.json"),"No manifest before completion")
		await process_frame
	print("Sequence: ",job.index," frames, ",Time.get_ticks_msec()-ms," ms; worker=",job.worker != null," processing=",job.is_processing()," readback=",RenderingServer.frame_post_draw.is_connected(job.read_frame))
	if not check(results == [[job.folder,"",false]] and not job.folder.ends_with(".partial") and not DirAccess.dir_exists_absolute(partial),"Complete sequence: "+str(results)): job.free(); return
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(job.folder+"/export_manifest.json"))
	check(doc.frame_count == 2 and doc.width == 1800 and doc.height == 1000 and doc.fps == 24 and doc.transparent_bg,"Final manifest")
	for i in [1,2]:
		var img := Image.load_from_file(job.folder+"/frame_%04d.png"%i)
		var pixel := img.get_pixel(20,20)
		check(img.get_size() == size*2 and pixel.r > 0.95 and absf(pixel.g-0.25)<0.04 and absf(pixel.a-0.5)<0.03 and img.get_pixel(300,300).a8 == 0,"Straight-alpha rendering at 2x")
	for writing in [false,true]:
		results.clear(); issue = job.begin("user://","actor",Vector2i(1000,1000),1,60,0.1,true,setup_frame,sample_frame)
		if not check(issue == "","Begin cancel test"): break
		partial = job.folder; watch(job.viewport,"Cancelled viewport "+str(writing))
		if writing:
			await RenderingServer.frame_post_draw
			check(job.worker != null,"Exercise writer rather than pending readback")
		IOS.simulate_focus = false
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT if writing else Node.NOTIFICATION_APPLICATION_PAUSED)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if writing else Node.NOTIFICATION_APPLICATION_RESUMED)
		IOS.simulate_focus = true
		check(results == [[partial,"",true]] and not job.viewport and not job.worker and not RenderingServer.frame_post_draw.is_connected(job.read_frame),"Synchronous pause disconnects readback and joins writer")
		check(not DirAccess.dir_exists_absolute(partial) and not Output.busy and IOS.scratch == 0,"Pause removes owned partial files and releases memory")
	job.free()


func single() -> void:
	var editor = CUSTOMIZER.instantiate(); root.add_child(editor); watch(editor,"Customizer")
	if not check(editor.stage.views[0].batch != null,"Synthetic editor layers"): editor.free(); return
	var before := DirAccess.get_files_at(Files.EXPORTS)
	editor.plane_action("savebt")
	check(editor.find_children("*","FileDialog",true,false).size() == 1,"No native save dialog")
	if not graphical:
		check(not Output.busy,"Headless single image rejected")
	else:
		for child in editor.get_children():
			if child is Capture:
				watch(child,"Cancelled capture"); child.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(not Output.busy and before == DirAccess.get_files_at(Files.EXPORTS),"Single PNG cancels before readback")
		for i in 2:
			editor.export_png("user://outside.png")
			for child in editor.get_children():
				if child is Capture and not child.is_queued_for_deletion(): watch(child,"Capture %d" % i)
			for frame in 12:
				if not Output.busy: break
				await process_frame
			var msg: String = editor.get_node("%SaveStatus").text
			check("exports/character_" in msg and not "user://" in msg,"Show Files-relative result: "+msg)
		var files := DirAccess.get_files_at(Files.EXPORTS)
		check(files.size() == before.size()+2 and not FileAccess.file_exists("user://outside.png"),"Two unique exports, no loose partials")
		for file in files:
			var image := Image.load_from_file(Files.EXPORTS.path_join(file))
			check(image != null and image.get_size() == Vector2i(1000,1000) and image.get_used_rect().has_area(),"Read back actual three-layer character PNG")
	editor.free()


func run() -> void:
	if not check(preload("res://tests/preset_card_cache_checks.gd").isolated(),"Requires isolated MATRIX_CASE with .gacha-qa"): quit(1); return
	graphical = DisplayServer.get_name() != "headless"
	if graphical: Engine.max_fps = 60
	set_meta(Navigation.FROM_MENU,true); Navigation.load_native_if_present()
	if not check(Navigation.native_ready(),"Requires Windows debug extension"): quit(1); return
	await process_frame
	# A background Windows job can receive focus-out before the first test frame.
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(not paused and not root.gui_disable_input,"Start Files tests in the foreground")
	var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(not Files.safe("user://../escape") and not Files.safe("user://Imports/..\\secret") and not Files.safe("res://data"),"Path checks")
	if DirAccess.dir_exists_absolute("user://test-link"): check(not Files.safe("user://test-link/file"),"Reject linked directory")
	game_data(); mods(); images(); music(); disk()
	await sequence(); await single()
	IOS.trim()
	for i in 30:
		await process_frame
		if refs.values().all(func(ref): return ref.get_ref() == null): break
	for label: String in refs: check(refs[label].get_ref() == null,"Retained: "+label)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(baseline == 0 and orphans == baseline and IOS.scratch == 0 and not Output.busy,"No orphan nodes, writers or scratch")
	print("IOS_FILES ",DisplayServer.get_name()," failures=",failures," weak=",refs.size()," orphans=",orphans," scratch=",IOS.scratch)
	quit(1 if failures else 0)
