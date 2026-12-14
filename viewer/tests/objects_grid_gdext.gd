extends "res://tests/objects_103_gdext.gd"


func tile_geometry(panel) -> Dictionary:
	var out := {}
	for slot in range(1,31):
		var holder := Visuals.locate(panel.tree,100,"studioobject%d.objectx"%slot)
		if not check(holder.get("id") == 27851,"Missing tile %d"%slot): return {}
		for p: Dictionary in Bundle.placements(panel.tree,holder.id):
			if p.symbolId != 27849: continue
			out[slot] = Rect2i(panel.host.get_global_transform_with_canvas()*holder.xf*panel.editor.bundle.hit_rect(panel.tree,p))
	return out


func measure_grid(ui, tag: String, require_ink := true) -> Dictionary:
	var panel = ui.panel_controls; var view = ui.skin.views[panel.host]
	var cells := tile_geometry(panel); var full := capture_frame(tag); var hidden := []
	for i in view.batch.items.size():
		var cmd: Dictionary = view.batch.items[i]
		if cmd.masks.any(func(group): return view.batch.masks[group].any(func(leaf): return leaf.symbol_id == 27849)) and view.sprites[i] != null and view.sprites[i].visible:
			hidden.append(view.sprites[i]); view.sprites[i].hide()
	await settle(); var background := root.get_texture().get_image()
	for sprite in hidden: sprite.show()
	await settle()
	var images := {}; var counts := []; var visible := 0
	for slot: int in cells:
		var box: Rect2i = cells[slot]
		if not check(box.has_area() and Rect2i(Vector2i.ZERO,full.get_size()).encloses(box),"Tile on screen"): continue
		var tile := full.get_region(box); images[slot] = tile
		var delta := difference(tile,background.get_region(box),32)
		counts.append(delta.n)
		if delta.n >= 32 and Rect2i(Vector2i.ZERO,box.size).grow(-1).encloses(delta.box): visible += 1
	counts.sort(); print(tag," visible=",visible,"/",cells.size()," ink(min/median/max)=",[counts.front(),counts[15],counts.back()])
	if require_ink: check(visible == 30,"All 30 masks carry recognizable model ink without clipping")
	return images


func exercise() -> void:
	var h := new_home(); current_scene = h; h.select_folder(external_bundle,false); h.pause_animation(true)
	if not check(h.bundle.source_hash == Bundle.FontBank.SOURCE and h.stage.nominal,"Real registered editor"): h.free(); return
	var first := h.bundle.initial_objects
	if not OS.get_cmdline_user_args().has("--diagnose") and not check(first.size() == 30,"Bundle includes 30 validated object presets"): h.free(); return
	var k := 0
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720)]:
		root.size = extent
		for lang: String in ["en","es"]:
			k += 1
			var tag := "%dx%d-%s"%[extent.x,extent.y,lang]
			if not OS.get_environment("OBJECTS_QA_CASE") in ["",tag]: continue
			root.get_node("I18n").apply(lang); await quiet()
			button_input(h.plane.controls.cobjectsbt); await scene_changed; await quiet()
			var ui = current_scene; var panel = ui.panel_controls
			var diagnose := OS.get_cmdline_user_args().has("--diagnose")
			var before := await measure_grid(ui,tag+"-grid",not diagnose)
			if diagnose: ui.free(); await quiet(); return
			var source := k; var destination := 24+k
			check(panel.object_record(source) == first[source],"Bundle preset wins only for a fresh slot")
			await press(ui,"objectbt%d"%source)
			await choose(ui,40,tag+"-car"); button_input(gallery_control(panel.picker,"closebt")); await quiet()
			await press(ui,"subobjectsbt")
			var model := await measure_grid(ui,tag+"-model")
			changed_pixels(before[source],model[source],tag+" model",100,32)
			await press(ui,"objectbt%d"%source); await press(ui,"objectcolorbt1")
			button_input(panel.picker.palette.buttons.colorbt9); await quiet(); button_input(panel.picker.palette.buttons.closebta); await quiet()
			await press(ui,"subobjectsbt"); var colored := await measure_grid(ui,tag+"-color")
			changed_pixels(model[source],colored[source],tag+" C165 alone",64,24)
			await press(ui,"objectbt%d"%source)
			await press(ui,"objectb1"); await press(ui,"leftobjectshadowbt"); await press(ui,"objectoutlinebt")
			await press(ui,"righttintobjectbt"); await press(ui,"tintobjectcolorbt")
			button_input(panel.picker.palette.buttons.colorbt12); await quiet(); button_input(panel.picker.palette.buttons.closebta); await quiet()
			var expected: Dictionary = panel.entity().duplicate(true)
			await press(ui,"subobjectsbt"); var edit := await measure_grid(ui,tag+"-edited")
			changed_pixels(model[source],edit[source],tag+" appearance",100,16)
			await press(ui,"copyobjectbt"); await press(ui,"objectbt%d"%source)
			check(panel.copy_source == source and ui.panel_frame == 100,"Copy picks a source, not an editor")
			await press(ui,"objectbt%d"%destination)
			check(panel.copy_source == 0 and panel.choices[100] == "copiar" and ui.panel_frame == 100,"Copy stays armed for another pair")
			await press(ui,"objectbt%d"%destination); await press(ui,"objectcopyselectx")
			check(panel.choices[100] == "editar" and panel.object_cursor == 21 and panel.copy_source == destination,"Cancel requests frame 21; original source remains pending")
			await press(ui,"copyobjectbt"); await press(ui,"objectbt%d"%source)
			await press(ui,"copyobjectbt"); await press(ui,"subpropsbt"); await press(ui,"subobjectsbt")
			var clone := await measure_grid(ui,tag+"-copy")
			changed_pixels(edit[destination],clone[destination],tag+" clone",100,32)
			var tile_a: Image = clone[source].duplicate(); var tile_b: Image = clone[destination].duplicate()
			tile_a.resize(32,32,Image.INTERPOLATE_LANCZOS); tile_b.resize(32,32,Image.INTERPOLATE_LANCZOS)
			var mismatch: int = difference(tile_a,tile_b,32).n
			check(mismatch < 100,"Source and destination have the same appearance after normalizing their subpixel positions: %d"%mismatch)
			for i in range(1,31):
				if i != destination: check(edit[i].get_data() == clone[i].get_data(),"Copy altered unrelated tile %d"%i)
				if i != source: check(before[i].get_data() == edit[i].get_data(),"Editing altered unrelated tile %d"%i)
			check(panel.object_record(destination) == expected and not is_same(panel.object_record(source),panel.object_record(destination)),"All ten fields cloned without alias")
			var refs := [weakref(ui),weakref(panel),weakref(ui.skin.views[panel.host]),weakref(panel.layer),weakref(ui.bundle),weakref(ui.session)]
			button_input(panel.layer.get_node("closebt")); await scene_changed; await quiet(); h = current_scene
			panel = null
			h.free(); await quiet(); check(refs.all(func(w): return w.get_ref() == null),"Scene, grid, bundle and session released")
			h = new_home(); current_scene = h
			check(not h.store.protected_save and h.session.get_meta(Store.Entities.META)[Store.Entities.OBJECT][destination] == expected,"Reopen from disk, before reloading any presets")
			h.select_folder(external_bundle,false); h.pause_animation(true); await quiet()
			button_input(h.plane.controls.cobjectsbt); await scene_changed; await quiet(); ui = current_scene; panel = ui.panel_controls
			var reopened := await measure_grid(ui,tag+"-reopened")
			for i in range(1,31): check(reopened[i].get_data() == clone[i].get_data(),"Reopened tile %d changed"%i)
			button_input(panel.layer.get_node("closebt")); await scene_changed; await quiet(); h = current_scene
	h.free(); await quiet()


