extends "res://tests/customizer_plane_gdext.gd"

var writes := 0
var arrivals := 0


func burst(home: UI, count: int, lang: Node) -> void:
	var selector := home.get_node("%Language") as OptionButton
	for i in count:
		var index := 1 if lang.language == "en" else 0
		selector.select(index)
		selector.item_selected.emit(index)


func exercise() -> void:
	var original: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var fields: PackedStringArray = original.export_save_payload().payload.get_slice("¦",1).trim_prefix("0||").split("|")
	fields[0] = "Mounted after seed"
	var initial := []; initial.resize(10); initial.fill("|".join(fields))
	manifest.modules.presets = {"index":"starter.json"}
	json("starter.json",{"schema_version":1,"source_swf_sha256":HASH,"slots":initial}); json("bundle.json",manifest)
	var direct = load(EDITOR).instantiate()
	direct.launch_bundle = folder; direct.store.save_path = folder.path_join("direct.dat")
	root.add_child(direct)
	check(direct.values.displayName == fields[0] and direct.get_node("%Slots").get_child(9).get_node("Caption").text == fields[0], "Direct customizer mounts both fields and captions after seeding")
	direct.free(); await settle()
	var lang := root.get_node("I18n")
	lang.prefs_path = folder.path_join("burst.json")
	lang.preference_result.connect(func(): writes += 1)
	scene_changed.connect(func(): arrivals += 1)
	var home := new_home(); current_scene = home
	home.select_folder(folder,true)
	home.pause_animation(true)
	home.open_options()
	var slot_batch: WeakRef = weakref(home.skin.views[home.plane.hosts.slots].batch)
	var refs := [weakref(home), weakref(home.session), weakref(home.bundle), slot_batch]
	burst(home,10,lang)
	check(writes == 0 and not FileAccess.file_exists(lang.prefs_path), "No synchronous writes during ten selections")
	await create_timer(0.3).timeout
	check(writes == 1 and TranslationServer.get_locale() == "en" and JSON.parse_string(FileAccess.get_file_as_string(lang.prefs_path)) == {"language":"en"}, "One atomic save of the final choice")
	burst(home,9,lang)
	await settle()
	check(TranslationServer.get_locale() == "es" and home.skin.views[home.plane.hosts.slots].batch == slot_batch.get_ref(), "Language refresh leaves all ten portraits intact")
	lang.prefs_path = folder.path_join("missing/prefs.json")
	lang.choose("en")
	home.open_editor(EDITOR)
	check(current_scene == home and not has_meta(Navigation.TRANSITION) and lang.dirty and not lang.preference_issue.is_empty() and home.get_node("%SaveStatus").text == tr("Could not save settings."), "Failed flush preserves scene, pending preference and actionable error")
	lang.prefs_path = folder.path_join("burst.json")
	var stage_batch: WeakRef = weakref(home.stage.views[1].batch)
	for i in 10:
		home.open_editor(EDITOR,1,"",6)
		Navigation.open_destination(self,Navigation.HUB,false)
	await scene_changed; await settle()
	var ui = current_scene
	check(arrivals == 1 and ui.scene_file_path == EDITOR and not lang.dirty and FileAccess.get_file_as_string(lang.prefs_path) == '{"language":"en"}', "First navigation wins; retry flush precedes handoff")
	check(ui.stage.views[1].batch == stage_batch.get_ref() and refs[0].get_ref() == null, "Only the visible batch, not the old scene, crosses the handoff")
	refs.append(weakref(ui))
	var rendered: WeakRef = weakref(ui.skin.views[ui.plane.hosts.customizer].batch)
	var controls: WeakRef = weakref(ui.panel_controls.layer)
	ui.panel_redraw(); ui.panel_redraw()
	check(rendered.get_ref() == ui.skin.views[ui.plane.hosts.customizer].batch and controls.get_ref() == ui.panel_controls.layer,"Identical 28001 requests preserve the rendered batch and live controls")
	var base: WeakRef = weakref(ui.bundle.panel_batches.values().back())
	refs.append(base)
	for frame in range(11,26): ui.panel_go(frame)
	check(ui.bundle.panel_batches.size() <= Bundle.PANEL_CACHE_LIMIT and base.get_ref() == null,"Eviction frees old topology without retaining a view")
	ui.back_to_hub(); await scene_changed; await settle()
	check(current_scene.bundle == refs[2].get_ref() and current_scene.session == refs[1].get_ref(),"Hub receives the committed editor bundle and session")
	refs.append(weakref(current_scene))
	for i in 10: Navigation.open_destination(self,Navigation.HOME,false)
	await scene_changed; await settle()
	check(arrivals == 3 and current_scene.bundle == refs[2].get_ref() and current_scene.session == refs[1].get_ref(), "Warm Home did not reload or replace the session")
	current_scene.clear_folder()
	current_scene.free(); await settle()
	check(refs.all(func(w): return w.get_ref() == null) and stage_batch.get_ref() == null,"No retained Hub, editor, session, clip, or cached batch")
