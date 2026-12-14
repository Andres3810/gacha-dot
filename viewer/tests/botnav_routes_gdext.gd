extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Wallet = preload("res://common/profile_economy.gd")
const BATTLE: String = Nav.GAMES.Battle[0]
var failures := 0
var arrivals := 0
var cap := ""
var lang := "en"
var refs := {}
var expected_stream: WeakRef
var expected_playback: WeakRef
var shots := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	if not ok: failures += 1; push_error(detail)
	return ok


func norm(p: String) -> String: return p.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


func isolated() -> bool:
	var base := norm(OS.get_environment("MATRIX_CASE"))
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not FileAccess.file_exists(base.path_join(".gacha-qa")): return false
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		var dir := norm(OS.get_environment(key))
		if dir != base and not dir.begins_with(base+"/"): return false
	return norm(OS.get_user_data_dir()).begins_with(base+"/")


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		for i in 2: await RenderingServer.frame_post_draw


func shot(label: String) -> void:
	if cap.is_empty(): return
	await settle()
	var im := root.get_texture().get_image()
	if check(im != null and im.get_size() == root.size and im.save_png(cap.path_join("%s-%dx%d-%s.png"%[lang,root.size.x,root.size.y,label])) == OK,"Capture: "+label): shots += 1


func press(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point; root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new(); event.position = point; event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down; root.push_input(event,true)


func click(hit: Control) -> bool:
	if not check(is_instance_valid(hit) and hit.is_visible_in_tree() and not (hit is BaseButton and hit.disabled),"Unavailable tab receiver"): return false
	press(hit.get_global_transform_with_canvas()*(hit.size*0.5)); return true


func studio_hit(address: String) -> bool:
	var plane = current_scene.plane
	var rect: Rect2 = plane.hits.get(address,Rect2())
	if not check(rect.has_area(),"Missing Studio receiver: "+address): return false
	press(plane.get_global_transform_with_canvas()*rect.get_center()); return true


func escape() -> void:
	preload("res://tests/inline_witness.gd").key(root,KEY_ESCAPE)


func studio_refs(studio) -> Dictionary:
	# Read the RefCounted state outside the coroutine so its temporary dies before the handoff.
	var retired := {"Studio":weakref(studio),"plane":weakref(studio.plane)}
	if studio.operational:
		retired["stage"] = weakref(studio.stage)
		retired["state"] = weakref(studio.state)
	return retired


func restored_actor(studio) -> bool:
	return studio.operational and studio.state.get_entity("actor",5).on


func studio_home(address := "") -> bool:
	var before := arrivals
	var retired := studio_refs(current_scene)
	if address.is_empty(): escape()
	elif not studio_hit(address): return false
	await settle()
	if not check(current_scene != null and current_scene.scene_file_path == Nav.HOME and arrivals == before+1 and not has_meta(Nav.TRANSITION),"Expected one normal return from Studio"): return false
	for key: String in retired:
		if not check(retired[key].get_ref()==null,"Studio return retained "+key): return false
	return check(current_scene.stage_return,"Missing Studio return flag on Home") and check(not current_scene.get_node("%GamePanel").visible,"Studio returned to Mini Games") and check(not current_scene.get_node("%OptionsPanel").visible,"Studio returned to Options")


func go(hit: Control, path: String, same := false, burst := false) -> bool:
	var before := arrivals; var old: WeakRef = weakref(current_scene)
	if not click(hit): return false
	if burst:
		for i in 5: Nav.open_destination(self,Nav.HUB,false)
	await settle()
	print("Botnav -> ",path," arrivals=",arrivals-before)
	return check(current_scene != null and current_scene.scene_file_path == path and arrivals == before+int(not same) and (old.get_ref() != null) == same and not has_meta(Nav.TRANSITION),"Incorrect/duplicate handoff to %s (%d arrivals)"%[path,arrivals-before])


func chrome(context: String) -> void:
	var ui = current_scene; var audio = root.get_node("ViewerAudio")
	var editor: Dictionary = ui.get_meta(Nav.RETURN_HOME) if ui.has_meta(Nav.RETURN_HOME) else {"session":ui.session,"store":ui.store}
	check(ui.bundle == refs.bundle.get_ref() and editor.session == refs.session.get_ref() and editor.store == refs.store.get_ref() and editor.session.get_active_slot() == 4,"Lost editor context: "+context)
	check(audio.bank == ui.bundle.audio and audio.context == context and audio.music.stream == expected_stream.get_ref() and audio.music.playing and audio.music.get_stream_playback() == expected_playback.get_ref(),"Interrupted or wrong BGM: "+context)


func custom_music(audio) -> bool:
	# MPEG-1 Layer III silence, mono, 128 kb/s at 44100 Hz; no recorded or bundled content.
	var bytes := PackedByteArray(); bytes.resize(417*60)
	for i in 60:
		var at := i*417; bytes[at]=255; bytes[at+1]=251; bytes[at+2]=144; bytes[at+3]=192
	var file := FileAccess.open("user://botnav-silence.mp3",FileAccess.WRITE)
	if not check(file != null and file.store_buffer(bytes),"Create private generated music"): return false
	file.close()
	var reply: Dictionary = audio.media.import_file("user://botnav-silence.mp3","global")
	if not check(reply.has("id") and audio.custom_id==reply.id and audio.music.playing,"Global custom BGM did not start"): return false
	expected_stream = weakref(audio.music.stream); expected_playback = weakref(audio.music.get_stream_playback()); return true


func studio_views() -> bool:
	var studio = current_scene; var plane = studio.plane
	if not check(studio.operational and not plane.hits.has("navigation"),"Expected Studio without tab navigation"): return false
	if not studio_hit("actor_slots:slotbt5"): return false
	# The former tab and bottom bar are ordinary stage ground, not invisible UI.
	for point: Vector2 in [Vector2(136,19),Vector2(450,466),Vector2(450,406)]:
		press(plane.get_global_transform_with_canvas()*point)
		if not check(current_scene==studio and studio.panel=="" and studio.slot==5 and studio.stage.rows[4].position.distance_to(point)<1,"Stage did not receive click at "+str(point)): return false
	chrome("studio"); await shot("studio")
	if not studio_hit("scene_tools:viewbt"): return false
	if not check(studio.clean and not plane.animator_tab.visible and plane.hits.keys()==["restore_ui"],"Hide UI left extra receivers"): return false
	Nav.open_tab(studio,"options")
	if not check(current_scene==studio and not has_meta(Nav.TRANSITION),"Hide UI accepted a tab"): return false
	await shot("studio-hide-ui")
	if not studio_hit("restore_ui") or not check(current_scene==studio and not studio.clean,"Restore hit leaked through to Studio"): return false
	if not studio_hit("scene_tools:viewbt"): return false
	escape(); await settle()
	if not check(current_scene==studio and not studio.clean,"Escape in Hide UI must only restore Studio"): return false
	if not studio_hit("scene_tools:bgbt") or not check(is_instance_valid(studio.picker),"Background picker did not open"): return false
	var picker: WeakRef = weakref(studio.picker)
	Nav.open_tab(studio,"options"); escape(); await settle()
	return check(current_scene==studio and picker.get_ref()==null and not has_meta(Nav.TRANSITION),"Escape must close just the Studio modal")


func real(path: String) -> void:
	var home = current_scene; home.select_folder(path,false); await settle()
	if not check(home.stage.nominal and home.bundle.modules.has_all(["studio","units","gacha","combat_ui","arcade_menu"]),"Expected complete local game data"): return
	home.select_slot(4); home.pause_animation(true)
	refs = {"bundle":weakref(home.bundle),"store":weakref(home.store),"session":weakref(home.session)}
	if not custom_music(home.audio): return
	chrome("home")
	if not await go(home.get_node("%Minigames"),Nav.HOME,true): return
	var menu = home.get_node("%GamePanel"); if not check(menu.visible and menu.navigation.drawn,"Missing 25905 on Mini Games"): return
	chrome("arcade"); await shot("mini-games")
	# Make the first save fail, then retry the same physical receiver in a burst.
	var store_path: String = home.store.save_path
	home.store.save_path = "user://missing-folder/slots.dat"; home.session.set_field(4,0,"Navigation check"); home.mark_slots_dirty()
	click(menu.navigation.buttons.battle)
	if not check(current_scene==home and not has_meta(Nav.TRANSITION) and home.store.dirty,"A failed flush must not dismiss the menu"): return
	home.store.save_path = store_path
	if not await go(menu.navigation.buttons.battle,BATTLE,false,true): return
	if not check(current_scene.plane.stage_frame==32 and not current_scene.has_meta(Nav.RETURN_ARCADE) and FileAccess.file_exists(store_path),"Battle must enter selector, never inherit arcade origin"): return
	chrome("combat"); await shot("battle")
	if not await go(current_scene.plane.hits["botnav:gachabt"],Nav.GACHA): return
	if not check(current_scene.phase=="selector","Expected capsule selectors"): return
	chrome("home"); await shot("gacha")
	click(current_scene.plane.hits.info)
	check(not current_scene.plane.hits.units.is_visible_in_tree(),"Capsule rates exposed cross-navigation"); click(current_scene.plane.hits.close_rates)
	if not await go(current_scene.plane.hits.units,Nav.UNITS): return
	chrome("home"); await shot("units")
	if not await go(current_scene.plane.hits.studio,Nav.STUDIO): return
	if not await studio_views(): return
	var wallet: Wallet = Wallet.for_tree(self); wallet.data.bits = Wallet.CAP+2
	if not await studio_home("scene_tools:homebt"): return
	if not check(wallet.data.bits==Wallet.CAP,"Studio's Home did not apply the normal cap"): return
	chrome("home")
	if not await go(current_scene.get_node("%Scenery"),Nav.STUDIO): return
	if not check(restored_actor(current_scene),"Studio's Home did not save the scene"): return
	if not await studio_home(): return
	chrome("home"); wallet.data.bits = Wallet.CAP+2
	if not await go(current_scene.get_node("%Options"),Nav.HOME,true): return
	if not check(current_scene.get_node("%OptionsPanel").visible and current_scene.options_navigation.drawn,"Expected Options from Home"): return
	check(wallet.data.bits == Wallet.CAP+2,"Opening Options reapplied the Home cap")
	chrome("home"); await shot("options")
	if not await go(current_scene.options_navigation.buttons.minigames,Nav.HOME,true): return
	menu = current_scene.get_node("%GamePanel")
	if not check(menu.visible and not current_scene.get_node("%OptionsPanel").visible,"Options > Mini Games did not change panel"): return
	if not await go(menu.navigation.buttons.home,Nav.HOME,true): return
	check(wallet.data.bits==Wallet.CAP,"Explicit Home did not apply its normal balance cap")
	check(not menu.visible and current_scene.session.get_field(4,0).value=="Navigation check","Slot or destination changed on return")
	chrome("home"); await shot("home")
	if not await go(current_scene.get_node("%Combat"),BATTLE): return
	var battle = current_scene; click(battle.plane.hits["storybt:"]); click(battle.plane.hits["battlestartbt:startx"])
	check(battle.plane.stage_frame==84 and not battle.plane.hosts.has("botnav"),"An active wave exposed navigation")
	Nav.open_tab(battle,"studio"); check(current_scene == battle and not has_meta(Nav.TRANSITION),"An active battle accepted an external tab action")
	battle.advance() # Prepare the wave before requesting its ordinary surrender/settlement.
	battle.confirm_exit(true); battle.advance(); battle.settle(); battle.enter_home()
	if not check(battle.plane.stage_frame==32,"Ordinary battle exit must restore the selector"): return
	if not await go(battle.plane.hits.get("botnav:minigamesbt"),Nav.HOME): return
	menu = current_scene.get_node("%GamePanel")
	var game: Button = current_scene.get_node("%Games").get_child(Nav.GAMES.keys().find("Memory Match"))
	if not await go(game,Nav.GAMES["Memory Match"][0]): return
	var memory = current_scene; click(memory.plane.hits["startgamebt:startx"])
	Nav.open_tab(memory,"options")
	check(memory.plane.phase == "play" and current_scene == memory and not has_meta(Nav.TRANSITION) and not memory.plane.pages.info.visible,"Active round bypassed its exit flow")


func fallback() -> void:
	var home = current_scene; refs = {"bundle":weakref(home.bundle),"store":weakref(home.store)}
	if not await go(home.get_node("%Minigames"),Nav.HOME,true): return
	var bar = home.get_node("%GamePanel").navigation
	check(not bar.drawn and bar.buttons.battle.disabled and bar.buttons.units.disabled and bar.buttons.gacha.disabled,"An unavailable mode was enabled")
	if not await go(bar.buttons.options,Nav.HOME,true): return
	check(home.get_node("%OptionsPanel").visible,"No-DLL Options")
	if not await go(home.options_navigation.buttons.studio,Nav.STUDIO): return
	var studio = current_scene
	if not check(not studio.operational and studio.session==null and studio.bundle==refs.bundle.get_ref() and studio.plane.hits.keys()==["back"],"No-DLL Studio must offer only Back"): return
	for point: Vector2 in [Vector2(136,19),Vector2(450,466)]:
		press(studio.plane.get_global_transform_with_canvas()*point)
		if not check(current_scene==studio,"No-DLL Studio intercepted the removed controls"): return
	Nav.open_tab(studio,"options")
	if not check(current_scene==studio and not has_meta(Nav.TRANSITION),"No-DLL Studio accepted a cross-tab shortcut"): return
	if not await studio_home("back"): return
	if not await go(current_scene.get_node("%Scenery"),Nav.STUDIO): return
	if not await studio_home(): return
	check(current_scene.session==null and current_scene.bundle==refs.bundle.get_ref() and current_scene.store==refs.store.get_ref(),"No-DLL Home lost context")


func run() -> void:
	if not check(isolated(),"Refusing a non-matrix profile"): quit(1); return
	var args := OS.get_cmdline_user_args(); var no_dll := "--without-dll" in args
	if "--language" in args: lang = args[args.find("--language")+1]
	Nav.load_native_if_present()
	if not check(lang in ["en","es"] and Nav.can_use(&"CharaEditorSession") != no_dll,"Wrong language or DLL lane"): quit(1); return
	var path := args[args.find("--external-bundle")+1] if "--external-bundle" in args else ""
	if not no_dll and not check(path.is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(path),"Specify --external-bundle for the integrated tour"): quit(1); return
	if DisplayServer.get_name() != "headless" and not no_dll:
		cap = OS.get_environment("MATRIX_CASE").path_join("cap"); DirAccess.make_dir_recursive_absolute(cap)
	set_meta(Nav.FROM_MENU,true); root.get_node("I18n").apply(lang)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene = home
	scene_changed.connect(func(): arrivals += 1); await settle()
	if no_dll: await fallback()
	else: await real(path)
	if not no_dll and cap != "": check(shots==8,"Incomplete set of eight physical-resolution captures")
	if current_scene != null: current_scene.free()
	# The global pointer effect borrows the bundle for ten 24-Hz frames after a real press.
	await create_timer(0.55).timeout; await settle()
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for key: String in refs: check(refs[key].get_ref()==null,"Retained after final scene: "+key)
	check(before==0 and after==0,"Orphan after navigation")
	print("BOTNAV failures=%d captures=%d orphans=%d->%d"%[failures,shots,before,after]); quit(int(failures>0))
