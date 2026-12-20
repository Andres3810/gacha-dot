extends "res://tests/home_plane_gdext.gd"

const TITLE := preload("res://title/title.tscn")
var captures := ""
var real_bundle := false
var shot_prefix := ""


func fixture() -> bool:
	if not super(): return false
	var role: String = manifest.modules.ui.timelines.home_beats
	if not tree(role,24517,[Fixture.timeline(24517,[[put(1,700,null,175,150,3)], [put(1,701,null,175,150,3)]])]): return false
	manifest.modules.screens = {"leaf_assets":"ui-index.json","timelines":{"title_background":"intro.json","options_panel":"options.json"}}
	var a := put(1,700,null,0,0,2); var b := put(1,701,null,0,0,2)
	return tree("intro.json",24516,[Fixture.timeline(24516,[[a],[b]])]) and tree("options.json",28741,[Fixture.timeline(28741,[[a]])]) and json("bundle.json",manifest)


func capture(label: String) -> void:
	if captures.is_empty(): return
	var im := root.get_texture().get_image()
	check(im.get_size() == root.size and im.save_png(captures.path_join(shot_prefix+label+".png")) == OK,"Captura: "+label)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e,true)


func receiver(home, key: String) -> Control:
	var art = home.get_node("%OptionsPanel/Art")
	return art.hits[key] if art.art_mode else home.get_node("%"+key)


func options(home, native: bool) -> void:
	click_at(home.get_node("%Options").get_global_rect().get_center())
	await settle()
	var panel: Control = home.get_node("%OptionsPanel")
	check(panel.is_visible_in_tree(),"Options abierto por puntero")
	check(preload("res://tests/plane_tooltips.gd").check_visible(panel),"Options without hover labels")
	check(panel.get_node("Art").art_mode == native,"Options usa el panel del módulo, o su respaldo sin DLL")
	var boxes := []
	for path in ["Language","FPSLimit","BGM","SFX","MuteBGM","MuteSFX","PauseAnimation","Choose","Reload","Clear","Save","BackToHub","BackToTitle","OptionsClose"]:
		var control: Control = receiver(home,path)
		var rect := control.get_global_rect()
		check(control.is_visible_in_tree() and panel.get_global_rect().grow(0.001).encloses(rect) and not boxes.any(func(r: Rect2): return r.intersects(rect)),"Control visible sin solapamiento: %s %s vs %s" % [path,rect,boxes.filter(func(r: Rect2): return r.intersects(rect))])
		boxes.append(rect)
	capture("options")
	var language = root.get_node("I18n")
	var art = panel.get_node("Art"); var observations := {}
	if native: preload("res://tests/plane_tooltips.gd").inspect_node(panel,panel,"options",observations)
	if real_bundle:
		preload("res://tests/plane_tooltips.gd").inspect_node(home,home,"full options scene",observations)
		var label_view = home.skin.views.get(art.layers.back())
		check(label_view != null and label_view.sprites.size() == 10 and label_view.is_visible_in_tree(),"All ten option labels must be painted, not just clickable")
	var original: String = language.language
	var fps: OptionButton = home.get_node("%FPSLimit")
	check(fps.item_count == 5 and fps.get_item_text(4) == "Unlimited" and fps.atr("Unlimited") == ("Infinito" if original == "es" else "Unlimited"),"FPS choices and locale")
	for cap: int in [90,120,240,0,60]:
		var idx := fps.get_item_index(cap)
		if native:
			click_at(receiver(home,"FPSLimit").get_global_rect().get_center())
			preload("res://tests/plane_tooltips.gd").inspect_node(panel,panel,"fps",observations)
			click_at(art.choice_hits[idx].get_global_rect().get_center())
		else: fps.select(idx); fps.item_selected.emit(idx)
		check(Engine.max_fps == cap and language.fps_limit == cap, "Applied FPS cap " + str(cap))
		if DisplayServer.get_name() != "headless":
			check(DisplayServer.window_get_vsync_mode() == (DisplayServer.VSYNC_ENABLED if cap == 60 else DisplayServer.VSYNC_DISABLED), "Applied VSync " + str(cap))
	var selector: OptionButton = home.get_node("%Language")
	for code: String in ["es" if original == "en" else "en", original]:
		var choice: int = language.LANGUAGES.keys().find(code)
		if native:
			click_at(receiver(home,"Language").get_global_rect().get_center())
			preload("res://tests/plane_tooltips.gd").inspect_node(panel,panel,"language",observations)
			click_at(art.choice_hits[choice].get_global_rect().get_center())
		else: selector.select(choice); selector.item_selected.emit(choice)
		await settle()
		check(language.language == code and panel.visible and panel.get_node("Art").art_mode == native,"Cambiar idioma conserva Options")
	var audio = root.get_node("ViewerAudio")
	home.get_node("%BGM").value = 38; home.get_node("%SFX").value = 71
	for path in ["%MuteBGM","%MuteSFX"]: home.get_node(path).button_pressed = true
	check(audio.prefs == {"bgm":38,"sfx":71,"mute_bgm":true,"mute_sfx":true},"Canales independientes")
	if native:
		click_at(art.hits.BGMUp.get_global_rect().get_center()); click_at(art.hits.SFX.get_global_rect().get_center())
		check(audio.prefs.bgm == 39 and audio.prefs.sfx == 70,"Volume receivers adjust channels independently")
		check(observations.is_empty(),"Native options chrome: "+str(observations))
	if native: check(home.get_node("%FolderPath").text == tr("Loaded") and not receiver(home,"Reload").disabled,"Data loaded and reload available without exposing the folder")
	key(KEY_ESCAPE)
	check(not panel.is_visible_in_tree(),"Escape cierra Options")
	click_at(home.get_node("%Options").get_global_rect().get_center())
	await settle()
	click_at(panel.get_global_transform_with_canvas()*Vector2(2,2) if native else Vector2(2,2))
	check(not panel.visible and not home.get_node("%GamePanel").visible,"Outside press does not activate Home through Options")
	click_at(home.get_node("%Options").get_global_rect().get_center())
	await settle()
	click_at(receiver(home,"OptionsClose").get_global_rect().get_center())
	check(not panel.visible,"Botón de cierre")


