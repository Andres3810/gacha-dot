extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Bundle = preload("res://common/bundle.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const SCENE = preload("res://combat/combat.tscn")
var failures := 0
var captures := ""


func _initialize() -> void: run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	if not ok: failures += 1; push_error(detail)
	return ok


func draw() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func click(p, key: String, child := "") -> bool:
	var hit: Control
	for address: String in p.hits:
		if address.get_slice(":",0) != key or (child != "" and address.get_slice(":",1) != child): continue
		var candidate: Control = p.hits[address]
		if candidate.is_visible_in_tree(): hit = candidate; break
	if not check(hit != null,"Missing hit: %s:%s (stage %d)" % [key,child,p.stage_frame]): return false
	var point := hit.get_global_transform_with_canvas()*(hit.size*0.5)
	var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point; root.push_input(motion,true)
	if not check(root.gui_get_hovered_control() == hit,"Hit blocked: %s:%s at %s by %s" % [key,child,point,root.gui_get_hovered_control()]): return false
	for pressed in [true,false]:
		var event := InputEventMouseButton.new(); event.button_index = MOUSE_BUTTON_LEFT; event.pressed = pressed
		event.position = point; event.global_position = point; root.push_input(event,true)
	return true


func click_battle_switches(ui) -> bool:
	var p = ui.plane
	if not check(p.stage_frame == 84 and not ui.board.profile.settings.auto and not ui.board.profile.settings.fast,"Expected manual battle at 1x"): return false
	for step: Array in [["autobt",true,false],["speedbt",true,true],["autobt",false,true],["speedbt",false,false]]:
		if not click(p,"batui",step[0]): return false
		var settings: Dictionary = ui.board.profile.settings
		if not check(settings.auto == step[1] and settings.fast == step[2] and not settings.repeat,
				"%s: expected auto=%s, fast=%s, repeat=false; got %s" % [step[0],step[1],step[2],settings]): return false
	return true


func capture(ui, label: String) -> void:
	# Let click flashes finish before measuring the stable framebuffer; the battle clock is paused.
	for i in 120:
		if root.get_node("ViewerPointer").plane.get_child_count() == 0: break
		await create_timer(0.01).timeout
	check(root.get_node("ViewerPointer").plane.get_child_count() == 0,"Pointer flash did not finish")
	await draw()
	preload("res://tests/combat_geometry.gd").new().verify(ui,label,check)
	for type in ["PanelContainer","Button","ProgressBar"]:
		for node in ui.find_children("*",type,true,false): check(not node.is_visible_in_tree(),label+": "+str(node.get_path()))
	for hit: Control in ui.plane.hits.values(): check(hit.tooltip_text == "",label+": tooltip")
	if DisplayServer.get_name() == "headless": return
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size,"Wrong framebuffer extent")
	if label in ["victory","defeat"]: await result_pixels(ui.plane,image)
	if not captures.is_empty(): check(image.save_png(captures.path_join("%d-%s-%s.png" % [root.size.x,TranslationServer.get_locale(),label])) == OK,"Capture failed")


func rgb_delta(a: Color, b: Color) -> int:
	return maxi(absi(a.r8-b.r8),maxi(absi(a.g8-b.g8),absi(a.b8-b.b8)))


func changed_ink(image: Image, underneath: Image, box: Rect2i) -> int:
	var changed := 0
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var a := image.get_pixel(x,y); var b := underneath.get_pixel(x,y)
			if rgb_delta(a,b) > 24: changed += 1
	return changed


