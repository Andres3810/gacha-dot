extends "res://tests/customizer_plane_gdext.gd"

const Inline = preload("res://common/inline_field.gd")
var observations := {}
var captures := ""


func inspect_node(node: Node, ui, page: String) -> void:
	preload("res://tests/plane_tooltips.gd").inspect_node(node,ui,page,observations)


func fixture() -> bool:
	var args := OS.get_cmdline_user_args()
	if not check(args.has("--external-bundle") and args.find("--external-bundle")+1 < args.size(),"An external 28001 bundle is required"): return false
	if args.has("--capture-dir"):
		captures = args[args.find("--capture-dir")+1].replace("\\","/").simplify_path()
		var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
		return check(not app.is_empty() and captures.begins_with(app+"/") and DirAccess.dir_exists_absolute(captures) and DisplayServer.get_name() != "headless","Private OpenGL capture folder required")
	return true


func exercise() -> void:
	var args := OS.get_cmdline_user_args()
	var home := new_home(); current_scene = home
	home.select_folder(args[args.find("--external-bundle")+1],false)
	if not check(home.stage.nominal,"Audited bundle required"): home.free(); return
	home.open_editor(EDITOR,0,"",6); await scene_changed
	var ui = current_scene; ui.pause_animation(true)
	for extent in ([Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)] if not captures.is_empty() else [root.size]):
		root.size = extent
		for lang in (["en","es"] if not captures.is_empty() else ["en"]):
			root.get_node("I18n").apply(lang); await settle()
			for frame: int in ui.panel_controls.Table.SECTIONS:
				if frame == 1: continue
				ui.panel_go(frame); await process_frame
				inspect_node(ui,ui,str(frame))
				if not captures.is_empty():
					await RenderingServer.frame_post_draw
					check(root.get_texture().get_image().save_png(captures.path_join("%d-%s-editor-%d.png" % [extent.x,lang,frame])) == OK,"Capture 28001")
	ui.panel_go(2); ui.panel_controls.preset_nav(1); await settle(); inspect_node(ui,ui,"clubs"); ui.panel_controls.picker.close()
	ui.panel_controls.preset(1); await settle(); inspect_node(ui,ui,"random"); ui.panel_controls.picker.close()
	if check(is_instance_valid(ui.modal) and ui.modal.subclip == 26526,"Randomizer uses original surface"): ui.modal.close(); await settle()
	ui.panel_go(11); ui.panel_controls.layer.get_node("rearhairbt").pressed.emit(); await settle(); inspect_node(ui,ui,"gallery"); ui.panel_controls.picker.close()
	ui.panel_go(108)
	ui.panel_controls.edit_text(0); await settle(); inspect_node(ui,ui,"108 inline")
	var field := root.gui_get_focus_owner()
	if check(field is LineEdit and field.get_parent() is Inline,"Inline focus"): field.get_parent().finish(false); await settle()
	for kind in ["sheet","details","import","export"]:
		if check(ui.panel_page(kind),kind):
			await settle(); inspect_node(ui,ui,kind)
			if kind == "import":
				ui.modal.edit_code(); await settle(); inspect_node(ui,ui,"import inline")
				field = root.gui_get_focus_owner(); check(field is TextEdit,"Inline multiline import"); field.get_parent().finish(false)
			ui.modal.close(); await settle()
	for indices in [[],[281]]:
		ui.open_picker(indices); await settle(); inspect_node(ui,ui,"28303" if indices.is_empty() else "28343"); ui.modal.close(); await settle()
	ui.plane_action("slotsbt"); await settle(); inspect_node(ui,ui,"slots")
	if check(is_instance_valid(ui.modal) and ui.modal.role == "slot_exchange","Original slots selector"):
		click_at(ui.modal.art.get_node("slotbt2").get_global_rect().get_center()); await settle()
		if check(ui.active == 1 and is_instance_valid(ui.modal) and ui.modal.is_visible_in_tree(),"Selecting an active slot keeps the artwork open"):
			click_at(ui.modal.art.get_node("closebt").get_global_rect().get_center()); await settle()
			check(not is_instance_valid(ui.modal),"Only Close dismisses the selector")
	for key in observations: print("AUDIT ",observations[key]," ",key)
	check(observations.is_empty(),"Visible native chrome: %d controls/states" % observations.size())
	ui.free(); await settle()
