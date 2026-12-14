extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
var failures := 0
var captures := ""
var probe := false
var refs: Array[WeakRef] = []


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures += 1; push_error(message)
	return ok


func settle() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func click(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point; event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down
		root.push_input(event,true)


func press(studio, address: String) -> bool:
	var bounds: Rect2 = studio.plane.hits.get(address,Rect2())
	if not check(bounds.has_area(),"Missing receiver: " + address): return false
	click(studio.plane.get_global_transform_with_canvas()*bounds.get_center())
	return true


func returns_original(studio) -> bool:
	# Keep temporary strong references out of a suspended test coroutine.
	return studio.bundle == refs[1].get_ref() and studio.session == refs[2].get_ref()


func chrome(node: Node) -> void:
	if node is SubViewport: return # Offscreen SWF text is part of its clip.
	if node is Control and node.is_visible_in_tree():
		check(node.tooltip_text.is_empty(),"Tooltip: "+str(node.get_path()))
		if node is Button: check(node.flat and node.text.is_empty() and node.get_theme_stylebox("focus") is StyleBoxEmpty,"Native button: "+str(node.get_path()))
		var authored := node is Label and node.get_parent().get_parent() is TextLeaf
		if not authored and not node.is_in_group(&"editor_inline_field"):
			check(not (node is Panel or node is PanelContainer or node is Label or node is Range or node is TabBar),"Native chrome: "+str(node.get_path()))
	for child in node.get_children(): chrome(child)


func snap(studio, label: String) -> void:
	if captures.is_empty(): return
	await settle()
	chrome(studio)
	var image := root.get_texture().get_image()
	var path := captures.path_join("%s-%dx%d-%s.png"%[TranslationServer.get_locale(),root.size.x,root.size.y,label])
	check(image != null and image.get_size() == root.size and image.save_png(path) == OK,"Capture "+path)


func populate(studio) -> void:
	for kind: String in ["actor","pet","object"]:
		for n in range(1,7 if kind == "actor" else 4):
			var e := {"on":true,"step":19 if kind == "actor" else 18,"x":105+n*93 if kind == "actor" else 100+n*160,"y":310+22*(n%2) if kind == "actor" else (410 if kind == "pet" else 465)}
			if kind == "actor" and n in [1,4]: e.chat = "QA %d"%n
			check(studio.state.set_entity(kind,n,e).is_empty(),"Populate %s/%d"%[kind,n])
	studio.paint()


func sample(studio, resolution: Vector2i, mode: Window.Mode) -> bool:
	root.mode = mode
	if mode == Window.MODE_WINDOWED: root.size = resolution
	await settle()
	if not check(root.size == resolution and root.mode == mode,"Studio benchmark requires %s in window mode %d"%[resolution,mode]): return false
	for i in 60: await process_frame
	var times := PackedFloat64Array()
	var draws := 0
	var start := Time.get_ticks_usec(); var last := start
	var ram0 := OS.get_static_memory_usage(); var vram0 := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	while times.size() < 120 or last-start < 6000000:
		await process_frame
		var now := Time.get_ticks_usec(); times.append(float(now-last)); last = now
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	if not check(is_instance_valid(studio) and current_scene == studio,"Studio changed during benchmark; discarding sample"): return false
	if not check(root.size == resolution and root.mode == mode,"Window changed during benchmark; discarding sample"): return false
	times.sort(); var slow := 0.0; var tail := ceili(times.size()*0.01)
	for i in tail: slow += times[times.size()-1-i]/tail
	var targets := []
	for vp: SubViewport in studio.find_children("*","SubViewport",true,false):
		targets.append([str(studio.get_path_to(vp)),vp.size.x,vp.size.y,RenderingServer.viewport_get_update_mode(vp.get_viewport_rid())])
	print("STUDIO_BUDGET ",JSON.stringify({"resolution":str(root.size),"mode":root.mode,"frames":times.size(),"fps":times.size()*1000000.0/(last-start),"low":1000000.0/slow,"draw_calls":float(draws)/times.size(),"targets":targets,"static_bytes":[ram0,OS.get_static_memory_usage()],"video_bytes":[vram0,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)]}))
	return true