func result_pixels(p, image: Image) -> void:
	var xf: Transform2D = p.surface.get_global_transform_with_canvas()
	var y := roundi((xf*Vector2(0,8)).y)
	var reference := image.get_pixel(roundi((xf*Vector2(1,8)).x),y)
	for x in range(2,899):
		var sample := image.get_pixel(roundi((xf*Vector2(x,8)).x),y)
		if not check(rgb_delta(reference,sample) <= 3,"Result header split by arena/border at x=%d" % x): break
	if p.screen.board.outcome == "defeat":
		# Only the two middle buttons may differ from the sheet on the bottom row.
		for stage_y in range(413,493,4):
			y = roundi((xf*Vector2(0,stage_y)).y)
			reference = image.get_pixel(roundi((xf*Vector2(10,stage_y)).x),y)
			for stage_x in range(710,895,4):
				var sample := image.get_pixel(roundi((xf*Vector2(stage_x,stage_y)).x),y)
				if not check(rgb_delta(reference,sample) <= 3,"Unexpected boss HP/Next ink outside defeat buttons"): return
	var samples := [["resultsd",""],["resultbts","battlehomebt"],["resultbts","retrybattlebt"],["resultbts","nextbattlebt"]]
	for i: int in p.screen.board.battle.allies.size():
		if p.screen.board.battle.allies[i].id != null: samples.append(["resultsparty","unitx%d" % (i+1)])
	var backgrounds := {}
	for pair: Array in samples:
		var key: String = pair[0]; var tag: String = pair[1]; var box: Rect2
		if key == "resultsd":
			var src: Array = p.sources[p.symbols[key]]; var frame: int = p.states[key][0]
			var title: Dictionary = Bundle.placements(src[2],src[2].root,frame)[-1]
			var b: Array = p.skin.bundle.texts.entries[int(title.symbolId)].bounds
			box = p.host(key).get_global_transform_with_canvas()*Bundle.placement_matrix(title)*Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
		elif key == "resultsparty":
			var src: Array = p.sources[p.symbols[key]]; var state: Array = p.states[key]
			var place := preload("res://common/ui_clips.gd").resolve_address(src[2],1,tag,state[1])
			box = p.host(key).get_global_transform_with_canvas()*Rect2(place.xf.origin-Vector2(27,38),Vector2(54,76))
		else:
			var hit: Control = p.hits.get(key+":"+tag)
			if hit == null: continue
			box = hit.get_global_transform_with_canvas()*Rect2(hit.size*0.20,hit.size*0.60)
		var area := Rect2i(box)
		if not check(area.has_area() and Rect2i(Vector2i.ZERO,image.get_size()).encloses(area),"Offscreen result ink: "+key+tag): continue
		if not backgrounds.has(key):
			p.host(key).hide(); await draw(); backgrounds[key] = root.get_texture().get_image()
			p.host(key).show(); await draw()
		if key == "resultsd":
			check(changed_ink(image,backgrounds[key],area) > area.get_area()/12,"Missing result title ink")
			continue
		var half := Rect2i(area.position,Vector2i(area.size.x/2,area.size.y))
		for i in 2:
			check(changed_ink(image,backgrounds[key],half) > half.get_area()/4,"Missing %s ink on side %d" % [tag,i]); half.position.x += half.size.x


func tick_until(ui, predicate: Callable) -> bool:
	for i in 4000:
		await process_frame
		if predicate.call(): return true
		if ui.prep_error or failures: break
		if not ui.get_node("%Step").disabled: ui.advance()
		elif not ui.get_node("%Settle").disabled: ui.settle()
		else: break
	return check(false,"Battle did not reach expected state: %s / %s" % [ui.board.phase,ui.next_event])


