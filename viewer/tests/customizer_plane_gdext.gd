extends "res://tests/home_plane_gdext.gd"


func fixture() -> bool:
	if not super(): return false
	var paths: Dictionary = manifest.modules.ui.timelines
	var frames := []
	for i in range(1,113):
		var art := [put(1,700,null,-340,-178)]
		if i == 1: art.append(put(78,24589,"cbodybt",-52.85,-31.8))
		else:
			art.append(put(30,24589,"presetsbt",-370.95,-147.9))
			art.append(put(32,24589,"presetsbt",-298.95,-147.9))
			art.append(put(34,24589,"headbt",-227.7,-147.9))
			art.append(put(36,24589,"clothesbt",-156.5,-147.9))
			art.append(put(38,24589,"mountsbt",-85,-147.9))
			art.append(put(40,24589,"profilebt",-13.4,-147.9))
			art.append(put(42,24590,"closebt",65.5,-148.5))
		if i >= 6 and i <= 10:
			art.append(put(95,26707,"posesx",-22.45,216.55))
			art.append(put(143,24589,"skintonebt",-187.55,-65.1))
		if i >= 11 and i <= 15: art.append(put(421,24589,"rightfronthairbt",-150,10))
		if i >= 39 and i <= 43: art.append(put(494,24589,"subupperbt",-210,-80))
		if i >= 49 and i <= 53: art.append(put(413,24589,"rightshirtbt",-150,10))
		frames.append(art)
	var receiver := Fixture.timeline(24589,[[put(1,24588,null,-15,-15)]])
	var index := Bundle.DrawData.new().read_object(folder.path_join("ui-index.json"))
	index.assets["24588"] = index.assets["700"]
	index.assets["4276"] = index.assets["700"]
	if not json("ui-index.json",index): return false
	if not tree(paths.customizer,28001,[Fixture.timeline(28001,frames),receiver,Fixture.timeline(24590,[[Fixture.placed(4,24589)]]),
		Fixture.timeline(26707,[[put(13,24589,"posebt2",-33.2,-236.5)]])]): return false
	if not tree(paths.editor_slot,25842,[Fixture.timeline(25842,[[],[put(2,25841,"charx",444.65,-52)]]),
		Fixture.timeline(25841,[[Fixture.placed(3,25831,"char"),put(21,24589,"rightbt",59.2,7.8),put(23,24589,"leftbt",-41.7,7.8)]]),
		Fixture.timeline(25831,[[Fixture.placed(1,701,"head")]]),receiver]): return false
	return tree(paths.navigation,25905,[Fixture.timeline(25905,[[Fixture.placed(1,700)],[],[put(1,25890,"studiobts",-170.85,0.1),put(12,25901,"standbt",-415.4,1.55)]]), Fixture.timeline(25890,[[Fixture.placed(1,701)]]),Fixture.timeline(25901,[[Fixture.placed(1,700)],[Fixture.placed(1,701)]])])


func panel_click(ui, local_point: Vector2) -> void:
	click_at(ui.plane.hosts.customizer.get_global_transform_with_canvas() * local_point)


func closed_to_home(started: int) -> bool:
	while Time.get_ticks_msec()-started < 5000:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Navigation.HOME:
			var elapsed := Time.get_ticks_msec()-started
			print("QA close to Home: ",elapsed," ms")
			return check(elapsed < 5000,"Close to Home <5 s")
	return check(false,"Home did not become current within 5 s")


func exercise() -> void:
	var home := new_home()
	current_scene = home
	home.select_folder(folder,false)
	await settle()
	click_at(home.plane.controls.cbodybt.get_global_rect().get_center())
	await scene_changed
	var ui = current_scene
	await settle()
	check(ui.panel_frame == 6 and ui.plane.visible and ui.stage.nominal and not ui.get_node("%Panels").is_visible_in_tree(), "Entrada real de Cuerpo en lugar del listado avanzado")
	check(preload("res://tests/plane_tooltips.gd").check_visible(ui), "28001 without hover labels")
	check(ui.stage.actor_x == 154 and ui.skin.requests[ui.plane.hosts.navigation][1] == 3 and ui.skin.requests[ui.plane.hosts.editor_slot][1] == 2, "Registro del actor, barra 3 y selector compacto 2")
	for resolution: Vector2i in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = resolution
		await settle()
		check(ui.stage.get_node("Frame").get_global_rect().is_equal_approx(Rect2(Vector2.ZERO,Vector2(resolution))), "Cobertura completa del escenario")
		if DisplayServer.get_name() != "headless":
			var image := root.get_texture().get_image()
			for point in [Vector2i(1,1),resolution-Vector2i(2,2)]: check(image.get_pixelv(point).is_equal_approx(Color.BLUE), "Sin borde gris en %s" % point)
	click_at(ui.plane.buttons.rightbt.get_global_rect().get_center())
	check(ui.active == 1, "Flecha real al segundo slot")
	click_at(ui.plane.buttons.leftbt.get_global_rect().get_center())
	check(ui.active == 0, "Flecha real al primer slot")
	panel_click(ui,Vector2(-22.45,216.55)+Vector2(-33.2,-236.5))
	check(ui.values.poseId == 2, "Pose mediante receptor hijo")
	click_at(ui.plane.buttons.standbt.get_global_rect().get_center())
	check(ui.standing and ui.stage.views[1].batch.parameters.pose == 1 and ui.values.poseId == 2,"Postura de pie sin sobrescribir la pose")
	click_at(ui.plane.buttons.standbt.get_global_rect().get_center())
	check(not ui.standing and ui.stage.views[1].batch.parameters.pose == 2,"Restaurar pose elegida")
	if DisplayServer.get_name() != "headless":
		var path := folder.path_join("portrait.png")
		await ui.export_png(path)
		var capture := Image.load_from_file(path)
		check(capture != null and capture.get_size() == Vector2i(1000,1000) and capture.get_used_rect().has_area(),"Exportar PNG sin controles")
	panel_click(ui,Vector2(-227.7,-147.9))
	check(ui.panel_frame == 11, "Pestaña Cabeza")
	var hair: int = ui.values.frontHairId
	panel_click(ui,Vector2(-150,10))
	check(ui.values.frontHairId != hair,"Pulsación sobre flecha de pelo")
	ui.panel_go(15)
	check(ui.skin.requests[ui.plane.hosts.customizer][1] == 15,"Frame físico de continuación")
	panel_click(ui,Vector2(-156.5,-147.9))
	check(ui.panel_frame == 39,"Pestaña Ropa")
	panel_click(ui,Vector2(-210,-80))
	check(ui.panel_frame == 49,"Subsección Torso")
	var shirt: int = ui.values.shirtId
	panel_click(ui,Vector2(-150,10))
	check(ui.values.shirtId != shirt,"Pulsación sobre flecha de camisa")
	ui.panel_advanced(); await settle()
	check(not ui.advanced and ui.catalog.size() == 445 and not ui.get_node("%Search").is_visible_in_tree(), "El plano registrado nunca abre el respaldo avanzado")
	panel_click(ui,Vector2(65.5,-148.5))
	await scene_changed
	check(current_scene.scene_file_path == Navigation.HOME, "Cierre real a Home")
	current_scene.free()
