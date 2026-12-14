extends SceneTree

const Menu = preload("res://minigames/arcade_menu.gd")
const Nav = preload("res://hub/navigation.gd")
const SIZES := [Vector2i(1180,760), Vector2i(1280,720), Vector2i(1394,768)]
const RESERVED := [34,70,105,106,141,142,177,178,213,214,249,250]

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func pixels() -> Image:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func rgb_delta(a: Color, b: Color) -> int:
	return maxi(maxi(absi(a.r8-b.r8), absi(a.g8-b.g8)), absi(a.b8-b.b8))


func check_figure(full: Image, without: Image, host: Control, id: int, tag: String) -> void:
	var xf := host.get_global_transform()
	var changed := 0
	var edges := 0
	for y in range(42,102,2):
		for x in range(14,70,2):
			var p := Vector2i(xf * Vector2(x,y))
			var color := full.get_pixelv(p)
			if rgb_delta(color,without.get_pixelv(p)) > 12: changed += 1
			var dx := rgb_delta(color, full.get_pixelv(Vector2i(xf * Vector2(x+3,y))))
			var dy := rgb_delta(color, full.get_pixelv(Vector2i(xf * Vector2(x,y+3))))
			if maxi(dx,dy) > 55: edges += 1
	check(changed > 420 and edges > 80, "%s unit %d: %d/840 changed, %d figure edges" % [tag,id,changed,edges])


func unit_at(page: int, slot: int) -> int:
	return 31+36*(page*2+floori(slot/4.0))+slot%4


func page_pixels(menu: Menu, captures: String) -> void:
	var page := menu.page
	var tag := "%dx%d-%s-p%d" % [root.size.x, root.size.y, TranslationServer.get_locale(), page+1]
	var full := await pixels()
	var violations := {}
	preload("res://tests/plane_tooltips.gd").inspect_node(menu,menu,tag,violations)
	check(violations.is_empty(),tag+": native chrome: "+str(violations))
	check(full.get_size() == root.size, tag+": framebuffer size")
	check(full.save_png(captures.path_join(tag+".png")) == OK, tag+": private capture")
	var tree := menu.skin.bundle.audited_tree("arcade_menu", "exchange", Menu.Bundle.ARCADE_MENU)
	var portraits := {}
	var slots := {}
	for slot in 8:
		var active := page < 3 or slot < 4
		var host := menu.items[slot]
		check(host.is_visible_in_tree() == active and menu.offers[slot].is_visible_in_tree() == active, tag+": active slot %d" % slot)
		if not active: continue
		var unit := unit_at(page,slot)
		slots[unit] = slot
		var figure := 0
		for p: Dictionary in Menu.Bundle.placements(tree, 28705, unit):
			if p.depth == 2: figure = int(p.symbolId)
		var view: Menu.Clips.DrawView = menu.skin.views.get(host)
		var sprite: Sprite2D
		if view != null:
			for i in view.batch.items.size():
				if view.batch.items[i].symbol_id == figure: sprite = view.sprites[i]
		if not check(sprite != null, tag+": missing portrait for unit %d" % unit): continue
		portraits[unit] = sprite
		sprite.hide()
	var without := await pixels()
	for unit: int in portraits:
		portraits[unit].show()
		var host := menu.items[int(slots[unit])]
		if unit not in RESERVED:
			check_figure(full,without,host,unit,tag)
		else:
			var area := Rect2i(host.get_global_transform() * Rect2(12,40,60,64))
			check(full.get_region(area).get_data() == without.get_region(area).get_data(), tag+": reserve exposes underlying atlas %d" % unit)
	var cover: Menu.Clips.DrawView = menu.skin.views.get(menu.hosts.get("reserves"))
	if not check(cover != null and cover.is_visible_in_tree(), tag+": missing reservation sheet"): return
	# Remove just the caption ink; the opaque reserve plate and underlying card stay in place.
	var hidden: Array[CanvasItem] = []
	for i in cover.batch.items.size():
		var layer := cover.sprites[i]
		if cover.batch.items[i].symbol_id == 29783 and layer != null and layer.visible:
			hidden.append(layer); layer.hide()
	for unit: int in slots:
		var button := menu.offers[int(slots[unit])]
		if unit in RESERVED and not button.text.is_empty():
			hidden.append(button); button.hide()
	var blank := await pixels()
	for node in hidden: node.show()
	for unit: int in slots:
		if unit not in RESERVED: continue
		var host := menu.items[int(slots[unit])]
		var area := Rect2i(host.get_global_transform() * Rect2(45,58,115,38))
		var ink := 0
		for y in range(area.position.y,area.end.y,2):
			for x in range(area.position.x,area.end.x,2):
				if rgb_delta(full.get_pixel(x,y),blank.get_pixel(x,y)) > 18: ink += 1
		check(ink > 40, "%s reserve %d: %d ink samples" % [tag,unit,ink])


