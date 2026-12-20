extends "res://tests/customizer_counters_gdext.gd"


func fixture() -> bool:
	if not super(): return false
	if not external_bundle.is_empty(): return true
	var path: String = manifest.modules.ui.timelines.customizer
	var doc := Bundle.DrawData.new().read_object(folder.path_join(path))
	for i in range(76,81):
		var placements: Array = doc.timelines[0].frames[i].placements
		placements.append_array([put(275,24589,"weaponbt1",-335,-38),put(518,27315,"opencustom",-350,-90)])
		placements.sort_custom(func(a,b): return a.depth < b.depth)
	var receiver := put(1,4276,null,-16,-16); receiver.colorTransform.multipliers[3] = 0
	var cells := [put(1,700,null,-36,-16,9),put(2,4277,"closebt",384,-35),put(3,4277,"removebt",8,-35)]
	for i in 20: cells.append(put(4+i,27307,"itemx%d"%(i+1),82*(i%5),55*floori(i/5.0)))
	cells.append_array([put(28,27314,"itemon",0,0),put(30,4277,"leftbt",75,225),put(31,4277,"rightbt",245,225)])
	var tint := put(1,701,"c1",-7,-7,0.5)
	var art := []; art.resize(21); art.fill([tint]); art[20] = [put(1,700,"c2",-6,-6,0.4)]
	var families := []; families.resize(37); families.fill([]); families[36] = [Fixture.placed(1,1502,"itemx")]
	var marker := []; marker.resize(21); marker.fill([])
	for i in 20: marker[i] = [put(1,701,null,82*(i%5)-18,55*floori(i/5.0)-16,0.18)]
	var mask := put(1,27304,null,-16,-16); mask.clipDepth = 3
	var tile := [mask,Fixture.placed(2,27250,"itemx"),Fixture.placed(4,4277,"itembt")]
	doc.timelines.append_array([Fixture.timeline(27315,[[],cells]),Fixture.timeline(27307,[tile,[Fixture.placed(4,4277,"itembt")]]),
		Fixture.timeline(27314,marker),Fixture.timeline(4277,[[receiver]]),Fixture.timeline(27250,families),Fixture.timeline(1502,art)])
	var index := Bundle.DrawData.new().read_object(folder.path_join("ui-index.json"))
	index.assets["27304"] = index.assets["25168"]
	return json("ui-index.json",index) and json(path,doc)


func screen_image() -> Image:
	return root.get_texture().get_image() if DisplayServer.get_name() != "headless" else null


func snapshot(key: String) -> void:
	if capture_dir.is_empty(): return
	var im := screen_image()
	if check(im != null,"Captures require a rendering display"): check(im.save_png(capture_dir.path_join(key+".png")) == OK,"Write opted-in review frame")


func crop(b: Control) -> Image:
	var im := screen_image()
	if im == null: return null
	return im.get_region(Rect2i(b.get_global_rect()).intersection(Rect2i(Vector2i.ZERO,im.get_size())))


func gallery_leaf(view, id: int) -> TextLeaf:
	for node in view.sprites:
		if node is TextLeaf and node.row.id == id: return node
	return null


func pager_ink(ui, s, key: String, id: int, image: Image) -> int:
	var leaf := gallery_leaf(s.picture,id)
	if not check(leaf != null,"Missing pager text: "+key): return 0
	var rect: Rect2 = s.buttons[key].get_rect()
	check(rect.is_equal_approx(ui.bundle.hit_rect(s.tree,s.members[key])),"Translation does not resize or move "+key)
	var xf: Transform2D = s.picture.get_global_transform_with_canvas()*leaf.layout.get_global_transform_with_canvas()
	var box := xf*Rect2(Vector2.ZERO,leaf.layout.size)
	check(s.buttons[key].get_global_rect().encloses(box),"Pager label fits its own pointer target: "+key)
	var ys := Vector2i(image.get_height(),-1)
	var c := leaf.color_for(leaf.runs[0].color)
	var area := Rect2i(box).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var px := image.get_pixel(x,y)
			if maxi(absi(c.r8-px.r8),maxi(absi(c.g8-px.g8),absi(c.b8-px.b8))) <= 30:
				ys = Vector2i(mini(ys.x,y),maxi(ys.y,y)); break
	return maxi(0,ys.y-ys.x+1)