func window_close(studio, bundle_path: String) -> void:
	var marker := "user://studio-close.json"
	var command := PackedStringArray(["--path",ProjectSettings.globalize_path("res://"),"--audio-driver","Dummy"])
	if DisplayServer.get_name() == "headless": command.append("--headless")
	else: command.append_array(["--rendering-method","gl_compatibility"])
	command.append_array(["--script",get_script().resource_path,"--quit-after","500","--","--external-bundle",bundle_path,"--close-writer"])
	var output := []
	var code := OS.execute(OS.get_executable_path(),command,output,true)
	check(code == 0 and not str(output).contains("ERROR:"),"Close writer failed: "+str(output))
	check(FileAccess.file_exists(marker),"No completion marker from close writer")
	if not FileAccess.file_exists(marker): return
	var path := FileAccess.get_file_as_string(marker)
	var reopened := preload("res://studio/studio_state.gd").new(); reopened.path = path
	check(reopened.bind(studio.session,studio.bundle).is_empty() and reopened.narrator.message == "Close QA", "Close flush is durable in another process")


func check_phases(studio) -> void:
	populate(studio); studio.set_process(false)
	var row = studio.stage.rows[0]; var actor = row.actor
	for i in 106:
		var ticks := 3 if i%11 == 0 else 1
		check(actor.advance(studio.stage.art,row.body,ticks).is_empty(),"Advance Studio playback")
		var reference: Dictionary = actor.playback.compose_character(0)
		if not check(reference.ok,"Compose native reference"): return
		var expected: Array = reference.draw_list.items.filter(func(c): return c.color_transform.multipliers[3] != 0 or c.color_transform.offsets[3] != 0)
		for j in expected.size(): expected[j].z = j
		if not check(expected == row.body.view.batch.items and reference.draw_list.masks == row.body.view.batch.masks,"Cached pose differs from native clock at tick %d"%actor.tick): return
	check(not actor.phases.is_empty(),"Exercise the bounded phase cache")


func compare_placement(studio) -> void:
	var row = studio.stage.rows[2]; var actor = row.actor
	var playback: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(playback.load_timelines("actor",studio.stage.art.trees.actor.path).ok,"Load independent reference")
	var payload: Dictionary = actor.playback.export_save_payload()
	check(payload.ok and playback.import_save_payload(payload.payload).ok,"Copy canonical pose to reference")
	playback.set_meta(actor.Entities.META,actor.playback.get_meta(actor.Entities.META))
	var facing := 2 if studio.selection().flip else 1
	check(playback.set_fields(0,{"editorFacing":facing,"figureRotation":studio.selection().rotation,"equippedPetSlot":actor.pet_slot}).ok,"Reference placement")
	var native: Dictionary = actor.Entities.compose(playback)
	if not check(native.ok,"Compose reference placement"): return
	var expected: Array = native.draw_list.items.filter(func(c):return c.color_transform.multipliers[3] != 0 or c.color_transform.offsets[3] != 0)
	var cursor := 0
	var undo_editor := Transform2D(0,Vector2(-1 if facing==2 else 1,1)/1.1,0,Vector2(0,-425.0/1.1))
	for layer in row.get_children():
		if layer == row.chat or not layer.visible or layer.view == null: continue
		for cmd: Dictionary in layer.view.batch.items:
			if not check(cursor < expected.size() and cmd.symbol_id == expected[cursor].symbol_id,"Retain native branch Z at %d (%s, expected %s, got %s)"%[cursor,layer.name,expected[cursor].symbol_id if cursor<expected.size() else -1,cmd.symbol_id]): return
			var want: Transform2D = undo_editor*row.actor.Art.Bundle.placement_matrix(expected[cursor]); var got: Transform2D = layer.transform*row.actor.Art.Bundle.placement_matrix(cmd)
			if not check(want.origin.distance_to(got.origin)<0.02 and want.x.distance_to(got.x)<0.001 and want.y.distance_to(got.y)<0.001,"Native leaf placement %s at depth %d facing %d (%s): %s vs %s"%[cmd.symbol_id,actor.fields.equippedPetDepthMode,facing,layer.name,want,got]): return
			cursor += 1
	check(cursor == expected.size(),"Compare all equipped pet and emote leaves")


