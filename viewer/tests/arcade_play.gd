extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Bundle = preload("res://common/bundle.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const GAMES := ["Lemo & Yuni Dance!","Mascot Whack!","Usagi vs. Neko","Memory Match"]
var failures := 0
var captures := ""
var from_home := false
var audio_overlap := false


func arrived(path: String) -> bool:
	var until := Time.get_ticks_msec()+5000
	while Time.get_ticks_msec() < until:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path: return true
	return check(false,"Did not reach "+path)


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	if not ok: failures += 1; push_error(label)
	return ok


func draw() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func click(c: Control) -> void:
	if not check(c != null and c.is_visible_in_tree(),"Hit not on stage"): return
	var pos := c.get_global_transform()*(c.size*0.55)
	var motion := InputEventMouseMotion.new(); motion.position = pos; motion.global_position = pos
	root.push_input(motion,true)
	if not check(root.gui_get_hovered_control() == c,"Pointer misses "+str(c.get_path())+" at "+str(pos)): return
	for pressed in [true,false]:
		var e := InputEventMouseButton.new(); e.position = pos; e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed; root.push_input(e,true)


func capture(ui: Control, name_: String) -> void:
	await draw()
	check(preload("res://tests/plane_tooltips.gd").check_visible(ui),name_+": interactive plane without tooltips")
	for type in ["Button","PanelContainer","ProgressBar"]:
		for c: Control in ui.find_children("*",type,true,false):
			check(not c.is_visible_in_tree(),name_+": fallback visible: "+str(c.get_path()))
	if not captures.is_empty() and DisplayServer.get_name() != "headless":
		var pixels := root.get_texture().get_image()
		check(pixels.get_size() == root.size,"Framebuffer dimensions")
		check(pixels.save_png(captures.path_join("%d-%s-%s.png" % [root.size.x,TranslationServer.get_locale(),name_])) == OK,"Private capture")


func play_inputs(ui, id: int) -> void:
	var count := 0
	var audio = root.get_node("ViewerAudio")
	audio_overlap = false
	for tick in 168:
		if ui.plane.phase != "play": break
		var target: Control
		match id:
			1:
				if ui.board.state == "response":
					var side := "left" if count%2 == 0 else "right"
					var key: Key = ui.KEYS[side][count%4]
					for down in [true,false]:
						var e := InputEventKey.new(); e.keycode = key; e.pressed = down; root.push_input(e,true)
					count += 1
			2:
				var key := "bunnybt%d" % (tick%14+1)
				for h: Dictionary in ui.session.snapshot().holes:
					if h.kind != "empty": key = "bunnybt%d" % h.id; break
				target = ui.plane.hits[key+":"+key]
			3:
				var key := "ladoreloadbt" if tick%25 == 24 else "ladoshootbt"
				target = ui.plane.hits[key+":"+key]
			4:
				for c in ui.card_hits:
					if c != null and c.is_visible_in_tree(): target = c; break
		if target != null and tick%3 == 0: click(target); count += 1
		ui._process(1.0/ui.tick_hz)
		if tick%2 == 0: await process_frame
		audio_overlap = audio_overlap or (audio.music.playing and audio.effects.any(func(player): return player.playing))
	check(count >= 2,"Repeated gameplay inputs: "+ui.plane.game)


func tour(bundle: Bundle, title: String, id: int) -> void:
	var ui
	if from_home:
		var card: Button = current_scene.get_node("%Games").get_child(Nav.GAMES.keys().find(title))
		click(card)
		if not await arrived(Nav.GAMES[title][0]): return
		ui = current_scene
	else:
		ui = load(Nav.GAMES[title][0]).instantiate(); ui.bundle = bundle
		root.add_child(ui); current_scene = ui
	if id != 3: ui.seed = 472
	print("Arcade enter ",title)
	if not check(ui.get_node_or_null("ArcadePlane") != null,title+": missing plane"): ui.free(); return
	var plane = ui.get_node("ArcadePlane"); var tag := str(plane.game)
	await capture(ui,tag+"-intro")
	click(plane.hits["hardbt:hardbt"]); check(ui.get_node("%Difficulty").selected == 1,"Hard by pointer")
	var toggle: Control = plane.hits["hardbt:hardbt"]
	for pressed in [true,false]:
		var touch := InputEventScreenTouch.new(); touch.index = 1; touch.pressed = pressed
		touch.position = toggle.get_global_transform()*(toggle.size*0.5); root.push_input(touch,true)
	check(ui.get_node("%Difficulty").selected == 0,"Easy by touch without a second emulated press")
	click(plane.hits["startgamebt:startx"]); ui.set_process(false)
	if not check(plane.phase == "play",title+": start by pointer"): ui.free(); return
	for i in ([58,95,57,116][id-1]): ui._process(1.0/ui.tick_hz)
	await capture(ui,tag+"-play")
	if from_home: await play_inputs(ui,id)
	var pause := "pausebt%d" % id
	if plane.phase == "play" and not ui.session.snapshot().finished:
		click(plane.hits[pause+":"+pause]); check(plane.dialog,"Open confirmation")
		click(plane.hits["gameconfirmx:nobt"]); check(not plane.dialog,"Dismiss confirmation")
		click(plane.hits[pause+":"+pause]); click(plane.hits["gameconfirmx:yesbt"])
	for i in 150:
		if plane.result_frame >= 44: break
		ui._process(1.0/ui.tick_hz)
		if from_home:
			await process_frame
			audio_overlap = audio_overlap or (ui.audio.music.playing and ui.audio.effects.any(func(player): return player.playing))
	if not check(plane.result_frame == 44,title+": results stop at 44"): ui.free(); return
	await capture(ui,tag+"-results")
	if not check(ui.session.call(&"snapshot").settled,"R37 settled"): ui.free(); return
	click(plane.hits["minigameover:retrybt"]); ui.set_process(false)
	check(plane.phase == "play" and not ui.session.call(&"snapshot").settled,"Retry by pointer")
	var ref := weakref(ui) as WeakRef
	if from_home:
		check(audio_overlap,"BGM and SFX played concurrently: "+tag)
		var again := "pausebt%d" % id
		click(plane.hits[again+":"+again]); click(plane.hits["gameconfirmx:yesbt"])
		for tick in 220:
			if plane.result_frame == 44: break
			ui._process(1.0/ui.tick_hz)
			if tick%4 == 0: await process_frame
		if not check(plane.result_frame == 44,"Retry reached results: "+tag): return
		click(plane.hits["minigameover:gamesbt"])
		if not await arrived(Nav.HOME): return
		await draw()
		check(current_scene.scene_file_path == Nav.HOME and current_scene.get_node("%GamePanel").visible,"Return to menu")
	else: ui.free(); await draw()
	check(ref.get_ref() == null,"Game released")


func run() -> void:
	var args := OS.get_cmdline_user_args(); var temp := DirAccess.create_temp("arcade-plane-")
	set_meta(Nav.FROM_MENU,true); Nav.load_native_if_present()
	Wallet.install(self,temp.get_current_dir())
	var native := Nav.can_use(&"CharaEngine"); var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if args.has("--external-bundle"):
		var i := args.find("--external-bundle"); var bundle := Bundle.new()
		if not check(native and i+1 < args.size() and bundle.open(args[i+1]),"External bundle: "+bundle.error): quit(1); return
		for flag: String in ["--size","--locale"]:
			i = args.find(flag)
			if i >= 0 and not check(i+1 < args.size() and args[i+1] in (["1180","1280","1394"] if flag == "--size" else ["en","es"]),"Unsupported selector: "+flag): quit(1); return
		if args.has("--capture-dir"):
			captures = args[args.find("--capture-dir")+1].replace("\\","/").simplify_path()
			var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
			if not check(not app.is_empty() and captures.begins_with(app+"/") and DirAccess.dir_exists_absolute(captures),"Isolated capture directory required"): quit(1); return
		from_home = args.has("--soak") or args.has("--play-through")
		if from_home:
			if not check(AudioServer.get_driver_name() == "WASAPI" and AudioServer.get_mix_rate() == 48000 and RenderingServer.get_current_rendering_method() == "gl_compatibility","Soak requires WASAPI at 48 kHz and OpenGL Compatibility"): quit(1); return
			var home = load(Nav.HOME).instantiate(); home.bundle = bundle
			root.add_child(home); current_scene = home; await draw()
			click(home.get_node("%Minigames")); await draw()
			var menu = home.get_node("%GamePanel")
			check(menu.hosts.navigation.is_visible_in_tree() and not menu.records[0].is_visible_in_tree() and menu.menu_back.text.is_empty(),"SWF Home receiver replaces the records panel and native back button")
		for resolution: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
			if args.has("--size") and args[args.find("--size")+1] != str(resolution.x): continue
			root.size = resolution
			for locale in ["en","es"]:
				if args.has("--locale") and args[args.find("--locale")+1] != locale: continue
				root.get_node("I18n").apply(locale)
				if from_home and not captures.is_empty():
					await draw(); check(root.get_texture().get_image().save_png(captures.path_join("%d-%s-menu.png" % [resolution.x,locale])) == OK,"Capture Mini Games menu")
				var previous := Vector2i.ZERO
				for lap in (2 if args.has("--soak") else 1):
					for n in GAMES.size():
						await tour(bundle,GAMES[n],n+1)
						if failures: quit(1); return
					if from_home:
						await create_timer(0.6).timeout; await draw()
						var used := Vector2i(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576)
						print("Soak: Home ",lap+1," RAM/VRAM MiB ",used)
						check(used.x > 0 and used.y > 0 and (lap == 0 or (used.x <= previous.x+8 and used.y <= previous.y+8)),"Unbounded memory after warm-up")
						previous = used
		if from_home: current_scene.free()
	else:
		check(native != args.has("--without-dll"),"Explicit DLL mode")
		for title: String in GAMES:
			var ui = load(Nav.GAMES[title][0]).instantiate(); ui.bundle.config_path = temp.get_current_dir().path_join("absent.json")
			root.add_child(ui); await draw()
			check(preload("res://tests/plane_tooltips.gd").check_visible(ui),title+": fallback without tooltips")
			check(ui.get_node_or_null("ArcadePlane") == null and ui.get_node("%Start").is_visible_in_tree() and ui.get_node("%Start").disabled != native,"Native fallback: "+title)
			ui.free()
	await draw()
	var final := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(baseline == 0 and final == 0,"Orphans %d -> %d" % [baseline,final]); print("Arcade plane: %d failures, %d -> %d" % [failures,baseline,final]); quit(1 if failures else 0)
