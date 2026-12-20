extends "res://tests/studio_plane_gdext.gd"


func frame() -> Image:
	await settle()
	return root.get_texture().get_image()


func delta(a: Image, b: Image, rect: Rect2i) -> int:
	var count := 0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var p := a.get_pixel(x,y); var q := b.get_pixel(x,y)
			if maxi(absi(p.r8-q.r8),maxi(absi(p.g8-q.g8),absi(p.b8-q.b8))) >= 24: count += 1
	return count


func grid(studio, role: String, prefix: String, slots: int, mask: int) -> void:
	var view = studio.plane.clips.views[studio.plane.hosts[role]]
	var shown := await frame(); var hidden := []
	for i in view.sprites.size():
		if view.sprites[i] != null and view.sprites[i].visible and view.batch.items[i].masks.any(func(g): return view.batch.masks[g].any(func(c): return c.symbol_id == mask)):
			hidden.append(view.sprites[i]); view.sprites[i].hide()
	var base := await frame(); var counts := []
	for n in range(1,slots+1):
		var rect: Rect2 = studio.plane.hits.get(role+":"+prefix+str(n),Rect2())
		var box := Rect2i(studio.plane.get_global_transform_with_canvas()*rect.grow(-2))
		if not check(box.has_area() and Rect2i(Vector2i.ZERO,root.size).encloses(box),"Missing physical cell %s/%d"%[role,n]): continue
		counts.append(delta(shown,base,box))
	for sprite in hidden: sprite.show()
	print("Studio cell ink ",role," page ",studio.page,": ",counts)
	check(counts.size()==slots and counts.min() >= 24,"Each cell must contain model ink, not its border: "+role)


func stage_objects(studio) -> void:
	var state = studio.state
	for row in studio.stage.rows: check(state.set_entity(row.kind,row.slot,{"on":false}).is_empty(),"Clear QA scene")
	studio.paint(); var empty := await frame()
	var area := Rect2i(studio.plane.get_global_transform_with_canvas()*Rect2(290,80,320,300))
	for n in range(1,31):
		check(state.set_entity("object",n,{"on":true,"x":450,"y":340,"step":17}).is_empty(),"Place slot %d"%n)
		studio.paint(); check(delta(empty,await frame(),area)>=32,"Stage ink missing for inventory slot %d"%n)
		check(state.set_entity("object",n,{"on":false}).is_empty(),"Hide slot %d"%n)
	# The same silhouette, at almost the same Y, makes the front ink unambiguous.
	for n in [1,2]:
		check(state.set_record("object",n,{"modelo":1,"intensidad del tinte":20,"RGB del tinte":"0xFF0000" if n==1 else "0x0000FF","sombra":0}).is_empty(),"Tint depth fixture")
		check(state.set_entity("object",n,{"on":true,"x":450,"y":340+n,"step":1}).is_empty(),"Overlap objects")
	studio.paint(); var blue := await frame()
	check(state.set_entity("object",1,{"y":343}).is_empty(),"Reverse depth"); studio.paint()
	var red := await frame()
	# Ignore the two antialiased silhouette edges displaced by the change in Y.
	var switched := 0
	for y in range(area.position.y,area.end.y,2):
		for x in range(area.position.x,area.end.x,2):
			var b := blue.get_pixel(x,y); var r := red.get_pixel(x,y)
			if b.b8>245 and b.r8<10 and r.r8>245 and r.b8<10: switched+=1
	check(switched>=32,"Y ordering must reverse the occluding model in the framebuffer")


