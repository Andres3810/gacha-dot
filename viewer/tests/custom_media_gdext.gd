extends "res://tests/studio_plane_gdext.gd"

const Media = preload("res://common/custom_media.gd")
const Chrome = preload("res://tests/plane_tooltips.gd")
const State = preload("res://studio/studio_state.gd")
const Store = preload("res://common/local_store.gd")
var directory := ""
var witness := {}
var weak_nodes: Array[WeakRef] = []


func safe_home() -> bool:
	directory = OS.get_environment("CUSTOM_MEDIA_QA")
	var base := directory.replace("\\","/").simplify_path().to_lower()
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not FileAccess.file_exists(base.path_join(".gacha-qa")): return false
	for item in [OS.get_user_data_dir(),OS.get_config_dir(),OS.get_cache_dir(),OS.get_temp_dir(),OS.get_environment("APPDATA"),OS.get_environment("LOCALAPPDATA"),OS.get_environment("TEMP"),OS.get_environment("TMP")]:
		var path: String = item.replace("\\","/").simplify_path().to_lower()
		if path != base and not path.begins_with(base+"/"): return false
	return true


func files() -> Dictionary:
	var result := {}
	for key in ["save_slots.dat","profile_economy.json","ui_preferences.json","audio_preferences.json"]:
		var path: String = "user://"+key
		result[key] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "absent"
	return result


func rendered(node: Control, name: String) -> void:
	await settle()
	var observed := {}; Chrome.inspect_node(node,node,name,observed)
	check(observed.is_empty(),"Native chrome in "+name+": "+str(observed))
	if not captures.is_empty():
		var im := root.get_texture().get_image()
		check(im.get_size()==root.size and im.save_png(captures.path_join("%s-%dx%d-%s.png"%[TranslationServer.get_locale(),root.size.x,root.size.y,name]))==OK,"Framebuffer capture: "+name)


func images(media: Media) -> String:
	var im := Image.create_empty(640,240,false,Image.FORMAT_RGB8); im.fill(Color("19cb74"))
	im.fill_rect(Rect2i(0,0,80,240),Color.RED); im.fill_rect(Rect2i(560,0,80,240),Color.BLUE)
	var selected := ""
	for ext: String in Media.IMAGES:
		var path := directory.path_join("Landscape."+ext)
		var rc := im.save_png(path) if ext=="png" else (im.save_webp(path,true) if ext=="webp" else im.save_jpg(path))
		check(rc==OK,"Encode synthetic "+ext)
		var result := media.import_file(path)
		if check(result.has("id"),"Import "+ext+": "+str(result)):
			check(Media.bg_image(result.id).get_pixel(320,120).g > 0.75,"Decode local image")
			if ext=="png": selected = result.id
			else: check(media.remove_bg(result.id).is_empty() and not FileAccess.file_exists(Media.BG_DIR+str(result.id)),"Delete from library and disk")
	for ext in Media.IMAGES+Media.AUDIO:
		var path := directory.path_join("broken."+ext); check(Store.write_text(path,"corrupt").is_empty(),"Write bad fixture")
		var previous := FileAccess.get_sha256(Media.CONFIG)
		check(media.import_file(path,"" if ext in Media.IMAGES else "global").has("error") and previous==FileAccess.get_sha256(Media.CONFIG),"Reject "+ext+" without touching config")
	var bomb := im.save_png_to_buffer(); bomb[17]=255
	check(not Media.allowed_size(Media.dimensions(bomb,"png")),"Reject huge dimensions before decoding")
	return selected


func test_music(home) -> void:
	var audio = home.audio; var page = home.advanced
	var mp3 := directory.path_join("Tone.mp3"); var ogg := directory.path_join("Tone.ogg")
	var bank = home.bundle.audio
	for pair in [["global",mp3],["home",ogg]]:
		page.choose_scope(pair[0]); page.file_chosen(true,PackedStringArray([pair[1]]),0)
		var stream: AudioStream = audio.music.stream
		if not check((stream is AudioStreamMP3 if pair[0]=="global" else stream is AudioStreamOggVorbis) and audio.music.playing,"Live switch: "+str(page.message)): return
		var p := stream.instantiate_playback(); p.start(0.1); var samples := p.mix_audio(1,256); p.stop()
		var peak := 0.0
		for v in samples: peak = maxf(peak,absf(v.x))
		check(peak>0.01 and stream.get("loop"),"Decoded non-silent samples and loop")
		check(files()==witness,"Audio import changed an unrelated file")
	await rendered(home,"advanced-active")
	var scoped: String = audio.custom_id
	var global_id: String = audio.media.tracks.global.id
	for scope: String in ["title","arcade","combat","studio"]:
		audio.play_context(scope,"title"); check(audio.custom_id==global_id,"Global for "+scope)
		check(audio.media.import_file(ogg,scope).has("id") and audio.custom_id==scoped,"Context for "+scope)
		check(audio.media.reset_music(scope).is_empty() and audio.custom_id==global_id,"Restore context")
	audio.play_context("home","title")
	check(audio.custom_id==scoped,"Home override takes precedence")
	var original_path: String = audio.prefs_path; audio.prefs_path = directory.path_join("level-test.json")
	audio.set_level("bgm",41,true); check(not audio.music.playing,"Muted override")
	audio.set_level("bgm",41,false); check(audio.music.playing and audio.custom_id==scoped and is_equal_approx(audio.music.volume_db,linear_to_db(0.41)),"Live gain and unmute")
	audio.prefs_path = original_path
	check(DirAccess.remove_absolute(Media.MUSIC_DIR+scoped)==OK,"Delete active Ogg externally"); await settle()
	check(audio.custom_id=="" and audio.music.stream==bank.streams[bank.roles.title] and audio.music.playing,"Immediate original on deletion")
	check(audio.media.reset_music("home").is_empty() and audio.custom_id==global_id,"Reset one track")
	page.reset(true); check(audio.media.tracks.is_empty() and audio.custom_id=="" and audio.music.stream==bank.streams[bank.roles.title],"Restore all")
	check(audio.media.import_file(mp3,"studio").has("id"),"Keep Studio track for next process")
	check(files()==witness,"Music actions changed an unrelated file")


