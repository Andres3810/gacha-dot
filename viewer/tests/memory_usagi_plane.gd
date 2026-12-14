extends SceneTree

const Memory = preload("res://minigames/memory_match.gd")
const Usagi = preload("res://minigames/usagi_vs_neko.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const Profile = preload("res://common/profile_economy.gd")
const AUDITED := "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func point(at: Vector2, click := true) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at; motion.global_position = at
	root.push_input(motion, true)
	if click:
		for pressed in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT; mouse.pressed = pressed
			mouse.position = at; mouse.global_position = at
			root.push_input(mouse, true)


func sample_card(center: Vector2) -> PackedInt32Array:
	var colors := PackedInt32Array()
	if DisplayServer.get_name() == "headless": return colors
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	for y in range(-24,25,4):
		for x in range(-16,17,4): colors.append(image.get_pixelv(Vector2i(center)+Vector2i(x,y)).to_rgba32())
	return colors


func memory(ui: Memory) -> void:
	for layout: Array in [["hard",10,6],["easy",4,2],["easy",7,3],["easy",10,4],["hard",7,5],["easy",1,1]]:
		ui.begin(ui.session.call(&"start", layout[0], 472, layout[1]))
		ui.set_process(false)
		if not check(ui.card_hits.size() == ui.board.card_count and ui.swf_layout == layout[2], "Wrong active deck"): return
		var card := ui.card_hits[0]
		check(card != null and not card.visible, "Ready notice must block picking")
		check(ui.plane.host("getready").visible, "Missing ready notice")
		ui._process(113.25 / ui.tick_hz)
		if not check(card != null and card.is_visible_in_tree(), "Card 1 has no active hitbox"): return
		var slot := ui.plane.child_placement("gamecardsx", "cardflip1", ui.swf_layout)
		var board_to_screen := ui.plane.host("gamecardsx").get_global_transform()
		var center := board_to_screen * Memory.Bundle.placement_matrix(slot).origin
		check(center.is_equal_approx(card.get_global_rect().get_center()), "Card art/hit registration drifted")
		var covered := PackedInt32Array()
		if layout[2] == 1:
			point(ui.plane.hits["pausebt4:pausebt4"].get_global_rect().get_center())
			check(ui.board.exit_dialog and ui.plane.dialog, "Physical pause opens both confirmation states")
			point(center)
			check(ui.board.first == -1, "Modal must block card input")
			point(ui.plane.hits["gameconfirmx:nobt"].get_global_rect().get_center())
			check(not ui.board.exit_dialog and not ui.plane.dialog, "Physical dismissal returns to the same board")
			covered = await sample_card(center)
		point(center)
		check(ui.board.first == 0 and ui.cover_frames[0] == 2, "Physical hit did not start the right flip")
		ui._process(3.0 / ui.tick_hz)
		check(ui.cover_frames[0] == 5 and not card.visible, "Revealed face must hold without another input")
		if not covered.is_empty(): check(covered != await sample_card(center), "Visible card never changed from back to face")
	check(ui.plane.skin.issues.is_empty(), "Memory composition: " + str(ui.plane.skin.issues))


func chat_box_sample(ui: Usagi) -> PackedByteArray:
	if DisplayServer.get_name() == "headless": return PackedByteArray()
	await process_frame
	await RenderingServer.frame_post_draw
	var tree := ui.bundle.game_tree("usagi_hud")
	var row := ui.plane.child_placement("ladoui", "chatx1", 1)
	var xf := ui.plane.host("ladoui").get_global_transform() * Usagi.Bundle.placement_matrix(row)
	for child: Dictionary in Usagi.Bundle.placements(tree, int(row.symbolId)):
		if child.instanceName == "textx":
			var box := ui.bundle.edit_box(int(child.symbolId), xf * Usagi.Bundle.placement_matrix(child))
			return root.get_texture().get_image().get_region(Rect2i(box)).get_data()
	return PackedByteArray()


func chat_messages(ui: Usagi) -> void:
	var catalog := ui.bundle.arcade_messages
	if not check(catalog.get("intro", []).size() == 6 and catalog.get("roll", []).size() == 100, "The test bundle must include the audited chat catalog"): return
	for kind: String in ["intro", "roll"]:
		for i in catalog[kind].size():
			check(Usagi.Chat.message(catalog, kind, i+1, "en") == catalog[kind][i], "English ID drift: %s/%d" % [kind,i+1])
			check(not Usagi.Chat.message(catalog, kind, i+1, "es").is_empty(), "Untranslated ID: %s/%d" % [kind,i+1])
	check(Usagi.Chat.message(catalog, "roll", 0, "es").is_empty() and Usagi.Chat.message(catalog, "roll", 101, "en").is_empty(), "IDs must not wrap into another message")
	var previous_locale := TranslationServer.get_locale()
	var chat: Array = ui.board.chat.duplicate(true)
	ui.board.chat[0].kind = "roll"; ui.board.chat[0].id = 66
	TranslationServer.set_locale("es")
	ui.present_hud()
	var wanted := "¿Y Gacha Life 2?"
	var hud = ui.plane.skin.views[ui.plane.host("ladoui")]
	var placed := 0
	for sprite in hud.sprites:
		if sprite is TextLeaf and int(sprite.row.id) in [30400,30401] and sprite.command.get("text_value") == wanted:
			if check(sprite.layout.get_child_count() == 1, "Translated edit field missing its label"):
				check(sprite.layout.get_child(0).text == wanted, "Translated chat and shadow must agree")
			placed += 1
	check(placed == 2, "Both HUD leaves must display roll 66")
	var shown := await chat_box_sample(ui)
	ui.bundle.arcade_messages = {}
	ui.present_hud()
	var blanks := 0
	for sprite in hud.sprites:
		if sprite is TextLeaf and int(sprite.row.id) in [30400,30401]:
			if sprite.command.get("text_value") == "" and sprite.layout.get_child_count() == 0: blanks += 1
	check(blanks == 12, "A missing catalog must leave all six rows and shadows blank")
	if DisplayServer.get_name() != "headless": check(not shown.is_empty() and shown != await chat_box_sample(ui), "Translated chat must paint inside its original first-row box")
	ui.bundle.arcade_messages = catalog; ui.board.chat = chat
	TranslationServer.set_locale(previous_locale)
	ui.present_hud()


func usagi(ui: Usagi) -> void:
	var words := PackedInt64Array(); words.resize(40)
	for i in 3: words[30+i] = -0x5380000000000000
	ui.begin(ui.session.call(&"start_with_tape", "easy", "MEDIUM", 472, words))
	ui.set_process(false)
	ui._process(57.25 / ui.tick_hz)
	await chat_messages(ui)
	var target := ui.plane.host("lado1")
	check(target.visible and target.position.is_equal_approx(Vector2(391,293)), "Aim-edge runner registration changed")
	check(ui.marker_sprites[0].visible and not ui.marker_sprites[1].visible, "Map markers collapsed into one repeated symbol")
	var hit: Control = ui.plane.hits["ladoshootbt:ladoshootbt"]
	point(hit.get_global_rect().get_center())
	check(ui.board.score == 3 and ui.board.ammo == 19 and ui.flash_left == 8, "One SWF press must retain all three MEDIUM hits")
	hit = ui.plane.hits["ladoreloadbt:ladoreloadbt"]
	point(hit.get_global_rect().get_center())
	check(ui.board.reload_visible and ui.board.reload_left == 74, "Manual reload zone")
	point(ui.zone_hits[1].get_global_rect().get_center(), false)
	ui._process(1.0 / ui.tick_hz)
	check(ui.board.pan == "right" and is_equal_approx(ui.plane.host("ladogr").position.x, ui.board.ground_x), "Hover must pan before a click")
	point(ui.plane.surface.get_global_transform() * Vector2(475,150), false)
	check(ui.board.pan == "none", "Leaving the SWF zone must stop the stage")
	ui._process(35.0 / ui.tick_hz)
	check(ui.board.reload_visible and ui.board.ammo == 19, "Reload cannot finish on active pulse 36")
	ui._process(1.0 / ui.tick_hz)
	check(not ui.board.reload_visible and ui.board.ammo == 20, "Reload must finish on active pulse 37")
	var hud = ui.plane.skin.views[ui.plane.host("ladoui2")]
	var has_full_ammo: bool = hud.batch.items.any(func(item): return item.symbol_id == 30501 and item.get("text_value") == "x20")
	check(has_full_ammo, "HUD2 must publish the reloaded count to its authored text field")
	# The aim fixture also hit hidden runners. Don't assume uninterrupted threat growth.
	for i in 8:
		if ui.board.popup_frame != 2: break
		ui._process((131.0-ui.board.threat) / ui.tick_hz)
	check(ui.board.popup_frame == 3 and ui.plane.host("ladopopup").visible, "Warning appears on suspension, before damage")
	ui._process(34.0 / ui.tick_hz)
	check(ui.board.popup_frame == 37 and ui.plane.host("minusone").visible and ui.board.lives == 2, "Warning damage is distinct from results")
	ui._process(14.0 / ui.tick_hz)
	check(ui.board.play_enabled and not ui.plane.host("ladopopup").visible, "Warning disappears on resume")
	check(ui.plane.skin.issues.is_empty(), "Usagi composition: " + str(ui.plane.skin.issues))


func run() -> void:
	Memory.Navigation.load_native_if_present()
	var folder := OS.get_environment("ARCADE_PAIR_TEST_BUNDLE")
	var profile := Profile.new()
	profile.path = "user://unused-arcade-pair-test.json"
	set_meta(Profile.ACTIVE, profile)
	var bundle := Memory.Bundle.new()
	for game: String in ["memory_match", "usagi_vs_neko"]:
		if not check(bundle.read_modules(folder, null, "memory_match" if game == "memory_match" else "minigames") and bundle.source_hash == AUDITED, "An audited real bundle is required: " + bundle.error): break
		var ui = (load("res://minigames/" + game + ".tscn") as PackedScene).instantiate()
		ui.bundle = bundle
		root.add_child(ui)
		await process_frame
		if check(ui.plane != null and not ui.get_node("Column").visible, "Missing SWF plane: " + game):
			if game == "memory_match": await memory(ui)
			else: await usagi(ui)
		ui.free()
	print("Memory / Usagi SWF plane: %d failures" % failures)
	quit(0 if failures == 0 else 1)
