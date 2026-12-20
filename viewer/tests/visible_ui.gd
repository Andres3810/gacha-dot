extends SceneTree
# --resolution WxH --script res://tests/visible_ui.gd -- --external-bundle PATH --language en|es [--captures]
# A copy without the extension uses --without-dll instead of --external-bundle PATH.

const Nav = preload("res://hub/navigation.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const Bundle = preload("res://common/bundle.gd")
const PROPERTIES := ["text","title","placeholder_text","dialog_text","tooltip_text","accessibility_name","accessibility_description"]
var forbidden := RegEx.create_from_string(r"(?i)bundle|oracle|(?:[a-z]:[\\/]|\\\\|(?:res|user)://)|(?:^|\s)/(?:[^\s/]+/)+|\b(?:dll|gdextension|leaf-assets|combat_data|arcade_play|home_bundle|custom_bgs|custom_audio|ui_preferences|mod\.json)\b")
var failures := 0
var screens := 0
var locale := ""
var caps := false
var native := false
var base := ""
var source := ""
var refs := []
var active: Bundle
var editor: RefCounted
var store: RefCounted


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures += 1; push_error(message)
	return ok


func inspect_text(value: String, location: String) -> void:
	if forbidden.search(value) or (not source.is_empty() and source.get_file().length() >= 4 and value.contains(source.get_file())):
		check(false,"Visible internal text on %s: %s" % [location,value])


func visit(node: Node, location: String, collect: Dictionary) -> void:
	if node is CanvasItem and not node.visible or node is Window and not node.visible: return
	# FileDialog is a system file picker. Its title belongs to the game; its OS listing does not.
	if node is FileDialog:
		inspect_text(node.atr(node.title),location); return
	if native and location not in ["Welcome / first start","Welcome / configured","Advanced","Mods","Animator","Clip library","Export destination","Chosen export destination"]:
		if node is LineEdit or node is TextEdit or node is ItemList or node is TabBar or node is OptionButton or node is Slider or node is PanelContainer or node is Panel:
			check(false,"Permanent native control in %s: %s"%[location,node.get_path()])
		if node is Button:
			for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
				if not node.get_theme_stylebox(state) is StyleBoxEmpty:
					check(false,"Native %s paint in %s: %s"%[state,location,node.get_path()]); break
	for key: String in PROPERTIES:
		if key in node and node.get(key) is String:
			var value := str(node.get(key))
			if not value.is_empty(): collect[node.atr(value)] = true
	if node is OptionButton or node is PopupMenu or node is ItemList:
		for i in node.item_count: collect[node.atr(node.get_item_text(i))] = true
	if node is TabBar:
		for i in node.tab_count: collect[node.atr(node.get_tab_title(i))] = true
	if node is TextLeaf:
		if node.translated_lines.is_empty():
			for run_row: Dictionary in node.runs: collect[node.tr(str(run_row.text))] = true
		else:
			for line: String in node.translated_lines: collect[line] = true
	for child in node.get_children(true): visit(child,location,collect)


func settle() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func scan(screen: Node, name: String, expected := "", shot := "") -> void:
	await settle()
	var words := {}; var callback := func(value: String): words[value] = true
	var painters := [screen] + screen.find_children("*","",true,false)
	var watched := []
	for node in painters:
		if node is CanvasItem and node.is_visible_in_tree() and node.has_signal("caption_drawn"):
			watched.append(node); node.connect("caption_drawn",callback); node.queue_redraw()
			if "animator_tab" in node: node.animator_tab.queue_redraw()
	await settle()
	for node in watched: node.disconnect("caption_drawn",callback)
	visit(screen,name,words)
	for value: String in words: inspect_text(value,name)
	if not expected.is_empty(): check(words.keys().any(func(value: String): return expected in value.split("\n")),name+" did not display: "+expected)
	screens += 1
	print("UI screen: ",name)
	if caps and not shot.is_empty():
		var image := root.get_texture().get_image()
		check(image != null and image.get_size() == root.size and image.save_png(base.path_join("cap/%s-%dx%d-%s.png" % [locale,root.size.x,root.size.y,shot])) == OK,"Physical capture: "+shot)


func mount(path: String):
	var screen = load(path).instantiate()
	if path == Nav.HOME: screen.news.path = "res://tests/fixtures/news.json"
	if active != null and "bundle" in screen: screen.bundle = active
	if editor != null and screen.has_method("flush_pending_saves_sync"): screen.session = editor; screen.store = store
	root.add_child(screen); current_scene = screen; refs.append(weakref(screen))
	return screen


func exercise() -> void:
	var title = mount(Nav.TITLE)
	await scan(title,"Welcome / first start",tr("Select Folder"))
	if native:
		title.get_node("Folder").dir_selected.emit(source)
		if not check(title.bundle.folder == source and title.bundle.scale_factor == 2 and title.issue.is_empty(),"Real HD game data required"): return
		active = title.bundle; editor = title.session; store = title.store
		refs.append(weakref(active)); refs.append(weakref(editor))
		await scan(title,"Welcome / configured",tr("Game Data")+": "+tr("Loaded"))
	title.finish_welcome(); await scan(title,"Title"); title.free()
	var home = mount(Nav.HOME)
	if not check(home.stage.nominal == native,"Home artwork state"): return
	await scan(home,"Home","","home")
	var banner = home.plane.controls.bannerbt if native else home.get_node("NewsFallback/Headline")
	home.plane_action("bannerbt",banner)
	var news = home.get_node("NewsPanel"); await scan(news,"News","","news")
	if native and check(news.art != null and not news.get_node("Paper").visible,"Registered news reader"):
		var point: Vector2 = news.art.hits[1].get_global_rect().get_center()
		for down in [true,false]:
			var event := InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT; event.position=point; event.pressed=down; root.push_input(event,true)
		check(news.selected==1 and news.get_node("%Body").text==home.news.entries[1][locale].body,"Read the second local article on its actual receiver")
	news.close(); await settle()
	if native:
		home.plane_action("gift",home.plane.controls.gift); await scan(home,"Gift tray")
		if check(is_instance_valid(home.tray_close),"Gift artwork has an interactive close"):
			for down in [true,false]:
				var event := InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT; event.position=home.tray_close.get_global_rect().get_center(); event.pressed=down; root.push_input(event,true)
			await settle(); check(not home.get_node("%Popovers").visible,"Physical close on the gift artwork")
	home.open_options(); var options = home.get_node("%OptionsPanel")
	if not check(options.is_visible_in_tree() and options.get_node("Art").art_mode == native,"Actual Options panel"): return
	await scan(options,"Options",(tr("Game Data")+": "+tr("Loaded")) if native else tr("Not selected"),"options")
	home.open_advanced(); await scan(home.advanced,"Advanced",tr("Mods")); home.open_mods(); await scan(home.mods_page,"Mods",tr("Reload mods"))
	home.close_panel(); await settle()
	home.plane_action("profilebt",home.plane.controls.profilebt if native else home.get_node("%ProfileFallback"))
	var profile = home.get_node("PlayerProfile"); await scan(profile,"Profile")
	if profile.art_mode:
		check(not profile.get_node("Card").is_visible_in_tree() and not profile.plane.buttons.has("characters") and not profile.plane.buttons.has("records"),"No client tabs over 28729:2")
	else:
		profile.show_page(true); await scan(profile,"Character sheet")
	profile.close(); await settle()
	home.open_arcade_menu(); var menu = home.get_node("%GamePanel"); await scan(menu,"Mini Games"); menu.open_shop(); await scan(menu,"Exchange Shop"); home.free()
	var custom = mount("res://customizer/customizer.tscn"); await scan(custom,"Customizer")
	if native:
		custom.panel_go(2); await scan(custom,"Presets"); custom.panel_go(108); await scan(custom,"Character profile")
	custom.free()
	var studio = mount(Nav.STUDIO); check(studio.operational == native,"Studio artwork state"); await scan(studio,"Studio")
	if native:
		if not check(root.get_node("I18n").choose_animator(true),"Enable Animator in isolated profile"): return
		studio.open_animator(); var animator = studio.animator
		if not check(is_instance_valid(animator) and animator.operational,"Animator available"): return
		await scan(animator,"Animator",tr("Clip library")); animator.plane.refresh_library(); await scan(animator,"Clip library",tr("Load clip"))
		animator.plane.command("dismiss"); animator.open_export(); var panel = animator.export_panel
		await scan(panel,"Export destination",tr("Destination")+": "+tr("Default folder"))
		panel.folder_chosen(true,PackedStringArray([source]),0)
		await scan(panel,"Chosen export destination",tr("Destination")+": "+tr("Selected folder")); panel.dismiss(); animator.close_editor()
	studio.free()
	var gacha = mount(Nav.GACHA); await scan(gacha,"Gacha")
	if native:
		check(gacha.phase == "selector","Gacha artwork state"); gacha.act("info"); check(gacha.rates,"Draw rates modal"); await scan(gacha,"Draw rates")
	gacha.free()
	var units = mount(Nav.UNITS); await scan(units,"Units")
	if native:
		check(units.scene_frame == 21,"Units artwork state"); units.act("open_enhance"); check(units.modal == "enhance","Enhance modal"); await scan(units,"Enhance")
	units.free()
	for game: String in Nav.GAMES:
		var screen = mount(Nav.GAMES[game][0]); await scan(screen,game)
		if native: check(screen.plane != null,game+" artwork state")
		if native and game == "Memory Match" and screen.plane != null:
			screen.plane.start(); screen.plane.open_confirm(); check(screen.plane.dialog,"Mini game exit confirmation"); await scan(screen,"Mini game exit confirmation")
		screen.free()
	active = null; editor = null; store = null


func run() -> void:
	base = OS.get_environment("MATRIX_CASE").replace("\\","/").simplify_path()
	var args := OS.get_cmdline_user_args(); var i := args.find("--language"); var b := args.find("--external-bundle")
	if not check(base.is_absolute_path() and FileAccess.file_exists(base.path_join(".gacha-qa")) and OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base.to_lower()+"/"),"Isolated matrix case required"): quit(1); return
	if not check(i >= 0 and i+1 < args.size() and args[i+1] in ["en","es"],"Expected --language en|es"): quit(1); return
	locale = args[i+1]; caps = args.has("--captures"); native = not args.has("--without-dll")
	Nav.load_native_if_present(); set_meta(Nav.FROM_MENU,true); root.get_node("I18n").apply(locale)
	if not check(Nav.can_use(&"CharaEditorSession") == native and (not caps or DisplayServer.get_name() != "headless"),"Unexpected test variant"): quit(1); return
	if native:
		if not check(b >= 0 and b+1 < args.size(),"Expected --external-bundle PATH"): quit(1); return
		source = args[b+1].replace("\\","/").simplify_path()
		if not check(source.is_absolute_path() and source.get_file() == "bundle-all-612c-2x","Use the approved HD game data"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await exercise()
	if current_scene != null: current_scene.free()
	active = null; editor = null; store = null
	await settle(); check(refs.all(func(ref: WeakRef): return ref.get_ref() == null),"A screen or its game data was retained")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before == 0 and after == 0,"Orphan count")
	print("VISIBLE_UI failures=%d locale=%s screens=%d orphans=%d->%d"%[failures,locale,screens,before,after]); quit(int(failures>0))
