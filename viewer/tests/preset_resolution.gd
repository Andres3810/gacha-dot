extends "res://tests/customizer_counters_gdext.gd"


func inspect_view(ui, picture, key: String) -> void:
	var xf: Transform2D = picture.get_screen_transform()
	var expected := Vector2i((picture.size * Vector2(xf.x.length(), xf.y.length())).round())
	check(picture.view.size == expected, "Framebuffer covers physical pixels: %s / %s" % [picture.view.size, expected])
	check(picture.get_node("Container").texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and picture.view.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Filter HD leaves once, not the screen-sized composite a second time")
	check(picture.view.render_target_update_mode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ONCE], "Static preset view is not continuously rendered")
	check(preload("res://tests/plane_tooltips.gd").check_visible(ui), "No native tooltip over preset art")
	print("PRESET ", key, " framebuffer=", picture.view.size, " nominal=", picture.size, " layers=", root.find_children("*", "SubViewport", true, false).size(), " vram=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	if DisplayServer.get_name() != "headless": capture_frame(key)


func exercise() -> void:
	var home := new_home(); current_scene = home
	home.select_folder(external_bundle, false)
	if not check(home.bundle.preset_clubs.size() == 40, "HD preset catalog required"): home.free(); return
	home.open_editor(EDITOR, 0, "", 2); await scene_changed; await settle()
	var ui = current_scene; ui.pause_animation(true)
	var refs := [weakref(ui), weakref(ui.session), weakref(ui.bundle)]
	for extent: Vector2i in [Vector2i(1180,760), Vector2i(1280,720), Vector2i(1394,768)]:
		root.size = extent
		for lang: String in ["en", "es"]:
			root.get_node("I18n").apply(lang); await settle()
			var prefix := "%dx%d-%s-" % [extent.x, extent.y, lang]
			var panel = ui.panel_controls
			inspect_view(ui, ui.skin.views[ui.plane.hosts.customizer], prefix+"page")
			button_input(panel.layer.get_node("presetclubbt")); await settle()
			if not check(panel.picker.surface != null and panel.picker.surface.symbol == 26532, "Club selector is mounted"): break
			refs.append(weakref(panel.picker.surface.picture))
			inspect_view(ui, panel.picker.surface.picture, prefix+"clubs")
			button_input(panel.picker.surface.buttons.closebt); await settle()
	ui.free(); await create_timer(0.6).timeout; await settle()
	check(refs.all(func(w): return w.get_ref() == null), "Preset scene, catalog and gallery surfaces released")