func run() -> void:
	if OS.get_cmdline_user_args().has("--external-bundle"): await super(); return
	# Offline contract without proprietary colors or art, also on builds without a DLL.
	var saved := {7:Store.Entities.initial(false,7)}; saved[7].modelo = 41
	var seed := {7:Store.Entities.initial(false,7),9:Store.Entities.initial(false,9)}; seed[9].modelo = 12
	check(Store.Entities.object_record(7,saved,seed).modelo == 41 and Store.Entities.object_record(9,saved,seed).modelo == 12 and saved.size() == 1,"Sparse user records override the catalog without modifying either")
	var out := {}; var row: Dictionary = saved[7].duplicate(); row.sombra = -1
	check(not Store.Entities.decode({Store.Entities.OBJECT:{"7":row}},out),"Reject an invalid stored object rather than replacing it with a preset")
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var directory := DirAccess.create_temp("objects-grid-",false)
	if check(directory != null,"Private object contract fixture directory"):
		folder = directory.get_current_dir(); var candidate := Bundle.new(); candidate.folder = folder; candidate.source_hash = HASH
		var tokens := PackedStringArray(); tokens.resize(445); tokens.fill("1")
		for i in range(279,445): tokens[i] = "0x000000"
		var slots := []; slots.resize(10); slots.fill("|".join(tokens))
		json("slots.json",{"schema_version":1,"source_swf_sha256":HASH,"slots":slots})
		var module := {"index":"slots.json"}
		check(candidate.read_initial_slots(module) and candidate.initial_objects.is_empty(),"Older bundle accepted without probing a default path")
		module.objects = "objects.json"; var rows := []
		for i in range(1,31): rows.append(Store.Entities.initial(false,31-i))
		var doc := {"schema_version":1,"source_swf_sha256":HASH,"objects":rows}
		json("objects.json",doc); check(candidate.read_initial_slots(module) and candidate.initial_objects[1].modelo == 30,"Load index by manifest path and row order")
		var bad_color := rows.duplicate(true); bad_color[29]["color 1"] = "ABCDEF"
		var bad_model := rows.duplicate(true); bad_model[29].modelo = 387
		for mutation in [rows.slice(1),bad_color,bad_model]:
			json("objects.json",doc.merged({"objects":mutation},true)); check(not candidate.read_initial_slots(module) and candidate.initial_objects[1].modelo == 30,"Bad object index never partially replaces valid records")
		json("objects.json",doc.merged({"source_swf_sha256":"0".repeat(64)},true)); check(not candidate.read_initial_slots(module),"Refuse index from another SWF")
		var store := Store.new(); store.save_path = folder.path_join("save.dat"); var session := RefCounted.new()
		Store.write_text(store.save_path,"{\"version\":2,\"slots\":\"test\",\"inventory\":{\"objetos\":{\"7\":{}}}}")
		var bytes := FileAccess.get_file_as_bytes(store.save_path)
		check(not store.restore(session).is_empty() and store.protected_save and store.save(session,false) == Store.PROTECTED_NOTICE and FileAccess.get_file_as_bytes(store.save_path) == bytes,"Corrupt object save cannot be replaced by automatic presets")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before == 0 and after == 0,"No orphan in object contract fixture")
	print("Objects grid fixture: %d failures; %d -> %d orphans"%[failures,before,after]); quit(1 if failures else 0)
