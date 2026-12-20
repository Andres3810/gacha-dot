extends SceneTree

const Combat = preload("res://combat/combat.gd")
const SCENE = preload("res://combat/combat.tscn")
const CombatPlane = preload("res://combat/combat_plane.gd")
const PULSES := 500
var failures := 0
var allocations := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	if not ok: failures += 1; push_error(detail)
	return ok


func allocated(n: Node) -> void:
	if n is Sprite2D or n is SubViewport: allocations += 1


func sample(ui: Combat) -> Array:
	var p: CombatPlane = ui.plane
	var bindings := 0; var textures := 0
	for group: Dictionary in p.skin.scale_bindings.values():
		for bars: Array in group.values(): bindings += bars.size()
	for index in ui.bundle.indices.values(): textures += index.textures.size()
	return [get_node_count(),int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		root.find_children("*","SubViewport",true,false).size(),int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),p.hosts.size(),p.hits.size(),p.states.size(),
		p.skin.views.size(),p.skin.engines.size(),p.skin.requests.size(),p.skin.frames.size(),bindings,textures,ui.lines.size(),ui.action_events.size()]


func trial(ui: Combat, catalog: Array) -> Dictionary:
	ui.new_demo()
	if not check(ui.accept(ui.session.initialize("legacy",ui.Demo.image(),catalog,472,null)),"Seeded soak initialization"): return {}
	ui.select_stage(); ui.start_attempt(false)
	var timings := []; var windows := []; var impacts := 0; var heals := 0; var wave := 0
	allocations = 0; node_added.connect(allocated)
	for pulse in range(1,PULSES+1):
		var start := Time.get_ticks_usec()
		if ui.board.phase == "results": ui.start_attempt(true)
		if ui.next_event == "dispatch" and not ui.allies[1].disabled: ui.aux_step("select",2)
		if pulse == 65: ui.aux_step("settings",{"auto":true,"fast":true,"repeat":false})
		var event := ui.next_event; var caster: Variant = ui.board.battle.pending
		ui.presentation_tick()
		if event == "effect" and ui.next_event != event and caster != null and catalog[ui.board.battle.allies[caster-1].id-1].active == 21: heals += 1
		if event == "basic_impact" and ui.next_event != event: impacts += 1
		wave = maxi(wave,ui.board.battle.wave)
		await process_frame
		if pulse > 100: timings.append((Time.get_ticks_usec()-start)/1000.0)
		if pulse % 100 == 0:
			var row := sample(ui); windows.append(row)
			check(row[1] == 0 and row[14] <= 24,"Orphan or unbounded event log at %d: %s" % [pulse,row])
	node_added.disconnect(allocated)
	timings.sort()
	var mean: float = timings.reduce(func(a,b): return a+b,0.0)/timings.size()
	check(impacts >= 3 and heals >= 1 and wave >= 2,"Missing sustained attacks/heal/wave: %s" % [[impacts,heals,wave]])
	return {"windows":windows,"mean":mean,"p95":timings[ceili(timings.size()*0.95)-1],"added":allocations,"impacts":impacts,"heals":heals}


func run() -> void:
	var args := OS.get_cmdline_user_args(); var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if not check(args.size() == 2 and args[0] == "--external-bundle","Pass --external-bundle with a read-only 1x combat bundle"): quit(1); return
	root.size = Vector2i(1394,768)
	Combat.Navigation.load_native_if_present()
	var temp := DirAccess.create_temp("combat-soak-"); preload("res://tests/economy_fixture.gd").install(self,temp.get_current_dir())
	var b := Combat.Bundle.new()
	if not check(b.open_combat(args[1]),b.error): quit(1); return
	var ui: Combat = SCENE.instantiate(); ui.bundle = b; root.add_child(ui)
	if not check(ui.session != null and ui.plane != null,"Real combat plane and debug DLL required"): ui.free(); quit(1); return
	var p: CombatPlane = ui.plane; p.set_process(false)
	var catalog: Array = b.combat_data.units.duplicate(true); catalog[11].active = 21
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	var early := await trial(ui,catalog); var late := await trial(ui,catalog)
	if not early.is_empty() and not late.is_empty():
		print("Soak 2 x %d: %s -> %s" % [PULSES,early,late])
		for i in early.windows.size():
			var a: Array = early.windows[i]; var z: Array = late.windows[i]
			check(absi(z[0]-a[0]) <= 3 and z[2] == a[2] and z[3] <= a[3]+96,"Live-object growth at matching phase: %s -> %s" % [a,z])
			check(z[4] <= a[4]+4 and z.slice(5,13) == a.slice(5,13),"Draw calls or active cache growth: %s -> %s" % [a,z])
		check(late.windows.back()[13] == early.windows.back()[13],"Textures grew on identical replay")
		check(late.windows.back()[3] <= early.windows.back()[3]+4,"Live objects grew after the texture cache was warm")
		check(early.added < 5*PULSES and late.added < 5*PULSES,"Recreated the party for cooldown ticks")
		check(late.mean < early.mean*1.45+2 and late.p95 < early.p95*1.5+4,"Progressive frame degradation on replay")
	ui.new_demo(); ui.select_stage(); ui.start_attempt(false)
	p._process(12.25 * p.PULSE)
	check(ui.action_ticks == 22 and is_equal_approx(p.clock,9.25*p.PULSE),"Frame budget failed to retain nine owed pulses")
	var party: Control = p.host("battleui"); var view = p.skin.views[party]
	var request: Array = p.skin.requests[party]; var styles: Dictionary = request[6].duplicate(true)
	var batch = view.batch; var bar := "uni1.hpbar.hpx"
	var slots: Array = p.skin.scale_bindings[party][bar]
	if check(not slots.is_empty(),"Missing HP recipient"):
		var sprite: Sprite2D = view.sprites[slots[0][0]]; var full := sprite.transform.x.length()
		styles[bar].scale_x *= 0.5
		p.skin.screen_layer(party,request[1],request[3],request[4],request[5],request[0],0,styles)
		check(full > 0 and view.batch == batch and view.sprites[slots[0][0]] == sprite and is_equal_approx(sprite.transform.x.length(),full*0.5),"Bar change rebuilt or misregistered an existing leaf")
		styles = styles.duplicate(true); styles["uni1.skillx.cdx"].scale_x = 0.4
		p.skin.screen_layer(party,request[1],request[3],request[4],request[5],request[0],0,styles)
		check(view.batch == batch,"Cooldown change recomposed the entire party")
	for i in 4: p._process(0)
	check(ui.action_ticks == 13 and p.clock < p.PULSE,"Lost or duplicated logical time while draining debt")
	ui.free(); await process_frame; await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Soak leaked orphans"); print("Combat soak: %d failures, %d -> %d" % [failures,before,after]); quit(1 if failures else 0)
