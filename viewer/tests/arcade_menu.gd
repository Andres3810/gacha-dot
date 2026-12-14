extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Economy = preload("res://tests/economy_fixture.gd")
const Menu = preload("res://minigames/arcade_menu.gd")
const SIZES := [Vector2i(1180,760), Vector2i(1280,720)]
var failures := 0
var bundle_path := ""
var captures := ""
var language := "en"
var native := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func settle() -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func click(button: Control) -> void:
	if not check(button.is_visible_in_tree() and not (button is BaseButton and button.disabled),"Inaccessible: "+str(button.name)): return
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center(); motion.global_position = motion.position
	root.push_input(motion,true)
	var hover := root.gui_get_hovered_control()
	if not check(hover == button or (hover != null and button.is_ancestor_of(hover)),"Pointer at %s for %s reaches %s" % [motion.position,button.get_path(),hover.get_path() if hover else "nothing"]): return
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center(); event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down
		root.push_input(event,true)


func capture(state: String) -> void:
	await settle()
	var screen: Control = current_scene.get_node("%GamePanel") if state in ["menu","shop"] else current_scene
	check(preload("res://tests/plane_tooltips.gd").check_visible(screen), state+": no native tooltip")
	if not check(screen.get_node("Backdrop/Sky").get_global_rect().is_equal_approx(Rect2(Vector2.ZERO,root.size)),"Backdrop does not cover viewport: "+state): return
	if DisplayServer.get_name() == "headless": return
	var image := root.get_texture().get_image()
	var extent := image.get_size()
	check(extent == root.size,"Framebuffer size")
	var edge_colors := {}
	for i in 19:
		var x := roundi(i*(extent.x-1)/18.0); var y := roundi(i*(extent.y-1)/18.0)
		for point in [Vector2i(x,1),Vector2i(x,extent.y-2),Vector2i(1,y),Vector2i(extent.x-2,y)]:
			var c := image.get_pixelv(point)
			edge_colors[c.to_rgba32()] = true
			if not check(c.a8 == 255 and max(c.r8,c.g8,c.b8)-min(c.r8,c.g8,c.b8)>7,"Unpainted edge: %s %s %s" % [state,point,c]): return
	check(edge_colors.size() >= 6,"Flat clear color instead of backdrop: "+state)
	if not captures.is_empty():
		check(image.save_png(captures.path_join("%d-%s-%s.png" % [extent.x,language,state])) == OK,"Save private capture")


