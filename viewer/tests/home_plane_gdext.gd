extends "res://tests/ui_clips_skin_gdext.gd"


func put(depth: int, id: int, member: Variant, x: float, y: float, scale_factor := 1.0) -> Dictionary:
	var p := Fixture.placed(depth, id, member)
	p.matrix.merge({"a":scale_factor, "d":scale_factor, "tx":x, "ty":y}, true)
	return p


func text_ink(image: Image, label: Label) -> Rect2i:
	var area := Rect2i(label.get_global_rect()).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	var ink := Rect2i()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := image.get_pixel(x,y)
			if minf(color.r,minf(color.g,color.b)) < 0.87: continue
			var pixel := Rect2i(x,y,1,1)
			ink = ink.merge(pixel) if ink.has_area() else pixel
	return ink


func fixture() -> bool:
	if not super(): return false
	var ui: Dictionary = manifest.modules.ui.timelines
	var slots := []
	for i in 10:
		slots.append(put(2+20*i,25833,"charslot%d"%(i+1),-19.45+(i%2)*64.8,-162.9+floori(i/2.0)*61.5,0.8358612060546875))
	slots.append(Fixture.placed(202,25836,"selectx"))
	var template := [Fixture.placed(1,700),put(2,25831,"char",0.05,-6.95,0.908188)]
	if not tree(ui.slots,25837,[Fixture.timeline(25837,[slots]), Fixture.timeline(25833,[template]),
			Fixture.timeline(25831,[[put(1,700,"head",-12,-10)], [put(1,701,"eye1",-12,-10)]]), Fixture.timeline(25836,[[],[]])]): return false
	var mask_image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	mask_image.fill(Color(1,1,1,2.0/255.0))
	if not check(mask_image.save_png(folder.path_join("mask.png")) == OK, "Máscara sintética"): return false
	var index := Bundle.DrawData.new().read_object(folder.path_join("ui-index.json"))
	for id in [25168,25169,25170,25557]:
		index.assets[str(id)] = {"type":"shape","png":"mask.png","width":32,"height":32,"offset_x":0,"offset_y":0}
	index.assets["24414"] = index.assets["700"]
	if not json("ui-index.json",index): return false
	var mask := Fixture.placed(3,25168)
	mask.clipDepth = 13
	var outer := Fixture.placed(1,25169)
	outer.clipDepth = 7
	var inner := Fixture.placed(2,25170)
	inner.clipDepth = 5
	outer.matrix.tx = 4
	inner.matrix.ty = 4
	inner.matrix.a = 0.5
	var bar := put(32,25539,"xpbar",237,51)
	bar.matrix.a = 0.125
	var top := [mask,Fixture.placed(4,25447,"avatars"),put(18,24414,null,233,5,0.35),put(21,702,"gems2",247,7),put(22,702,"level2",177,7),put(23,702,"namex2",96,7),
		put(24,702,"gold2",377,7),put(25,702,"gems",246,6),put(26,702,"level",176,6),put(27,702,"namex",95,6),put(29,702,"xp",216,33),put(31,702,"gold",376,6),bar,put(35,24589,"gembt",239,14),put(37,24589,"profilebt",40,24)]
	if not tree(ui.top_bar,25541,[Fixture.timeline(25541,[top]), Fixture.timeline(25539,[[put(1,701,null,4,0)]]),
			Fixture.timeline(24589,[[put(1,700,null,-16,-16)]]),
			Fixture.timeline(25447,[[outer,inner,Fixture.placed(3,700)], [outer,inner,Fixture.placed(3,701)]])]): return false
	var tools := []
	var i := 0
	for key: String in ["slotsbt","bgbt","visiblebt","zoominbt","zoomoutbt"]:
		tools.append(put(12+i*2,4277,key,0.05,[-144.55,-72.3,0,72.25,144.55][i]))
		i += 1
	ui.tool_strip = "tools.json"
	if not tree(ui.tool_strip,25576,[Fixture.timeline(25576,[tools]), Fixture.timeline(4277,[[put(1,700,null,-16,-16)]])]): return false
	ui.news_banner = "news.json"
	var news_frames := []
	var news_mask := Fixture.placed(19,25557)
	news_mask.clipDepth = 28
	var news_target := put(31,24589,"bannerbt",46,-1)
	news_target.matrix.a = 7.5
	news_target.matrix.d = 2.5
	for f in range(1,13):
		news_frames.append([Fixture.placed(1,25555,"tabletx"), news_mask, put(20,25567,"news1",80,0), put(21,25567,"news2",110,0), news_target, put(32,24589,"newsrightbt",418 if f <= 10 else 194.55,-25)])
	var news := Fixture.timeline(25568,news_frames)
	news.frames[11].labels = ["start"]
	if not tree(ui.news_banner,25568,[news, Fixture.timeline(25555,[[Fixture.placed(6,25546,"char")]]), Fixture.timeline(25546,[[Fixture.placed(1,700)],[Fixture.placed(1,701)]]),
			Fixture.timeline(24589,[[put(1,700,null,-16,-16)]]), Fixture.timeline(25567,[[Fixture.placed(1,700)],[Fixture.placed(1,701)],[],[],[],[]])]): return false
	var card_targets := []
	for row in [["cpresetsbt",-148.65,-31.8],["cbodybt",-52.85,-31.8],["cheadbt",42,-31.8],["cclothesbt",-148.8,62.65],["cpropsbt",-53.45,62.65],["cchatbt",42.45,63.05],["cpetsbt",-148.8,158.05],["cobjectsbt",-53.45,158.05],["cprofilebt",42.45,158.5]]:
		card_targets.append(put(76+2*card_targets.size(),24589,row[0],row[1],row[2]))
	if not tree(ui.customizer,28001,[Fixture.timeline(28001,[card_targets]),Fixture.timeline(24589,[[put(1,700,null,-16,-16)]])]): return false
	for role: String in Bundle.UI_ROOTS:
		if ui.has(role): continue
		ui[role] = role + ".json"
		if not tree(ui[role], Bundle.UI_ROOTS[role],[Fixture.timeline(Bundle.UI_ROOTS[role],[[Fixture.placed(1,700)]])]): return false
	return json("bundle.json", manifest)


