extends "res://tests/home_plane_gdext.gd"

const Identity = preload("res://common/player_identity.gd")
const Wallet = preload("res://tests/economy_fixture.gd")
const ProfileUI = preload("res://common/player_profile.gd")
const Witness = preload("res://tests/inline_witness.gd")
const CHILD := "--reopen-identity"
const LITERAL := {"name":"Name", "title":"Birthday", "bio":"Blue\nSave · Close"}
var ledger: Wallet.Profile
var base := ""
var identity_path := ""
var sentinels := {}
var behind_clicks := 0
var capture_dir := ""
var external_bundle := ""


func fixture() -> bool:
	if not super(): return false
	var assets := Bundle.DrawData.new().read_object(folder.path_join("ui-index.json"))
	assets.assets["25538"] = assets.assets["701"]
	assets.unsupported["703"] = "DefineEditText"
	var plate := put(3,700,null,-1005,-119); plate.matrix.a = 900.0/32; plate.matrix.d = 500.0/32
	var ps := [plate,put(4,24590,"closebt",-164,-85),put(9,25546,"avatars",-976,-14,3),
		put(12,27889,"profilex",-619,-24),put(18,25525,"titlex",-918,-49),
		put(61,703,"gemsx",-591,119),put(66,703,"goldx",-591,151),put(67,703,"ticketsx",-453,119),put(68,703,"bitsx",-453,151),
		put(72,25539,"xpbar",-754,17,1.75),put(74,26468,"clubx",-715,62),put(77,702,"namex",-811,-108),
		put(78,703,"idx",-300,-180),put(89,703,"xpx",-754,-18),put(93,703,"levelx",-754,-61)]
	for i in 7: ps.append(put(95+i*14,28728,"unitx%d"%(i+1),-713+i*90,286))
	var bank := [[Fixture.placed(1,700)],[Fixture.placed(1,701)]]
	var title := Fixture.timeline(25525,bank)
	for f: Dictionary in title.frames: f.placements = [put(1,700 if f.number == 1 else 701,null,0,0,1.2)]
	var symbols := [Fixture.timeline(28729,[[],ps]),Fixture.timeline(24590,[[put(1,700,null,-16,-16)]]),
		Fixture.timeline(25546,bank),title,Fixture.timeline(26468,bank),Fixture.timeline(27889,[[Fixture.placed(3,703,"textx")]]),
		Fixture.timeline(25539,[[Fixture.placed(1,25538)]]),Fixture.timeline(28728,[[Fixture.placed(1,701)],[],[],[],[]])]
	var rows := []
	for id in [702,703]:
		rows.append({"id":id,"tag":"DefineEditText","bounds":[0,0,480 if id==702 else 90,40 if id==702 else 32],
			"font_id":null,"font_height":18,"color":[244,250,255,255],"align":"center","left_margin":0,"right_margin":0,
			"indent":0,"leading":0,"initial_text":"DESIGN ONLY","variable_name":"","word_wrap":true,"multiline":true,"read_only":true,"html":false})
	manifest.modules.texts = {"index":"profile-text.json"}
	return json("profile-text.json",{"schema_version":1,"source_swf_sha256":HASH,"tag_counts":{"DefineEditText":2,"DefineText":0,"DefineText2":0},"texts":rows}) and json("ui-index.json",assets) and tree(manifest.modules.ui.timelines.player_profile,28729,symbols) and json("bundle.json",manifest)


