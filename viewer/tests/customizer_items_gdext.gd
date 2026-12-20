extends "res://tests/customizer_plane_gdext.gd"

const Visuals = preload("res://customizer/item_visuals.gd")


func fixture() -> bool:
	if not super(): return false
	var ui: Dictionary = manifest.modules.ui.timelines
	var index := Bundle.DrawData.new().read_object(folder.path_join(ui.customizer))
	for i in range(10,15):
		var ps: Array = index.timelines[0].frames[i].placements
		ps.append_array([put(131,27251,"rearhairx",-270,14),put(413,24589,"rearhairbt",-270,14),put(415,24589,"rearhaircolorbt1",-200,14),put(490,702,null,900,900)])
	var shape := put(1,700,null,-16,-16)
	var bank := []; bank.resize(23); bank.fill([shape]); bank[20] = [put(1,701,null,-16,-16)]
	var mask := put(5,26726,null,-16,-16); mask.clipDepth = 28
	var gloss := put(2,701,null,-16,-16); gloss.colorTransform.multipliers = [0,0,0,0.3]
	var data := Bundle.DrawData.new().read_object(folder.path_join("ui-index.json"))
	data.assets["26726"] = data.assets["25168"]
	if not json("ui-index.json",data): return false
	index.timelines.append_array([Fixture.timeline(27251,[[mask,Fixture.placed(6,27250,"itemx"),put(29,26517,"colorx1",70,0)]]),
		Fixture.timeline(26517,[[Fixture.placed(1,26515,"colorx"),gloss]]),Fixture.timeline(26515,[[shape]]),Fixture.timeline(27250,[[Fixture.placed(1,1500,"itemx")]]),Fixture.timeline(1500,bank)])
	for ps: Dictionary in index.timelines[0].frames: ps.placements.sort_custom(func(a,b): return a.depth < b.depth)
	for tl: Dictionary in index.timelines:
		if tl.symbolId == 24589: tl.frames[0].placements[0].colorTransform.multipliers[3] = 0
	if not json(ui.customizer,index): return false
	if not tree(ui.palette,28343,[Fixture.timeline(28343,[[],[put(1,24589,"colorbt3",440,120),put(2,24589,"closebta",750,80)]]),Fixture.timeline(24589,[[shape]])]): return false
	# This fixture uses flat synthetic shapes, including shared PNGs and the low-alpha mask.
	var scaled := {}
	var indices := {}
	for module: Dictionary in manifest.modules.values():
		if module.has("leaf_assets"): indices[module.leaf_assets] = true
	for path: String in indices:
		var leaves := Bundle.DrawData.new().read_object(folder.path_join(path))
		for leaf: Dictionary in leaves.assets.values():
			var png := folder.path_join(path).get_base_dir().path_join(leaf.png)
			if leaf.type != "shape" or scaled.has(png): continue
			var image := Image.load_from_file(png)
			image.resize(ceili(leaf.width*2),ceili(leaf.height*2),Image.INTERPOLATE_NEAREST)
			if not check(image.save_png(png) == OK,"Write 2x synthetic shape"): return false
			scaled[png] = true
		leaves.scale = 2
		if not json(path,leaves): return false
	manifest.scale = 2
	return json("bundle.json",manifest)