func exercise(studio) -> void:
	if not check(DisplayServer.get_name() != "headless" and studio.operational,"Requires Studio framebuffer"): return
	var args := OS.get_cmdline_user_args()
	if "--full" in args: root.mode = Window.MODE_FULLSCREEN
	root.get_node("I18n").choose("es" if "--es" in args else "en"); await settle()
	if not check(root.size == (Vector2i(1920,1080) if "--full" in args else Vector2i(1280,720)),"Wrong framebuffer size"): return
	studio.set_process(false)
	press(studio,"actor_slots:slotbt3")
	check(studio.state.set_entity("actor",3,{"x":340,"y":380,"step":19}).is_empty(),"Place actor")
	studio.paint(); press(studio,"actor_tools:facebt")
	for page in 2:
		await grid(studio,"face","faceprebt",20,27364)
		if page == 0: press(studio,"face:facepagebt")
	var before := await frame()
	press(studio,"face:faceprebt3")
	var actor = studio.stage.rows[2]
	var box := Rect2i(actor.body.get_global_transform_with_canvas()*actor.body.view.bounds)
	box.size.y = ceili(box.size.y*0.52)
	var after := await frame()
	check(studio.fields().expressionPresetId == 23 and delta(before,after,box.intersection(Rect2i(Vector2i.ZERO,root.size))) >= 20,"Physical face click must change the selected actor's upper face")
	await snap(studio,"faces"); press(studio,"face:closebt")
	press(studio,"scene_tools:objectsbt")
	press(studio,"objects:objectbt1")
	var first = studio.stage.rows[30]; var spawn := await frame(); first.hide(); var underneath := await frame(); first.show()
	var spawn_box := Rect2i(first.body.get_global_transform_with_canvas()*first.body.view.bounds).intersection(Rect2i(Vector2i.ZERO,root.size))
	var exposed := delta(spawn,underneath,spawn_box)
	print("Object 1 at initial registration ",first.position," with editor open: ",exposed," changed pixels")
	studio.set_clean(true); spawn = await frame(); first.hide(); underneath = await frame(); first.show()
	var clean_ink := delta(spawn,underneath,spawn_box); print("Object 1 at same registration with Hide UI: ",clean_ink)
	check(clean_ink>=32,"First object at original registration has no scene ink")
	studio.set_clean(false); press(studio,"scene_tools:objectsbt"); press(studio,"objects:removebt")
	for page in 3:
		await grid(studio,"objects","objectbt",10,27849)
		press(studio,"objects:objectbt3")
		var slot := 3+page*10; var row = studio.stage.rows[29+slot]
		check(row.visible and studio.slot==slot,"Add configured inventory slot")
		check(studio.state.set_entity("object",slot,{"x":230+page*110,"y":370,"step":19}).is_empty(),"Position object")
		studio.paint()
		var appearance := await frame(); row.hide(); var empty := await frame(); row.show()
		var room := Rect2i(studio.plane.get_global_transform_with_canvas()*Rect2(100+page*110,100,250,350))
		var ink := delta(appearance,empty,room)
		print("Studio stage ink slot/model ",slot,"/",studio.state.get_record("object",slot).modelo,": ",ink," bounds=",row.body.view.bounds)
		check(ink>=32,"No object ink in scene, slot %d"%slot)
		if page < 2: press(studio,"objects:pagebt")
	var region := Rect2i(studio.plane.get_global_transform_with_canvas()*Rect2(370,140,205,300))
	var cell := Rect2i(studio.plane.get_global_transform_with_canvas()*studio.plane.hits["objects:objectbt3"].grow(-3))
	check(studio.state.set_record("object",23,{"modelo":40}).is_empty(),"Change inventory model"); studio.paint()
	var uncolored := await frame()
	check(studio.state.set_record("object",23,{"color 1":"0xFF0099"}).is_empty(),"Change one channel"); studio.paint()
	var colored := await frame()
	check(delta(uncolored,colored,cell)>=24 and delta(uncolored,colored,region)>=24,"Changing C1 must repaint both stage model and selector tile")
	press(studio,"objects:rotupbt"); press(studio,"objects:scaleupbt"); press(studio,"objects:flipbt")
	studio.dragging = true; studio.drag(Vector2(487,399)); studio.release_drag()
	press(studio,"objects:closebt"); press(studio,"scene_tools:viewbt")
	var moved := await frame(); check(delta(colored,moved,region)>=50,"Transformed model has new pixels")
	check(studio.state.save_memory(15).is_empty(),"Save transformed object"); await snap(studio,"objects")
	check(studio.state.set_entity("object",23,{"on":false}).is_empty(),"Hide object"); studio.paint()
	check(delta(moved,await frame(),region)>=32,"Removing the object must remove actual ink")
	check(studio.state.set_record("object",23,{"modelo":23,"color 1":"0x002244"}).is_empty(),"Edit hidden inventory before recall")
	check(studio.state.load_memory(15).is_empty(),"Restore transformed object"); studio.paint()
	check(delta(moved,await frame(),region)==0,"Restoring memory must recover the object pixels")
	await stage_objects(studio)
	studio.set_clean(false); chrome(studio)