func check_prop_labels(ui, context: String) -> void:
	var es := context.ends_with("-es")
	var panel = ui.panel_controls
	for row in [["txt14.weaponxx",67,"Acc. cercano" if es else "Near prop"],["txt14.rightweaponxx",68,"Acc. lejano" if es else "Far prop"]]:
		check(label(ui,row[0]) == "%s %d/288"%[row[2],panel.value(row[1])],"Compact, distinct prop row headers")
	var smallest := 100
	for i in range(1,4):
		for member in ["xpos","ypos","sizex","rotx"]:
			var leaf := presented(ui,"propadjust%d.%s"%[i,member])
			if not check(leaf != null,"Missing adjustment counter"): return
			var field := leaf.layout.get_child(0) as Label
			var prefix: String = {"xpos":"X","ypos":"Y","sizex":"Escala" if es else "Scale","rotx":"Giro" if es else "Rotation"}[member]
			check(field.text.begins_with(prefix+" ") and field.get_line_count() == 1,"Short single-line adjustment: "+field.text)
			smallest = mini(smallest,field.get_theme_font_size("font_size"))
	check(smallest >= 14,"Adjustment counters remain legible: %d px"%smallest)
	if es:
		var hide := gallery_leaf(ui.skin.views[ui.plane.hosts.customizer],27665)
		check(hide != null and hide.translated_lines == ["Ocultar"],"Hide tab is translated in the panel artwork")
	print(context,": smallest adjustment font ",smallest," local px")


func props(ui, context: String) -> void:
	var p = ui.panel_controls; var picker = p.picker
	var real := not external_bundle.is_empty()
	var art: Variant = p.layer.get_node("weaponbt1")
	var equipped_before := crop(art)
	button_input(art); await settle()
	if not check(is_instance_valid(picker.surface) and picker.window == null,"Props opens inside 28001, not a Window"): return
	var s = picker.surface
	check(s.symbol == 27315 and s.frame == 2 and s.get_parent() == ui.plane.hosts.customizer,"Registered opencustom:2")
	check(s.group == 50 and s.buttons.itemx1.get_global_rect().has_area(),"Near prop recipient and group")
	if real:
		check(picker.maximum == 288,"Authored prop domain")
		var title := gallery_leaf(s.picture,27291)
		check(title != null and title.layout.get_child(0).text == ("Acc. cercano" if context.ends_with("-es") else "Near prop"),"Compact gallery title")
		var image := screen_image()
		if image != null and context.ends_with("-es"):
			var prev := pager_ink(ui,s,"leftbt",27297,image); var next := pager_ink(ui,s,"rightbt",27296,image)
			check(prev > 0 and next >= 0.85*prev and next <= 1.5*prev,"Comparable visible pager ink; Previous %d px, Next %d px"%[prev,next])
			print(context,": pager ink Anterior/Siguiente ",prev,"/",next," px")
	button_input(s.buttons.rightbt); await settle()
	check(picker.page == 2 and p.value(67) == 1 and not s.buttons.itemx1.button_pressed,"Browse without writing or displaying stale marker")
	var sample := crop(s.buttons.itemx1)
	if not real and sample != null:
		var color := Color(str(p.value(413)).trim_prefix("0x"))
		check(sample.get_pixelv(sample.get_size()/2).is_equal_approx(color),"Registered cell paints the active prop's second RGB through the 2/255 mask")
	button_input(s.buttons.itemx1); await settle()
	check(picker.surface == s and p.value(67) == 21 and p.value(68) == 2 and s.buttons.itemx1.button_pressed,"Selection updates only near prop, marker and actor without dismissing")
	snapshot(context+"-props-open")
	button_input(s.buttons.leftbt); await settle()
	if sample != null: diff(sample,crop(s.buttons.itemx1),context,"registered thumbnail",24)
	button_input(s.buttons.leftbt); await settle()
	check(picker.page == ceili(float(picker.maximum)/20) and p.value(67) == 21,"Page wrap preserves selection")
	var last: int = posmod(picker.maximum-1,20)+1
	if last < 20:
		check(s.buttons["itemx%d"%(last+1)].disabled,"Surplus cell on final page is disabled")
		picker.apply(picker.maximum+1)
		check(p.value(67) == 21,"Out-of-domain selection ignored")
	button_input(s.buttons.closebt); await settle()
	check(picker.surface == null and ui.panel_frame == 77 and p.value(67) == 21,"Dismiss returns to Props, not Home")
	snapshot(context+"-props-equipped")
	if real: check_prop_labels(ui,context)
	if real and equipped_before != null: diff(equipped_before,crop(p.layer.get_node("weaponbt1")),context,"equipped prop",24)
	button_input(p.layer.get_node("weaponbt1")); await settle()
	check(picker.page == 2 and picker.surface.buttons.itemx1.button_pressed,"Reopen tracks selected item across pages")
	button_input(picker.surface.buttons.removebt); await settle()
	check(p.value(67) == 0 and p.value(68) == 2 and not picker.surface.buttons.itemx1.button_pressed,"Remove clears one hand only")
	button_input(picker.surface.buttons.closebt); await settle()