func purchase_offers(menu: Menu, profile: Menu.Profile) -> void:
	profile.data.bits = 28*3000
	for page in 4:
		for slot in range(4 if page == 3 else 8):
			var unit := unit_at(page,slot)
			var button := menu.offers[slot]
			var price := profile.exchange_price(unit)
			var before: int = profile.data.bits
			var nameplate := "%s · %s · %d Bits" % [menu.tr("Unit %d") % unit,menu.tr("New"),price]
			check(not button.disabled and button.tooltip_text.is_empty() and button.accessibility_name == nameplate, "Accessible purchase %d" % unit)
			var point := button.get_global_rect().get_center()
			var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point
			root.push_input(motion,true)
			for down in [true,false]:
				var event := InputEventMouseButton.new(); event.position = point; event.global_position = point
				event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down; root.push_input(event,true)
			if not check(price == 3000 and profile.data.bits == before-3000 and profile.data.exchange_units.get(str(unit),-1) == 0, "Purchase by pointer %d" % unit): return
		menu.turn_page(1)
		await process_frame
	var restored := Menu.Profile.new(); restored.path = profile.path
	check(restored.restore().is_empty() and restored.data == profile.data, "All 28 UI purchases survive reload")


func tour(bundle: Menu.Bundle, profile: Menu.Profile, captures: String, test_purchases: bool) -> void:
	# Use the actual panel from Home without opening its editor or rendering character slots.
	var home = load(Nav.HOME).instantiate()
	var menu: Menu = home.get_node("%GamePanel")
	home.remove_child(menu)
	home.free()
	var games: Control = menu.get_node("Plane/Menu/Games")
	games.owner = menu
	for title: String in Menu.IDS:
		var button := Button.new(); button.text = title; games.add_child(button)
	root.add_child(menu); current_scene = menu
	menu.open(bundle,profile)
	for button: Button in games.get_children():
		check(button.tooltip_text.is_empty() and button.accessibility_name == button.text, "Game button accessibility")
	menu.open_shop()
	for extent: Vector2i in SIZES:
		root.size = extent
		for p in 4:
			await page_pixels(menu, captures)
			menu.turn_page(1)
		if failures: break
	if test_purchases and not failures: await purchase_offers(menu,profile)
	menu.free()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 4 and args[0] == "--external-bundle" and args[2] == "--capture-dir", "Provide an external bundle and private capture directory"): quit(1); return
	var captures := args[3].replace("\\","/").simplify_path()
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not check(not app.is_empty() and captures.begins_with(app+"/") and DirAccess.dir_exists_absolute(captures) and DisplayServer.get_name() != "headless", "Isolated APPDATA and graphical renderer required"): quit(1); return
	Nav.load_native_if_present()
	var bundle := Menu.Bundle.new()
	# Memory's direct entry loads the menu and its text/fonts, without Home's full character assets.
	if not check(Nav.can_use(&"CharaEngine") and bundle.read_modules(args[1],null,"memory_match") and bundle.modules.has_all(["arcade_menu","texts","fonts"]), "Exchange bundle: "+bundle.error): quit(1); return
	root.get_node("ViewerFonts").bind(bundle.fonts)
	var profile := Menu.Profile.new()
	profile.path = app.path_join("exchange-test-profile.json")
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for locale in ["en", "es"]:
		root.get_node("I18n").apply(locale)
		await process_frame
		await tour(bundle,profile,captures,locale == "es")
		if failures: break
	await process_frame; await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Shop leaked orphans")
	print("Exchange portraits: %d failures, %d -> %d" % [failures,before,after])
	quit(1 if failures else 0)
