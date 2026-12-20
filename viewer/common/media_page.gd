extends Control

const Clips = preload("res://common/ui_clips.gd")
const Media = preload("res://common/custom_media.gd")
const Preferences = preload("res://common/i18n.gd")
const PlayerMessage = preload("res://common/player_message.gd")
signal back_requested
signal close_requested
signal mods_requested
signal caption_drawn(value: String)
signal background_selected(id: String)
const AREA := Rect2(0,0,900,500)
var media: Media
@onready var preferences: Preferences = get_node("/root/I18n")
var library := false
var scope := "global"
var selected := ""
var page := 0
var message := ""
var entries := {}
var plate: Texture2D
var backdrop: Texture2D
var font: Font
var buttons := {}
var pending := false
var importing := false
var imports := PackedStringArray()
var import_page := 0
var chosen := ""
var chosen_hash := ""


func setup(source: Clips.Bundle, service: Media, images: bool, active := "") -> void:
	media = service; library = images; selected = active
	size = AREA.size; clip_contents = true; mouse_filter = MOUSE_FILTER_STOP
	font = source.fonts.fonts.get("label") if source.fonts else null
	if not font: font = ThemeDB.fallback_font
	if source.modules.has("screens"):
		var header := source.audited_tree("screens","options_header_plate",Clips.Bundle.SCREENS)
		plate = source.scene_leaf("screens",header,28770)
		var beats := source.audited_tree("screens","options_beats",Clips.Bundle.SCREENS)
		backdrop = source.scene_leaf("screens",beats,28735)
	if not selected.is_empty(): page = maxi(0,floori(media.backgrounds.keys().find(selected)/4.0))
	message = "" if media.issue.is_empty() else PlayerMessage.problem(media.issue,"Could not open your media library.")
	if not library: service.music_changed.connect(queue_redraw)
	refresh()
	buttons.Back.grab_focus()


func row(key: String, label: String, box: Rect2, action: Callable, active := false, enabled := true) -> void:
	entries[key] = [label,box,active,enabled]
	var b: Button = buttons.get(key)
	if not b:
		b = Button.new(); b.name = key; Clips.hitbox(b); add_child(b); buttons[key] = b
		b.focus_entered.connect(queue_redraw); b.focus_exited.connect(queue_redraw)
		b.pressed.connect(func(): if not pending: action.call())
	b.accessibility_name = label; b.position = box.position; b.size = box.size; b.disabled = not enabled; b.show()


func refresh() -> void:
	entries.clear()
	if importing:
		for i in mini(4,imports.size()-import_page*4):
			var file := imports[import_page*4+i]
			row("Staged%d"%i,file,Rect2(110,142+i*52,415,45),select_import.bind(i),file == chosen)
		row("Refresh",tr("Refresh"),Rect2(548,142,240,45),list_imports)
		row("Import",tr("Import"),Rect2(548,205,240,45),confirm_import,false,not chosen_hash.is_empty())
		row("Cancel",tr("Cancel"),Rect2(548,268,240,45),cancel_import)
		row("Earlier","<",Rect2(110,354,75,38),turn_import.bind(-1),false,import_page>0)
		row("Later",">",Rect2(450,354,75,38),turn_import.bind(1),false,(import_page+1)*4<imports.size())
		for key: String in buttons: buttons[key].visible = entries.has(key)
		queue_redraw()
		return
	if library:
		var ids := media.backgrounds.keys()
		page = clampi(page,0,maxi(0,ceili(ids.size()/4.0)-1))
		for i in 4:
			var n := page*4+i
			if n >= ids.size(): break
			var id: String = ids[n]
			row("Image%d"%i,media.backgrounds[id],Rect2(110,138+i*52,375,45),select_index.bind(i),id==selected)
		row("Prev","<",Rect2(110,354,75,37),turn.bind(-1),false,page>0)
		row("Next",">",Rect2(410,354,75,37),turn.bind(1),false,(page+1)*4<ids.size())
		row("Remove",tr("Delete background"),Rect2(520,202,269,48),remove,false,media.backgrounds.has(selected))
		row("Original",tr("Game background"),Rect2(520,265,269,48),normal_bg)
	else:
		var i := 0
		for key: String in Media.CONTEXTS:
			row(key,tr(Media.CONTEXTS[key]),Rect2(110,132+i*42,299,37),choose_scope.bind(key),scope==key); i+=1
		row("Original",tr("Restore original"),Rect2(448,254,343,43),reset.bind(false),false,media.tracks.has(scope))
		row("All",tr("Restore all music"),Rect2(448,313,343,43),reset.bind(true),false,not media.tracks.is_empty())
		row("Mods",tr("Mods"),Rect2(678,78,115,43),mods_requested.emit)
		row("Sandbox",tr("Sandbox Mode") + ": " + tr("On" if preferences.sandbox_mode else "Off"),Rect2(110,78,245,43),toggle_sandbox,preferences.sandbox_mode)
		buttons.Sandbox.toggle_mode = true
		buttons.Sandbox.set_pressed_no_signal(preferences.sandbox_mode)
		row("Animator",tr("OC Animator (Beta)") + ": " + tr("On" if preferences.animator_enabled else "Off"),Rect2(365,78,302,43),toggle_animator,preferences.animator_enabled)
		buttons.Animator.toggle_mode = true
		buttons.Animator.set_pressed_no_signal(preferences.animator_enabled)
	row("Choose",tr("Import from Files" if Media.IOS.enabled else "Choose file"),Rect2(520 if library else 448,139 if library else 195,269 if library else 343,46),choose)
	row("Back",tr("Game backgrounds" if library else "Back to Options"),Rect2(109,433,315,45),func(): back_requested.emit())
	row("Close",tr("Close"),Rect2(520,433,270,45),func(): close_requested.emit())
	for key: String in buttons:
		if not entries.has(key): buttons[key].hide()
	queue_redraw()


