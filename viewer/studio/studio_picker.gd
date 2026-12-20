extends "res://common/stage_picker.gd"

const BG := {240:"id",241:"x",242:"y",243:"step_x",244:"step_y",245:"intensity",246:"foreground",
	247:"foreground_intensity",440:"tint",441:"base1",442:"base2",443:"foreground_tint"}
const NARRATOR := {436:"name_color",437:"message_color",438:"name_bg",439:"message_bg"}
const MediaPage = preload("res://common/media_page.gd")
signal failed(reason: String)
var studio: RefCounted
var narrator_palette := false
var actor_slot := 0
var library_page: MediaPage
var access: Button


func set_mode(frame: int, reset_page: bool) -> void:
	super(frame,reset_page)
	if closing or frame != 2: return
	access = Button.new(); access.name = "CustomBG"; UIClips.hitbox(access)
	access.position = Vector2(6,12)-targets.position; access.size = Vector2(130,48)
	access.accessibility_name = tr("Custom BG"); targets.add_child(access); buttons.CustomBG = access
	var plate: Texture2D
	if bundle.modules.has("screens"): plate = bundle.scene_leaf("screens",bundle.audited_tree("screens","options_header_plate",Bundle.SCREENS),28770)
	var font: Font = bundle.fonts.fonts.get("label") if bundle.fonts else ThemeDB.fallback_font
	access.draw.connect(func():
		if plate: access.draw_texture_rect(plate,Rect2(Vector2.ZERO,access.size),false)
		access.draw_string(font,Vector2(2,30),tr("Custom BG"),HORIZONTAL_ALIGNMENT_CENTER,126,19))
	access.pressed.connect(open_library)


func open_library() -> void:
	if library_page: return
	art.hide(); targets.hide(); notice.hide()
	library_page = MediaPage.new(); add_child(library_page)
	library_page.background_selected.connect(func(id: String):
		var err: String = studio.set_custom_bg(id) if id != "" else studio.set_background({"id":1})
		if err.is_empty(): changed.emit()
		else: library_page.message = err)
	library_page.back_requested.connect(back); library_page.close_requested.connect(close)
	library_page.setup(bundle,get_node("/root/ViewerAudio").media,true,studio.custom_bg)


func back() -> void:
	if library_page:
		library_page.hide(); library_page.queue_free(); library_page = null
		art.show(); targets.show(); refresh_background(); access.grab_focus()
	else: super()


func _input(event: InputEvent) -> void:
	if library_page:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled(); back()
	else: super(event)


func scene_id() -> int:
	return studio.background.id if bg_frame == 2 else maxi(1,studio.background.foreground)


func choose_scene(n: int) -> void:
	var id := (bg_page-1)*page_size()+n
	if scene_available(id) and write_fields([240 if bg_frame == 2 else 246],id):
		refresh_background()
		changed.emit()


func value(i: int) -> Variant:
	if i in BG: return studio.background[BG[i]]
	if narrator_palette and i in NARRATOR: return studio.narrator[NARRATOR[i]]
	if i in NARRATOR: return session.get_field(actor_slot,i).value
	return super(i)


func assign(edits: Dictionary) -> bool:
	var issue := ""
	var translated := {}
	if edits.keys()[0] in BG:
		for i: int in edits: translated[BG[i]] = edits[i]
		issue = studio.set_background(translated)
	elif narrator_palette:
		for i: int in edits: translated[NARRATOR[i]] = edits[i]
		issue = studio.set_narrator(translated)
	else:
		var reply: Dictionary = session.set_fields(actor_slot,edits)
		if not reply.ok: issue = reply.error
	if not issue.is_empty(): failed.emit(issue)
	return issue.is_empty()


func batch_action(key: String) -> void:
	if key in ["tintallcolorbt","tintalldownbt","tintallupbt"]:
		super(key)
		return
	var chars := "char" in key
	var kind := "pet" if "pets" in key else "object"
	var outline := "outline" in key
	var enabled: int = session.get_field(0,96).value if chars else studio.get_record(kind,1).contorno
	for i in (10 if chars else (20 if kind == "pet" else 30)):
		var issue := ""
		if chars:
			var reply: Dictionary = session.set_fields(i,{96:3-enabled} if outline else {434:batch_rgb,95:batch_step})
			if not reply.ok: issue = reply.error
		else:
			issue = studio.set_record(kind,i+1,{"contorno":3-enabled} if outline else {"RGB del tinte":batch_rgb,"intensidad del tinte":batch_step})
		if not issue.is_empty(): failed.emit(issue); return
	changed.emit()


func caption(_button: Button, _text: String) -> void:
	pass # Studio never adds a native caption on top of SWF ink.
