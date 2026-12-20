extends "res://tests/sandbox_mode.gd"

# Matrix only: --resolution WxH --script res://tests/battle_balances.gd --
# --language en|es (--external-bundle PATH [--captures CASE/cap] | --without-dll)
const Battle = preload("res://combat/combat.tscn")
const Bundle = Clips.Bundle
var released: Array[WeakRef] = []


func argument(args: PackedStringArray, flag: String) -> String:
	var i := args.find(flag)
	return args[i+1] if i >= 0 and i+1 < args.size() else ""


func click_art(plane, key: String) -> bool:
	var button: Control = plane.hits.get(key)
	if not check(button != null and button.is_visible_in_tree() and button.tooltip_text.is_empty(), "Missing Battle receiver: " + key): return false
	var point := button.get_global_transform_with_canvas() * (button.size / 2)
	var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point
	root.push_input(motion, true)
	if not check(root.gui_get_hovered_control() == button, "Covered Battle receiver: " + key): return false
	for down in [true, false]:
		var event := InputEventMouseButton.new(); event.position = point; event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down; root.push_input(event, true)
	return true


func expected_wallet(sandbox: bool) -> Dictionary:
	# The wallet deliberately keeps comma grouping in Spanish, just as in English.
	return {"gems":"99,999,999" if sandbox else "10,000", "gold":"99,999,999" if sandbox else "80,000"}


func fallback(sandbox: bool) -> void:
	var ui = Battle.instantiate(); ui.bundle.config_path = "user://battle-balances-no-bundle.json"
	root.add_child(ui); current_scene = ui; released.append(weakref(ui))
	var label: Label = ui.get_node("%Economy")
	var amounts := expected_wallet(sandbox)
	var line := ui.tr("Profile: %s gems · %s gold · %s XP") % [amounts.gems, amounts.gold, "0"]
	check(ui.plane == null and (ui.session != null) == native and label.is_visible_in_tree() and line in label.text.split("\n"), "Missing fallback profile: " + label.text)
	ui.free()


func capture_wallet(ui, results: bool, sandbox: bool) -> void:
	var plane = ui.plane; var key := "resultsparty" if results else "topbar"
	var host: Control = plane.host(key); var view: Clips.DrawView = plane.skin.views.get(host)
	if not check(view != null and view.is_visible_in_tree() and not ui.get_node("Page").is_visible_in_tree(), "Missing Battle artwork: " + key): return
	var state: Array = plane.states[key]; var tree: Dictionary = plane.sources[plane.symbols[key]][2]
	var expected := expected_wallet(sandbox); var labels: Array[Label] = []; var boxes := {}
	for currency: String in expected:
		var text: String = expected[currency]
		if not check(text == HomePlane.grouped(profile.progress()[currency]), "Unexpected effective Home balance: " + currency): return
		for tail: String in (["x"] if results else ["x", "xx"]):
			var address := ("total" if results else "") + currency + tail
			var placed := Clips.resolve_address(tree, state[0], address, state[1]); var matched := false
			if not check(not placed.is_empty(), "Missing field: " + address): return
			for i in view.batch.items.size():
				var cmd: Dictionary = view.batch.items[i]
				if int(cmd.symbol_id) != placed.id or not Bundle.placement_matrix(cmd).is_equal_approx(placed.xf): continue
				var leaf := view.sprites[i] as Clips.DrawView.TextLeaf
				if not check(leaf != null and leaf.is_visible_in_tree() and leaf.layout.get_child_count() == 1, "Unpainted field: " + address): return
				var label := leaf.layout.get_child(0) as Label
				if not check(label != null and label.is_visible_in_tree() and label.text == text, "%s must show %s, got %s" % [address, text, cmd.get("text_value")]): return
				labels.append(label); matched = true
				var box: Rect2 = host.get_global_transform_with_canvas() * placed.xf * leaf.box
				boxes[currency] = box if not boxes.has(currency) else box.merge(boxes[currency]); break
			if not check(matched, "Missing composed field: " + address): return
	if captures.is_empty(): return
	await settle(); await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not check(image != null and image.get_size() == root.size, "Wrong Battle framebuffer"): return
	# Hide just the numeric ink, including its shadow. A flat/occluded screenshot cannot pass.
	for label in labels: label.hide()
	view.invalidate(); await settle(); await RenderingServer.frame_post_draw
	var under := root.get_texture().get_image()
	for label in labels: label.show()
	view.invalidate()
	if not check(under != null and under.get_size() == image.get_size(), "Missing comparison framebuffer"): return
	for currency: String in boxes:
		var area := Rect2i(boxes[currency]).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var changed := 0
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var a := image.get_pixel(x,y); var b := under.get_pixel(x,y)
				if maxi(absi(a.r8-b.r8), maxi(absi(a.g8-b.g8), absi(a.b8-b.b8))) > 12: changed += 1
		if not check(changed >= 12, "No visible currency ink: %s.%s" % [key, currency]): return
	var path := "battle-balances-%s-%dx%d-%s-%s.png" % [language, root.size.x, root.size.y, "sandbox" if sandbox else "welcome", "results" if results else "selector"]
	if check(image.save_png(captures.path_join(path)) == OK, "Cannot save " + path): shots += 1