func click(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new(); motion.position = point; root.push_input(motion,true)
	var hovered := root.gui_get_hovered_control()
	if check(hovered == button or (hovered != null and button.is_ancestor_of(hovered)),"Receptor bajo el puntero: %s / %s en %s (%s)" % [button.name,hovered,point,button.get_global_rect()]): click_at(point)


func press(key: Key, shift := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		event.shift_pressed = shift
		root.push_input(event, true)


func opened(host: Control, button: Button) -> ProfileUI:
	click(button)
	await settle()
	var panel: ProfileUI = host.get_node_or_null("PlayerProfile")
	check(panel != null and panel.is_visible_in_tree(), "El receptor abre el panel compartido: " + str(button.name))
	if panel != null: check(preload("res://tests/plane_tooltips.gd").check_visible(panel),"Profile without hover labels")
	return panel


func fill(panel: ProfileUI, fields: Dictionary) -> void:
	for key: String in fields:
		var b: Button = panel.plane.buttons[key] if panel.art_mode else panel.field_button(key)
		click(b)
		if not check(is_instance_valid(panel.editor) and panel.editor.input.has_focus(),"Editor en foco: " + key): return
		check(panel.editor.get_global_rect().is_equal_approx(b.get_global_rect()),"El editor ocupa el receptor en el plano local: " + key)
		if not panel.editor.input.text.is_empty(): press(KEY_BACKSPACE)
		panel.editor.input.insert_text_at_caret(fields[key])
		var typed: String = panel.editor.input.text
		press(KEY_ENTER)
		check(panel.draft[key] == fields[key],"Texto ingresado/aceptado %s: %s / %s (esperado %s)" % [key,typed.left(90),str(panel.draft[key]).left(90),str(fields[key]).left(90)])


func shows(panel: ProfileUI, fields: Dictionary) -> bool:
	return panel.draft == fields


func capture_sentinels(paths: Array) -> void:
	for path: String in paths: sentinels[path] = FileAccess.get_sha256(path)


func unchanged() -> void:
	for path: String in sentinels: check(FileAccess.get_sha256(path) == sentinels[path], "Archivo vecino modificado: " + path.get_file())


func reopen() -> void:
	var child_dir := base.path_join("fresh-process")
	check(DirAccess.make_dir_absolute(child_dir) == OK, "Crear APPDATA separado para el proceso hijo")
	# El hijo comprueba persistencia, no píxeles; no necesita una segunda caché de shaders.
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--audio-driver", "Dummy", "--log-file", child_dir.path_join("child.log"), "--quit-after", "180"])
	args.append_array(["--script", get_script().resource_path, "--", CHILD, base])
	var prior := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", child_dir)
	var lines := []
	var status := OS.execute(OS.get_executable_path(), args, lines, true)
	OS.set_environment("APPDATA", prior)
	var output := "".join(lines)
	check(status == 0 and output.contains("Player profile reopened OK") and not "ERROR:" in output and not "WARNING:" in output, "Reinicio del visor con los datos guardados: " + output)


func check_layout_profile(panel: ProfileUI) -> void:
	var card: Rect2 = panel.get_node("Card").get_global_rect()
	check(root.get_visible_rect().encloses(card), "Panel dentro del plano nominal: " + str(root.size))
	for key in ["%Portrait", "%NameField", "%TitleField", "%BioField", "%SaveIdentity", "%Dismiss", "%Language"]:
		var box: Rect2 = panel.get_node(key).get_global_rect()
		check(box.has_area() and card.encloses(box), "Sin recorte: " + key)


func basic(home: UI) -> void:
	var entry: Button = home.get_node("%ProfileFallback")
	var panel := await opened(home, entry)
	if panel == null: return
	var initial := panel.draft.duplicate()
	check(not panel.art_mode and panel.get_node("Card").visible,"Respaldo nativo sin rol")
	check(not FileAccess.file_exists(identity_path) and panel.get_node("%Portrait").portrait == null, "Primera consulta sin archivo ni retrato inventado")
	check(panel.get_node("%Level").text == "Level 2 · Total XP 102\n148 XP to next level" and is_equal_approx(panel.get_node("%XP").value,2.0/150.0), "Nivel, XP y barra")
	check(panel.get_node("%Wallet").text == "Gems 12 · Gold 17\nTickets 23 · Bits 31", "Las cuatro divisas distintas")
	for i in 4:
		for j in 2: check(panel.get_node("%Records").get_child((i+1)*3+j+1).text == str(10*i+j+1), "Récord por juego y dificultad")
	check(panel.get_node("%BattleState").text.contains("is available") == (home.session != null), "Disponibilidad realmente cargada")
	var long_fields := {"name":"Name".repeat(16),"title":"Birthday".repeat(12),"bio":"Blue\nSave\n".repeat(120)}
	fill(panel,long_fields)
	var ledger_bytes := FileAccess.get_file_as_bytes(ledger.path)
	check(ledger.arcade_receipt("whack","hard",987,{"bits":5,"gems":3}).is_empty(),"Nuevo recibo con el panel abierto")
	check(panel.get_node("%Wallet").text.begins_with("Gems 15") and panel.get_node("%Records").get_child(8).text == "987" and shows(panel,long_fields),"Actualización en vivo sin perder el borrador")
	check(Store.write_text(ledger.path,ledger_bytes.get_string_from_utf8()).is_empty() and ledger.restore().is_empty(),"Restaurar la semilla aislada")
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = extent
		await settle()
		check_layout_profile(panel)
		check(shows(panel,long_fields),"Los campos largos no pierden datos al cambiar de tamaño")
	root.size = Vector2i(1180,760)
	await settle()
	fill(panel, LITERAL)
	click(panel.get_node("%BioField"))
	click(panel.get_node("%Language"))
	await settle()
	var prefs: String = root.get_node("I18n").prefs_path
	if panel.language.dirty: await panel.language.preference_result
	check(JSON.parse_string(FileAccess.get_file_as_string(prefs)) == {"language":"es"}, "El botón de idioma conserva su preferencia fuera de la identidad")
	capture_sentinels([prefs])
	unchanged()
	check(shows(panel,LITERAL) and panel.get_node("%Level").text.begins_with("Nivel 2") and panel.get_node("%NameField").accessibility_name == "Nombre del jugador", "EN/ES mantiene el borrador literal")
	click(panel.get_node("%BioField"))
	press(KEY_ESCAPE)
	check(is_instance_valid(panel) and panel.visible and panel.editor == null and shows(panel,LITERAL),"El primer Escape sólo cancela el editor integrado")
	press(KEY_ESCAPE)
	await settle()
	check(not home.has_node("PlayerProfile") and root.gui_get_focus_owner() == entry and not FileAccess.file_exists(identity_path), "Escape con foco en biografía: descarta, restaura foco y no escribe")
	root.get_node("I18n").apply("en")
	await settle()
	panel = await opened(home, entry)
	if panel == null: return
	check(shows(panel,initial), "El borrador cerrado no reaparece")
	fill(panel,LITERAL)
	click(panel.get_node("%SaveIdentity"))
	check(panel.identity.data == LITERAL and FileAccess.file_exists(identity_path), "Guardar publica la identidad")
	click(panel.get_node("%Dismiss"))
	await settle()
	check(root.gui_get_focus_owner() == entry, "Botón Cerrar devuelve foco")
	reopen()
	var saved := FileAccess.get_sha256(identity_path)
	var witness := Button.new()
	witness.position = Vector2(3,3)
	witness.size = Vector2(52,30)
	witness.z_index = 20
	home.add_child(witness)
	witness.pressed.connect(func(): behind_clicks += 1)
	panel = await opened(home,entry)
	if panel == null: return
	fill(panel,{"name":"unsaved"})
	panel.get_node("%Dismiss").grab_focus()
	press(KEY_TAB)
	check(root.gui_get_focus_owner() == panel.get_node("%Overview"), "Tab permanece en el panel")
	press(KEY_TAB,true)
	check(root.gui_get_focus_owner() == panel.get_node("%Dismiss"), "Mayús+Tab permanece en el panel")
	click_at(witness.get_global_rect().get_center())
	await settle()
	check(behind_clicks == 0 and not home.has_node("PlayerProfile") and root.gui_get_focus_owner() == entry and FileAccess.get_sha256(identity_path) == saved, "Clic exterior completo no alcanza el testigo ni escribe")
	click(witness)
	check(behind_clicks == 1, "Testigo realmente operable tras cerrar")
	witness.free()
	unchanged()


func bad_files(home: UI) -> void:
	var button: Button = home.get_node("%ProfileFallback")
	var saved := FileAccess.get_file_as_string(identity_path)
	var panel := await opened(home,button)
	if panel == null: return
	# Windows no permite reemplazar un destino de sólo lectura; sí permite crear el vecino temporal.
	var expected := LITERAL.duplicate()
	expected.name = "not published"
	fill(panel,expected)
	var readonly := OS.get_name() == "Windows"
	if readonly:
		check(FileAccess.set_read_only_attribute(identity_path,true) == OK,"Proteger el destino del rename")
	else:
		panel.identity.path = base.path_join("absent/failed.json")
		panel.identity.exists = false
		panel.identity.data = {"name":"", "title":"", "bio":""}
	var prior := panel.identity.data.duplicate()
	click(panel.get_node("%SaveIdentity"))
	if readonly: check(FileAccess.set_read_only_attribute(identity_path,false) == OK,"Restaurar permisos del destino")
	check(panel.identity.data == prior and panel.get_node("%Notice").text.contains("Could not") and shows(panel,expected) and FileAccess.get_file_as_string(identity_path) == saved, "Fallo de reemplazo no publica ni pierde el borrador")
	check(not Array(DirAccess.get_files_at(base)).any(func(f): return f.ends_with(".tmp")),"Fallo atómico no deja archivos temporales")
	click(panel.get_node("%Dismiss"))
	await settle()
	check(Store.write_text(identity_path,"{invalid").is_empty(),"Preparar identidad inválida")
	panel = await opened(home,button)
	if panel == null: return
	check(panel.get_node("%SaveIdentity").disabled and panel.get_node("%Notice").text.contains("invalid") and FileAccess.get_file_as_string(identity_path) == "{invalid", "Archivo dañado conservado con aviso")
	click(panel.get_node("%Dismiss"))
	await settle()
	check(Store.write_text(identity_path,saved).is_empty(),"Restaurar fixture")
	ledger.data.account_xp = 9007199254740991
	panel = await opened(home,button)
	if panel == null: return
	check(panel.get_node("%Level").text.ends_with("Maximum level") and panel.get_node("%XP").value == 1, "Progreso terminal sin XP restante negativo")
	click(panel.get_node("%Dismiss"))
	await settle()
	ledger.issue = "invalid"
	panel = await opened(home,button)
	if panel == null: return
	check(not panel.get_node("%Wallet").visible and not panel.get_node("%Records").visible and not panel.get_node("%XP").visible, "Sin saldos ni récords ficticios cuando falla la economía")
	click(panel.get_node("%Dismiss"))
	await settle()
	ledger.restore()
	unchanged()


func displayed(panel: ProfileUI, key: String) -> String:
	var art := panel.plane
	if not check(art.painted.has(key),"Receptor de texto compuesto: "+key): return ""
	var leaf = art.view.sprites[art.painted[key]]
	if not check(leaf.visible and leaf.layout.get_child_count() == 1,"Texto visible: "+key): return ""
	return leaf.layout.get_child(0).text


func presents_frame(panel: ProfileUI, key: String, frame: int) -> bool:
	var art := panel.plane
	var p: Dictionary = art.members[key]
	var engine := art.bundle.clip_engine(art.tree)
	var reply: Dictionary = engine.call(&"compose_clip",int(p.symbolId),frame,[])
	if not reply.ok or reply.draw_list.items.is_empty(): return false
	var leaf: Dictionary = reply.draw_list.items[0]
	var matrix := Bundle.placement_matrix(p) * Bundle.placement_matrix(leaf)
	for i in art.view.batch.items.size():
		var actual: Dictionary = art.view.batch.items[i]
		if actual.symbol_id == leaf.symbol_id and matrix.is_equal_approx(Bundle.placement_matrix(actual)):
			return art.view.sprites[i] != null and art.view.sprites[i].visible
	return false


func capture(tag: String) -> Image:
	if DisplayServer.get_name() == "headless": return null
	var img := root.get_texture().get_image()
	if not capture_dir.is_empty(): check(img.save_png(capture_dir.path_join(tag+".png")) == OK,"Guardar captura: "+tag)
	return img


func view_matrix(panel: ProfileUI) -> void:
	var art := panel.plane
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
		root.size = extent
		await settle()
		for lang: String in ["en","es"]:
			panel.language.apply(lang)
			await settle()
			var tag := "profile-%dx%d-%s" % [extent.x,extent.y,lang]
			check(displayed(panel,"namex") == LITERAL.name and displayed(panel,"bio") == LITERAL.bio,"La identidad nunca se traduce")
			if not external_bundle.is_empty():
				var heading = art.view.sprites.filter(func(s):return s is ProfileUI.InlineField.TextLeaf and s.row.id == 28676).front()
				check(heading.visible and heading.painted_locale == lang,"Cabecera del clip en su propia hoja")
			var observations := {}; preload("res://tests/plane_tooltips.gd").inspect_node(panel,panel,tag,observations)
			check(observations.is_empty(),"Chrome ajeno al perfil: "+str(observations))
			for b: Button in art.buttons.values(): check(art.get_global_rect().grow(1).encloses(b.get_global_rect()),"Receptor dentro del plano: " + str(b.name))
			var before := capture(tag)
			if before != null and external_bundle.is_empty():
				var p := art.get_global_transform_with_canvas() * Vector2(76,155)
				check(before.get_pixelv(Vector2i(p)).is_equal_approx(ALT),"Píxel del frame de avatar 2 en el plano nominal")
			for key: String in ["name","bio"]:
				var rect: Rect2 = art.buttons[key].get_global_rect()
				var background := await Witness.blank(self,art.field_leaf(key),rect)
				click(art.buttons[key]); await settle()
				if not check(is_instance_valid(panel.editor),"Click abre "+key): return
				var weak: WeakRef = weakref(panel.editor)
				await Witness.check_empty(self,panel.editor,rect,background)
				Witness.type_text(root,"New local draft")
				await Witness.check_written(self,panel.editor,rect,background)
				capture(tag+"-"+key+"-active")
				press(KEY_ESCAPE); await settle()
				check(weak.get_ref() == null and panel.visible and panel.editor == null and displayed(panel,ProfileUI.Art.INPUTS[key]) == LITERAL[key],"Escape cancela sólo este campo y restituye la hoja")
	panel.language.apply("en")
	await settle()


func registered(home: UI) -> void:
	home.select_folder(external_bundle if not external_bundle.is_empty() else folder,false)
	if not check(home.plane.controls.has("profilebt") and home.bundle.texts != null,"El bundle provee Home y textos: " + home.bundle.error): return
	var state := home.session
	home.pause_animation(true)
	for i in 10: check(state.set_fields(i,{"displayName":"Literal %d"%i, "biography":"Name", "iconId":1,"avatarId":2,"clubId":2,"titleId":2}).ok, "Ficha sintética")
	home.select_slot(2)
	capture_sentinels([home.store.save_path])
	var payload: String = state.export_save_payload().payload
	await settle()
	var source: Button = home.plane.controls.profilebt
	var panel := await opened(home,source)
	if panel == null or not check(panel.art_mode and panel.plane.visible and not panel.get_node("Card").visible,"28729:2 sin el formulario genérico encima"): return
	var art := panel.plane
	var ref: WeakRef = weakref(art.view)
	check(art.tree.root == 28729 and art.host.position == Vector2(1004.9,118.9) and art.get_global_rect().is_equal_approx(home.plane.get_global_rect()),"Registro de escenario, sin ajustar por la caja de hojas")
	for key: String in ["avatars","clubx","titlex"]: check(presents_frame(panel,key,2),"Frame del slot activo: "+key)
	check(is_equal_approx((art.bar.transform * art.bar_leaf.affine_inverse()).x.length(),2.0/150.0),"El relleno reemplaza la escala nominal, sin contar la densidad del PNG")
	for pair: Array in [["gemsx","12"],["goldx","17"],["ticketsx","23"],["bitsx","31"],["xpx","XP 2/150"]]: check(displayed(panel,pair[0]) == pair[1],"Dato económico por instancia: "+pair[0])
	if not external_bundle.is_empty():
		for i in 7: check(presents_frame(panel,"unitx%d"%(i+1),5),"Sin equipo ficticio")
	await view_matrix(panel)
	check(art.buttons.size() == 3 and art.buttons.has_all(["name","bio","dismiss"]) and not panel.get_node("Card").is_visible_in_tree(),"Sólo receptores acreditados; título gráfico y ninguna pestaña añadida")
	click(art.buttons.name); Witness.type_text(root,"Aster"); press(KEY_ENTER); await settle()
	click(art.buttons.bio)
	if not check(is_instance_valid(panel.editor) and panel.editor.input is TextEdit,"Editor multilínea en el receptor de biografía"): return
	Witness.type_text(root,"Field\nnotes")
	click(art.buttons.name)
	check(panel.editor != null and panel.editor.input is LineEdit,"Clic exterior acepta el borrador de bio y abre el nombre")
	press(KEY_ESCAPE)
	var saved := FileAccess.get_sha256(identity_path)
	check(displayed(panel,"namex") == "Aster" and displayed(panel,"bio") == "Field\nnotes" and panel.identity.data.title == LITERAL.title,"Enter y clic exterior confirman sólo los campos correspondientes")
	click(art.buttons.dismiss); await settle()
	check(ref.get_ref() == null and source.has_focus() and FileAccess.get_sha256(identity_path) == saved,"El cierre compuesto descarta y restaura el foco")
	panel = await opened(home,source)
	if panel == null: return
	check(displayed(panel,"namex") == "Aster" and displayed(panel,"bio") == "Field\nnotes" and panel.identity.data.title == LITERAL.title,"Reabrir recupera los dos campos aceptados sin sobrescribir el título")
	click(panel.plane.buttons.dismiss); await settle()
	check(state.get_active_slot() == 2 and state.export_save_payload().payload == payload,"Perfil nunca activa ni escribe slots")
	if external_bundle.is_empty():
		manifest.modules.erase("texts"); json("bundle.json",manifest); home.select_folder(folder,false); await settle()
		panel = await opened(home,home.plane.controls.profilebt)
		if panel == null or not check(panel.art_mode and panel.plane.painted.is_empty(),"Sin módulo de textos se conserva el arte de 28729"): return
		check(panel.plane.buttons.keys() == ["dismiss"],"Sin cajas del bundle: ningún campo supuesto sobre el arte")
		click(panel.plane.buttons.dismiss); await settle()
		manifest.modules.ui.timelines.erase("player_profile")
		json("bundle.json",manifest); home.select_folder(folder,false); await settle()
		panel = await opened(home,home.plane.controls.profilebt)
		if panel != null:
			check(not panel.art_mode and panel.get_node("%NameField").text == "Aster" and panel.active == 2,"Bundle sin rol: identidad y slots siguen accesibles")
			click(panel.get_node("%Dismiss")); await settle()
	unchanged()


func options(args: PackedStringArray) -> bool:
	if args.is_empty(): return true
	if args == PackedStringArray(["--without-dll"]): return true
	if not check(args.size() in [2,4] and args[0] == "--external-bundle" and DirAccess.dir_exists_absolute(args[1]),"--external-bundle <directorio> [--capture-dir <directorio bajo APPDATA>]"): return false
	external_bundle = args[1].replace("\\","/").simplify_path()
	if args.size() == 2: return true
	var private_root := OS.get_environment("APPDATA").replace("\\","/").simplify_path().trim_suffix("/")
	capture_dir = args[3].replace("\\","/").simplify_path().trim_suffix("/")
	if not check(args[2] == "--capture-dir" and DisplayServer.get_name() != "headless" and private_root.is_absolute_path() and capture_dir.to_lower().begins_with(private_root.to_lower()+"/") and not (capture_dir.to_lower()+"/").begins_with(external_bundle.to_lower()+"/"),"Las capturas requieren render y una carpeta privada bajo APPDATA, fuera del bundle"): return false
	return check(DirAccess.make_dir_recursive_absolute(capture_dir) == OK,"Directorio de capturas")


func run() -> void:
	root.size = Vector2i(1180,760)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == CHILD:
		base = args[1]
		private_dir = base
		Wallet.install(self,base)
		var home := new_home()
		await settle()
		var panel := await opened(home,home.get_node("%ProfileFallback"))
		if panel != null and check(shows(panel,LITERAL),"Datos de usuario en proceso independiente"): print("Player profile reopened OK")
		home.free()
		quit(1 if failures else 0)
		return
	if not options(args): quit(1); return
	Navigation.load_native_if_present()
	if "--without-dll" in args and not check(not Navigation.can_use(&"CharaEngine"),"--without-dll requiere una copia sin la biblioteca nativa"): quit(1); return
	temp = DirAccess.create_temp("player-profile-")
	if not check(temp != null,"Directorio aislado"): quit(1); return
	folder = temp.get_current_dir()
	base = folder.path_join("user")
	private_dir = base
	if not check(DirAccess.make_dir_absolute(base) == OK,"Subdirectorio de la cuenta"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var seed := Wallet.Profile.initial()
	seed.merge({"gems":12,"gold":17,"tickets":23,"bits":31,"account_xp":102},true)
	for i in 4: seed.records[Wallet.Profile.GAMES[i]] = {"easy":10*i+1,"hard":10*i+2}
	var economy_path := base.path_join("profile_economy.json")
	check(Store.write_text(economy_path,JSON.stringify(seed)).is_empty(),"Semilla económica")
	ledger = Wallet.install(self,base)
	identity_path = base.path_join(Identity.FILE_NAME)
	var audio = root.get_node("ViewerAudio")
	var language = root.get_node("I18n")
	audio.prefs_path = base.path_join("audio_preferences.json")
	language.prefs_path = base.path_join("ui_preferences.json")
	for path: String in [audio.prefs_path,language.prefs_path]: check(Store.write_text(path,"{\"sentinel\":true}").is_empty(),"Sentinela")
	capture_sentinels([economy_path,audio.prefs_path,language.prefs_path])
	var home := new_home()
	current_scene = home
	var slot_path := home.store.save_path
	var slots_saved := FileAccess.file_exists(slot_path)
	await settle()
	await basic(home)
	await bad_files(home)
	check(FileAccess.file_exists(slot_path) == slots_saved, "Consultar sin guardar nunca crea el archivo de slots")
	if home.session != null:
		if not external_bundle.is_empty() or fixture(): await registered(home)
	else:
		check(external_bundle.is_empty(),"El modo externo necesita el compositor nativo")
		var panel := await opened(home,home.get_node("%ProfileFallback"))
		if panel != null:
			click(panel.get_node("%Characters"))
			check(panel.active == -1 and panel.get_node("%PreviousSlot").disabled and panel.get_node("%SlotIndex").text == "Character slots are unavailable.","Sin DLL: sin slots ni cifras inventadas")
			click(panel.get_node("%Dismiss")); await settle()
	if current_scene != null: current_scene.free()
	await settle()
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Cero huérfanos antes y después")
	temp = null
	check(not DirAccess.dir_exists_absolute(folder),"Eliminar archivos, APPDATA hijo y logs de la prueba")
	print("player_profile.gd: %d fallo(s), %d -> %d huérfanos" % [failures,before,after])
	quit(1 if failures else 0)