func exercise() -> void:
	var profile := preload("res://tests/economy_fixture.gd").install(self, folder)
	check(profile.combat_receipt({"earned_xp":50,"gems":1234,"gold":2345}).is_empty(), "Economía sintética")
	var home := new_home()
	home.news.path = "res://tests/fixtures/news.json"
	home.news.read()
	current_scene = home
	home.select_folder(folder, false)
	await settle()
	if not check(home.stage.nominal and home.plane.visible and home.plane.size == Vector2(900,500), "Plano nominal activo"):
		home.free(); return
	for role: String in Bundle.UI_ROOTS:
		check(not home.bundle.ui_tree(role).is_empty(), "Raíz opcional: " + role)
	var skin := home.skin
	var hosts: Dictionary = home.plane.hosts
	var heading: Label = home.get_node("Plane/Heading")
	check(heading.z_index == hosts.news_banner.z_index and heading.get_index() > hosts.news_banner.get_index(), "El texto de la tableta queda delante de su propio arte")
	var slot: Button = home.get_node("%Slots").get_child(7)
	home.slot_caption(slot, 7, "Nombre\ncon otra línea")
	await settle()
	check(slot.get_node("Caption").get_visible_line_count() == 1, "Un nombre multilínea no invade el retrato de la fila siguiente")
	for role in ["slots", "top_bar", "tool_strip", "news_banner", "gift_button", "free_gems", "customizer"]:
		check(skin.views.has(hosts[role]), "Falta composición: " + role)
	var avatar = skin.views[hosts.top_bar]
	var text: Dictionary = home.plane.fields_ui
	check(text[21].text == "11,234" and text[25].text == text[21].text and text[24].text == "82,345" and text[31].text == text[24].text, "Gemas y oro duplicados y con millares")
	check(text[23].text == home.get_node("%Title").text and text[27].text == text[23].text and text[22].text == "Level 1" and text[26].text == "Level 1" and text[29].text == "XP: 50", "Nombre y nivel duplicados; XP restante identificada")
	for depth in [22,26,29]:
		var label: Label = text[depth]
		var width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		check(label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER and width <= label.size.x, "Identificador centrado y legible: " + label.text)
	check(text[26].get_rect().end.x < 233 and text[29].get_rect().end.y <= 51, "Nivel y XP no pisan el icono ni la barra: %s / %s" % [text[26].get_rect(),text[29].get_rect()])
	var fill: Sprite2D = avatar.sprites[-3]
	check(is_equal_approx(fill.transform.x.x,0.5) and is_equal_approx(fill.position.x,239), "El relleno XP reemplaza scaleX nominal desde el registro, no lo multiplica")
	check(avatar.shared_bounds.end.x >= 255, "La ampliación no recorta el relleno a la caja nominal")
	var saved_profile := FileAccess.get_file_as_string(profile.path)
	click_at(home.plane.controls.gembt.get_global_rect().get_center())
	check(home.get_node("%Toast").visible and home.get_node("%Toast").text == "Balance: 11,234 gems." and not home.get_node("%Popovers").visible, "gembt muestra el saldo sin abrir una tienda")
	var arrow: Button = home.plane.controls.newsrightbt
	check(home.plane.get_global_rect().encloses(arrow.get_global_rect()) and skin.requests[hosts.news_banner][1] == 12, "Gráfico y flecha de noticias están en el frame visible")
	click_at(arrow.get_global_rect().get_center())
	var news_panel := home.get_node("NewsPanel")
	check(news_panel.selected == 1 and news_panel.get_node("%Headline").text == home.news.entries[1].en.title, "La flecha abre la segunda noticia local")
	news_panel.get_node("%Close").pressed.emit()
	check(not home.get_node("%Popovers").visible and FileAccess.get_file_as_string(profile.path) == saved_profile, "Noticias y gemas nunca escriben el perfil")
	home.plane.controls.profilebt.pressed.emit()
	var player_panel := home.get_node("PlayerProfile")
	check(player_panel.get_node("%Summary").is_visible_in_tree() and player_panel.get_node("%Level").text.contains("Total XP 50"), "Resumen de cuenta no abre el perfil del personaje")
	player_panel.get_node("%Dismiss").pressed.emit()
	check(not player_panel.visible and FileAccess.get_file_as_string(profile.path) == saved_profile, "Abrir/cerrar resumen no escribe la economía")
	var active: int = home.session.get_active_slot()
	home.get_node("%SaveStatus").text = ""
	home.plane.controls.slotsbt.pressed.emit()
	check(home.session.get_active_slot() == active and home.get_node("%NavBar").is_visible_in_tree() and not home.picker.is_visible_in_tree() and not is_instance_valid(home.get("extra_slots")), "Sin 28161:2 se mantiene Home, sin abrir controles nativos")
	check(not home.get_node("%SaveStatus").text.is_empty(), "El bundle sin pantalla de reservas recibe un diagnóstico")
	check(avatar.batch.items[0].masks.size() == 3 and avatar.sprites[0].visible, "Avatar con tres máscaras activas")
	var slots = skin.views[hosts.slots]
	for change in [{"iconId":1,"skinRgb1":"0xFF0000", "avatarId":2}, {"skinRgb1":"0x00FF00"}, {"iconId":2,"eye1Rgb1":"0x0000FF"}]:
		check(home.session.set_fields(1,change).ok, "Editar slot 2")
		home.select_slot(1)
		await settle()
		var expected := Color.BLUE if change.has("eye1Rgb1") else Color(str(change.skinRgb1).substr(2))
		var cmd: Dictionary = slots.batch.items[3]
		var rgb: Array = cmd.color_transform.offsets
		check(Vector3(rgb[0],rgb[1],rgb[2]) == Vector3(expected.r8,expected.g8,expected.b8), "Tinte en la instancia correcta: %s vs %s" % [cmd,expected])
		check(avatar.batch.items[0].symbol_id == 701 and skin.views[hosts.news_banner].batch.items[0].symbol_id == 701, "Ambos bancos piden avatar, no icono")
		for resolution in [Vector2i(1180,760), Vector2i(1280,720)]:
			root.size = resolution
			await settle()
			var k: float = minf(resolution.x/900.0,resolution.y/500.0)
			check(home.plane.scale.is_equal_approx(Vector2.ONE*k), "Escala uniforme")
			if DisplayServer.get_name() == "headless": continue
			var image := root.get_texture().get_image()
			if change.has("avatarId"):
				for depth in [25,26,29,31]:
					var ink := text_ink(image,text[depth])
					check(ink.has_area(), "Texto visible en %s: %s" % [resolution,text[depth].text])
					if depth in [26,29]:
						check(absf(ink.get_center().x - text[depth].get_global_rect().get_center().x) <= 3*k, "Glifos centrados en %s: %s (%s de %s)" % [resolution,text[depth].text,ink,text[depth].get_global_rect()])
			var avatar_map: Transform2D = avatar.get_global_transform_with_canvas() * avatar.view.canvas_transform
			var point := Vector2i(avatar_map * Vector2(9,9))
			var actual := image.get_pixelv(point)
			check(actual.is_equal_approx(ALT), "Interior del avatar visible: %s en %s" % [actual,point])
			for outside in [Vector2(2,9),Vector2(9,2),Vector2(25,9)]:
				check(not image.get_pixelv(Vector2i(avatar_map*outside)).is_equal_approx(ALT), "Recorte intersectado del avatar")
			var center: Vector2 = slots.get_global_transform_with_canvas() * slots.view.canvas_transform * slots.sprites[3].transform * Vector2(16,16)
			check(image.get_pixelv(Vector2i(center)).is_equal_approx(expected), "Color en framebuffer del segundo slot: " + str(center))
			var first: Vector2 = slots.get_global_transform_with_canvas() * slots.view.canvas_transform * slots.sprites[1].transform * Vector2(16,16)
			check(not image.get_pixelv(Vector2i(first)).is_equal_approx(expected), "No teñir el slot vecino")
	var saved = slots.batch
	var initial := home.stage.views[1].shared_bounds
	for key in ["zoominbt", "zoomoutbt", "zoomoutbt", "zoominbt"]:
		var previous := home.stage.views[1].shared_bounds
		click_at(home.plane.controls[key].get_global_rect().get_center())
		check(home.stage.views[1].shared_bounds != previous, "Zoom por hitbox: " + key)
	check(home.stage.zoom_step == 0 and initial == home.stage.views[1].shared_bounds, "Zoom circular 1–5 reversible")
	click_at(home.plane.controls.visiblebt.get_global_rect().get_center())
	check(home.clean_view and not home.plane.visible and not home.get_node("%NavBar").visible and home.stage.actor_x == 451, "Ocultar UI y centrar actor")
	click_at(Vector2(root.size)/2)
	check(not home.clean_view and home.plane.visible, "Restaurar por clic")
	home._process(home.ANIMATION_STEP)
	check(slots.batch == saved, "El reloj no recompone retratos")
	var ref: WeakRef = weakref(slots)
	check(home.plane.controls.has_all(home.plane.CARDS.keys()), "Nueve receptores en 28001:1")
	click_at(home.plane.controls.cheadbt.get_global_rect().get_center())
	await scene_changed
	check(current_scene.scene_file_path == EDITOR and current_scene.get_node("%Categories").current_tab == 2 and current_scene.panel_frame == 11, "Cabeza abre directamente Hair:11")
	if not find_field("eye1Rgb1"): return
	var swatch: Button = current_scene.get_node("%Palette").get_child(0)
	var edited := Color(swatch.accessibility_name)
	swatch.pressed.emit()
	if not await go(current_scene.get_node("%BackHome"), Navigation.HOME): return
	home = current_scene
	await settle()
	check(home.stage.actor_x == 317 and ref.get_ref() == null, "Retorno de edición libera retrato y restaura registro")
	slots = home.skin.views[home.plane.hosts.slots]
	ref = weakref(slots)
	if DisplayServer.get_name() != "headless":
		var center: Vector2 = slots.get_global_transform_with_canvas() * slots.view.canvas_transform * slots.sprites[3].transform * Vector2(16,16)
		check(root.get_texture().get_image().get_pixelv(Vector2i(center)).is_equal_approx(edited) and not edited.is_equal_approx(Color.BLUE), "Volver del Personalizador repinta el retrato editado")
	home.clear_folder()
	check(ref.get_ref() == null and not home.stage.nominal, "Liberar el plano al retirar bundle")
	home.free()