func exercise(studio) -> void:
	if not check(studio.operational,"Studio not active: "+studio.status): return
	var state = studio.state
	press(studio,"actor_slots:slotbt3"); check(studio.slot == 3 and state.get_entity("actor",3).on,"Slot click selects and adds")
	var initial_pose = studio.stage.rows[2].body.view.batch
	var initial_sprite: Sprite2D = studio.stage.rows[2].body.view.sprites[0]
	var initial_material := initial_sprite.material
	press(studio,"actor_tools:flipbt"); check(state.get_entity("actor",3).flip,"Mirror")
	press(studio,"actor_tools:movebt"); press(studio,"move:rotupbt"); press(studio,"move:scaleupbt"); press(studio,"move:closebt")
	var sprite: Sprite2D = studio.stage.rows[2].body.view.sprites[0]
	studio.ground(Vector2(323,247)); studio.drag(Vector2(330,250)); studio.release_drag()
	check(sprite == studio.stage.rows[2].body.view.sprites[0],"Dragging reuses the actor sprite")
	check(initial_pose == studio.stage.rows[2].body.view.batch and sprite == initial_sprite and sprite.material == initial_material,"Flip, scale, rotate and drag retain the actor DrawList, sprite and ink")
	var e: Dictionary = state.get_entity("actor",3)
	check(e.step == 2 and Vector2(e.x,e.y) == Vector2(330,280),"Drag plus scale compensation: "+str(e))
	press(studio,"actor_tools:movebt"); press(studio,"actor_tools:posebt")
	check(studio.move_open and studio.plane.hosts.move.visible and studio.plane.hosts.pose.visible,"Move and pose can coexist")
	var expected_pose: int = (studio.page-1)*12+2
	press(studio,"pose:posesx.posebt2"); check(studio.session.get_field(2,16).value == expected_pose,"Pose bank writes the selected actor")
	press(studio,"pose:closebt"); press(studio,"move:closebt")
	press(studio,"actor_tools:facebt"); press(studio,"face:faceprebt3"); press(studio,"face:closebt")
	check(studio.session.get_field(2,203).value == 3,"Face selection does not replace the actor")
	press(studio,"actor_tools:chatbt"); press(studio,"chat:typex")
	var input = studio.plane.get_node_or_null("InlineField")
	if check(input != null,"Inline chat box"):
		input.input.text = "Local QA"; studio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(state.get_entity("actor",3).chat == "Local QA" and FileAccess.file_exists(state.path),"Pause commits text before disk flush")
	await settle()
	press(studio,"chat:closebt")
	for k: String in ["pet","object"]:
		press(studio,"scene_tools:"+k+"sbt"); press(studio,k+"s:"+k+"bt2")
		press(studio,k+"s:rotupbt"); check(studio.kind == k and state.get_entity(k,2).rotation == 5,"Independent "+k)
		var node = studio.stage.rows[11 if k == "pet" else 31]
		studio.dragging = true; studio.drag(Vector2(417,240)); studio.release_drag()
		check(node.position == Vector2(417,240) and node.get_index() < studio.stage.rows[2].get_index(),"Depth follows Y: "+k)
		studio.dragging = true; studio.drag(Vector2(417,350)); studio.release_drag()
		check(node.get_index() > studio.stage.rows[2].get_index(),"Depth reverses: "+k)
		press(studio,k+"s:removebt"); check(not state.get_entity(k,2).on,"Remove "+k); press(studio,k+"s:closebt")
	press(studio,"scene_tools:narratorbt"); press(studio,"narrator:alwaysbt"); press(studio,"narrator:topbt")
	press(studio,"narrator:chatbt"); press(studio,"narrator:starttype.typex")
	var narrator_input = studio.plane.get_node_or_null("InlineField")
	if check(narrator_input != null,"Narrator inline editor"):
		narrator_input.input.text = "QA narrator"; studio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(state.narrator.message == "QA narrator" and studio.stage.narrator.position.y == 131,"Independent narrator anchor and text: %s at %s"%[state.narrator.message,studio.stage.narrator.position])
	press(studio,"narrator:starttype.donebt"); press(studio,"narrator:offbt"); press(studio,"narrator:closebt")
	press(studio,"scene_tools:bgbt")
	var home_bg: int = studio.session.get_scene_state().background
	if check(studio.picker != null,"Shared selector on Studio plane"):
		var bg = studio.picker.buttons.get("bgbt2")
		if check(bg != null,"Background receiver"): click(bg.get_global_rect().get_center())
		check(state.background.id == 2 and studio.session.get_scene_state().background == home_bg,"Scene background never overwrites Home")
		studio.picker.choose_scene(1); studio.picker.close()
	press(studio,"scene_tools:presetsbt")
	for n in range(1,16):
		check(state.set_entity("actor",3,{"x":n*7}).is_empty(),"Edit before saving")
		press(studio,"scene_slots:savebt%d"%n)
	press(studio,"scene_slots:loadscenebt")
	for n in range(1,16):
		press(studio,"scene_slots:savebt%d"%n)
		check(state.get_entity("actor",3).x == n*7,"Restore memory %d"%n)
	press(studio,"scene_slots:closebt"); press(studio,"scene_tools:viewbt")
	check(studio.clean and studio.plane.hits.keys() == ["restore_ui"],"Only fullstudiobt receives input")
	click(studio.plane.get_global_transform_with_canvas()*Vector2(47,31))
	check(not studio.clean and current_scene == studio,"Restore without Home click-through")
	check(root.get_node("ViewerPointer").plane.get_child_count() == 0,"Map 34 suppresses the global Home click FX")
	chrome(studio)
	if "--check-phases" in OS.get_cmdline_user_args():
		studio.kind = "actor"; studio.slot = 3
		for depth in [1,2]:
			check(studio.session.set_fields(2,{"emoteId":2,"equippedPetSlot":2,"equippedPetDepthMode":depth}).ok,"Set split branches")
			studio.paint(); compare_placement(studio)
		await check_phases(studio)
	if captures.is_empty() and not probe:
		await settle(); return
	for language: String in (["en","es"] if not captures.is_empty() else ["en"]):
		root.get_node("I18n").choose(language)
		var sizes := [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)] if not captures.is_empty() else [Vector2i(1280,720)]
		if "--hd-captures" in OS.get_cmdline_user_args(): sizes = [Vector2i(1280,720),Vector2i(1920,1080)]
		for resolution: Vector2i in sizes:
			root.mode = Window.MODE_FULLSCREEN if resolution.x == 1920 else Window.MODE_WINDOWED
			root.size = resolution; await settle()
			for k: String in ["actor","pet","object"]:
				for n in range(1,1+int({"actor":10,"pet":20,"object":30}[k])): check(state.set_entity(k,n,{"on":false}).is_empty(),"Hide QA entity")
			studio.kind = ""; studio.slot = 0; studio.open_panel(""); await snap(studio,"empty")
			populate(studio); await snap(studio,"ensemble")
			studio.open_panel("scene_slots"); await snap(studio,"memories"); studio.open_panel("")
			studio.open_picker(); await snap(studio,"backdrop"); studio.picker.close()
			studio.set_clean(true); await snap(studio,"clean"); studio.set_clean(false)
	if probe:
		var was_disabled := root.gui_disable_input
		root.gui_disable_input = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
		if await sample(studio,Vector2i(1280,720),Window.MODE_WINDOWED):
			await sample(studio,Vector2i(1920,1080),Window.MODE_FULLSCREEN)
		root.gui_disable_input = was_disabled