func tour(bundle: Bundle) -> void:
	var ui = SCENE.instantiate(); ui.bundle = bundle; root.add_child(ui); current_scene = ui
	if not check(ui.plane != null,"Combat plane missing: "+bundle.error): ui.free(); return
	var p = ui.plane; p.set_process(false)
	var fixture: Dictionary = ui.Demo.image(); var xp: PackedStringArray = fixture.xpstring.split("|")
	for id in ui.Demo.TEAM: xp[id-1] = "99"
	fixture.xpstring = "|".join(xp)
	if not check(ui.accept(ui.session.initialize("legacy",fixture,bundle.combat_data.units,472,null)),"Unit XP fixture"): ui.free(); return
	var account: Dictionary = ui.economy.data.duplicate(true); account.account_xp = 99
	if not check(ui.economy.persist(account).is_empty(),"Isolated DJ XP fixture"): ui.free(); return
	ui.refresh()
	var refs := [weakref(ui),weakref(p),weakref(ui.session),weakref(p.skin)]
	await capture(ui,"modes")
	if not click(p,"storybt") or not check(p.stage_frame == 37,"Story selector"): ui.free(); return
	if not click(p,"chbt") or not click(p,"changechgo","chapterbt1") or not click(p,"stagediscs","discbt1"): ui.free(); return
	if not click(p,"stages","stage1.bt"): ui.free(); return
	await capture(ui,"stage")
	if not click(p,"battlestartbt") or not await tick_until(ui,func(): return ui.next_event == "dispatch"): ui.free(); return
	check(ui.board.ram.ids == [1,2,0,0,0],"Stage 1 first wave, not the synthetic demo")
	if not click_battle_switches(ui): ui.free(); return
	if not click(p,"ene2","selectbt") or not click(p,"battleui","skillbt2"): ui.free(); return
	check(ui.board.battle.marked_enemy == 2,"Enemy 2 not marked")
	check(not ui.board.profile.settings.auto and not ui.board.profile.settings.fast,"Expected Auto OFF / 1x")
	check(ui.board.battle.wave == 1 and ui.board.battle.wave_count == 2,"Expected wave 1/2")
	await capture(ui,"battle")
	if not await tick_until(ui,func(): return ui.board.battle.mp.ready[1] < 360): ui.free(); return
	if not await tick_until(ui,func(): return ui.board.battle.prepared_wave == 2 and ui.next_event == "dispatch"): ui.free(); return
	check(ui.board.ram.ids == [5,4,3,0,0],"Stage 1 second wave")
	if not click(p,"ene1","selectbt"): ui.free(); return
	await capture(ui,"wave2")
	if not await tick_until(ui,func(): return p.stage_frame == 90): ui.free(); return
	check(ui.receipt.earned_xp > 0 and ui.board.outcome == "victory","Expected paid victory")
	check(ui.economy.progress().level == 2 and ui.receipt.before[0] == 1 and ui.receipt.after[0] == 2,"Expected DJ and unit level gains")
	var paid := FileAccess.get_file_as_bytes(ui.economy.path); check(not paid.is_empty(),"No persistent receipt")
	await capture(ui,"victory")
	p._process(1.0/24); check(FileAccess.get_file_as_bytes(ui.economy.path) == paid,"Receipt paid twice")
	if not click(p,"resultbts","nextbattlebt") or not await tick_until(ui,func(): return ui.next_event == "dispatch"): ui.free(); return
	check(p.stage_frame == 84 and not p.hosts.has("resultbts") and p.host("batui").is_visible_in_tree(),"Next did not restore the battle HUD")
	check(ui.board.stage.id != 1 and ui.receipt.is_empty() and FileAccess.get_file_as_bytes(ui.economy.path) == paid,"Next reused the old card or receipt")
	ui.free(); await draw(); check(refs.all(func(w): return w.get_ref() == null),"Victory retained after exit")

	ui = SCENE.instantiate(); ui.bundle = bundle; root.add_child(ui); current_scene = ui
	p = ui.plane; p.set_process(false); refs = [weakref(ui),weakref(p),weakref(ui.session),weakref(p.skin)]
	# A single level-one ally faces the unmodified boss, rather than forcing the outcome.
	var solo: Dictionary = ui.Demo.image(); var team: PackedStringArray = solo.mainstring.split("|")
	for i in range(172,178): team[i] = "0"
	solo.mainstring = "|".join(team)
	if not check(ui.accept(ui.session.initialize("legacy",solo,bundle.combat_data.units,472,null)),"Solo team"): ui.free(); return
	ui.refresh()
	if not click(p,"shadowmodebt") or not click(p,"id29582","bossbt1") or not click(p,"id29582","bossbt1a") or not click(p,"shadowstartbt"): ui.free(); return
	if not await tick_until(ui,func(): return p.stage_frame == 90): ui.free(); return
	check(ui.board.outcome == "defeat" and ui.board.end_reason != "abandoned" and ui.receipt.earned_xp == 0 and ui.board.shadow_card.tries > 0,"Expected a lost shadow battle, not surrender")
	await capture(ui,"defeat")
	paid = FileAccess.get_file_as_bytes(ui.economy.path)
	if not click(p,"resultbts","retrybattlebt") or not await tick_until(ui,func(): return ui.next_event == "dispatch"): ui.free(); return
	check(p.stage_frame == 84 and not p.hosts.has("resultbts") and p.host("enehpbar").is_visible_in_tree() and ui.receipt.is_empty() and FileAccess.get_file_as_bytes(ui.economy.path) == paid,"Retry did not restore the boss HUD without a second payment")
	if not await tick_until(ui,func(): return p.stage_frame == 90): ui.free(); return
	if not click(p,"resultbts","battlehomebt"): ui.free(); return
	await scene_changed; await draw()
	check(current_scene.scene_file_path == Nav.HOME,"Result exit did not reach Home")
	current_scene.free(); await draw()
	check(refs.all(func(w): return w.get_ref() == null),"Combat retained after exit")