func tour(profile) -> void:
	var panel: Menu = current_scene.get_node("%GamePanel")
	click(current_scene.get_node("%Minigames")); await settle()
	if not check(panel.visible and panel.get_global_rect().size == Vector2(root.size),"Full screen menu"): return
	check(panel.records[1].text == panel.tr("Easy %d  ·  Hard %d") % [7,23],"Live Easy and Hard records")
	await capture("menu")
	if not bundle_path.is_empty():
		var view = panel.skin.views.get(panel.hosts.cards)
		if check(view != null and view.has_bounds,"Illustrated card sheet") and DisplayServer.get_name() != "headless":
			var image := root.get_texture().get_image()
			for p: Vector2 in Menu.CENTERS:
				var colors := {}
				for y in range(-40,40,5):
					for x in range(-64,64,5): colors[image.get_pixelv(Vector2i(panel.get_node("Plane").get_global_transform()*(p+Vector2(x,y)))).to_rgba32()] = true
				check(colors.size()>40,"Card illustration at "+str(p))
	click(panel.shop_button); await settle()
	await capture("shop")
	var old_gems: int = profile.data.gems
	var old_bits: int = profile.data.bits
	var old_lb: int = profile.data.exchange_units.get("31",-1)
	click(panel.offers[0]); await settle()
	check(profile.data.bits == old_bits-(3000 if old_lb < 0 else 1000) and profile.data.exchange_units.get("31",-1) == old_lb+1 and profile.data.gems == old_gems,"Atomic unit purchase")
	if not bundle_path.is_empty():
		for p in 4:
			panel.turn_page(1); await settle()
			check(panel.skin.issues.is_empty(),"Page clips: "+str(panel.skin.issues))
	var restored := Economy.Profile.new(); restored.path = profile.path
	check(restored.restore().is_empty() and restored.data == profile.data,"Purchase survives reload")
	panel.turn_page(-1)
	check(panel.page == 3 and not panel.offers[4].visible and panel.offers[3].accessibility_name.contains("250"),"Final page has four offers")
	panel.close_shop()
	for title: String in Menu.IDS:
		var bundle_before = current_scene.bundle
		var idx := Nav.GAMES.keys().find(title)
		var card: Button = current_scene.get_node("%Games").get_child(idx)
		click(card)
		if not native:
			check(panel.notice.text == panel.tr("%s is unavailable.") % title,"Missing game notice")
			continue
		await scene_changed; await settle()
		check(current_scene.scene_file_path == Nav.GAMES[title][0],"Right game: "+title)
		var weak_scene := weakref(current_scene) as WeakRef
		var weak_session := weakref(current_scene.session) as WeakRef
		var plane = current_scene.get_node_or_null("ArcadePlane")
		var to_home: bool = plane != null and title == "Memory Match"
		if plane:
			click(plane.hits["startgamebt:startx"])
			if not check(plane.phase == "play","Start on authored surface"): return
		else: click(current_scene.get_node("%Start"))
		current_scene.set_process(false)
		if title == "Lemo & Yuni Dance!": current_scene._process(53.0/current_scene.tick_hz)
		elif title == "Usagi vs. Neko": current_scene._process(57.0/current_scene.tick_hz)
		elif title == "Memory Match": current_scene._process(113.0/current_scene.tick_hz); current_scene.press(0)
		else: current_scene._process(37.0/current_scene.tick_hz)
		await capture(Economy.Profile.GAMES[Menu.IDS[title]])
		if plane:
			var pause := "pausebt%d" % (Menu.IDS[title]+1)
			click(plane.hits[pause+":"+pause]); click(plane.hits["gameconfirmx:yesbt"])
			for tick in 150:
				if plane.result_frame >= 44: break
				current_scene._process(1.0/current_scene.tick_hz)
			if not check(plane.result_frame == 44,"Exit reached results"): return
			click(plane.hits["minigameover:homebt" if to_home else "minigameover:gamesbt"])
		else: click(current_scene.get_node("%BackToHub"))
		await scene_changed; await settle()
		panel = current_scene.get_node("%GamePanel")
		check(panel.visible != to_home and weak_scene.get_ref() == null and weak_session.get_ref() == null,"Right destination and old game released")
		if not bundle_before.modules.is_empty(): check(current_scene.bundle == bundle_before,"Reuse loaded bundle on return")
		if to_home: click(current_scene.get_node("%Minigames")); await settle()
	panel.close(); await settle()
	if not native:
		for title: String in Nav.GAMES:
			var back: Node = current_scene
			var unavailable = load(Nav.GAMES[title][0]).instantiate()
			var weak_scene := weakref(unavailable) as WeakRef
			root.add_child(unavailable); current_scene = unavailable; back.hide()
			check(unavailable.session == null and unavailable.get_node("%Start").disabled,"No simulation without DLL")
			await capture("fallback-"+title)
			current_scene = back; unavailable.free(); back.show(); await settle()
			check(weak_scene.get_ref() == null,"No-DLL scene released")
		return
	click(current_scene.get_node("%Combat")); await scene_changed
	await capture("battle-selection")
	for key in ["SelectStage","Start","Step","Step"]: current_scene.get_node("%"+key).pressed.emit()
	check(current_scene.next_event == "dispatch","Active battle wave")
	await capture("battle-wave")
	click(current_scene.get_node("%BackToHub")); await scene_changed; await settle()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 4 and args[0] == "--external-bundle" and args[2] == "--capture-dir":
		bundle_path = args[1]; captures = args[3].replace("\\","/").simplify_path()
		var isolated := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
		if not check(not isolated.is_empty() and captures.begins_with(isolated+"/") and DirAccess.dir_exists_absolute(captures),"Expected private capture folder under the test APPDATA"): quit(1); return
	set_meta(Nav.FROM_MENU,true)
	Nav.load_native_if_present(); native = Nav.can_use(&"CharaEngine")
	if not check(native != ("--without-dll" in args),"Explicit DLL configuration"): quit(1); return
	var temp := DirAccess.create_temp("arcade-menu-")
	var profile := Economy.install(self,temp.get_current_dir())
	profile.data.records.whack = {"easy":7,"hard":23}
	profile.data.bits = 12000
	var home = load(Nav.HOME).instantiate()
	home.store.save_path = temp.get_current_dir().path_join("slots.dat")
	home.bundle.config_path = temp.get_current_dir().path_join("bundle.json")
	if not bundle_path.is_empty(): home.launch_bundle = bundle_path
	root.add_child(home); current_scene = home
	var initial := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for resolution: Vector2i in SIZES:
		root.size = resolution
		for code in ["en","es"]:
			language = code; root.get_node("I18n").apply(code); await settle()
			await tour(profile)
			if failures: break
		if failures: break
	current_scene.free(); await settle()
	var final := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(initial == 0 and final == 0,"No orphan after screen cycles")
	print("Arcade menu: %d failures, %d -> %d" % [failures,initial,final]); quit(1 if failures else 0)