func beats(home: UI) -> void:
	var host: Control = home.plane.hosts.home_beats
	var view = home.skin.views.get(host)
	if not check(view != null and host.is_visible_in_tree(),"Clip ambiental en Home"): return
	var count: int = home.bundle.ui_tree("home_beats").frames[24517]
	home.get_node("%PauseAnimation").button_pressed = true
	await settle()
	for hz: int in [60,240]:
		root.get_node("I18n").apply_fps(60 if hz == 60 else 0)
		home.get_node("%PauseAnimation").button_pressed = false
		home.set_process(false); home.animation_time = 0.0
		var start: int = home.plane.beats_frame
		for step in hz: home._process((1.0+0.5/24)/hz)
		check(home.plane.beats_frame == 1+(start-1+24)%count,"Home ring advances by exactly 24 ticks")
		home.get_node("%PauseAnimation").button_pressed = true
	var initial: int = home.plane.beats_frame
	await settle()
	var image: PackedByteArray = view.view.get_texture().get_image().get_data() if DisplayServer.get_name() != "headless" else PackedByteArray()
	capture("home-a")
	await create_timer(0.12).timeout
	check(home.plane.beats_frame == initial and not home.is_processing(),"Pausa conserva frame")
	if not image.is_empty(): check(view.view.get_texture().get_image().get_data() == image,"Pausa conserva píxeles")
	home.get_node("%PauseAnimation").button_pressed = false
	home._process(home.ANIMATION_STEP * maxi(1, count/4))
	home.get_node("%PauseAnimation").button_pressed = true
	await settle()
	check(home.plane.beats_frame != initial,"Avance con el reloj de Home")
	if not image.is_empty(): check(view.view.get_texture().get_image().get_data() != image,"Cambio de píxeles en el framebuffer del aro aislado del actor")
	capture("home-b")
	home.set_clean(true)
	check(not host.is_visible_in_tree(),"Ocultar UI oculta el ambiente")
	home.set_clean(false)
	check(host.is_visible_in_tree(),"Restaurar UI devuelve el ambiente")


