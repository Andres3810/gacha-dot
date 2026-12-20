extends "res://tests/customizer_counters_gdext.gd"


func quiet() -> void:
	await settle()
	for i in 120:
		if not root.get_node("ViewerPointer").plane.get_child_count(): break
		await process_frame
	check(not root.get_node("ViewerPointer").plane.get_child_count(),"Pointer animation finished")
	await settle()


func press(ui, key: String) -> void:
	button_input(ui.panel_controls.layer.get_node(key)); await quiet()


func aperture(ui, modal: bool) -> Rect2i:
	var panel = ui.panel_controls
	var holder := Visuals.locate(panel.tree,103,"objectbox")
	var xf: Transform2D = holder.xf
	if modal: xf.origin = Vector2(-560,-10)
	for mask: Dictionary in Bundle.placements(panel.tree,holder.id):
		if mask.symbolId == 27871: return Rect2i(panel.host.get_global_transform_with_canvas()*xf*ui.bundle.hit_rect(panel.tree,mask))
	return Rect2i()


func stage_crop(area: Rect2i) -> Image:
	return root.get_texture().get_image().get_region(area)


func difference(a: Image,b: Image,threshold := 24) -> Dictionary:
	var count := 0; var box := Rect2i()
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x,y); var d := b.get_pixel(x,y)
			if maxi(absi(c.r8-d.r8),maxi(absi(c.g8-d.g8),absi(c.b8-d.b8))) < threshold: continue
			var point := Rect2i(x,y,1,1); box = box.merge(point) if count else point
			count += 1
	return {"n":count,"box":box}


func figure(ui, modal: Control, tag: String) -> Image:
	var in_modal := is_instance_valid(modal)
	var area := aperture(ui,in_modal)
	if not check(area.has_area() and Rect2i(Vector2i.ZERO,root.size).encloses(area),tag+" visible aperture"): return null
	var host = modal.get_node_or_null("ObjectPreview") if in_modal else ui.panel_controls.host
	if not check(host != null,tag+" live selected model next to options"): return null
	check(ui.stage.views[1].is_visible_in_tree() != in_modal,tag+" object and actor workspaces do not overlap")
	var clips = modal.clips if in_modal else ui.skin
	var view = clips.views.get(host)
	if not check(view != null,tag+" model draw list"): return null
	var full := capture_frame(tag).get_region(area)
	var hidden := []
	for i in view.batch.items.size():
		var item: Dictionary = view.batch.items[i]
		if not item.masks.any(func(g): return view.batch.masks[g].any(func(c): return c.symbol_id == 27871)): continue
		if view.sprites[i] != null and view.sprites[i].visible:
			hidden.append(view.sprites[i]); view.sprites[i].hide()
	await settle()
	var delta := difference(full,stage_crop(area),32)
	for node in hidden: node.show()
	await settle()
	check(delta.n > 500 and Rect2i(Vector2i.ZERO,area.size).grow(-2).encloses(delta.box),tag+" complete unclipped silhouette, not card/shadow: "+str(delta))
	print(tag," coverage=",delta.n," bbox=",delta.box," aperture=",area.size)
	return full


func changed_pixels(before: Image, after: Image, tag: String, minimum := 32, threshold := 24) -> void:
	if before == null or after == null: return
	var n := int(difference(before,after,threshold).n)
	check(n >= minimum,tag+" expected visible change, got "+str(n)); print(tag," delta=",n)


func choose(ui, id: int, tag: String) -> Image:
	var panel = ui.panel_controls; var picker = panel.picker
	if not gallery_open(picker): await press(ui,"changeobjectbt")
	if not check(gallery_open(picker) and picker.surface.group == 54 and picker.maximum == 386,"G54, not fallback buttons"): return null
	var previous: int = panel.entity().modelo
	var area := aperture(ui,true); var before := stage_crop(area)
	if picker.page != ceili(id/20.0):
		button_input(gallery_control(picker,"rightbt" if picker.page == 1 else "leftbt")); await quiet()
		check(panel.entity().modelo == previous and before.get_data() == stage_crop(area).get_data(),"Paging cannot change the model")
	var cell := gallery_control(picker,"itemx%d"%(posmod(id-1,20)+1))
	if not check(cell.get_viewport() == root and cell.text.is_empty(),"Real gallery cell with artwork"): return null
	button_input(cell); await quiet()
	check(gallery_open(picker) and picker.chosen == id and panel.entity().modelo == id and label(ui,"objectxx").ends_with(" %d/386"%id),tag+" selection reached the entity and its rendered label")
	return await figure(ui,picker.surface,tag+"-G54")