func other_selectors(ui) -> void:
	var p = ui.panel_controls; var picker = p.picker
	for row in [["weaponbt2",51,68],["shieldbt",52,71]]:
		button_input(p.layer.get_node(row[0])); await settle()
		if not check(picker.surface != null and picker.surface.group == row[1],"Separate far prop / shield gallery"): return
		button_input(picker.surface.buttons.itemx2); await settle()
		check(p.value(row[2]) == 2 and p.value(67) == 0,"Selection writes the right destination")
		button_input(picker.surface.buttons.closebt); await settle()
	var x: int = p.value(271); var fx: int = p.value(273)
	button_input(p.layer.get_node("leftpropxposbt2")); await settle()
	check(p.value(271) == x+1 and p.value(273) == fx,"Near X adjustment does not move the far prop")
	for row in [["rightpropsizebt1",84,85],["rightproprotbt1",86,87]]:
		var near: int = p.value(row[1]); var far: int = p.value(row[2])
		button_input(p.layer.get_node(row[0])); await settle()
		check(p.value(row[1]) != near and p.value(row[2]) == far,"Independent prop scale and rotation")
	for row in [["subpetbt","studiopet2","changepetbt",53,238],["subobjectsbt","objectbt3","changeobjectbt",54,386]]:
		button_input(p.layer.get_node(row[0])); await settle()
		button_input(p.layer.get_node(row[1])); await settle()
		var model: int = p.entity().modelo
		button_input(p.layer.get_node(row[2])); await settle()
		if not check(picker.surface != null and picker.surface.group == row[3] and picker.maximum == row[4],"Entity uses its own model bank"): return
		check(not picker.surface.buttons.has("removebt"),"No remove action for entity models")
		button_input(picker.surface.buttons.leftbt); await settle()
		check(p.entity().modelo == model and picker.surface.buttons.itemx20.disabled,"Last entity page doesn't change the model")
		button_input(picker.surface.buttons.itemx1); await settle()
		check(p.entity().modelo == (picker.page-1)*20+1,"Model is assigned to the selected entity")
		button_input(picker.surface.buttons.closebt); await settle()
		var pet: bool = row[3] == 53
		button_input(p.layer.get_node("petcolorbt1" if pet else "objectcolorbt1")); await settle()
		var pal = picker.palette
		if not check(pal != null and picker.window == null and pal.buttons.has("extrabt"),"Entity colors use the registered four-channel palette"): return
		button_input(pal.buttons.extrabt); await settle()
		button_input(pal.buttons.colorbt4); await settle()
		check(p.entity()["color 4"] == "0x"+ui.colors[3],"Palette writes the fourth entity channel")
		button_input(pal.buttons.closebta); await settle()
		if pet:
			var depth: int = p.value(217)
			button_input(p.layer.get_node("rightpetposbt")); await settle()
			check(p.value(217) != depth and p.value(102) == 2,"Pet order belongs to the character link, not the model")
	button_input(p.layer.get_node("subeffectsbt")); await settle()
	var front: int = p.value(97)
	button_input(p.layer.get_node("behindeffectbt")); await settle()
	button_input(p.layer.get_node("changespecialbt")); await settle()
	if not check(picker.surface != null and picker.surface.group == 56,"Rear FX gallery"): return
	button_input(picker.surface.buttons.itemx2); await settle()
	check(p.value(263) == 2 and p.value(97) == front,"FX selection is scoped to the chosen layer")
	button_input(picker.surface.buttons.closebt); await settle()
	ui.panel_go(6); await settle()
	var pose: int = p.value(16)
	button_input(p.layer.get_node("rightposebt")); await settle()
	check(p.pose_page == 7 and p.value(16) == pose,"Pose family navigation without assigning")
	button_input(p.layer.get_node("posebt2")); await settle()
	check(p.value(16) == 74 and picker.surface == null and picker.window == null,"Pose selected through 26707, independent of item gallery")
	var facing: int = p.value(18)
	button_input(p.layer.get_node("posemore_flipbt")); await settle()
	check(p.value(18) != facing and p.value(16) == 74,"Character mirror preserves the pose")
	ui.panel_go(108); await settle()
	for row in [["avatarbt",2,"pagebt8","avatarbt1",10,253],["titlebt",3,"rightbt2","titlebt2",12,26],["clubbt",4,"rightbt3","clubbt2",11,22]]:
		ui.panel_write([row[4]],1); ui.panel_redraw(); await settle()
		button_input(p.layer.get_node(row[0])); await settle()
		if not check(picker.surface != null and picker.surface.symbol == 28000 and picker.surface.frame == row[1],"Registered identity gallery"): return
		button_input(picker.surface.buttons[row[2]]); await settle()
		button_input(picker.surface.buttons[row[3]]); await settle()
		check(p.value(row[4]) == row[5],"Identity picks the correct absolute frame")
		if row[1] == 4: button_input(picker.surface.buttons.closebt); await settle()
		else: check(picker.surface == null,"Avatar and title return to the panel on selection")
	ui.panel_go(2); await settle()
	var code_before: String = ui.session.export_offline_code(ui.active).code
	button_input(p.layer.get_node("presetrightbt")); await settle()
	button_input(p.layer.get_node("presetclubbt")); await settle()
	var families = picker.surface
	if not check(families != null and families.symbol == 26532 and families.frame == 2 and picker.window == null,"Preset family picker uses 26532:2 without a Window"): return
	for i in range(1,41):
		var b: Button = families.buttons.get("clubbt%d"%i)
		check(b != null and b.is_visible_in_tree() and not b.disabled,"Reachable family %d"%i)
	check(p.preset_family == 1 and p.preset_page == 2,"Opening the family gallery does not change the preset")
	button_input(families.buttons.clubbt40); await settle()
	check(picker.surface == null and p.preset_family == 40 and p.preset_page == 1 and ui.panel_frame == 2,"Choosing family 40 closes the gallery and resets the preset page")
	check(ui.session.export_offline_code(ui.active).code == code_before,"Family navigation leaves all character fields untouched")


func exercise() -> void:
	var home := new_home(); current_scene = home
	home.select_folder(folder if external_bundle.is_empty() else external_bundle,false)
	home.open_editor(EDITOR,5,"",77); await scene_changed
	var ui = current_scene
	ui.pause_animation(true)
	for resolution in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = resolution
		for lang in ["en","es"]:
			root.get_node("I18n").apply(lang)
			ui.panel_assign({67:1,68:2,412:"0xE06F58",413:"0x4CB3C7"}); ui.panel_go(77); await settle()
			await props(ui,"%dx%d-%s"%[resolution.x,resolution.y,lang])
			if failures: ui.free(); await settle(); return
	if not external_bundle.is_empty(): await other_selectors(ui)
	ui.free(); await settle()
