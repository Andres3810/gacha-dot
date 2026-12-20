extends "res://tests/animator_gdext.gd"


func pixels(area: Rect2i) -> PackedByteArray:
	return root.get_texture().get_image().get_region(area).get_data()


func real() -> void:
	var home = Home.instantiate(); root.add_child(home); current_scene = home
	home.select_folder(bundle_path,false); home.get_node("%Scenery").pressed.emit(); await scene_changed
	var studio = current_scene; studio.open_animator(); var ed = studio.animator
	if not check(ed != null and ed.operational,"Live Animator"): studio.free(); return
	refs.append_array([weakref(ed),weakref(ed.session),weakref(ed.bundle)])
	ed.plane.command("library"); await settle()
	var font: Font = ed.bundle.fonts.fonts.label
	var area := Rect2(189,58,400,40); var text: String = ed.plane.tr("Clip library")
	var probe := Control.new(); probe.mouse_filter = Control.MOUSE_FILTER_IGNORE; ed.plane.add_child(probe)
	var sample := [1.0]
	probe.draw.connect(func():
		probe.draw_rect(area,ed.plane.HEADER)
		var y := (area.size.y-font.get_height(25))/2+font.get_ascent(25)
		probe.draw_string(font,area.position+Vector2(4,y),text,HORIZONTAL_ALIGNMENT_LEFT,392,25,ed.plane.ICE,3,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,sample[0]))
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768),Vector2i(1920,1080)]:
		root.size = extent; probe.hide(); await settle()
		var xf: Transform2D = ed.plane.get_global_transform_with_canvas()
		check(ed.plane.get_viewport()==root and ed.plane.cursor.get_viewport()==root and ed.plane.size==Vector2(900,500) and is_equal_approx(xf.x.length(),minf(extent.x/900.0,extent.y/500.0)),"Unscaled framebuffer and nominal hits at "+str(extent))
		if not gl: continue
		check(root.get_texture().get_size()==Vector2(extent),"Framebuffer equals physical window")
		var crop := Rect2i(xf*area.grow(-2)); var actual := pixels(crop)
		sample[0] = xf.x.length(); probe.show(); probe.queue_redraw(); await settle()
		check(pixels(crop)==actual,"Library glyphs match native-density reference at "+str(extent))
		sample[0] = 1.0; probe.queue_redraw(); await settle()
		check(pixels(crop)!=actual,"Logical-resolution glyphs must not match at "+str(extent))
	studio.free()
