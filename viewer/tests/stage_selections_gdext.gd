extends "res://tests/customizer_counters_gdext.gd"


func fixture() -> bool:
	if not super() or not external_bundle.is_empty(): return failures == 0
	var actor := Bundle.DrawData.new().read_object(folder.path_join("actor.json"))
	var t := {}
	for timeline: Dictionary in actor.timelines: t[int(timeline.symbolId)] = timeline
	var figure: Array = t[2].frames[0].placements
	figure.push_front(put(1,1700,"fx2",0,-120)); figure[1].depth = 2
	figure.append_array([put(3,1700,"fx",0,-120),put(4,1703,"emote",0,-150)])
	t[3].frames[0].placements.append(put(2,1704,"head",0,-100))
	var pet := put(2,1702,"pet",-60,7)
	t[24343].frames[0].placements.append(pet)
	actor.timelines.append_array([Fixture.timeline(1700,[[Fixture.placed(1,1701,"fx")]]),Fixture.timeline(1701,[[put(1,60,null,0,-50)],[put(1,61,null,40,-25)],[put(1,60,null,-45,-35)]]),Fixture.timeline(1702,[[put(1,60,"c1",0,-25)],[put(1,61,"c1",0,-50)]]),Fixture.timeline(1703,[[],[put(1,61,null,0,0)]]),Fixture.timeline(1704,[[]])])
	var path: String = manifest.modules.ui.timelines.customizer
	var ui := Bundle.DrawData.new().read_object(folder.path_join(path))
	for row in [[82,"rightspecialbt"],[82,"behindeffectbt"],[82,"fronteffectbt"],[90,"rightemotebt"],[94,"studiopet2"]]:
		var record: Array = preload("res://customizer/control_table.gd").RECORDS[row[0]].filter(func(r): return r[0] == row[1])[0]
		var ps: Array = ui.timelines[0].frames[row[0]-1].placements
		ps.append(put(record[1][0][1],record[1][0][0],row[1],-320+40*ps.size(),0)); ps.sort_custom(func(a,b): return a.depth < b.depth)
	# The real pet button has a specific child acting as the hit surface.
	ui.timelines.append_array([Fixture.timeline(27771,[[Fixture.placed(9,4277,"petbt")]]),Fixture.timeline(4277,[[put(1,4276,null,-10,-10)]])])
	return json(path,ui) and json("actor.json",actor)


func frame(ui, home: bool) -> Image:
	if DisplayServer.get_name() == "headless": return null
	var image := root.get_texture().get_image()
	# Final screen, inside the stage but outside the panel, slot rack and tools.
	var box := Rect2(168,62,310,365) if home else Rect2(0,79,274,320)
	return image.get_region(Rect2i(ui.plane.get_global_transform_with_canvas()*box))


func changed(a: Image,b: Image,key: String,expect_change: bool) -> void:
	if a == null: return
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x,y); var d := b.get_pixel(x,y)
			if maxi(absi(c.r8-d.r8),maxi(absi(c.g8-d.g8),absi(c.b8-d.b8))) >= 24: count += 1
	print(key,": ",count," stage pixels")
	check(count >= 12 if expect_change else count == 0,key+": incorrect stage coverage")


func press(ui,key: String) -> void:
	var button: Button = ui.panel_controls.layer.get_node_or_null(key)
	if check(button != null,"Panel receiver "+key): button_input(button)
	await settle()


func capture(key: String) -> void:
	if not capture_dir.is_empty(): check(root.get_texture().get_image().save_png(capture_dir.path_join(key+".png")) == OK,"Write opted-in image")