func adjustments(ui, tag: String) -> void:
	var panel = ui.panel_controls; var obj: Dictionary = panel.entity()
	var picker = panel.picker; var detail := aperture(ui,false); var lateral := aperture(ui,true)
	var before := stage_crop(detail)
	await press(ui,"objectb1"); check(obj["desplazamiento Y"] == 1 and label(ui,"objposy").begins_with("Y 1 "),"One step of Y")
	changed_pixels(before,stage_crop(detail),tag+" Y"); await press(ui,"objectb2")
	check(before.get_data() == stage_crop(detail).get_data(),"Restoring Y restores every model pixel")
	await press(ui,"leftobjectshadowbt"); check(obj.sombra == 0,"Hidden shadow")
	changed_pixels(before,stage_crop(detail),tag+" shadow",16,8); await press(ui,"rightobjectshadowbt")
	await press(ui,"objectoutlinebt"); check(obj.contorno == 2,"Hidden outline")
	changed_pixels(before,stage_crop(detail),tag+" outline"); await press(ui,"objectoutlinebt")
	check(before.get_data() == stage_crop(detail).get_data(),"Outline and shadow round-trip")
	await press(ui,"objectcolorbt1")
	if not check(is_instance_valid(picker.palette) and picker.palette.base == 165,"Object palette"): return
	var palette = picker.palette; var open := stage_crop(lateral)
	button_input(palette.buttons.colorbt4); await quiet()
	check(palette.visible and obj["color 1"] == "0x"+palette.swatches[3],"C165 updates the same object while open")
	changed_pixels(open,stage_crop(lateral),tag+" C165 open")
	capture_frame(tag+"-palette")
	var modal_ref: WeakRef = weakref(palette.get_node("ObjectPreview"))
	button_input(palette.buttons.closebta); await quiet(); check(modal_ref.get_ref() == null,"Release the palette preview")
	changed_pixels(before,stage_crop(detail),tag+" C165 closed")
	before = stage_crop(detail)
	await press(ui,"tintobjectcolorbt"); palette = picker.palette
	button_input(palette.buttons.colorbt9); await quiet(); button_input(palette.buttons.closebta); await quiet()
	check(before.get_data() == stage_crop(detail).get_data(),"Tint RGB with zero strength cannot recolor the model")
	await press(ui,"righttintobjectbt"); check(obj["intensidad del tinte"] == 1 and label(ui,"tintobjectxx").ends_with("5%"),"H218 enables 5% tint")
	changed_pixels(before,stage_crop(detail),tag+" tint",32,4)
	for i in range(2,5):
		before = stage_crop(detail)
		await press(ui,"objectcolorbt%d"%i); palette = picker.palette
		var key := "color %d"%i; open = stage_crop(lateral)
		button_input(palette.buttons["colorbt%d"%(i*11)]); await quiet()
		check(palette.tab == i-1 and obj[key] == "0x"+palette.swatches[i*11-1],"Tapped object color channel %d"%i)
		changed_pixels(open,stage_crop(lateral),tag+" C%d open"%(164+i)); button_input(palette.buttons.closebta); await quiet()
		changed_pixels(before,stage_crop(detail),tag+" C%d closed"%(164+i))


