extends "res://common/media_page.gd"

const PER_PAGE := 4
var mods: Node
var rows := []
var art_mode := false
var marker := ""


func open(bundle: Clips.Bundle, authored: bool) -> void:
	name = "ModsPage"; size = AREA.size; clip_contents = true; mouse_filter = MOUSE_FILTER_STOP
	art_mode = authored
	font = bundle.fonts.fonts.get("label") if bundle.fonts else null
	if not font: font = ThemeDB.fallback_font
	if bundle.modules.has("screens"):
		plate = bundle.scene_leaf("screens",bundle.audited_tree("screens","options_header_plate",Clips.Bundle.SCREENS),28770)
		backdrop = bundle.scene_leaf("screens",bundle.audited_tree("screens","options_beats",Clips.Bundle.SCREENS),28735)
	mods = Clips.Bundle.mod_manager()
	if mods:
		message = "" if mods.issue.is_empty() else PlayerMessage.problem(mods.issue,"Could not open your mods.")
		mods.catalog_changed.connect(refresh)
	refresh(); buttons.Back.grab_focus()


func identity(item: Dictionary) -> String:
	return str(item.get("folder",item.id))


func current() -> int:
	return rows.find_custom(func(item: Dictionary): return identity(item) == marker)


func state_label(item: Dictionary) -> String:
	if not str(item.error).is_empty(): return tr("Error")
	return "OK · " + tr("Active" if item.active else "Inactive")


func details(item: Dictionary) -> String:
	return "%s  ·  %s  ·  %s  ·  %s" % [item.author if not str(item.author).is_empty() else "—",item.version if not str(item.version).is_empty() else "—",tr("%d items") % int(item.count),state_label(item)]


func refresh() -> void:
	entries.clear(); rows = mods.rows() if mods else []
	page = clampi(page,0,maxi(0,ceili(float(rows.size())/PER_PAGE)-1))
	var first := page*PER_PAGE; var at := current()
	if at < first or at >= first+PER_PAGE:
		at = first if first < rows.size() else -1; marker = identity(rows[at]) if at >= 0 else ""
	for i in mini(PER_PAGE,rows.size()-first):
		var item: Dictionary = rows[first+i]
		var label := str(item.name) if not str(item.name).is_empty() and not item.id.is_empty() else tr("Unrecognized mod")
		row("Row%d"%i,label,Rect2(65,86+i*62,506,57),select_row.bind(i),first+i == at)
		buttons["Row%d"%i].accessibility_name = label + " · " + details(item)
	var valid := at >= 0 and str(rows[at].error).is_empty()
	var valid_rows := rows.filter(func(item): return str(item.error).is_empty()); var rank := valid_rows.find(rows[at]) if valid else -1
	row("Toggle",tr("Disable mod" if valid and rows[at].active else "Enable mod"),Rect2(595,86,240,48),run.bind("toggle"),false,valid)
	row("Up",tr("Move up"),Rect2(595,144,115,46),run.bind("up"),false,rank>0)
	row("Down",tr("Move down"),Rect2(720,144,115,46),run.bind("down"),false,valid and rank+1<valid_rows.size())
	row("Reload",tr("Reload mods"),Rect2(595,210,240,49),run.bind("reload"),false,mods != null)
	row("Folder",tr("Show in Files" if Media.IOS.enabled else "Open mods folder"),Rect2(595,272,240,49),run.bind("folder"),false,mods != null and (Media.IOS.enabled or OS.has_feature("pc")))
	row("Prev","‹",Rect2(65,339,80,36),turn.bind(-1),false,page>0)
	row("Next","›",Rect2(490,339,81,36),turn.bind(1),false,first+PER_PAGE<rows.size())
	row("Back",tr("Back to Advanced"),Rect2(65,436,330,45),back_requested.emit)
	row("Close",tr("Close"),Rect2(595,436,240,45),close_requested.emit)
	for key: String in buttons:
		var b: Button = buttons[key]; b.visible = entries.has(key)
		if art_mode or not b.visible: continue
		b.flat = false
		for style: String in ["normal","pressed","hover","hover_pressed","disabled","focus"]: b.remove_theme_stylebox_override(style)
		b.text = entries[key][0]
		if key.begins_with("Row"):
			b.text += "\n" + details(rows[first+key.substr(3).to_int()]); b.toggle_mode = true; b.set_pressed_no_signal(entries[key][2])
	queue_redraw()


func select_row(i: int) -> void:
	marker = identity(rows[page*PER_PAGE+i]); message = ""; refresh()


func turn(step: int) -> void:
	page += step; marker = ""; message = ""; refresh()


func run(action: String) -> void:
	var at := current()
	if action == "reload": message = mods.reload_mods()
	elif action == "folder": message = mods.open_folder()
	elif at >= 0:
		var item: Dictionary = rows[at]; var keep := marker
		if action == "toggle": message = mods.set_active(item.id,not item.active)
		else: message = mods.move_mod(item.id,-1 if action == "up" else 1)
		rows = mods.rows(); marker = keep
		if current() >= 0: page = floori(float(current())/PER_PAGE)
	if not message.is_empty(): message = PlayerMessage.problem(message,"Could not update your mods.")
	elif action == "folder" and Media.IOS.enabled:
		message = tr("Files → Gacha Dot → mods: copy each mod folder (mod.json and PNGs), then tap Reload mods.")
	refresh()


func _draw() -> void:
	if not font: return
	draw_rect(AREA,Color("171c35"))
	if backdrop: draw_texture_rect(backdrop,AREA,false,Color("9099be"))
	var heading := Rect2(65,14,770,54)
	if plate: draw_texture_rect(plate,heading,false)
	text(tr("Advanced")+"  /  "+tr("Mods"),heading,31)
	if rows.is_empty(): text(tr("No mods found."),Rect2(65,160,506,80),23)
	if art_mode:
		for key: String in entries:
			var e: Array = entries[key]; var box: Rect2 = e[1]
			var color := Color("a9efef") if e[2] else Color.WHITE
			if not e[3]: color = Color("959ab1")
			if plate: draw_texture_rect(plate,box,false,color)
			else: draw_rect(box,Color("394765"))
			if buttons[key].has_focus(): draw_rect(box.grow(-2),Color("b7e2ef"),false,1.5)
			if key.begins_with("Row"):
				text(("•  " if e[2] else "")+str(e[0]),Rect2(box.position,Vector2(box.size.x,32)),22,color)
				text(details(rows[page*PER_PAGE+key.substr(3).to_int()]),Rect2(box.position+Vector2(0,31),Vector2(box.size.x,21)),15,color)
			else: text(e[0],box,20,color)
	text("%d / %d"%[page+1,maxi(1,ceili(float(rows.size())/PER_PAGE))],Rect2(145,339,345,36),20)
	var at := current(); var diagnostic := message
	if diagnostic.is_empty() and at >= 0 and not str(rows[at].error).is_empty(): diagnostic = PlayerMessage.problem(rows[at].error,"This mod could not be loaded.")
	if not diagnostic.is_empty():
		if caption_drawn.has_connections(): caption_drawn.emit(tr(diagnostic))
		draw_multiline_string(font,Vector2(70,395),tr(diagnostic),HORIZONTAL_ALIGNMENT_LEFT,765,16,2,Color("ffdda5"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and mods and is_inside_tree(): refresh.call_deferred()