func toggle_sandbox() -> void:
	message = "" if preferences.choose_sandbox(not preferences.sandbox_mode) else PlayerMessage.problem(preferences.preference_issue,"Could not save settings.")
	refresh()


func toggle_animator() -> void:
	message = "" if preferences.choose_animator(not preferences.animator_enabled) else PlayerMessage.problem(preferences.preference_issue,"Could not save settings.")
	refresh()


func choose_scope(key: String) -> void:
	scope = key; message = ""; refresh()


func select_index(index: int) -> void:
	var id: String = media.backgrounds.keys()[page*4+index]; message = ""
	var ready := Media.bg_texture(id) if Media.IOS.enabled else null
	if not Media.IOS.enabled or ready: selected = id
	if ready or (not Media.IOS.enabled and FileAccess.file_exists(Media.BG_DIR+selected)): background_selected.emit(selected)
	else: message = tr("Background file not found.")
	refresh()


func turn(step: int) -> void: page += step; refresh()


func normal_bg() -> void:
	selected = ""; background_selected.emit(""); back_requested.emit()


func remove() -> void:
	message = media.remove_bg(selected)
	if not message.is_empty(): message = PlayerMessage.problem(message,"Could not save changes.")
	if message.is_empty(): selected = ""; background_selected.emit("")
	refresh()


func reset(all: bool) -> void:
	message = media.reset_music("all" if all else scope)
	if not message.is_empty(): message = PlayerMessage.problem(message,"Could not save changes.")
	refresh()


func list_imports() -> void:
	imports.clear(); chosen = ""; chosen_hash = ""; import_page = 0; message = ""
	var dir := DirAccess.open(Media.Files.IMPORTS) if Media.Files.ensure(Media.Files.IMPORTS) else null
	if not dir: message = tr("Cannot open Imports in Files.")
	else:
		for file in dir.get_files():
			if not file.begins_with(".") and file.get_extension().to_lower() in (Media.IMAGES if library else Media.AUDIO) and Media.Files.safe(Media.Files.IMPORTS.path_join(file)):
				imports.append(file)
		if imports.is_empty(): message = tr("No files found.")
	refresh()


func turn_import(step: int) -> void:
	import_page += step; chosen = ""; chosen_hash = ""; message = ""; refresh()


func select_import(index: int) -> void:
	chosen = imports[import_page*4+index]
	chosen_hash = Media.Files.revision(Media.Files.IMPORTS.path_join(chosen),Media.IMAGE_LIMIT if library else Media.AUDIO_LIMIT)
	if chosen_hash.length() != 64: chosen_hash = ""
	message = tr("File is empty, inaccessible or too large.") if chosen_hash.is_empty() else ""
	refresh()