func run() -> void:
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await cycle()
	await settle()
	if current_scene != null:
		check(failures > 0,"Studio QA left a scene active: "+current_scene.scene_file_path)
		current_scene.free()
		await settle()
	for ref: WeakRef in refs: check(ref.get_ref() == null,"Retained after exit: "+str(ref.get_ref()))
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Studio orphan count")
	print("Studio plane: %d failure(s), %d -> %d orphans"%[failures,before,after]); quit(1 if failures else 0)


func cycle() -> void:
	var args := OS.get_cmdline_user_args()
	var sandbox := OS.get_environment("STUDIO_QA_ROOT")
	var userdir := OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var expected := sandbox.replace("\\","/").simplify_path().trim_suffix("/").to_lower()
	if not sandbox.is_absolute_path() or not userdir.begins_with(expected+"/") or not FileAccess.file_exists(sandbox.path_join(".studio-qa")):
		check(false,"Studio QA requires a marked temporary APPDATA (STUDIO_QA_ROOT)"); return
	Nav.load_native_if_present()
	if "--without-dll" in args:
		check(not Nav.can_use(&"CharaEngine"),"Expected a no-DLL copy")
		var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene = home
		refs.assign([weakref(home),weakref(home.bundle),weakref(home.store)])
		home.get_node("%Scenery").pressed.emit(); await scene_changed
		var fallback = current_scene
		refs.append(weakref(fallback)); refs.append(weakref(fallback.plane))
		if not check(not fallback.operational and fallback.status == tr("Studio is unavailable.") and fallback.plane.hits.keys()==["back"],"No-DLL Studio has only Back"): return
		if not press(fallback,"back"): return
		await scene_changed
		check(current_scene.scene_file_path == Nav.HOME,"Fallback returns Home"); current_scene.free()
	else:
		if args.size() < 2 or args[0] != "--external-bundle": check(false,"Expected --external-bundle PATH"); return
		if "--captures" in args: captures = args[args.find("--captures")+1]
		if not captures.is_empty() and (not captures.is_absolute_path() or not captures.replace("\\","/").simplify_path().to_lower().begins_with(expected+"/") or not DirAccess.dir_exists_absolute(captures)):
			check(false,"Capture directory must be inside the temporary QA root"); return
		probe = "--budget" in args
		if (probe or not captures.is_empty()) and DisplayServer.get_name() == "headless": check(false,"Graphical run required"); return
		var temp := DirAccess.create_temp("studio-plane-"); Wallet.install(self,temp.get_current_dir()); set_meta(Nav.FROM_MENU,true)
		var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene = home
		home.select_folder(args[1],false)
		if not check(home.bundle.folder == args[1] and home.stage.nominal,"Rejected HD bundle: "+home.get_node("%BundleStatus").text): home.free(); quit(1); return
		refs.assign([weakref(home),weakref(home.bundle),weakref(home.session)])
		home.get_node("%Scenery").pressed.emit(); await scene_changed
		var studio = current_scene; refs.append(weakref(studio))
		check(refs[0].get_ref() == null and returns_original(studio),"No reload or replacement on entry")
		if "--close-writer" in args:
			if not check(studio.operational and studio.state.set_narrator({"message":"Close QA"}).is_empty(),"Pending Studio change"): quit(1); return
			check(preload("res://common/local_store.gd").write_text("user://studio-close.json",studio.state.path).is_empty(),"Write fixture marker")
			root.close_requested.emit(); return
		if studio.bundle.modules.has("studio"):
			await exercise(studio)
			if failures: return
			if not check(is_instance_valid(studio) and current_scene == studio,"Studio exited before the return to Home"): return
			if "--check-close" in args: window_close(studio,args[1])
		else: check(not studio.operational and not studio.status.is_empty(),"Legacy bundle fallback")
		if not press(studio,"scene_tools:homebt" if studio.operational else "back"): return
		await scene_changed
		check(current_scene.scene_file_path == Nav.HOME and returns_original(current_scene),"Home receives original bundle and session")
		current_scene.free()