func chip(ui, label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle()
	var position: Vector2 = ui.plane.hosts.customizer.get_global_transform_with_canvas()*Vector2(-200,14)
	var pixel := root.get_texture().get_image().get_pixelv(Vector2i(position)).to_html(false)
	check(pixel == str(ui.values.rearHairRgb1).trim_prefix("0x").to_lower(),label+": "+pixel+" vs "+str(ui.values.rearHairRgb1))


func exercise() -> void:
	var home := new_home(); current_scene = home
	home.select_folder(folder,false)
	home.open_editor(EDITOR,2,"",11); await scene_changed
	var ui = current_scene
	# A reachable text leaf activates the same authored-text branch as a texts bundle.
	ui.bundle.texts = Bundle.TextBank.new()
	ui.bundle.texts.entries[702] = {"id":702,"tag":"DefineText","bounds":[0,0,1,1],"text_matrix":[1,0,0,1,0,0],"runs":[]}
	ui.panel_go(11); await settle()
	var refs := [weakref(ui.bundle),weakref(ui.panel_controls.visuals)]
	check(ui.panel_controls.authored_text,"Fixture reaches the authored text branch")
	ui.panel_write([23],1); ui.panel_redraw(); await settle()
	if DisplayServer.get_name() != "headless":
		var pos: Vector2 = ui.plane.hosts.customizer.get_global_transform_with_canvas()*Vector2(-270,14)
		check(root.get_texture().get_image().get_pixelv(Vector2i(pos)).to_html(false) == INK.to_html(false),"Equipped item visible through low-alpha geometric mask")
	var first: String = ui.values.rearHairRgb1
	await chip(ui,"Initial RGB")
	panel_click(ui,Vector2(-200,14)); await settle()
	if not check(is_instance_valid(ui.modal) and ui.modal.buttons.has("colorbt3"),"Palette from real receptor"): ui.free(); return
	click_at(ui.modal.buttons.colorbt3.get_global_rect().get_center()); await settle()
	click_at(ui.modal.buttons.closebta.get_global_rect().get_center()); await settle()
	check(first != ui.values.rearHairRgb1 and ui.values.rearHairRgb1 == "0x"+ui.colors[2],"Palette writes source field")
	await chip(ui,"After palette")
	click_at(ui.plane.buttons.rightbt.get_global_rect().get_center()); await settle()
	check(ui.active == 1 and ui.values.rearHairRgb1 == first,"Different slot and unchanged RGB")
	await chip(ui,"After slot change")
	var tokens: PackedStringArray = ui.session.export_offline_code(1).code.split("|")
	tokens[281] = "F0B088"; ui.get_node("%ImportText").text = "|".join(tokens); ui.import_code()
	check(ui.values.rearHairRgb1 == "0xF0B088","Imported RGB")
	await chip(ui,"After import")
	panel_click(ui,Vector2(-270,14)); await settle()
	var picker = ui.panel_controls.picker
	if not check(is_instance_valid(picker.window) and picker.grid.get_child(0).has_node("ItemArt"),"Actual gallery art mounted"): ui.free(); return
	var picture = picker.grid.get_child(0).get_node("ItemArt")
	refs.append(weakref(picture)); refs.append(weakref(picture.batch)); refs.append(weakref(picture.batch.textures["700"]))
	if DisplayServer.get_name() != "headless":
		var img: Image = picture.view.get_texture().get_image()
		check(img.get_pixelv(img.get_size()/2).to_html(false) == INK.to_html(false),"Page 1 art framebuffer")
	picker.turn(1); await settle()
	picture = picker.grid.get_child(0).get_node("ItemArt")
	if DisplayServer.get_name() != "headless":
		var img: Image = picture.view.get_texture().get_image()
		check(img.get_pixelv(img.get_size()/2).to_html(false) == ALT.to_html(false),"Page 2 distinct art framebuffer")
	check(not picker.grid.get_child(3).has_node("ItemArt"),"No invented frame 24")
	picker.turn(-1); await settle()
	check(refs[3].get_ref() == picker.grid.get_child(0).get_node("ItemArt").batch,"Repeated page reuses composition")
	picker.close(); picker = null; picture = null
	ui.bundle = Bundle.new(); ui.empty_view(""); await settle()
	check(refs[0].get_ref() == null and refs[3].get_ref() == null and refs[4].get_ref() == null,"Replacing the bundle drops the previous art while the editor is still alive")
	ui.free(); await settle()
	check(refs.all(func(w): return w.get_ref() == null),"Gallery views, batch, texture, cache and bundle released")
