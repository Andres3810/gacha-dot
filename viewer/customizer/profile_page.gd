extends Control

const Clips = preload("res://common/ui_clips.gd")
const Visuals = preload("res://customizer/item_visuals.gd")
const InlineField = preload("res://common/inline_field.gd")
const Labels = preload("res://customizer/control_labels.gd")
const STAGE := Rect2(0,0,900,500)
const DETAILS := ["colorx", "foodx", "locx", "personalityx", "occupationx"]
const BIO := ["namex","birthdayx.textx","agex.textx","profilex.textx","creatorx"]
signal closed

var ui: Variant
var mode: String
var role: String
var frame: int
var tree: Dictionary
var subclip := 0
var clips := Clips.new()
var art := Control.new()
var draft := ""
var closing := false


func open(editor: Control, page: String) -> bool:
	ui = editor
	mode = page
	role = {"random":"customizer","details":"customizer","pet":"customizer","sheet":"home_profile","export":"code_panel","import":"code_panel"}[page]
	frame = {"random":2,"details":2,"pet":2,"sheet":2,"export":3,"import":5}[page]
	tree = ui.bundle.ui_tree(role)
	size = STAGE.size
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	if ui.bundle.texts == null: return false
	if role == "customizer":
		var holder := Visuals.locate(tree,ui.panel_frame,{"details":"detailsgo","pet":"typetext","random":"randomopen"}[mode])
		if holder.is_empty(): return false
		subclip = holder.id
		var xf: Transform2D = ui.plane.hosts.customizer.get_transform() * holder.xf
		art.position = xf.origin
		art.scale = xf.get_scale()
		tree = tree.duplicate(false)
		tree.root = subclip
	else:
		art.position = Vector2(1207.2,120.05) if mode == "sheet" else Vector2(1213.35,200.1)
	if int(tree.get("frames",{}).get(tree.get("root",0),0)) < frame: return false
	clips.bind(ui.bundle)
	var values := {}
	var overrides := []
	match mode:
		"random": values = scope_values()
		"sheet":
			for i in BIO.size(): values[BIO[i]] = str(ui.panel_controls.value(i))
			for i in DETAILS.size(): values[DETAILS[i]+".textx"] = str(ui.panel_controls.value(i+5))
			values.idx = ""
			for item: Array in [["avatarx.avatars",10],["clubx",11],["titlex",12]]:
				var at := Visuals.locate(tree,frame,item[0])
				var n := int(ui.panel_controls.value(item[1]))
				if not at.is_empty() and n in range(1,int(tree.frames.get(at.id,0))+1): overrides.append({"path":at.path,"frame":n})
		"details":
			for i in DETAILS.size(): values[DETAILS[i]+".textx"] = str(ui.panel_controls.value(i+5))
		"pet": values.typetextx = str(ui.panel_controls.entity().get("nombre",""))
		"export":
			var result: Dictionary = ui.session.export_offline_code(ui.active)
			if not result.ok: message(preload("res://common/player_message.gd").problem(str(result.error),"Could not update this character.")); return false
			draft = result.code
			values.codesnippet = draft
			for i in range(1,8): values["lastexport%d.numx" % i] = ""
		"import": values.importsnippet = ""
	if not paint(values,overrides): return false
	var close_key: String = {"export":"closebt2","import":"closebt3","pet":"cancelbt"}.get(mode,"closebt")
	if not target_member(close_key,"Close",close): return false
	match mode:
		"random":
			for i in 7:
				if not target_member("allrandombt" if i == 0 else "randombt%d" % i,"Random shapes",ui.panel_controls.random_shapes.bind(i)): return false
			for i in 3:
				var scope: Array = ui.panel_controls.random_scope
				var cycle := func(): scope[i] = scope[i] % 4 + 1; paint(scope_values())
				if not target_member("changecolbt%d" % (i+1),"Apply a color by group",cycle): return false
				var select := func(): close(); ui.panel_palette(ui.panel_controls.colors_mask(i,scope[i]))
				if not target_member(["allbasecolorbt","allsubcolorbt","alloutlinecolorbt"][i],"Choose color",select): return false
		"details":
			for i in DETAILS.size():
				var path: String = DETAILS[i]+".textx"
				var r := field_rect(path)
				if not r.has_area(): return false
				target(r,DETAILS[i],Labels.PROFILE[i+5],edit_detail.bind(i))
		"pet":
			var box := field_rect("typetextx")
			if not box.has_area() or not target_member("savebt","Apply",close): return false
			target(box,"PetName","Pet name",edit_pet)
			if not target_member("deletebt","Clear",edit_pet.bind(true)): return false
			edit_pet()
		"import", "export":
			if not code_controls(): return false
	if mode != "pet": art.get_node(close_key).grab_focus()
	get_viewport().gui_focus_changed.connect(keep_focus)
	return true