func secret(bundle: Bundle, warm: bool) -> void:
	var ui = SCENE.instantiate(); ui.bundle = bundle; root.add_child(ui); current_scene = ui
	var p = ui.plane; p.set_process(false)
	check(not p.open_illustration(146),"Wrong illustration offered the secret")
	if warm:
		if not click(p,"shadowmodebt") or not click(p,"id29582","bossbt1") or not click(p,"id29582","bossbt1a"): ui.free(); return
		check(p.stage_frame == 47 and ui.board.stage.mode == "shadow","Missing shadow card before warm entry")
	if not check(p.open_illustration(147),"Secret unavailable from illustration 147"): ui.free(); return
	if not click(p,"fullpicx","secretx.runbt"): ui.free(); return
	check(p.stage_frame == 32 and ui.prep_error == 0,"Run must not prepare a secret fight")
	if not p.open_illustration(147) or not click(p,"fullpicx","secretx.fightbt"): ui.free(); return
	p._process(1.0/24)
	if warm:
		check(ui.board.prepared.background == 22 and ui.board.prepared.body_children == 0 and ui.board.ram.body_frames[0] == 101,"Warm secret must not draw a replacement for body 101")
	else: check(ui.prep_error == 2109 and ui.receipt.is_empty(),"Cold secret must not award a result")
	ui.free(); await draw()


func tower_and_training(bundle: Bundle) -> void:
	for entry: Array in [["tower","towermodetbt","towerstartbt"],["training","trainingmodebt","trainingstartbt"]]:
		var ui = SCENE.instantiate(); ui.bundle = bundle; root.add_child(ui); current_scene = ui
		var p = ui.plane; p.set_process(false)
		if click(p,entry[1]) and click(p,entry[2],"startx") and await tick_until(ui,func(): return ui.next_event == "dispatch"):
			check(ui.board.stage.mode == entry[0] and p.stage_frame == 84 and not ui.get_node("Page").is_visible_in_tree(),"Wrong art or mode: "+entry[0])
			click_battle_switches(ui)
		ui.free(); await draw()


func from_home(folder: String) -> void:
	var home = load(Nav.HOME).instantiate()
	home.bundle.config_path = "user://combat-qa-bundle.json"; home.store.save_path = "user://combat-qa-slots.dat"
	root.add_child(home); current_scene = home; home.select_folder(folder,false); await draw()
	if not check(home.bundle.modules.has("combat_ui"),"Home did not load the complete bundle"): home.free(); return
	var shared: WeakRef = weakref(home.bundle); var editor: WeakRef = weakref(home.session)
	var swords: Control = home.get_node("%Combat")
	var point := swords.get_global_transform_with_canvas()*(swords.size*0.5)
	var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point; root.push_input(motion,true)
	if not check(root.gui_get_hovered_control() == swords and swords.tooltip_text == "","Home swords not reachable"): home.free(); return
	for pressed in [true,false,true,false]:
		var event := InputEventMouseButton.new(); event.position = point; event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = pressed; root.push_input(event,true)
	await draw()
	var ui = current_scene
	if not check(ui != null and ui.scene_file_path == SCENE.resource_path and ui.bundle == shared.get_ref() and ui.plane != null,"Home did not hand off its validated bundle"): return
	var released: WeakRef = weakref(ui.plane)
	var p = ui.plane
	# Let the real _process create the result views, not a test calling advance/settle.
	var account: Dictionary = ui.economy.data.duplicate(true); account.account_xp = 5445
	if not check(ui.economy.persist(account).is_empty(),"Live account fixture"): ui.free(); return
	if not click(p,"shadowmodebt") or not click(p,"id29582","bossbt1") or not click(p,"id29582","bossbt1a") or not click(p,"shadowstartbt"): ui.free(); return
	var until := Time.get_ticks_msec()+120000
	while p.stage_frame != 90 and Time.get_ticks_msec() < until: await process_frame
	if not check(p.stage_frame == 90 and ui.board.outcome == "defeat" and ui.board.end_reason != "abandoned", "Live five-ally shadow defeat"): ui.free(); return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var first := root.get_texture().get_image()
		for i in 3: await RenderingServer.frame_post_draw
		check(first.get_data() == root.get_texture().get_image().get_data(),"Defeat frame changed after presentation")
		await result_pixels(p,first)
		if not captures.is_empty(): check(first.save_png(captures.path_join("live-%d-%s-defeat.png" % [root.size.x,TranslationServer.get_locale()])) == OK,"Live capture failed")
	preload("res://tests/combat_geometry.gd").new().verify(ui,"defeat",check)
	if not click(p,"resultbts","battlehomebt"): ui.free(); return
	await scene_changed; await draw()
	check(current_scene.bundle == shared.get_ref() and current_scene.session == editor.get_ref() and released.get_ref() == null,"Home context or battle plane retained incorrectly")
	current_scene.free(); await draw()


