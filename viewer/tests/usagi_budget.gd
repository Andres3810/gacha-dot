extends SceneTree

const Usagi = preload("res://minigames/usagi_vs_neko.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const PULSES := 320
var targets := {}
var sprite_count := 0
var materials := {}
var repaints := 0


func _initialize() -> void: run.call_deferred()


func added(node: Node) -> void:
	if node is SubViewport: targets[node] = true
	if node is Sprite2D:
		sprite_count += 1
		if node.material != null: materials[node.material.get_instance_id()] = true


func removed(node: Node) -> void:
	if node is SubViewport: targets.erase(node)


func count_updates() -> void:
	for vp: SubViewport in targets:
		if RenderingServer.viewport_get_update_mode(vp.get_viewport_rid()) == SubViewport.UPDATE_ONCE: repaints += 1


func bench(game: Usagi) -> bool:
	game.begin(game.session.call(&"start", "easy", "MEDIUM", 472)); game.set_process(false)
	game._process(57.25/game.tick_hz)
	for i in 60: await process_frame
	var expected := Vector2i(1920,1080) if root.mode == Window.MODE_FULLSCREEN else Vector2i(1280,720)
	if root.size != expected or not game.board.play_enabled: return false
	for vp in game.find_children("*","SubViewport",true,false): targets[vp] = true
	node_added.connect(added); node_removed.connect(removed); RenderingServer.frame_pre_draw.connect(count_updates)
	var start := Time.get_ticks_usec(); var last := start; var pulses := 0; var calls := 0.0
	var samples := PackedFloat64Array(); var moving := 0; var running := 0; var shots := 0
	while pulses < PULSES:
		await process_frame
		var now := Time.get_ticks_usec(); samples.append((now-last)/1000.0); last = now
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		if pulses < floori((now-start)*game.tick_hz/1000000.0):
			if pulses%24 == 0: game.send("key_right" if pulses%48 == 0 else "key_left")
			if pulses%9 == 0:
				var ammo: int = game.board.ammo; game.send("fire"); shots += int(game.board.ammo < ammo)
			var x: float = game.board.ground_x; game._process(1.0/game.tick_hz)
			moving += int(game.board.ground_x != x); running += int(game.board.runners.any(func(r): return r.visible))
			pulses += 1
	await RenderingServer.frame_post_draw
	RenderingServer.frame_pre_draw.disconnect(count_updates); node_added.disconnect(added); node_removed.disconnect(removed)
	var seconds := (last-start)/1000000.0; var n := samples.size(); samples.sort(); var tail := ceili(n*0.01); var slow := 0.0
	for i in tail: slow += samples[n-1-i]/tail
	print("USAGI_BUDGET ",JSON.stringify({"size":str(root.size),"mode":root.mode,"pulses":pulses,"moving":moving,"running":running,"shots":shots,"frames":n,"fps":n/seconds,"low":1000/slow,"mean":seconds*1000/n,"p95":samples[ceili(n*0.95)-1],"targets":targets.size(),"updates_s":repaints/seconds,"calls":calls/n,"vram_mib":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0,"sprites":sprite_count,"materials":materials.size()}))
	targets.clear()
	return moving > 0 and running > 0 and shots > 0 and not game.board.finished and root.size == expected


func capture_play(game: Usagi, path: String) -> bool:
	var words := PackedInt64Array(); words.resize(40)
	for i in 3: words[30+i] = -0x5380000000000000
	game.begin(game.session.call(&"start_with_tape","easy","MEDIUM",472,words)); game.set_process(false)
	game._process(57.25/game.tick_hz)
	if not game.board.play_enabled or not game.plane.host("lado1").visible: return false
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(path)==OK


func run() -> void:
	var args := OS.get_cmdline_user_args(); var folder := OS.get_environment("STUDIO_QA_ROOT")
	if args.size()<2 or args[0]!="--external-bundle" or DisplayServer.get_name()=="headless" or not FileAccess.file_exists(folder.path_join(".studio-qa")) or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(folder.replace("\\","/").to_lower()+"/"):
		push_error("Requires graphical run in marked temporary APPDATA"); quit(1); return
	Usagi.Navigation.load_native_if_present(); Wallet.install(self,folder)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); var bundle := Usagi.Bundle.new()
	if not bundle.read_modules(args[1],null,"minigames") or bundle.scale_factor != 2 or bundle.source_hash != Usagi.Bundle.FontBank.SOURCE: push_error("Requires audited HD bundle: "+bundle.error); quit(1); return
	root.mode = Window.MODE_FULLSCREEN if "--full" in args else Window.MODE_WINDOWED
	root.get_node("I18n").choose("es" if "--es" in args else "en")
	root.gui_disable_input = true; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	var game: Usagi = load("res://minigames/usagi_vs_neko.tscn").instantiate(); game.bundle = bundle; root.add_child(game); game.set_process_input(false)
	var ok := game.plane != null and await bench(game)
	if ok and "--captures" in args:
		var i := args.find("--captures")+1
		var dest := args[i].replace("\\","/").simplify_path() if i < args.size() else ""
		ok = dest.to_lower().begins_with(folder.replace("\\","/").to_lower()+"/") and DirAccess.dir_exists_absolute(dest)
		if ok:
			var path := dest.path_join("%s-%dx%d-usagi.png"%[TranslationServer.get_locale(),root.size.x,root.size.y]); ok = await capture_play(game,path)
		if not ok: push_error("Invalid capture destination or framebuffer write failure")
	game.free(); await process_frame; await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); print("Usagi benchmark: ",before," -> ",after," orphans")
	quit(0 if ok and before == 0 and after == 0 else 1)
