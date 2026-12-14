extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const N := 120
var render_start := 0
var render_ms := 0.0
var process_start := 0
var process_ms := 0.0


func _initialize() -> void: run.call_deferred()


func sample_screen(label: String) -> void:
	for i in 24: await process_frame
	var intervals := PackedFloat64Array()
	var process_sum := 0.0; var render_sum := 0.0; var calls := 0.0
	var previous := Time.get_ticks_usec()
	var start := previous
	while intervals.size() < N or previous-start < 4000000:
		await process_frame
		var now := Time.get_ticks_usec()
		intervals.append((now-previous)/1000.0); previous = now
		process_sum += process_ms
		render_sum += render_ms
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	intervals.sort()
	var n := intervals.size(); var mean := 0.0; var slow := 0.0; var tail := ceili(n*0.01)
	for ms in intervals: mean += ms/n
	for i in tail: slow += intervals[n-1-i]/tail
	var targets := {}; var active := 0
	for v: SubViewport in root.find_children("*","SubViewport",true,false):
		var mode := RenderingServer.viewport_get_update_mode(v.get_viewport_rid())
		if mode != SubViewport.UPDATE_DISABLED: active += 1
		targets[str(root.get_path_to(v))] = [v.size.x,v.size.y,v.size.x*v.size.y,v.render_target_update_mode,mode]
	print("BUDGET ",JSON.stringify({"scene":label,"width":root.size.x,"height":root.size.y,"mode":root.mode,
		"frames":n,"fps":1000/mean,"low":1000/slow,"mean":mean,"p95":intervals[ceili(n*0.95)-1],"calls":calls/n,
		"process_ms":process_sum/n,"render_wall_ms":render_sum/n,"armed":active,"targets":targets}))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--external-bundle" or DisplayServer.get_name() == "headless":
		push_error("Requires a graphical HD bundle run"); quit(1); return
	Nav.load_native_if_present(); set_meta(Nav.FROM_MENU,true)
	var temp := DirAccess.create_temp("angle-budget-"); Wallet.install(self,temp.get_current_dir())
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene = home
	home.select_folder(args[1],false)
	if not home.stage.nominal or home.bundle.scale_factor != 2:
		push_error("Requires the registered 2x stage"); home.free(); quit(1); return
	var bundle = home.bundle
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	process_frame.connect(func(): process_start = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func(): render_start = Time.get_ticks_usec(); process_ms = (render_start-process_start)/1000.0)
	RenderingServer.frame_post_draw.connect(func(): render_ms = (Time.get_ticks_usec()-render_start)/1000.0)
	await sample_screen("Home")
	home.open_editor(home.CUSTOMIZER,0,"",6); await scene_changed
	await sample_screen("28001"); current_scene.free()
	var game = load(Nav.GAMES["Memory Match"][0]).instantiate(); game.bundle = bundle
	root.add_child(game); current_scene = game
	if not game.swf_play: push_error("Missing arcade plane"); game.free(); quit(1); return
	game.plane.start()
	for i in 116: game._process(1.0/game.tick_hz)
	await sample_screen("Memory Match")
	if game.plane.phase != "play": push_error("Not in active play"); game.free(); quit(1); return
	game.free()
	var combat = load(Nav.GAMES.Battle[0]).instantiate(); combat.bundle = bundle
	root.add_child(combat); current_scene = combat
	combat.select_stage(); combat.start_attempt(false)
	await sample_screen("Battle")
	var played: bool = combat.plane != null and combat.board.phase == "fighting"
	combat.free(); await process_frame; await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("Budget: battle=",played," orphans ",orphans," -> ",after)
	quit(0 if played and orphans == 0 and after == 0 else 1)