func play_battle(bundle: Bundle, sandbox: bool) -> void:
	if sandbox:
		# Exercise a paid victory with owned allies, not a mocked receipt or patched snapshot.
		if not check(profile.units_open(bundle).ok, "Cannot open Sandbox party"): return
		var party: Dictionary = profile.data.unit_progress
		party.parties[party.party-1] = [9,12,13,14,15,0,0]
		for id: int in party.parties[party.party-1]:
			if id: party.xp[id-1] = int(bundle.units_data.levels[24].start)
	var ui = Battle.instantiate(); ui.bundle = bundle; root.add_child(ui); current_scene = ui
	var plane = ui.plane
	if not check(ui.real_party and plane != null and plane.stage_frame == 32 and ui.board.phase == "menu", "No native mode selector"): return
	released.append_array([weakref(ui), weakref(ui.session), weakref(plane), weakref(plane.skin)])
	plane.set_process(false)
	await capture_wallet(ui, false, sandbox)
	if failures or not click_art(plane, "storybt:") or not click_art(plane, "battlestartbt:startx"): return
	ui.advance()
	if not check(plane.stage_frame == 84 and ui.board.battle.prepared_wave == 1, "Did not enter the first wave"): return
	if not sandbox:
		# A genuine retreat before the first drop preserves exactly 10,000 and 80,000 in results.
		if not check(not ui.get_node("%Exit").disabled, "Retreat is not available"): return
		ui.confirm_exit(true)
	for i in 800:
		if not ui.get_node("%Settle").disabled: break
		if ui.get_node("%Step").disabled: break
		if ui.next_event == "side_delay_tick": ui.finish_delay()
		else: ui.advance()
		if i % 16 == 0: await process_frame
	if not check(not ui.get_node("%Settle").disabled, "Battle never reached settlement"): return
	ui.settle()
	if not check(plane.stage_frame == 90 and ui.board.phase == "results" and ui.board.settled and not ui.receipt.is_empty(), "No settled native result"): return
	if sandbox:
		if not check(ui.board.outcome == "victory" and ui.receipt.gems > 0 and profile.data.gems == Economy.CAP and profile.data.gold == Economy.CAP, "Sandbox did not refill the paid victory"): return
	else:
		if not check(ui.board.end_reason == "abandoned" and ui.receipt.gems == 0 and ui.receipt.gold == 0, "Retreat awarded a currency"): return
	await capture_wallet(ui, true, sandbox)
	ui.free()


func exercise(args: PackedStringArray) -> void:
	var bundle := Bundle.new()
	if native:
		var path := argument(args,"--external-bundle").replace("\\","/").simplify_path()
		if not check(path.is_absolute_path() and path.get_file() == "bundle-all-612c-2x" and not preload("res://tests/qa_paths.gd").is_profile(path), "Approved external bundle required"): return
		if not check(bundle.open_combat(path) and bundle.units_session != null and bundle.texts != null, "Invalid Battle data: " + bundle.error): return
	released.append(weakref(bundle))
	profile = Economy.new(); profile.path = "user://battle-balances-profile.json"; prefs.prefs_path = "user://battle-balances-prefs.json"
	if not check(not FileAccess.file_exists(profile.path) and not FileAccess.file_exists(prefs.prefs_path), "Fresh matrix case required"): return
	set_meta(Economy.ACTIVE, profile); Economy.for_tree(self); prefs.apply(language)
	if not check(profile.persist(profile.data).is_empty(), "Cannot seed isolated welcome wallet"): return
	fallback(false)
	if native and not failures: await play_battle(bundle,false)
	if failures: return
	var digest := FileAccess.get_sha256(profile.path)
	if not check(prefs.choose_sandbox(true) and profile.sandbox_mode and funded(), "Sandbox did not fund the effective wallet"): return
	fallback(true)
	if native and not failures: await play_battle(bundle,true)
	if not check(FileAccess.get_sha256(profile.path) == digest and prefs.choose_sandbox(false) and profile.data.gems == 10000 and profile.data.gold == 80000, "Sandbox modified the welcome profile"): return


func run() -> void:
	if not check(isolated(), "Refusing to run outside the isolated matrix"): quit(1); return
	var args := OS.get_cmdline_user_args(); language = argument(args, "--language"); native = not args.has("--without-dll")
	prefs = root.get_node("I18n"); Nav.load_native_if_present()
	if not check(language in ["en","es"] and native == args.has("--external-bundle") and native == Nav.can_use(&"CombatSession"), "Expected matching language and native variant"): quit(1); return
	if args.has("--captures"):
		captures = OS.get_environment("MATRIX_CASE").path_join("cap")
		if not check(native and DisplayServer.get_name() != "headless" and norm(argument(args,"--captures")) == norm(captures) and DirAccess.dir_exists_absolute(captures), "Graphical Battle captures require MATRIX_CASE/cap"): quit(1); return
	set_meta(Nav.FROM_MENU,true)
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode = Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await exercise(args)
	if current_scene: current_scene.free()
	await settle()
	check(released.all(func(ref: WeakRef): return ref.get_ref() == null), "Battle retained its scene, session, skin or bundle")
	check(shots == (0 if captures.is_empty() else 4), "Missing Battle captures")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before == 0 and after == 0, "Orphan nodes")
	print("BATTLE_BALANCES failures=%d captures=%d orphans=%d->%d" % [failures,shots,before,after]); quit(int(failures > 0))