func run() -> void:
	# Pixel checks measure the stage, never the optional F5 diagnostics overlay.
	var hud := root.get_node("RenderProfiler") as CanvasLayer
	hud.set_process_input(false); hud.set_process(false); hud.hide()
	var temp := DirAccess.create_temp("combat-plane-"); Wallet.install(self,temp.get_current_dir())
	Nav.load_native_if_present()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); var args := OS.get_cmdline_user_args()
	if args.has("--external-bundle"):
		var bundle := Bundle.new()
		if not check(bundle.open_combat(args[args.find("--external-bundle")+1]),bundle.error): quit(1); return
		if not check(bundle.modules.has("combat_data") and not bundle.combat_data.is_empty(),"Visual QA requires the extended combat_data bundle"): quit(1); return
		print("Combat geometry: combat_data loaded (%d story cards, %d units)" % [bundle.combat_data.story.size(),bundle.combat_data.units.size()])
		if args.has("--capture-dir"):
			captures = args[args.find("--capture-dir")+1].replace("\\","/").simplify_path()
			var base := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
			if not check(not base.is_empty() and captures.begins_with(base+"/") and DirAccess.dir_exists_absolute(captures),"Private QA directory required"): quit(1); return
		var resolutions := [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]; var locales := ["en","es"]
		if args.has("--size"):
			var choice := args[args.find("--size")+1]
			resolutions = resolutions.filter(func(s): return "%dx%d" % [s.x,s.y] == choice)
			if not check(not resolutions.is_empty(),"Unknown QA size"): quit(1); return
		if args.has("--locale"):
			var locale := args[args.find("--locale")+1]
			if not check(locale in locales,"Unknown QA locale"): quit(1); return
			locales = [locale]
		if args.has("--live-only"):
			if not check(resolutions.size() == 1 and locales.size() == 1,"--live-only requires --size and --locale"): quit(1); return
			root.size = resolutions[0]; root.get_node("I18n").apply(locales[0]); await draw()
		else:
			for resolution: Vector2i in resolutions:
				root.size = resolution
				for locale: String in locales:
					root.get_node("I18n").apply(locale); await draw(); await tour(bundle)
					if failures: quit(1); return
			if bundle.modules.has("combat_secret"):
				await secret(bundle,false); await secret(bundle,true)
			await tower_and_training(bundle)
		var folder := bundle.folder
		bundle = null
		if not failures: await from_home(folder)
	else:
		var ui = SCENE.instantiate(); ui.bundle.config_path = temp.get_current_dir().path_join("absent.json"); root.add_child(ui)
		check(ui.plane == null and ui.get_node("Page").is_visible_in_tree(),"Missing native fallback")
		check((ui.session == null) == args.has("--without-dll"),"Unexpected DLL state"); ui.free()
	await draw(); var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Orphan nodes: %d -> %d" % [before,after]); print("Combat plane: %d failures, %d -> %d" % [failures,before,after]); quit(1 if failures else 0)