func confirm_import() -> void:
	if not importing or chosen_hash.is_empty(): return
	file_chosen(true,PackedStringArray([Media.Files.IMPORTS.path_join(chosen)]),0)


func cancel_import() -> void:
	file_chosen(false,PackedStringArray(),0)


func choose() -> void:
	if Media.IOS.enabled:
		importing = true; list_imports(); buttons.Refresh.grab_focus(); return
	pending = true
	message = Media.pick(library,file_chosen)
	if not message.is_empty(): pending = false; message = PlayerMessage.problem(message,"Could not open the file picker.")
	queue_redraw()


func file_chosen(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	pending = false
	var expected := ""
	if Media.IOS.enabled:
		if not importing: return
		if ok and (chosen_hash.is_empty() or paths.size() != 1 or paths[0] != Media.Files.IMPORTS.path_join(chosen)): return
		expected = chosen_hash
		importing = false; imports.clear(); chosen = ""; chosen_hash = ""; message = ""
		refresh(); buttons.Choose.grab_focus()
	if not ok or paths.is_empty() or not is_visible_in_tree(): return
	var result := media.import_file(paths[0],"" if library else scope,expected)
	message = result.get("error","")
	if not message.is_empty(): message = PlayerMessage.problem(message,"Could not import this file.")
	if library and message.is_empty():
		var ready := Media.bg_texture(result.id) if Media.IOS.enabled else null
		if Media.IOS.enabled and not ready: message = tr("Could not open this background.")
		else:
			selected = result.id; page = floori(media.backgrounds.keys().find(selected)/4.0); background_selected.emit(selected)
	refresh()


func text(value: String, box: Rect2, px: int, color := Color.WHITE) -> void:
	if caption_drawn.has_connections(): caption_drawn.emit(value)
	var line := TextLine.new(); line.add_string(value,font,px); line.width = box.size.x-12
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; line.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var origin := Vector2(box.position.x+6,box.get_center().y-line.get_size().y/2)
	line.draw_outline(get_canvas_item(),origin,3,Color("10142c")); line.draw(get_canvas_item(),origin,color)


func _draw() -> void:
	if not font: return
	draw_rect(AREA,Color("171c35"))
	if backdrop: draw_texture_rect(backdrop,AREA,false,Color("9099be"))
	var heading := Rect2(88,17,724,58)
	if plate: draw_texture_rect(plate,heading,false)
	if importing:
		text(tr("Import from Files"),heading,31)
		text(tr("Copy to Files → Gacha Dot → Imports, then tap Refresh."),Rect2(68,78,764,34),21)
		text("PNG / JPG / JPEG / WebP · 16 MiB" if library else "MP3 / OGG · 32 MiB · "+tr(Media.CONTEXTS[scope]),Rect2(68,109,764,28),18)
		text("%d / %d"%[import_page+1,maxi(1,ceili(imports.size()/4.0))],Rect2(185,354,265,37),20)
	else: text(tr("Custom BG") if library else tr("Options")+"  /  "+tr("Advanced"),heading,31)
	if library and not importing:
		text(tr("Local backgrounds"),Rect2(108,82,680,44),28)
		if media.backgrounds.is_empty(): text(tr("No imported backgrounds"),Rect2(110,172,375,54),21)
		text("%d / %d"%[page+1,maxi(1,ceili(media.backgrounds.size()/4.0))],Rect2(185,354,225,37),20)
	elif not importing:
		var track: Dictionary = media.tracks.get(scope,{})
		text(str(track.name) if not track.is_empty() and Media.managed(str(track.id),false) else tr("Original music"),Rect2(446,136,345,48),22)
	for key: String in entries:
		var e: Array = entries[key]; var box: Rect2 = e[1]
		var color := Color("a9efef") if e[2] else Color.WHITE
		if not e[3]: color = Color("959ab1")
		if plate: draw_texture_rect(plate,box,false,color)
		else: draw_rect(box,Color("394765"))
		if buttons[key].has_focus(): draw_rect(box.grow(-2),Color("b7e2ef"),false,1.5)
		text(("•  " if e[2] else "")+str(e[0]),box,21,color)
	var hint := tr("Sandbox progress is not saved.") if not importing and not library and preferences.sandbox_mode else ""
	text(hint if message.is_empty() else message,Rect2(65,386,770,42),19,Color("ffdda5"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and media and is_inside_tree(): refresh.call_deferred()