func reopen() -> void:
	Nav.load_native_if_present(); var session: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var state := State.new(); var audio = root.get_node("ViewerAudio")
	var id := FileAccess.get_file_as_string(directory.path_join("expected"))
	check(state.bind(session,null).is_empty() and state.custom_bg==id and state.get_entity("actor",1).x==341,"Reopen paused live scene")
	for n in range(2,16): check(state.load_memory(n).is_empty() and state.custom_bg==id,"Reopen memory %d"%n)
	check(state.load_memory(1).is_empty() and state.custom_bg=="","Legacy memory")
	audio.play_context("studio","title"); check(audio.music.stream is AudioStreamMP3 and audio.music.playing,"Reopen local music")
	await release_audio(audio)
	print("CUSTOM_MEDIA_REOPEN ",failures)


func audio_refs(audio) -> Array[WeakRef]:
	var out: Array[WeakRef] = []
	if audio.music.stream: out.append(weakref(audio.music.stream))
	if audio.music.playing: out.append(weakref(audio.music.get_stream_playback()))
	return out


func release_audio(audio) -> void:
	var references := audio_refs(audio)
	audio.clear()
	for i in 100:
		if references.all(func(ref): return ref.get_ref()==null): return
		await create_timer(0.02).timeout
	check(false,"Audio mixer retained the active stream or playback")


func foreground_pixels(studio, im: Image) -> void:
	for i in [0,30]:
		var item = studio.stage.rows[i]; item.hide(); await settle()
		var uncovered := root.get_texture().get_image(); var count := 0
		var box := Rect2i(item.body.get_global_transform_with_canvas()*item.body.view.bounds).intersection(Rect2i(Vector2i.ZERO,root.size))
		for y in range(box.position.y,box.end.y,2):
			for x in range(box.position.x,box.end.x,2):
				if absf(im.get_pixel(x,y).g-uncovered.get_pixel(x,y).g)>0.1: count+=1
		check(count>20,"Real pixels above background: "+str(item.name)); item.show(); await settle()


func studio_qa(studio, id: String) -> void:
	var audio = studio.audio
	check(audio.custom_id==audio.media.tracks.studio.id,"Music followed live scene navigation")
	var s = studio.state
	check(s.save_memory(1).is_empty() and s.scene_snippet(1).count("|")==1162,"Original-format scene available")
	check(s.set_entity("actor",1,{"on":true,"x":320,"y":370,"step":19}).is_empty(),"Place actor")
	check(s.set_entity("object",1,{"on":true,"x":600,"y":375}).is_empty(),"Place object"); studio.paint(); await settle()
	var corner: Vector2i = Vector2i(studio.plane.get_global_transform_with_canvas()*Vector2(430,65))
	var old := Color.BLACK
	if DisplayServer.get_name()!="headless": old=root.get_texture().get_image().get_pixelv(corner)
	studio.open_picker(); studio.picker.access.pressed.emit(); var gallery = studio.picker.library_page
	weak_nodes.append(weakref(gallery)); await rendered(studio,"library")
	gallery.buttons.Image0.pressed.emit()
	check(s.custom_bg==id and studio.stage.photo.visible,"Select local image")
	gallery.buttons.Close.pressed.emit(); await rendered(studio,"studio")
	studio.set_clean(true); await rendered(studio,"hidden")
	if DisplayServer.get_name()!="headless":
		var im := root.get_texture().get_image(); var pixel := im.get_pixelv(corner)
		check(absf(pixel.g-203.0/255)<0.04 and absf(pixel.r-25.0/255)<0.04 and (old-pixel).to_rgba32()!=0,"Actual synthetic background replaces original")
		await foreground_pixels(studio,im)
	check(studio.stage.photo.get_index()<studio.stage.entities.get_index() and studio.stage.entities.get_index()<studio.stage.front.get_index(),"Z ordering")
	check(s.set_background({"foreground":2}).is_empty(),"Enable foreground"); studio.paint(); check(studio.stage.front.visible and studio.stage.photo.visible,"Foreground and custom BG coexist")
	for n in range(2,16): check(s.save_memory(n).is_empty(),"Persist memory %d"%n)
	check(s.load_memory(1).is_empty() and s.custom_bg=="","Load legacy")
	check(s.load_memory(15).is_empty() and s.custom_bg==id,"Load extended memory")
	check(s.set_entity("actor",1,{"x":341}).is_empty(),"Pending scene edit"); studio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not s.dirty and Store.write_text(directory.path_join("expected"),id).is_empty(),"Synchronous pause flush")
	if "--reopen" in OS.get_cmdline_user_args():
		var log := []; var cmd := PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","reader"])
		var rc := OS.execute(OS.get_executable_path(),cmd,log,true)
		check(rc==0 and "CUSTOM_MEDIA_REOPEN 0" in str(log) and not "ERROR:" in str(log),"New process: "+str(log))
	check(DirAccess.remove_absolute(Media.BG_DIR+id)==OK,"External image removal")
	check(s.load_memory(15).is_empty() and s.custom_bg=="" and s.background.id==1 and not s.protected_save,"Missing media is not corrupt Studio data")
	studio.paint(); check(not studio.stage.photo.visible,"Fallback releases image")
	check(files()==witness,"Studio media changed slots, reserves, wallet or preferences")


