extends "res://tests/customizer_counters_gdext.gd"

var clubs := []


func fixture() -> bool:
	if not super() or not external_bundle.is_empty(): return failures == 0
	var path: String = manifest.modules.ui.timelines.customizer
	var doc := Bundle.DrawData.new().read_object(folder.path_join(path))
	for f in range(1,5):
		var ps: Array = doc.timelines[0].frames[f].placements
		for row in [[77,"presetrightbt",-330],[79,"presetbt1",-230],[81,"presetbt2",-140],[83,"presetbt3",-50]]:
			ps.append(put(row[0],24589,row[1],row[2],0))
		ps.sort_custom(func(a,b): return a.depth < b.depth)
	if not json(path,doc): return false
	var seed: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var fields: PackedStringArray = seed.export_offline_code(0).code.split("|")
	for i in 40:
		var entries := []
		for j in (80 if i == 0 else 10):
			var row := {"pick":j+1}
			if i == 0 and j == 0: row.status = "randomizer"
			else:
				fields[0] = "Test %d %d" % [i+1,j+1]
				fields[43] = str(1+j%2); fields[20] = "3"; fields[346] = "123456"
				row.code = "|".join(fields)
			entries.append(row)
		clubs.append({"id":i+1,"name":"Family %d" % (i+1),"entries":entries})
	var initial := seed.export_save_payload().payload.get_slice("¦",1).trim_prefix("0||") as String
	var slots := []; slots.resize(10); slots.fill(initial)
	return json("initial.json",{"schema_version":1,"source_swf_sha256":HASH,"slots":slots}) and json("catalog.json",{"schema_version":1,"source_swf_sha256":HASH,"clubs":clubs})


func fields(ui) -> PackedStringArray:
	return ui.session.export_offline_code(ui.active).code.split("|")


func verify_records(bundle: Bundle) -> void:
	var scratch: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var count := 0
	for club: Dictionary in bundle.preset_clubs:
		for row: Dictionary in club.entries:
			if not row.has("code"): continue
			var expected: PackedStringArray = row.code.split("|"); expected[20] = "1"
			var result: Dictionary = scratch.apply_club_preset(0,row.code,"full",1)
			if not check(result.ok and scratch.export_offline_code(0).code == "|".join(expected),"Complete record did not round-trip: %d/%d" % [club.id,row.pick]): return
			count += 1
	check(count == 468,"Every verified record was applied in a disposable session")


