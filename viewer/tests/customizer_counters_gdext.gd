extends "res://tests/customizer_plane_gdext.gd"

const Visuals = preload("res://customizer/item_visuals.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const SYNTH_TEXT := 702
var external_bundle := ""
var capture_dir := ""


func fixture() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--external-bundle" in args:
		var i := args.find("--external-bundle")+1
		if not check(i < args.size(),"Missing external bundle"): return false
		external_bundle = args[i]
		# Opt-in screenshots go to an existing private review directory, never to the input bundle.
		if "--capture-dir" in args:
			i = args.find("--capture-dir")+1
			if not check(i < args.size(),"Missing private capture directory"): return false
			capture_dir = args[i].replace("\\","/").simplify_path()
			var profile := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
			if not check(not profile.is_empty() and capture_dir.is_absolute_path() and capture_dir.begins_with(profile+"/") and DirAccess.dir_exists_absolute(capture_dir),"Captures require a directory in the isolated APPDATA"): return false
		return true
	if not super(): return false
	var path: String = manifest.modules.ui.timelines.customizer
	var doc := Bundle.DrawData.new().read_object(folder.path_join(path))
	var frames: Array = doc.timelines[0].frames
	for i in range(10,15):
		var ps: Array = frames[i].placements
		ps.append_array([put(400,1500,"txt1",-350,30),put(413,24589,"rearhairbt",-270,14),put(411,24589,"rightrearhairbt",-200,14)])
		ps.sort_custom(func(a,b): return a.depth<b.depth)
	# Reuse one edit definition at two positions, with a misleading design-time denominator.
	doc.timelines.append(Fixture.timeline(1500,[[put(1,SYNTH_TEXT,"rearhairxx",0,0),put(2,SYNTH_TEXT,"fronthairxx",160,0)]]))
	for i in range(15,20):
		var ps: Array = frames[i].placements
		ps.append_array([put(400,1501,"txt2",-350,30),put(413,24589,"eyesbt",-270,14),put(423,24589,"eyes2bt",-180,14)])
		ps.sort_custom(func(a,b): return a.depth<b.depth)
	doc.timelines.append(Fixture.timeline(1501,[[put(1,SYNTH_TEXT,"eyesxx",0,0),put(2,SYNTH_TEXT,"righteyexx",160,0)]]))
	return json(path,doc)


func button_input(b: Button) -> bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"Visible, enabled pointer target"): return false
	var vp := b.get_viewport()
	var point := b.get_global_transform_with_canvas() * (b.size/2)
	var embedded := vp is Window and vp != root and (vp as Window).is_embedded()
	if embedded:
		# Embedded windows have their own focus and accept actions. Exercise the real
		# button (not pressed.emit() or the gallery callback), also without an OS cursor.
		b.grab_focus()
		if not check(b.has_focus(),"Keyboard focus inside the modal gallery"): return false
		for down in [true,false]:
			var key := InputEventKey.new(); key.keycode = KEY_ENTER; key.pressed = down
			vp.push_input(key,true)
		return true
	var motion := InputEventMouseMotion.new(); motion.position = point
	vp.push_input(motion,true)
	var hovered := vp.gui_get_hovered_control()
	if not check(hovered == b or (hovered != null and b.is_ancestor_of(hovered)),"Hit target: %s at %s (got %s)" % [b.name,point,hovered]): return false
	for down in [true,false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.position = point; e.pressed = down
		vp.push_input(e,true)
	return true


func presented(ui, path: String) -> TextLeaf:
	var panel = ui.panel_controls
	var target := Visuals.locate(panel.tree,ui.panel_frame,path)
	var view = ui.skin.views[ui.plane.hosts.customizer]
	for node in view.sprites:
		if node is TextLeaf and node.row.id == target.get("id") and Bundle.placement_matrix(node.command).is_equal_approx(target.xf): return node
	return null


func label(ui, path: String) -> String:
	var leaf := presented(ui,path)
	if not check(leaf != null and leaf.is_visible_in_tree() and leaf.layout.get_child_count() == 1,"Missing presented text: "+path): return ""
	return (leaf.layout.get_child(0) as Label).text


func capture_frame(key: String) -> Image:
	if DisplayServer.get_name() == "headless": return null
	var image := root.get_texture().get_image()
	if not capture_dir.is_empty(): check(image.save_png(capture_dir.path_join(key+".png")) == OK,"Save temporary review frame")
	return image


func text_crop(ui, leaf: TextLeaf, image: Image) -> Image:
	if image == null or leaf == null: return null
	var view = ui.skin.views[ui.plane.hosts.customizer]
	var global: Transform2D = view.get_global_transform_with_canvas() * leaf.get_global_transform_with_canvas()
	var area := Rect2i(global * Rect2(Vector2.ZERO,leaf.box.size)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	return image.get_region(area) if check(area.has_area(),"Counter box on screen") else null


func diff(before: Image, after: Image, context: String, region := "text box", minimum_delta := 1) -> void:
	if DisplayServer.get_name() == "headless": return
	if not check(before != null and after != null and before.get_size() == after.get_size(),"Same screen-space "+region): return
	var pixels := 0
	for y in before.get_height():
		for x in before.get_width():
			var a := before.get_pixel(x,y); var b := after.get_pixel(x,y)
			var delta := maxi(absi(a.r8-b.r8),maxi(absi(a.g8-b.g8),absi(a.b8-b.b8)))
			pixels += int(delta >= minimum_delta)
	var min_pixels := ceili(before.get_width()*before.get_height()*0.01) if minimum_delta > 1 else 1
	check(pixels >= min_pixels,"Insufficient visible change inside "+region+": "+context)
	print(context,": ",pixels," changed pixels inside the ",region," (RGB delta >= ",minimum_delta,")")


func import_value(ui, edits: Dictionary) -> void:
	var tokens: PackedStringArray = ui.session.export_offline_code(ui.active).code.split("|")
	for index: int in edits: tokens[index] = str(edits[index])
	ui.get_node("%ImportText").text = "|".join(tokens)
	check(ui.import_code(),"Import fixture through the editor codec"); await settle()


func gallery_open(picker) -> bool:
	if external_bundle.is_empty(): return is_instance_valid(picker.window) and picker.window.visible
	return is_instance_valid(picker.surface) and picker.surface.is_visible_in_tree() and picker.window == null


func gallery_control(picker, key: String) -> Button:
	if is_instance_valid(picker.surface): return picker.surface.buttons[key]
	if key.begins_with("itemx"): return picker.grid.get_child(key.trim_prefix("itemx").to_int()-1)
	return picker.page_label.get_parent().get_child({"leftbt":0,"rightbt":2,"closebt":-1}[key])


func select_gallery(picker, cell: int) -> void:
	button_input(gallery_control(picker,"itemx%d"%cell)); await settle()
	if not external_bundle.is_empty():
		if not check(gallery_open(picker),"Selecting an item leaves the registered gallery open"): return
		button_input(gallery_control(picker,"closebt")); await settle()


func round_trip(ui, context: String) -> void:
	const PATH := "txt1.rearhairxx"
	const OTHER := "txt1.fronthairxx"
	var panel = ui.panel_controls
	ui.panel_go(11); await settle()
	var original: int = ui.values.rearHairId
	var total: int = ui.catalog[23].max
	var max_front: int = ui.catalog[22].max
	var baseline := label(ui,PATH); var other := label(ui,OTHER)
	check(baseline.ends_with(" %d/%d" % [original,total]) and other.ends_with(" %d/%d" % [ui.values.frontHairId,max_front]),"Bound before editing; separate hair counters")
	var before := text_crop(ui,presented(ui,PATH),capture_frame(context+"-before"))
	if not external_bundle.is_empty():
		check(baseline.begins_with("Pelo trasero" if context.ends_with("es") else "Rear Hair"),"Caption follows selected language")
	button_input(panel.layer.get_node("rightrearhairbt")); await settle()
	var stepped: int = ui.values.rearHairId
	check(stepped != original and label(ui,PATH).ends_with(" %d/%d" % [stepped,total]) and label(ui,OTHER) == other,"Only the edited counter changes")
	button_input(panel.layer.get_node("rearhairbt")); await settle()
	var picker = panel.picker
	if not check(gallery_open(picker),"Gallery opened by pointer"): return
	var old_page: int = picker.page
	if external_bundle.is_empty(): check(picker.selection_label.is_visible_in_tree() and picker.selection_label.text.ends_with("%d / %d" % [stepped,total]),"Fallback selection label")
	check(picker.chosen == stepped and picker.maximum == total,"Selection and domain on entry")
	button_input(gallery_control(picker,"rightbt")); await settle()
	var page: int = old_page%ceili(float(total)/20)+1
	var chosen := (page-1)*20+1
	var page_text: String = picker.surface.page_text if picker.surface else picker.page_label.text.replace(" ","")
	check(page_text == "%d/%d" % [page,ceili(float(total)/20)] and picker.chosen == stepped and ui.values.rearHairId == stepped,"Actual page text changes without equipping a piece")
	await select_gallery(picker,1)
	check(not gallery_open(picker) and ui.session.get_field(ui.active,23).value == chosen and label(ui,PATH).ends_with(" %d/%d" % [chosen,total]),"Real gallery selection reaches slot and displayed text")
	check(other == label(ui,OTHER),"Unselected instance unchanged after gallery selection")
	diff(before,text_crop(ui,presented(ui,PATH),capture_frame(context+"-after")),context)
	button_input(panel.layer.get_node("rearhairbt")); await settle()
	check(picker.chosen == chosen and gallery_control(picker,"itemx1").button_pressed,"Reopening shows the new equipped ID, page and selected cell")
	button_input(gallery_control(picker,"closebt")); await settle()
	button_input(ui.plane.buttons.rightbt); await settle()
	check(ui.active == 1 and label(ui,PATH).ends_with(" %d/%d" % [ui.values.rearHairId,total]),"Switched slot display")
	await import_value(ui,{23:7,22:9})
	check(label(ui,PATH).ends_with(" 7/%d" % total) and label(ui,OTHER).ends_with(" 9/%d" % max_front),"Imported values reach both painted fields")
	button_input(ui.plane.buttons.leftbt); await settle()
	check(ui.active == 0 and label(ui,PATH).ends_with(" %d/%d" % [chosen,total]),"Returning to first slot restores its selection")
	# Restore the first fixture slot so both languages and resolutions traverse the same transition.
	await import_value(ui,{23:original})


func object_model(ui, context: String) -> void:
	var panel = ui.panel_controls
	ui.panel_go(100); await settle()
	button_input(panel.layer.get_node("objectbt3")); await settle()
	if not check(ui.panel_frame == 103 and panel.selected_object == 3,"Open the third entity for editing"): return
	var prefix := "Objeto " if context.ends_with("es") else "Object "
	check(panel.entity().modelo == 3 and label(ui,"objectxx") == prefix+"3/386","Original entity model in the actual text field")
	var tint := label(ui,"tintobjectxx")
	var before := capture_frame(context+"-object-before")
	var before_text := text_crop(ui,presented(ui,"objectxx"),before)
	var holder := Visuals.locate(panel.tree,103,"objecta")
	var model := Visuals.Geometry.named(panel.tree,holder.id,1,"objectx")
	var bounds: Rect2 = ui.bundle.hit_rect(panel.tree,model,3).merge(ui.bundle.hit_rect(panel.tree,model,21))
	var art_box := Rect2i(ui.plane.hosts.customizer.get_global_transform_with_canvas() * holder.xf * bounds)
	var before_art: Image
	var before_large: Image
	var large := Visuals.locate(panel.tree,103,"objectbox")
	var aperture := Rect2()
	for child: Dictionary in Bundle.placements(panel.tree,large.id):
		if int(child.symbolId) == 27871: aperture = ui.bundle.hit_rect(panel.tree,child)
	var large_box := Rect2i(ui.plane.hosts.customizer.get_global_transform_with_canvas() * large.xf * aperture)
	if before != null:
		if not check(art_box.has_area() and Rect2i(Vector2i.ZERO,before.get_size()).encloses(art_box),"Object preview is inside the presented frame"): return
		if not check(large_box.has_area() and not large_box.intersects(art_box) and Rect2i(Vector2i.ZERO,before.get_size()).encloses(large_box),"Large model aperture is distinct and on screen"): return
		before_art = before.get_region(art_box)
		before_large = before.get_region(large_box)
	button_input(panel.layer.get_node("changeobjectbt")); await settle()
	var picker = panel.picker
	if not check(gallery_open(picker) and picker.chosen == 3 and picker.maximum == 386,"G54 opens on the equipped model"): return
	button_input(gallery_control(picker,"rightbt")); await settle()
	check(picker.surface.page_text == "2/20" and panel.entity().modelo == 3,"Paging alone does not equip an object")
	await select_gallery(picker,1)
	check(not gallery_open(picker) and panel.entity().modelo == 21 and label(ui,"objectxx") == prefix+"21/386","G54 changes the selected entity model and its presented label")
	check(label(ui,"tintobjectxx") == tint,"Tint did not cause the visible change")
	var after := capture_frame(context+"-object-after")
	diff(before_text,text_crop(ui,presented(ui,"objectxx"),after),context+" object")
	# A 2/255 mask applied as opacity produces non-identical but unreadable pixels.
	if after != null:
		diff(before_art,after.get_region(art_box),context+" object","catalog tile",32)
		diff(before_large,after.get_region(large_box),context+" object","large model aperture",32)
	ui.panel_go(100); await settle()
	button_input(panel.layer.get_node("objectbt2")); await settle()
	check(label(ui,"objectxx") == prefix+"2/386","Adjacent object is untouched")
	ui.panel_go(100); await settle()
	button_input(panel.layer.get_node("objectbt3")); await settle()
	check(label(ui,"objectxx") == prefix+"21/386","Third object retains its model on re-entry")
	button_input(panel.layer.get_node("changeobjectbt")); await settle()
	button_input(gallery_control(picker,"leftbt")); await settle()
	await select_gallery(picker,3)
	check(label(ui,"objectxx") == prefix+"3/386","Restore comparable starting state for each size and language")


func audit_real(ui) -> void:
	var n := 0
	for frame: int in ui.panel_controls.Table.SECTIONS:
		if frame == 1: continue
		ui.panel_go(frame)
		var panel = ui.panel_controls
		var values: Dictionary = panel.counters.values(panel)
		for path: String in values:
			var leaf := presented(ui,path)
			if not check(leaf != null and leaf.command.get("text_value") == values[path],"Unbound physical recipient %d:%s" % [frame,path]): continue
			if not str(values[path]).is_empty() and not str(values[path]).contains("\n"):
				check(label(ui,path) == values[path],"Wrong label node %d:%s" % [frame,path])
			n += 1
	check(n == 158,"All 133 audited indicator paths and 25 data fields in one sweep")
	print("Checked ",n," bound text placements in 25 editor entries")
	await paired_eyes(ui)
	await more_real_branches(ui)


func paired_eyes(ui) -> void:
	ui.panel_go(16); await settle()
	button_input(ui.panel_controls.layer.get_node("eyesbt")); await settle()
	var picker = ui.panel_controls.picker
	if not check(gallery_open(picker),"Paired eye gallery"): return
	await select_gallery(picker,5)
	check(label(ui,"txt2.eyesxx").ends_with(" 5/125") and label(ui,"txt2.righteyexx").ends_with(" 5/125"),"Paired change updates both counters")
	button_input(ui.panel_controls.layer.get_node("eyes2bt")); await settle()
	await select_gallery(picker,9)
	check(label(ui,"txt2.eyesxx").ends_with(" 5/125") and label(ui,"txt2.righteyexx").ends_with(" 9/125"),"Second eye has an independent display")


func more_real_branches(ui) -> void:
	ui.panel_go(82); await settle()
	var front := label(ui,"specialxx")
	button_input(ui.panel_controls.layer.get_node("behindeffectbt")); await settle()
	button_input(ui.panel_controls.layer.get_node("rightspecialbt")); await settle()
	check(label(ui,"specialxx").ends_with(" %d/113" % ui.panel_controls.value(263)),"Rear FX recipient is not front FX")
	button_input(ui.panel_controls.layer.get_node("fronteffectbt")); await settle()
	check(label(ui,"specialxx") == front,"Front layer unchanged")
	ui.panel_go(6); await settle()
	button_input(ui.panel_controls.layer.get_node("rightposebt")); await settle()
	check(label(ui,"posesx.pagex") == "7/50" and label(ui,"posesx.posex") != "Standing","Family navigation uses real page boundaries")
	await import_value(ui,{16:97}); check(label(ui,"posesx.pagex") == "9/50","Import changes pose page without changing section or slot")
	ui.panel_go(31); await settle()
	button_input(ui.panel_controls.layer.get_node("adjbt1")); await settle()
	button_input(ui.panel_controls.layer.get_node("adjrightbt")); await settle()
	check(label(ui,"adjxpos") == "X +1" and label(ui,"adjrot").ends_with(" 1/30"),"Signed offset and frame-based angle for bangs")
	ui.panel_go(54); await settle()
	var near_leg := label(ui,"txt9.pantsxx")
	button_input(ui.panel_controls.layer.get_node("rightpantsbt2")); await settle()
	check(label(ui,"txt9.pantsxx") == near_leg and label(ui,"txt9.rightpantsxx").ends_with(" %d/%d" % [ui.panel_controls.value(48),ui.catalog[48].max]),"Far leg does not read the near one")
	ui.panel_go(100); await settle()
	button_input(ui.panel_controls.layer.get_node("objectbt3")); await settle()
	check(label(ui,"objectxx").ends_with(" 3/386"),"Entity model belongs to the selected object")
	button_input(ui.panel_controls.layer.get_node("righttintobjectbt")); await settle()
	check(label(ui,"tintobjectxx").ends_with(" 5%"),"Object tint is in five-percent units")
	ui.panel_go(94); await settle()
	button_input(ui.panel_controls.layer.get_node("studiopet2")); await settle()
	check(label(ui,"petxx").ends_with(" 2/238"),"Equipped pet is distinct from object and character")
	button_input(ui.panel_controls.layer.get_node("petchatbubblebt")); await settle()
	button_input(ui.panel_controls.layer.get_node("petpopupchat_rightnamefontbt")); await settle()
	check(label(ui,"petpopupchat.namefontxx").ends_with(" 2/20"),"Pet font indicator uses the edited entity rather than the character's chat settings")


func exercise() -> void:
	var home := new_home(); current_scene = home
	home.select_folder(folder if external_bundle.is_empty() else external_bundle,false)
	home.open_editor(EDITOR,2,"",11); await scene_changed
	var ui = current_scene
	if external_bundle.is_empty():
		ui.bundle.texts = Bundle.TextBank.new()
		ui.bundle.texts.entries[SYNTH_TEXT] = {"tag":"DefineEditText","id":SYNTH_TEXT,"bounds":[0,0,145,30],"initial_text":"Test 100/100","html":false,"font_id":null,"font_height":18,"color":[255,255,255,255],"align":"center","left_margin":0,"right_margin":0,"indent":0,"leading":0,"multiline":false,"word_wrap":false}
	elif not check(ui.bundle.texts != null and ui.bundle.source_hash == Bundle.FontBank.SOURCE,"Audited external bundle with texts required"): ui.free(); return
	ui.pause_animation(true)
	for res: Vector2i in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = res
		for lang: String in ["en","es"]:
			root.get_node("I18n").apply(lang)
			var context := "%dx%d-%s" % [res.x,res.y,lang]
			await round_trip(ui,context)
			if not failures and not external_bundle.is_empty(): await object_model(ui,context)
			if failures: ui.free(); await settle(); return
	if not external_bundle.is_empty(): await audit_real(ui)
	else: await paired_eyes(ui)
	ui.free(); await settle()