func exercise() -> void:
	var real := not external_bundle.is_empty()
	var h := new_home(); current_scene = h
	h.select_folder(external_bundle if real else folder,false)
	h.pause_animation(true)
	for extent: Vector2i in ([Vector2i(1180,760),Vector2i(1280,720)] if real else [Vector2i(1180,760)]):
		root.size = extent
		for lang: String in (["en","es"] if real else ["en"]):
			root.get_node("I18n").apply(lang); await settle()
			if h.session.has_meta(Store.Entities.META): h.session.remove_meta(Store.Entities.META)
			var context := "%dx%d-%s"%[extent.x,extent.y,lang]
			h.open_editor(EDITOR,0,"",82); await scene_changed
			var ui = current_scene
			check(ui.panel_assign({97:0,263:0,237:1,238:1,218:0,102:0}),"Neutral references")
			ui.open_editor(Navigation.HOME); await scene_changed; await settle(); h = current_scene
			var before_home := frame(h,true)
			for item in (["FX1","FX2","Chat","Pet","Object"] if real else ["FX1","FX2","Chat","Pet"]):
				var section: int = {"FX1":82,"FX2":82,"Chat":90,"Pet":94,"Object":100}[item]
				h.open_editor(EDITOR,0,"",section); await scene_changed; await settle(); ui = current_scene
				var before := frame(ui,false)
				match item:
					"FX1","FX2":
						await press(ui,"behindeffectbt" if item == "FX2" else "fronteffectbt")
						if real:
							await press(ui,"changespecialbt"); await select_gallery(ui.panel_controls.picker,3 if item == "FX2" else 2)
						else:
							for j in (3 if item == "FX2" else 2): await press(ui,"rightspecialbt")
					"Chat":
						if real:
							var preview := Visuals.locate(ui.panel_controls.tree,90,"chatx")
							var host: Control = ui.plane.hosts.customizer
							var p := Visuals.Geometry.named(ui.panel_controls.tree,28001,90,"chatx")
							var area := Rect2i(host.get_global_transform_with_canvas()*ui.bundle.hit_rect(ui.panel_controls.tree,p))
							var bubble: Image = root.get_texture().get_image().get_region(area) if before != null else null
							await press(ui,"rightbubblebt")
							if bubble != null: changed(bubble,root.get_texture().get_image().get_region(area),context+" panel bubble",true)
							check(preview.id == 2249,"Chat sample uses the panel instance")
							changed(before,frame(ui,false),context+" style alone on actor",false)
						await press(ui,"rightemotebt")
						if real: capture(context+"-chat")
					"Pet":
						await press(ui,"studiopet2")
						if real:
							await press(ui,"changepetbt"); await select_gallery(ui.panel_controls.picker,4)
							var model := frame(ui,false)
							await press(ui,"petb2")
							changed(model,frame(ui,false),context+" pet X",true)
							var pet_before := frame(ui,false)
							await press(ui,"petcolorbt1")
							var palette = ui.panel_controls.picker.palette
							button_input(palette.buttons.colorbt4); await settle(); button_input(palette.buttons.closebta); await settle()
							changed(pet_before,frame(ui,false),context+" pet RGB",true)
							capture(context+"-editor")
					"Object":
						await press(ui,"objectbt3"); await press(ui,"changeobjectbt"); await select_gallery(ui.panel_controls.picker,7)
						var box := Visuals.locate(ui.panel_controls.tree,103,"objectbox")
						var mask := Bundle.placements(ui.panel_controls.tree,box.id).filter(func(p): return p.clipDepth != null)[0] as Dictionary
						var area := Rect2i(ui.plane.hosts.customizer.get_global_transform_with_canvas()*box.xf*ui.bundle.hit_rect(ui.panel_controls.tree,mask))
						var y_before: Image = root.get_texture().get_image().get_region(area) if before != null else null
						await press(ui,"objectb1")
						if before != null: changed(y_before,root.get_texture().get_image().get_region(area),context+" object Y",true)
						var old_color: Image = root.get_texture().get_image().get_region(area) if before != null else null
						await press(ui,"objectcolorbt1")
						var palette = ui.panel_controls.picker.palette
						button_input(palette.buttons.colorbt4); await settle(); button_input(palette.buttons.closebta); await settle()
						if old_color != null: changed(old_color,root.get_texture().get_image().get_region(area),context+" object RGB",true)
						capture(context+"-object")
				changed(before,frame(ui,false),context+" editor "+item,item != "Object")
				ui.open_editor(Navigation.HOME); await scene_changed; await settle(); h = current_scene
				var after := frame(h,true)
				changed(before_home,after,context+" Home "+item,item != "Object"); before_home = after
			capture(context+"-home")
			h.select_slot(1); await settle(); changed(before_home,frame(h,true),context+" other slot",true)
			h.select_slot(0); await settle()
			if real: changed(before_home,frame(h,true),context+" restored slot",false)
			check(h.session.get_field(0,102).value == 2 and h.session.get_field(0,238).value == 2,"Switching slots preserves equipped fields")
	var refs := [weakref(h.session),weakref(h.stage),weakref(h.bundle)]
	h.free(); await settle(); check(refs.all(func(w): return w.get_ref() == null),"Release stage, session and artwork")