func ink(ui, actor: bool) -> Image:
	if DisplayServer.get_name() == "headless": return null
	var image: Image = root.get_texture().get_image()
	if actor: return image.get_region(Rect2i(ui.plane.get_global_transform_with_canvas()*Rect2(0,79,274,320)))
	var tree: Dictionary = ui.bundle.ui_tree("editor_slot")
	var holder := Visuals.Geometry.named(tree,25842,2,"charx")
	for child: Dictionary in Bundle.placements(tree,int(holder.symbolId)):
		if child.symbolId == 25831:
			var xf: Transform2D = ui.plane.hosts.editor_slot.get_global_transform_with_canvas()*Bundle.placement_matrix(holder)
			var area := Rect2i(xf*ui.bundle.hit_rect(tree,child)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
			if area.has_area(): return image.get_region(area)
	check(false,"Missing 25831 portrait on screen")
	return null


func pick(ui, cell: int, context: String, visual := true) -> void:
	var p = ui.panel_controls
	var family: int = p.preset_family; var num := cell+10*(int(p.preset_page)-1)
	var row: Dictionary = ui.bundle.preset_clubs[family-1].entries[num-1]
	if not check(row.has("code"),"Selected test position has a complete record"): return
	var expected: PackedStringArray = row.code.split("|")
	var before := fields(ui); var a := ink(ui,true) if visual else null; var b := ink(ui,false) if visual else null
	var actor: Image = ui.stage.views[1].view.get_texture().get_image() if a != null else null
	var other: String = ui.session.export_offline_code((ui.active+1)%10).code
	button_input(p.layer.get_node("presetbt%d" % cell)); await settle()
	if family == 40:
		if not check(p.picker.surface != null and p.picker.surface.symbol == 26618 and before == fields(ui),"Information precedes application"): return
		button_input(p.picker.surface.buttons.usepresetbt); await settle()
	if not check(p.picker.window == null and p.picker.surface == null,"A catalog choice needs no offline code"): return
	var after := fields(ui)
	for i in 445:
		var writes: bool = i != 20 and (i < 279 or p.color_policy != 2)
		match p.preset_mask:
			"hair": writes = i in range(22,27) or i in range(204,216) or (p.color_policy == 1 and i in range(281,298))
			"clothes": writes = i in range(43,67) or i in range(192,202) or (p.color_policy == 1 and i in range(346,412))
			"colors": writes = i >= 281 and p.color_policy != 2
		if not check(after[i] == (expected[i] if writes else before[i]),"Mask %s, family %d position %d, field %d" % [p.preset_mask,family,num,i]): return
	check(other == ui.session.export_offline_code((ui.active+1)%10).code,"Neighbor slot unchanged")
	if a != null:
		var next: Image = ui.stage.views[1].view.get_texture().get_image()
		check(next.get_used_rect().has_area() and next.get_data() != actor.get_data(),"The actor layer itself changed, independently of the background")
		diff(a,ink(ui,true),context,"actor on stage",24)
		diff(b,ink(ui,false),context,"25831 portrait",24)
	if visual: capture_frame(context+"-preset-%d-%d" % [family,num])


func exercise() -> void:
	var real := not external_bundle.is_empty()
	var h := new_home(); current_scene = h
	if not real:
		manifest.modules.presets = {"index":"initial.json"}; json("bundle.json",manifest)
		h.select_folder(folder,false); h.open_editor(EDITOR,0,"",2); await scene_changed; await settle()
		var old = current_scene; var before := fields(old)
		button_input(old.panel_controls.layer.get_node("presetbt2")); await settle()
		check(is_instance_valid(old.panel_controls.picker.window) and old.panel_controls.picker.box.get_child(0).text == "This preset is unavailable. Paste a character code to use your own." and fields(old) == before,"Old v1 keeps the slot and offers the character code alternative")
		old.panel_controls.picker.close(); old.free(); await settle()
		manifest.modules.presets.catalog = "catalog.json"; json("bundle.json",manifest)
		var invalid: Array = clubs.duplicate(true)
		invalid.back().entries.back().code += "!"
		json("catalog.json",{"schema_version":1,"source_swf_sha256":HASH,"clubs":invalid})
		var candidate := Bundle.new(); candidate.folder = folder; candidate.source_hash = HASH
		check(not candidate.read_initial_slots(manifest.modules.presets) and not candidate.error.is_empty() and candidate.initial_slots.is_empty() and candidate.preset_clubs.is_empty(),"A malformed last preset never installs a partial module")
		json("catalog.json",{"schema_version":1,"source_swf_sha256":HASH,"clubs":clubs})
		h = new_home(); current_scene = h
	h.select_folder(external_bundle if real else folder,false)
	if not check(h.bundle.preset_clubs.size() == 40,"Catalog rejected: "+h.get_node("%BundleStatus").text): h.free(); return
	if real: verify_records(h.bundle)
	h.select_slot(4); h.open_editor(EDITOR,0,"",2); await scene_changed; await settle()
	var ui = current_scene; ui.pause_animation(true)
	var p = ui.panel_controls
	for extent in ([Vector2i(1180,760),Vector2i(1280,720)] if real else [Vector2i(1180,760)]):
		root.size = extent
		for lang: String in (["en","es"] if real else ["en"]):
			root.get_node("I18n").apply(lang); await settle()
			var context := "%dx%d-%s" % [extent.x,extent.y,lang]
			if p.preset_family != 1:
				button_input(p.layer.get_node("presetclubbt")); await settle(); button_input(p.picker.surface.buttons.clubbt1); await settle()
			await pick(ui,2,context,real)
			button_input(p.layer.get_node("presetrightbt")); await settle()
			await pick(ui,3,context,real)
			if failures: ui.free(); await settle(); return
			if real:
				button_input(p.layer.get_node("presetclubbt")); await settle(); button_input(p.picker.surface.buttons.clubbt2); await settle()
				await pick(ui,2,context)
				ui.panel_go(108); await settle()
				check(label(ui,"namex.textx") == fields(ui)[0],"108 reads applied preset")
				ui.panel_go(11); await settle()
				var chip: Button = p.layer.get_node("rearhaircolorbt1")
				check(chip.get_child_count() == 0,"No native swatch over the artwork")
				if DisplayServer.get_name() != "headless": check(root.get_texture().get_image().get_pixelv(Vector2i(chip.get_global_rect().get_center())).to_html(false) == Color(fields(ui)[281]).to_html(false),"Visible authored color square")
				ui.panel_go(2); await settle()
				if failures: ui.free(); await settle(); return
	if real:
		var saved := fields(ui)
		for row in [["clothesonlybt",3],["haironlybt",5],["coloronlybt",7],["coloronlybt",8]]:
			button_input(p.layer.get_node(row[0])); await settle(); await pick(ui,row[1],"mask",false)
			if row[0] == "clothesonlybt":
				button_input(ui.plane.buttons.undobt); await settle(); check(fields(ui) == saved,"Undo restores pre-selection fields")
		button_input(p.layer.get_node("presetclubbt")); await settle(); button_input(p.picker.surface.buttons.clubbt40); await settle()
		var before_info := fields(ui)
		button_input(p.layer.get_node("presetbt1")); await settle()
		button_input(p.picker.surface.buttons.closebt); await settle()
		check(fields(ui) == before_info,"Closing the club 40 sheet does not apply a preset")
		await pick(ui,2,"info",false)
		button_input(p.layer.get_node("presetrightbt")); await settle()
		for page in 6: button_input(p.layer.get_node("presetrightbt")); await settle()
		var original := fields(ui)
		button_input(p.layer.get_node("presetbt7")); await settle()
		check(fields(ui) == original and not ui.plane.status.text.is_empty() and not ui.plane.status.visible and p.picker.window == null,"Unverified position gives a diagnostic, not a fabricated record or popup")
	check(preload("res://tests/plane_tooltips.gd").check_visible(ui),"No native tooltips on the SWF plane")
	var refs := [weakref(ui),weakref(ui.session),weakref(ui.bundle)]; ui.free(); await settle()
	# A click flash can legitimately use the bundle for ten 24 Hz frames after its button is gone.
	await create_timer(0.6).timeout
	await settle()
	for i in refs.size(): check(refs[i].get_ref() == null,"Not released after click effect: "+["panel","session","catalog"][i])