func exercise_title(native: bool) -> void:
	var lang = root.get_node("I18n")
	var audio = root.get_node("ViewerAudio")
	lang.prefs_path = private_dir.path_join("ui.json")
	audio.prefs_path = private_dir.path_join("audio.json")
	lang.restore()
	check(not lang.welcome_seen and lang.language == "en","Primer inicio en inglés")
	var title = TITLE.instantiate()
	title.bundle.config_path = private_dir.path_join("config.json")
	title.store.save_path = private_dir.path_join("slots.dat")
	root.add_child(title); current_scene = title
	await settle()
	check(title.get_node("%Welcome").visible,"Welcome inicial")
	if native:
		title.get_node("Folder").dir_selected.emit(folder)
		if not check(title.bundle.folder == folder and title.issue.is_empty(),"Seleccionar bundle en Welcome: " + title.issue): return
	if native and not real_bundle:
		var module = title.bundle.modules.screens
		title.bundle.modules.erase("screens")
		title.show_title()
		check(title.get_node("Plane/Brand").visible and not title.is_processing(),"Bundle v1 anterior sin screens: título nativo")
		title.bundle.modules.screens = module
	for resolution in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
		root.size = resolution
		for code in ["en","es"]:
			var idx: int = lang.LANGUAGES.keys().find(code)
			title.show_welcome()
			title.get_node("%Language").select(idx)
			title.get_node("%Language").item_selected.emit(idx)
			check(lang.language == code,"Selector de bienvenida")
			shot_prefix = "%dx%d-%s-" % [root.size.x,root.size.y,code]
			await settle(); capture("welcome")
			click_at(title.get_node("%Continue").get_global_rect().get_center())
			await settle()
			check(title.get_node("Plane").is_visible_in_tree() and lang.welcome_seen,"Continuar muestra Título")
			lang.restore()
			check(lang.welcome_seen and lang.language == code,"Relectura independiente de Welcome e idioma")
			var art = title.get_node("Plane/Art")
			check(preload("res://tests/plane_tooltips.gd").check_visible(title),"Title without hover labels")
			check(art.visible == native and title.get_node("Plane/Brand").visible != native,"Título extraído o fallback")
			check(title.get_node("%Setup").is_visible_in_tree() != native,"La configuración local no se dibuja sobre el título registrado")
			if native:
				title.set_process(false)
				var hz := 60 if code == "en" else 240
				lang.choose_fps(60 if hz == 60 else 0)
				title.elapsed = 0; art.paint(0)
				for step in hz: title._process((1.0+0.5/24)/hz)
				check(art.phase == 24,"Title clock independent of render cadence")
				check(art.paint(10),"Frame del título")
				await settle(); capture("title")
				var prior := root.get_texture().get_image().get_data() if DisplayServer.get_name() != "headless" else PackedByteArray()
				check(art.paint(99),"Pose visible al entrar el personaje")
				await settle(); capture("title-b")
				if not prior.is_empty(): check(prior != root.get_texture().get_image().get_data(),"La animación del título llega al framebuffer")
				if real_bundle: check(audio.track == "title" and audio.music.stream != null,"BGM 30 del título")
				if real_bundle and code == "en":
					for locale in ["en","es","en"]:
						lang.apply(locale); check(art.paint(99),"Repaint the same title instance")
						var v = art.skin.views[art.hosts.title_prompt]; var ink := 0
						for i in v.sprites.size():
							if v.batch.items[i].symbol_id == 24527 and v.sprites[i].is_visible_in_tree(): ink += 1
						check(ink == int(locale == "en") and (art.prompt_label != null and art.prompt_label.is_visible_in_tree()) == (locale == "es"),"Exactly one prompt: "+locale)
					await settle(); capture("title-en-restored")
				title.set_process(true)
			else: capture("title")
			var previous: WeakRef = weakref(title)
			if resolution.x == 1280: click_at(title.get_node("%Start").get_global_rect().get_center())
			else: key(KEY_ENTER if code == "en" else KEY_SPACE)
			await scene_changed; await settle()
			if not check(current_scene is UI and previous.get_ref() == null,"Título -> Home limpia"): return
			var home: UI = current_scene
			check(preload("res://tests/plane_tooltips.gd").check_visible(home),"Home without hover labels")
			if native: await beats(home)
			await options(home,native)
			home.open_options(); await settle()
			click_at(receiver(home,"BackToTitle").get_global_rect().get_center())
			await scene_changed; await settle()
			title = current_scene
			if not check(title.scene_file_path == Navigation.TITLE and not title.get_node("%Welcome").visible,"Volver al título sin perder la sesión"): return
	# Fresh scene: reload the recorded folder and the persisted flag, not a navigation hand-off.
	var next = TITLE.instantiate()
	if real_bundle: print("Title QA: reopen")
	next.bundle.config_path = title.bundle.config_path
	next.store.save_path = title.store.save_path
	check(change_scene_to_node(next) == OK,"Reabrir el arranque")
	await scene_changed; await settle()
	check(next.get_node("%Welcome").visible != native,"Con bundle válido ya configurado se omite Welcome; sin bundle se reabre")
	if native:
		if real_bundle: print("Title QA: enter home again")
		next.start_home(); await scene_changed; await settle()
		var home: UI = current_scene
		home.open_options(); await settle()
		var snapshot: String = home.session.export_save_payload().payload
		var previous: WeakRef = weakref(home.bundle)
		if real_bundle: print("Title QA: reload")
		click_at(receiver(home,"Reload").get_global_rect().get_center()); await settle()
		check(previous.get_ref() == null and home.get_node("%OptionsPanel/Art").art_mode and home.session.export_save_payload().payload == snapshot,"Recargar reemplaza el bundle sin cambiar los slots")
		if real_bundle: print("Title QA: forget")
		click_at(receiver(home,"Clear").get_global_rect().get_center()); await settle()
		check(home.bundle.recalled_folder().is_empty() and not home.get_node("%OptionsPanel/Art").art_mode and home.get_node("%Language").is_visible_in_tree(),"Olvidar devuelve los controles al tema nativo")
		check(home.session.export_save_payload().payload == snapshot,"Olvidar no borra los slots")
		home.close_panel()
		check(home.get_node("%NavBar").is_visible_in_tree() and home.get_node("%SlotRack").is_visible_in_tree(),"Forgetting the bundle restores Home navigation")


func run() -> void:
	set_meta(Navigation.FROM_MENU,true)
	Navigation.load_native_if_present()
	var args := OS.get_cmdline_user_args()
	var native := Navigation.can_use(&"CharaEditorSession")
	check(native != ("--without-dll" in args),"Configuración nativa explícita")
	temp = DirAccess.create_temp("title-options-")
	if not check(temp != null,"Crear perfil aislado"): quit(1); return
	private_dir = temp.get_current_dir(); folder = private_dir
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if args.size() == 4 and args[0] == "--qa-bundle" and args[2] == "--capture-dir":
		real_bundle = true; folder = args[1]; captures = args[3].replace("\\","/").simplify_path()
		var isolated := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
		if not check(DisplayServer.get_name() != "headless" and not isolated.is_empty() and captures.begins_with(isolated+"/") and DirAccess.dir_exists_absolute(captures),"QA needs OpenGL and a capture directory inside the isolated APPDATA"):
			quit(1); return
	if real_bundle or not native or fixture(): await exercise_title(native)
	if current_scene != null: current_scene.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Sin huérfanos tras los ciclos")
	print("Title/Options: %d failures, %d -> %d" % [failures,before,after]); quit(1 if failures else 0)