func benchmark(studio, id: String) -> void:
	populate(studio); studio.kind=""; studio.slot=0; studio.open_panel("")
	root.gui_disable_input = true; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0
	for res: Vector2i in [Vector2i(1280,720),Vector2i(1920,1080)]:
		for local in [false,true]:
			check(studio.state.set_custom_bg(id if local else "").is_empty(),"Benchmark background"); studio.paint()
			print("MEDIA_SAMPLE ",res," local=",local)
			await sample(studio,res,Window.MODE_WINDOWED if res.x==1280 else Window.MODE_FULLSCREEN)
	root.gui_disable_input=false


func run() -> void:
	if not check(safe_home(),"Requires isolated media QA home"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); var args := OS.get_cmdline_user_args()
	if "reader" in args: await reopen(); quit(1 if failures else 0); return
	if "--shots" in args: captures=directory.path_join("cap")
	if args.size()<2: check(false,"Expected bundle and locale"); quit(1); return
	Nav.load_native_if_present(); set_meta(Nav.FROM_MENU,true); root.get_node("I18n").apply(args[1])
	var home=load(Nav.HOME).instantiate(); root.add_child(home); current_scene=home
	if "--without-dll" in args:
		check(not Nav.can_use(&"CharaEngine"),"DLL unexpectedly present"); home.open_options(); home.get_node("%Advanced").pressed.emit()
		check(home.advanced.is_visible_in_tree(),"Fallback Advanced"); home.back_to_options(); home.close_panel()
	else:
		home.select_folder(args[0],false)
		if not check(home.stage.nominal and home.save(true).is_empty(),"Real 2x bundle and slot baseline"): home.free(); quit(1); return
		for key: String in ["audio_preferences.json","ui_preferences.json"]:
			check(Store.write_text("user://"+key,JSON.stringify(home.audio.prefs if key.begins_with("audio") else {"language":args[1]})).is_empty(),"Seed independent preferences")
		check(home.economy.persist(home.economy.data).is_empty(),"Wallet baseline")
		witness=files(); weak_nodes.append(weakref(home)); weak_nodes.append(weakref(home.session))
		home.open_options(); await rendered(home,"options"); var art=home.get_node("%OptionsPanel/Art")
		click(art.hits.Advanced.get_global_rect().get_center()); await settle()
		if not check(home.advanced!=null,"Physical Advanced button"): home.free(); quit(1); return
		weak_nodes.append(weakref(home.advanced)); await rendered(home,"advanced-original")
		var id := images(home.audio.media)
		await test_music(home); home.advanced.buttons.Back.pressed.emit(); await settle()
		check(home.get_node("%OptionsPanel").visible and art.visible,"Return without closing Options"); home.close_panel()
		home.get_node("%Scenery").pressed.emit(); await scene_changed; var studio=current_scene
		if check(studio.operational and not id.is_empty(),"Studio ready"):
			weak_nodes.append(weakref(studio)); weak_nodes.append(weakref(studio.stage.photo));
			if "--bench" in args: await benchmark(studio,id)
			else: await studio_qa(studio,id)
	await release_audio(root.get_node("ViewerAudio"))
	current_scene.free(); await settle()
	for ref in weak_nodes: check(ref.get_ref()==null,"Retained node/resource")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before==0 and after==0,"Orphans")
	print("CUSTOM_MEDIA failures=%d orphans=%d->%d"%[failures,before,after]); quit(1 if failures else 0)
