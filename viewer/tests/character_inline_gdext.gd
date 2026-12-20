extends "res://tests/customizer_plane_gdext.gd"

const Visuals = preload("res://customizer/item_visuals.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
var external := ""
var captures := ""


func fixture() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--external-bundle" in args:
		external = args[args.find("--external-bundle")+1]
		if "--capture-dir" in args:
			captures = args[args.find("--capture-dir")+1].replace("\\","/").simplify_path()
			var profile := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
			return check(not profile.is_empty() and captures.begins_with(profile+"/") and DirAccess.dir_exists_absolute(captures),"Private capture directory required")
		return true
	if not super(): return false
	var path: String = manifest.modules.ui.timelines.customizer
	var doc := Bundle.DrawData.new().read_object(folder.path_join(path))
	var ps: Array = doc.timelines[0].frames[107].placements
	ps.append_array([put(48,1507,"namex",-280,-70,1.15),put(120,24589,"namebt",-280,-70,1.3)])
	doc.timelines.append(Fixture.timeline(1507,[[put(1,702,"textx",-10,-8,0.8)]]))
	return json(path,doc)


func key(code: Key, unicode := 0) -> void:
	for pressed in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.unicode = unicode
		e.pressed = pressed
		root.push_input(e,true)


func type_text(text: String) -> void:
	for ch in text: key(ch.to_upper().unicode_at(0) as Key,ch.unicode_at(0))


func check_live(ui, path: String, value: String) -> void:
	var at := Visuals.locate(ui.panel_controls.tree,ui.panel_frame,path)
	for node in ui.skin.views[ui.plane.hosts.customizer].sprites:
		if node is TextLeaf and node.row.id == at.id and Bundle.placement_matrix(node.command).is_equal_approx(at.xf):
			check(node.layout.get_child_count() == 1 and node.layout.get_child(0).text == value,"Literal value in painted SWF text")
			return
	check(false,"No text at authored placement")


func open_field(ui) -> Control:
	var at := Visuals.locate(ui.panel_controls.tree,108,"namex.textx")
	var b: Array = ui.bundle.texts.entries[at.id].bounds
	var local: Rect2 = at.xf * Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
	var expected: Rect2 = ui.plane.hosts.customizer.get_global_transform_with_canvas()*local
	click_at(expected.get_center())
	var field := root.gui_get_focus_owner() as LineEdit
	if not check(field != null and field.get_window() == root and ui.panel_controls.layer.is_ancestor_of(field),"Click on the text starts an inline LineEdit, not a Window"): return null
	check(expected.is_equal_approx(field.get_global_rect()),"Exact transformed text bounds: %s vs %s" % [expected,field.get_global_rect()])
	return field


func exercise() -> void:
	var home := new_home(); current_scene = home
	home.select_folder(folder if external.is_empty() else external,false)
	home.open_editor(EDITOR,0,"",108); await scene_changed
	var ui = current_scene
	if external.is_empty():
		ui.bundle.texts = Bundle.TextBank.new()
		ui.bundle.texts.entries[702] = {"tag":"DefineEditText","id":702,"bounds":[-35,-2,85,26],"font_height":16,"font_id":null,"color":[255,255,255,255],"initial_text":null,"html":false,"word_wrap":false,"multiline":false,"align":"left","indent":0,"left_margin":0,"right_margin":0,"leading":0}
	elif not check(ui.bundle.source_hash == Bundle.FontBank.SOURCE and ui.bundle.texts != null,"Audited source and text module"): ui.free(); return
	ui.pause_animation(true)
	ui.panel_redraw(); await settle()
	var marker := ""
	for extent: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
		root.size = extent
		for lang: String in ["en","es"]:
			root.get_node("I18n").apply(lang); await settle()
			check(ui.find_children("*","LineEdit",true,false).all(func(n): return not n.is_visible_in_tree()) and ui.find_children("*","TextEdit",true,false).all(func(n): return not n.is_visible_in_tree()),"No permanent inputs on 108")
			if not captures.is_empty() and DisplayServer.get_name() != "headless": check(root.get_texture().get_image().save_png(captures.path_join("rest-108-%dx%d-%s.png" % [extent.x,extent.y,lang])) == OK,"Save private rest view")
			var previous := str(ui.values.displayName)
			var field := open_field(ui)
			if field == null: ui.free(); return
			check(field.get_theme_stylebox("normal") is StyleBoxEmpty and not field.get_parent().backing.visible,"Transparent input replaces, not overlays, the painted literal")
			var ref: WeakRef = weakref(field)
			type_text("Name"); await settle()
			check(field.get("text") == "Name" and ui.values.displayName == previous,"Typing changes only the draft")
			if not captures.is_empty() and DisplayServer.get_name() != "headless": check(root.get_texture().get_image().save_png(captures.path_join("108-%dx%d-%s.png" % [extent.x,extent.y,lang])) == OK,"Save private inline view")
			key(KEY_ESCAPE); await settle()
			check(ref.get_ref() == null and ui.panel_frame == 108 and ui.values.displayName == previous,"Escape cancels just this edit and releases it")
			if open_field(ui) == null: ui.free(); return
			marker = "Name" if lang == "es" else "Slot"
			type_text(marker)
			if lang == "en": key(KEY_ENTER)
			else: click_at(ui.plane.get_global_transform_with_canvas() * Vector2(152,212))
			await settle()
			check(ui.session.get_field(ui.active,0).value == marker,"Commit through a real event to the active slot")
			check_live(ui,"namex.textx",marker)
	if not external.is_empty(): await real_pages(ui,marker)
	var slot := int(ui.active)
	var started := Time.get_ticks_msec()
	var close := ui.panel_controls.layer.get_node("closebt") as Button
	click_at(close.get_global_rect().get_center())
	if not await closed_to_home(started): ui.free(); return
	home = current_scene
	check(home.session.get_field(slot,0).value == marker and home.get_node("%Title").text == marker,"Home shows the edited slot")
	var restored: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	check(home.store.restore(restored).is_empty() and restored.export_save_payload().payload == home.session.export_save_payload().payload,"Persisted on editor close in the isolated store")
	started = Time.get_ticks_msec(); home.free(); await settle()
	var elapsed := Time.get_ticks_msec()-started
	print("QA close Profile Home: ",elapsed," ms"); check(elapsed < 5000,"Final Profile Home release <5 s")


func real_pages(ui, marker: String) -> void:
	var panel = ui.panel_controls
	for item in [["birthdaybt",1,"July"],["agebt",2,"32"]]:
		click_at(ui.plane.hosts.customizer.get_global_transform_with_canvas()*panel.field_box(item[1]).get_center()); await settle()
		check(root.gui_get_focus_owner() is LineEdit,"Inline focus for "+item[0]); type_text(item[2]); key(KEY_ENTER); await settle()
		check(panel.value(item[1]) == item[2],"%s: expected %s, found %s"%[item[0],item[2],panel.value(item[1])])
	click_at(panel.layer.get_node("createbybt").get_global_rect().get_center()); type_text("Author"); key(KEY_ENTER); await settle()
	check(panel.value(4) == "Author" and panel.value(0) == marker,"Two placements of the same text ID remain independent")
	click_at(panel.layer.get_node("profilexbt").get_global_rect().get_center()); await settle()
	if not check(root.gui_get_focus_owner() is TextEdit,"Biography uses a multiline editor"): return
	type_text("First")
	var newline := InputEventKey.new(); newline.keycode = KEY_ENTER; newline.shift_pressed = true; newline.pressed = true
	root.push_input(newline,true); newline.pressed = false; root.push_input(newline,true)
	type_text("Second"); key(KEY_ENTER); await settle()
	check(panel.value(3) == "First\nSecond","Shift+Enter inserts a paragraph; Enter accepts it")
	click_at(panel.layer.get_node("detailsbt").get_global_rect().get_center()); await settle()
	if not check(is_instance_valid(ui.modal) and ui.modal.subclip == 27964,"Additional details use the authored child"): return
	for i in 5:
		click_at(ui.modal.art.get_node(ui.modal.DETAILS[i]).get_global_rect().get_center()); type_text("Sample"); key(KEY_ENTER); await settle()
	check(panel.value(6) == "Sample" and panel.value(0) == marker,"Additional text writes only its own field")
	key(KEY_ESCAPE); await settle()
	click_at(panel.layer.get_node("fprofilebt").get_global_rect().get_center()); await settle()
	if not check(is_instance_valid(ui.modal) and ui.modal.role == "home_profile" and ui.stage.actor_x == 182,"Read-only character sheet is not player identity"): return
	var tokens: PackedStringArray = ui.session.export_offline_code(ui.active).code.split("|")
	for i in 10:
		var path: String = ui.modal.BIO[i] if i < 5 else ui.modal.DETAILS[i-5]+".textx"
		var at := Visuals.locate(ui.modal.tree,2,path)
		var leaf = ui.modal.InlineField.presented(ui.modal.clips.views[ui.modal.art],at)
		check(leaf != null and leaf.command.text_value == panel.value(i) and tokens[i] == panel.value(i),"Query sheet and offline export reflect field %d"%i)
	click_at(ui.modal.art.get_node("closebt").get_global_rect().get_center()); await settle()
	check(ui.stage.actor_x == 154,"Character returns to its editor registration")
	click_at(panel.layer.get_node("exportbt").get_global_rect().get_center()); await settle()
	var raw: String = ui.session.export_offline_code(ui.active).code
	if not check(ui.modal != null and ui.modal.draft == raw and export_text(ui.modal) == raw,"Integrated export uses the existing codec"): return
	check(ui.modal.find_children("*","TextEdit",true,false).is_empty(),"Export is a painted readout without a native editor")
	key(KEY_ESCAPE); await settle()
	click_at(panel.layer.get_node("importbt").get_global_rect().get_center()); await settle()
	var receiver: Control = ui.modal.art.get_node("importsnippet")
	click_at(receiver.get_global_rect().get_center()); type_text("not applied"); key(KEY_ENTER); await settle()
	check(ui.modal.draft == "not applied" and ui.session.export_offline_code(ui.active).code == raw,"Accepting import text never imports the draft")
	click_at(receiver.get_global_rect().get_center()); type_text("discard"); key(KEY_ESCAPE); await settle()
	check(ui.modal.draft == "not applied","Escape restores only the import draft")
	click_at(receiver.get_global_rect().get_center()); type_text("invalid")
	click_at(ui.modal.art.get_node("importbt").get_global_rect().get_center()); await settle()
	check(is_instance_valid(ui.modal) and ui.session.export_offline_code(ui.active).code == raw,"Rejected import leaves slot intact")
	click_at(receiver.get_global_rect().get_center()); (root.gui_get_focus_owner() as TextEdit).text = raw
	click_at(ui.modal.art.get_node("importbt").get_global_rect().get_center()); await settle()
	check(ui.modal == null and ui.session.export_offline_code(ui.active).code == raw,"Successful inline import round trips")
	ui.panel_go(94); await settle()
	click_at(panel.layer.get_node("studiopet2").get_global_rect().get_center()); await settle()
	click_at(panel.layer.get_node("petnamebt").get_global_rect().get_center()); await settle()
	if not check(is_instance_valid(ui.modal) and ui.modal.subclip == 27847 and root.gui_get_focus_owner() is LineEdit,"Pet name uses the authored input surface"): return
	type_text("Pet"); key(KEY_ENTER); await settle()
	click_at(ui.modal.art.get_node("deletebt").get_global_rect().get_center()); await settle()
	key(KEY_ESCAPE); await settle()
	check(panel.entity().nombre == "Pet" and ui.values.displayName == marker,"Cancelling clear preserves the pet name; character is independent")
	click_at(ui.modal.art.get_node("cancelbt").get_global_rect().get_center()); await settle()
	ui.panel_go(108); await settle()


func export_text(page) -> String:
	var at := Visuals.locate(page.tree,page.frame,"codesnippet")
	var sprite = page.InlineField.presented(page.clips.views[page.art],at)
	return sprite.command.get("text_value","") if sprite != null else ""