func keep_focus(control: Control) -> void:
	if not closing and is_visible_in_tree() and control != self and not is_ancestor_of(control): grab_focus()


func scope_values() -> Dictionary:
	var values := {}
	for i in 3: values["coltext%d" % (i+1)] = tr(["Pieces","Also hair","Also skin","Hair and skin"][ui.panel_controls.random_scope[i]-1])
	return values


func paint(values: Dictionary, overrides := []) -> bool:
	return clips.registered_ui(art,role,art.get_transform().affine_inverse()*STAGE,overrides,null,frame,values,{},subclip)


func field_rect(path: String) -> Rect2:
	var at := Visuals.locate(tree,frame,path)
	return ui.bundle.edit_box(at.id,at.xf) if not at.is_empty() else Rect2()


func target(r: Rect2, key: String, caption: String, fn: Callable) -> Button:
	var b := Button.new()
	b.name = key
	b.position = r.position
	b.clip_text = true
	b.accessibility_name = tr(caption)
	Clips.hitbox(b)
	b.size = r.size
	b.pressed.connect(fn)
	art.add_child(b)
	return b


func target_member(key: String, caption: String, fn: Callable) -> bool:
	var p := Visuals.Geometry.named(tree,tree.root,frame,key)
	if p.is_empty(): return false
	var rect: Rect2 = ui.bundle.hit_rect(tree,p)
	if not rect.has_area(): return false
	target(rect,key,caption,fn)
	return true


func edit_detail(i: int) -> void:
	var path: String = DETAILS[i]+".textx"
	var at := Visuals.locate(tree,frame,path)
	InlineField.begin_leaf(art,field_rect(path),str(ui.panel_controls.value(i+5)),false,InlineField.presented(clips.views[art],at),func(ok: bool, text: String):
		if ok and ui.commit_profile_text(i+5,text):
			var values := {}
			for j in DETAILS.size(): values[DETAILS[j]+".textx"] = str(ui.panel_controls.value(j+5))
			paint(values)
			return true
		return not ok,ui.capture_slot_draft.bind(ui.active,i+5))


func edit_pet(clear := false) -> void:
	var path := "typetextx"
	var at := Visuals.locate(tree,frame,path)
	var value := str(ui.panel_controls.entity().get("nombre",""))
	var field := InlineField.begin_leaf(art,field_rect(path),value,false,InlineField.presented(clips.views[art],at),func(ok: bool, text: String):
		if ok:
			ui.panel_controls.set_entity_text(text)
			paint({path:text}),ui.capture_pet_name.bind(ui.panel_controls.selected_pet))
	if clear and field != null: field.input.text = ""


func edit_code() -> void:
	var path := "importsnippet"
	var at := Visuals.locate(tree,frame,path)
	InlineField.begin_leaf(art,field_rect(path),draft,true,InlineField.presented(clips.views[art],at),func(ok: bool, text: String):
		if ok:
			draft = text
			paint({path:draft}))


func code_controls() -> bool:
	var exporting := mode == "export"
	var path := "codesnippet" if exporting else "importsnippet"
	var box := field_rect(path)
	if not box.has_area(): return false
	if exporting:
		if not target_member("copyallbt","Copy",func(): DisplayServer.clipboard_set(draft)): return false
		art.get_node("copyallbt").disabled = not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
		return target_member("exportbt","Export",func(): message(tr("Online export is unavailable. Use the offline code below.")))
	target(box,path,"Offline code",edit_code)
	if not target_member("importbt","Import",func():
		ui.get_node("%ImportText").text = draft
		if ui.import_code(): close()
		else:
			var status := Visuals.locate(tree,frame,"showexport")
			if not status.is_empty(): paint({path:draft},[{"path":status.path,"frame":2}])
			message(ui.get_node("%SaveStatus").text)): return false
	if not target_member("backbt","Back",close): return false
	return true


func message(text: String) -> void:
	ui.panel_feedback(text)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if closing: return
	closing = true
	hide()
	queue_free()
	closed.emit()


func _exit_tree() -> void:
	clips.clear()