func exercise() -> void:
	var h := new_home(); current_scene = h
	h.select_folder(external_bundle,false); h.pause_animation(true)
	if not check(h.bundle.source_hash == Bundle.FontBank.SOURCE and h.stage.nominal,"Complete audited bundle"): h.free(); return
	# Home's first and return entries use different actor registrations; compare like with like.
	await quiet(); button_input(h.plane.controls.cobjectsbt); await scene_changed; await quiet()
	button_input(current_scene.panel_controls.layer.get_node("closebt")); await scene_changed; await quiet(); h = current_scene
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
		root.size = extent
		for lang: String in ["en","es"]:
			root.get_node("I18n").apply(lang); await quiet()
			var tag := "%dx%d-%s"%[extent.x,extent.y,lang]
			var home_area := Rect2i(h.plane.get_global_transform_with_canvas()*Rect2(168,62,310,365))
			var original := stage_crop(home_area)
			button_input(h.plane.controls.cobjectsbt); await scene_changed; await quiet()
			var ui = current_scene; var panel = ui.panel_controls; var picker = panel.picker
			var slot := 3
			var records: Dictionary = panel.entities(100)
			records.erase(slot) # Same private fixture colors for all four comparisons.
			await press(ui,"objectbt%d"%slot)
			if not check(panel.selected_object == slot and ui.panel_frame == 103,"Real object list receiver"): ui.free(); return
			var previous: Image
			for id in [1,40,7]:
				var chosen := await choose(ui,id,tag+"-"+str(id))
				if previous != null: changed_pixels(previous,chosen,tag+" -> "+str(id),500,32)
				previous = chosen
				button_input(gallery_control(picker,"closebt")); await quiet()
				await figure(ui,null,tag+"-"+str(id)+"-detail")
			await adjustments(ui,tag)
			var started := Time.get_ticks_msec()
			if not button_input(panel.layer.get_node("closebt")) or not await closed_to_home(started): return
			await quiet(); h = current_scene
			check(original.get_data() == stage_crop(home_area).get_data(),tag+" Object does not appear in Home")
			print(tag," Home delta=",difference(original,stage_crop(home_area),1).n)
	var refs := [weakref(h.bundle),weakref(h.stage),weakref(h.session)]
	var started := Time.get_ticks_msec()
	h.free(); await quiet(); check(refs.all(func(w): return w.get_ref() == null),"Scene, bundle and session released")
	var elapsed := Time.get_ticks_msec()-started
	print("QA close Objects Home: ",elapsed," ms"); check(elapsed < 5000,"Final Objects Home release <5 s")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "--without-dll" in args:
		var bundle := Bundle.new(); var index := Bundle.DrawData.new()
		bundle.modules = {"ui":{"leaf_assets":"fixture"}}; bundle.indices["fixture"] = index
		index.assets = {"60":{"offset_x":-400,"offset_y":-100,"width":800,"height":100},"61":{"offset_x":-100,"offset_y":0,"width":200,"height":200}}
		var tree := {"frames":{27872:1,4271:1},"layout":{27872:[put(4,61,null,0,0)],4271:[put(3,60,"c1",0,0)]}}
		tree.layout[27872][0].clipDepth = 5
		var obj := Store.Entities.initial(false,3); var at := {"id":4271,"xf":Transform2D.IDENTITY,"path":[5]}
		var inks := {}; var preview = preload("res://customizer/object_preview.gd")
		preview.style(bundle,tree,Transform2D.IDENTITY,at,{},obj,inks)
		var fitted: Transform2D = inks[60][0][1].move
		var bounds := fitted*Rect2(-400,-100,800,100)
		check(Rect2(-100,0,200,200).encloses(bounds) and bounds.size.x >= 190 and is_equal_approx(fitted.x.length(),fitted.y.length()),"Wide model fits without distortion")
		obj["desplazamiento Y"] = 10; inks.clear(); preview.style(bundle,tree,Transform2D.IDENTITY,at,{},obj,inks)
		check(inks[60][0][1].move.origin.is_equal_approx(fitted.origin+Vector2(0,10)),"Stable framing preserves user Y")
		print("Objects framing fixture: %d failures" % failures); quit(1 if failures else 0); return
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not check(args.has("--external-bundle") and args.has("--capture-dir") and app.get_file().begins_with("objects-qa-") and ProjectSettings.globalize_path("user://").begins_with(app+"/") and DisplayServer.get_name() != "headless", "Use an isolated APPDATA named objects-qa-*, a real bundle and OpenGL"): quit(1); return
	Navigation.load_native_if_present()
	if not check(Navigation.can_use(&"CharaEditorSession"),"Native viewer required") or not fixture(): quit(1); return
	private_dir = app
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await exercise(); await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"No orphan after Objects")
	print("Objects 103: %d failures; %d -> %d orphans" % [failures,before,after]); quit(1 if failures else 0)
