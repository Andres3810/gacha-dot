extends "res://common/editor_screen.gd"

const CATEGORIES := ["Profile", "Body and pose", "Head and hair", "Face", "Clothes", "Other / FX"]
const SafeArea = preload("res://common/safe_area.gd")
const InlineField = preload("res://common/inline_field.gd")
const MASKS := ["full", "clothes", "hair", "colors"]
const PANEL_FRAMES := [108, 6, 11, 16, 49, 82]
var catalog: Array = []
var groups: Array[int] = []
var values := {}
var selected := -1
var syncing := false
var active := 0
var colors := PackedStringArray()
var entry_category := -1
var entry_field := ""
var panel_frame := 6
var panel_controls = preload("res://customizer/panel_controls.gd").new()
var advanced := false
var modal: Control
var undo_fields := {}
var undo_adjust := {}
var undo_preset_code := ""
var standing := false
var locale_queued := false
var controls_dirty := true
var controls_text_bank: RefCounted
@onready var plane := $Plane


func _ready() -> void:
	if panel_frame == 6 and entry_category >= 0: panel_frame = [108,6,11,16,39,82][entry_category]
	var args := Navigation.launch_args(get_tree())
	if args.size() == 2 and args[0] == "--bundle": launch_bundle = args[1]
	SafeArea.mount(self, Vector2.ZERO, false, $Page)
	if SafeArea.IOS.enabled:
		for entry: Control in [%Search, %TextValue, %Number.get_line_edit(), %ImportText]:
			entry.virtual_keyboard_enabled = false
			entry.focus_entered.connect(edit_form.bind(entry), CONNECT_DEFERRED)
	plane.action.connect(plane_action)
	resized.connect(fit_stage)
	%Preview.resized.connect(fit_stage)
	$Page/Body.sort_children.connect(fit_stage)
	$Page/ReturnPanel.pressed.connect(close_advanced)
	%BackHome.pressed.connect(open_editor.bind(Navigation.HOME))
	%BackToHub.pressed.connect(back_to_hub)
	%ProfileFallback.pressed.connect(panel_profile)
	%Scenery.toggled.connect(func(on):
		stage.views[0].visible = on
		stage.views[2].visible = on)
	%Panels.set_tab_title(0, "Fields")
	%Panels.set_tab_title(1, "Import / Export")
	for label: String in ["Profile", "Body", "Head", "Face", "Clothes", "Other / FX"]:
		%Categories.add_tab(label)
	%Categories.tab_changed.connect(change_category)
	%Search.text_changed.connect(func(_text): list_fields())
	# Los 445 campos se listan por su identificador del contrato: no pasan por el catálogo.
	%Fields.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	%Fields.item_selected.connect(choose_field)
	%TextValue.text_changed.connect(func(): edit(%TextValue.text))
	%Number.value_changed.connect(func(n): edit(int(n)))
	%Previous.pressed.connect(func(): %Number.value -= 1)
	%Next.pressed.connect(func(): %Number.value += 1)
	%Flag.toggled.connect(func(on): edit(1 if on else 2))
	for label: String in ["Strict", "Legacy"]:
		%Mode.add_item(label)
	for label: String in ["Whole character", "Clothes", "Hair", "Colors"]:
		%Mask.add_item(label)
	%Copy.pressed.connect(func(): DisplayServer.clipboard_set(%ExportText.text))
	%Paste.pressed.connect(func(): %ImportText.text = DisplayServer.clipboard_get())
	%Apply.pressed.connect(import_code)
	super()
	if entry_category >= 0 and session != null:
		%Categories.current_tab = entry_category
		if not entry_field.is_empty():
			%Search.text = entry_field
			list_fields()
	fit_stage.call_deferred()


func edit_form(entry: Control) -> void:
	if not entry.has_focus() or not entry.is_visible_in_tree() or not entry.editable: return
	var submit := func(accepted: bool, text: String) -> bool:
		if not accepted or entry.text == text: return true
		if entry == %Number.get_line_edit():
			if not text.is_valid_int() or text.to_int() < %Number.min_value or text.to_int() > %Number.max_value: return false
			%Number.value = text.to_int()
			return %Number.value == text.to_int()
		entry.text = text
		if entry == %Search: list_fields()
		if entry == %TextValue:
			edit(text)
			return entry.text == text
		return true
	InlineField.begin(entry, Rect2(Vector2.ZERO,entry.size), entry.text, entry is TextEdit, 16, submit)


func fit_stage() -> void:
	plane.fit(size)
	if stage.nominal:
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		stage.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		stage.position = get_global_transform().affine_inverse() * %Preview.global_position
		stage.size = %Preview.size


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not locale_queued:
		locale_queued = true
		refresh_locale.call_deferred()


func refresh_locale() -> void:
	locale_queued = false
	controls_dirty = true
	if extra_slots != null:
		extra_slots.refresh(); return
	if is_inside_tree() and stage.nominal and not is_instance_valid(modal): panel_redraw()


func back_to_hub() -> void:
	if is_inside_tree(): Navigation.open_destination(get_tree(), Navigation.HUB, false)


func category(field: Dictionary) -> int:
	var key: String = field.name.to_snake_case()
	if field.index <= 13 or key.begins_with("name_") or key.begins_with("chat_") or key.begins_with("bubble"):
		return 0
	if key.contains("hair") or key.begins_with("ponytail") or key.begins_with("tuft") or key == "head_shape_id":
		return 2
	for prefix in ["eye", "brow", "pupil", "mouth", "glasses", "face_", "nose", "blush", "expression_", "blink_"]:
		if key.begins_with(prefix):
			return 3
	if key.begins_with("show_") or key.begins_with("body_tint"):
		return 5
	var part := key.trim_prefix("near_").trim_prefix("far_")
	for prefix in ["shirt", "jacket", "sleeve", "pants", "sock", "shoe", "belt", "glove", "wrist", "cape", "scarf", "hat", "head_extra", "shoulder", "knee", "logo"]:
		if part.begins_with(prefix):
			return 4
	if field.index in range(14, 21) or key.begins_with("head_") or key.begins_with("skin_") or part == "hand_id":
		return 1
	return 5


func refresh_session() -> void:
	controls_dirty = true
	super()
	%Panels.visible = session != null
	%Scenery.disabled = session == null
	if session == null:
		return
	if catalog.is_empty():
		catalog = session.call(&"get_field_catalog")
		for field: Dictionary in catalog:
			groups.append(category(field))
		colors = session.call(&"get_ui_palette").ui
		if bundle.ui_tree("customizer").get("frames",{}).get(28001,0) < 112: build_palette()
	active = session.call(&"get_active_slot")
	var result: Dictionary = session.call(&"get_all_fields", active)
	if not result.ok:
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Could not update this character.")
		return
	values = result.fields
	%Mode.select(1 if session.call(&"get_scene_state").mode == "legacy" else 0)
	list_fields()
	export_code()


func mod_catalog_changed() -> void:
	panel_controls.clear_thumbnails(); controls_dirty = true
	panel_controls.picker.close(); panel_controls.visuals.cache.clear()
	undo_fields.clear(); undo_adjust.clear(); undo_preset_code = ""
	if session and not catalog.is_empty(): catalog = session.get_field_catalog()
	super()


func change_category(_tab: int) -> void:
	%Search.clear()
	list_fields()
	if not stage.nominal: refresh_skin()
	update_skin_notice()


func refresh_skin() -> void:
	var tree := bundle.ui_tree("customizer")
	var registered: bool = session != null and tree.get("frames",{}).get(28001,0) >= 112 and bundle.home_issue().is_empty()
	if registered != stage.nominal:
		if not registered:
			panel_controls.release()
			controls_text_bank = null
			plane.bind(bundle)
			if not colors.is_empty() and %Palette.get_child_count() == 0: build_palette()
		skin.clear()
		stage.nominal = registered
		stage.fill_aperture = true
		stage.zoom_step = home_zoom
		stage.actor_x = 154
		advanced = false
		%SlotRack.visible = not registered
		$Page/ReturnPanel.visible = registered
		%Preview.visible = not registered
		$Page.visible = not registered
		plane.visible = registered
		$Backdrop.visible = not registered
		fit_stage()
	if registered:
		skin.bind(bundle)
		configure_background(values)
		plane.fit(size)
		panel_redraw()
		return
	super()
	stage.fill_aperture = true
	var decorated := skin.paint(%Campos, "customizer", PANEL_FRAMES[%Categories.current_tab])
	%Campos.get_node("Surface").anchor_top = 0.17 if decorated else 0.0
	%Campos.get_node("Controls").anchor_top = 0.17 if decorated else 0.0
	paint_palette()


func panel_go(frame: int) -> void:
	if frame == 1:
		open_editor(Navigation.HOME)
		return
	if frame < 2 or frame > 112:
		panel_feedback("That section does not exist.")
		return
	if panel_frame != frame: controls_dirty = true
	panel_frame = frame
	panel_redraw()


func panel_redraw() -> void:
	if not stage.nominal or values.is_empty(): return
	if controls_dirty or controls_text_bank != bundle.texts or not is_instance_valid(panel_controls.layer):
		controls_text_bank = bundle.texts
		panel_controls.bind(self,plane.hosts.customizer,panel_frame)
		controls_dirty = false
	plane.paint(self,panel_frame)


func panel_feedback(message: String) -> void:
	%SaveStatus.text = message
	plane.notify(message)


func panel_write(indices: Array, value: Variant) -> bool:
	var edits := {}
	for index: int in indices: edits[index] = value
	return panel_assign(edits)


func panel_assign(edits: Dictionary) -> bool:
	var old := {}
	for index: int in edits: old[index] = values[catalog[index].name]
	var extra: Dictionary = session.get_all_fields(active).get("adjust",{})
	var previous_adjust := {}
	for index: int in extra:
		if edits.has(index): previous_adjust[index] = extra[index]
	if old == edits:
		if previous_adjust.is_empty(): return true
	var reply: Dictionary = session.call(&"set_fields",active,edits)
	if not reply.ok:
		panel_feedback(PlayerMessage.problem(str(reply.error),"Could not update this character."))
		return false
	undo_fields = old
	undo_adjust = previous_adjust
	undo_preset_code = ""
	controls_dirty = true
	for index: int in edits: values[catalog[index].name] = edits[index]
	configure_background(values)
	render_layers()
	export_code()
	mark_slots_dirty()
	return true


func commit_profile_text(index: int, text: String) -> bool:
	if not panel_write([index],text): return false
	return flushing or save(false).is_empty() or store.protected_save


# Children exit before the scene. A detached inline receiver must not rebuild its controls.
func capture_slot_draft(text: String, slot: int, index: int) -> void:
	var reply: Dictionary = session.set_field(slot,index,text)
	if reply.ok: mark_slots_dirty()
	else:
		save_status(PlayerMessage.problem(str(reply.error),"Could not update this character."))
		push_warning(str(reply.error))


func capture_pet_name(text: String, number: int) -> void:
	var records: Dictionary = session.get_meta(LocalStore.Entities.META,{})
	var pets: Dictionary = records.get_or_add(LocalStore.Entities.PET,{})
	var pet: Dictionary = pets.get_or_add(number,LocalStore.Entities.initial(true,number))
	pet.nombre = text
	session.set_meta(LocalStore.Entities.META,records)
	mark_slots_dirty()


func panel_profile() -> void:
	if is_instance_valid(modal): return
	if stage.nominal and panel_page("sheet"): return
	if stage.nominal and panel_controls.missing_surface(): return
	var button: Control = %ProfileFallback if %ProfileFallback.is_visible_in_tree() else panel_controls.layer.get_node_or_null("fprofilebt")
	modal = preload("res://common/player_profile.tscn").instantiate()
	add_child(modal)
	modal.open(self, button, true)


func panel_page(kind: String) -> bool:
	if is_instance_valid(modal): return true
	if not stage.nominal: return false
	if kind == "slots":
		if not open_extra_slots(plane.buttons.get("slotsbt")): return false
		modal = extra_slots
		return true
	var page := preload("res://customizer/profile_page.gd").new()
	plane.add_child(page)
	if not page.open(self,kind):
		page.free()
		return false
	modal = page
	var receiver := {"sheet":"fprofilebt","details":"detailsbt","pet":"petnamebt","import":"importbt","export":"exportbt","random":"presetbt1"}
	if kind in ["sheet","import","export"]:
		for host: Control in plane.hosts.values(): host.hide()
		if kind == "sheet":
			stage.actor_x = 182
			stage.frame_layers()
	page.closed.connect(func():
		modal = null
		stage.actor_x = 154
		stage.frame_layers()
		panel_redraw()
		var origin := panel_controls.layer.get_node_or_null(receiver[kind]) as Control
		if origin: origin.grab_focus())
	return true


func refresh_reserve_actor() -> void:
	undo_fields.clear(); undo_adjust.clear(); undo_preset_code = ""
	super()


func return_from_extra_slots() -> void:
	modal = null; stage.actor_x = 154
	super(); stage.frame_layers()


func panel_palette(indices: Array) -> void:
	open_picker(indices)


func panel_advanced(index := -1, code := false) -> void:
	if stage.nominal:
		if code: panel_page("import")
		return
	if %Palette.get_child_count() == 0: build_palette()
	advanced = true
	plane.hide()
	$Page.show()
	%Panels.current_tab = 1 if code else 0
	%Search.text = "[%d]" % index if index >= 0 else ""
	list_fields()
	export_code()
	if code: %ImportText.grab_focus()
	else: %Search.grab_focus()


func close_advanced() -> void:
	advanced = false
	$Page.hide()
	plane.show()
	refresh_skin()


func render_layers() -> void:
	super()
	if standing and stage.nominal: display_standing()


func can_pass_actor_batch() -> bool:
	return not standing


func display_standing() -> void:
	# Stand changes the displayed pose bank, not the pose in the character code.
	var issue := stage.display_actor(bundle,session,true)
	if not issue.is_empty():
		standing = false
		panel_feedback(PlayerMessage.problem(issue,"Could not display this character."))
		return
	set_process(false)


func open_picker(indices: Array) -> void:
	if is_instance_valid(modal): return
	modal = preload("res://common/stage_picker.gd").new()
	for host: Control in plane.hosts.values(): host.hide()
	plane.status.hide()
	stage.views[1].visible = not indices.is_empty()
	plane.add_child(modal)
	modal.connect(&"changed",func(): mark_slots_dirty(); refresh_session(); configure_background(values); render_layers())
	modal.connect(&"closed",func():
		modal = null
		stage.views[1].show()
		refresh_skin())
	if indices.is_empty(): modal.call(&"open_background",bundle,skin,session)
	else: modal.call(&"open_palette",bundle,skin,session,indices)


func select_slot(i: int) -> void:
	undo_fields.clear()
	undo_adjust.clear()
	undo_preset_code = ""
	super(i)


func plane_action(key: String) -> void:
	match key:
		"leftbt","rightbt": select_slot(posmod(active + (-1 if key == "leftbt" else 1),10))
		"bgbt": open_picker([])
		"slotsbt":
			panel_page("slots")
		"visiblebt":
			var on: bool = not plane.restore.visible
			plane.clean(on)
			stage.actor_x = 451 if on else 154
			stage.frame_layers()
			if not on: refresh_skin()
		"zoominbt","zoomoutbt":
			stage.zoom_step = posmod(stage.zoom_step + (1 if key == "zoominbt" else -1),5)
			stage.frame_layers()
		"advanced": panel_advanced()
		"pause":
			if standing:
				standing = false
				render_layers()
			pause_animation(not session.is_animation_paused())
		"undobt":
			if not undo_preset_code.is_empty():
				if panel_preset(undo_preset_code,"full",1,false): panel_feedback("Change undone.")
			elif undo_fields.is_empty() and undo_adjust.is_empty(): panel_feedback("There is nothing to undo yet.")
			else:
				var adjust := undo_adjust.duplicate()
				if not undo_fields.is_empty() and not panel_assign(undo_fields): return
				if not adjust.is_empty(): panel_controls.apply_piece_adjust(adjust)
				undo_fields.clear(); undo_adjust.clear(); panel_redraw(); panel_feedback("Change undone.")
		"standbt":
			standing = not standing
			render_layers()
			panel_redraw()
		"studiobts": open_editor(Navigation.STUDIO)
		"savebt":
			if Sandbox.IOS.enabled: export_png(""); return
			var dialog := FileDialog.new()
			dialog.use_native_dialog = true
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.access = FileDialog.ACCESS_FILESYSTEM
			dialog.filters = PackedStringArray([tr("*.png ; PNG image")])
			dialog.current_file = tr("character.png")
			dialog.title = "Save character image"
			add_child(dialog)
			dialog.canceled.connect(dialog.queue_free)
			dialog.file_selected.connect(func(path): dialog.queue_free(); export_png(path))
			dialog.popup_centered_ratio(0.7)
		"adbt": panel_feedback("Ads are not available offline.")


func _unhandled_key_input(event: InputEvent) -> void:
	if not stage.nominal or not event.is_action_pressed("ui_cancel") or is_instance_valid(modal): return
	if advanced: close_advanced()
	elif plane.restore.visible: plane_action("visiblebt")
	else: return
	get_viewport().set_input_as_handled()


func export_png(path: String) -> void:
	var extent := Vector2(1000,1000)
	var z: float = 2.5 / Stage.ZOOM[0]
	var boxes := [Rect2(-stage.background_register/stage.background_scale,extent/stage.background_scale),
		Rect2(-Vector2(500,900)/z + Vector2(0,425),extent/z),Rect2(-Vector2(450,250),extent)]
	if Sandbox.IOS.enabled:
		var capture := preload("res://customizer/ios_character_png.gd").new()
		add_child(capture); capture.finished.connect(panel_feedback)
		capture.begin(stage.views,boxes)
		return
	var image := Image.create_empty(1000,1000,false,Image.FORMAT_RGBA8)
	var view: UIClips.DrawView = UIClips.VIEW.instantiate()
	add_child(view)
	view.position = Vector2(-2000,-2000)
	view.size = Vector2(1000,1000)
	for i in 3:
		view.display(stage.views[i].batch)
		view.shared_bounds = boxes[i]
		view.fit()
		await RenderingServer.frame_post_draw
		var layer := view.view.get_texture().get_image()
		if layer == null or layer.get_size() != Vector2i(1000,1000):
			view.queue_free()
			panel_feedback("The drawing could not be captured for export.")
			return
		layer.convert(Image.FORMAT_RGBA8)
		image.blend_rect(layer,Rect2i(0,0,1000,1000),Vector2i.ZERO)
	view.queue_free()
	var error := image.save_png(path)
	panel_feedback(tr("Image saved.") if error == OK else PlayerMessage.problem(error_string(error),"Could not save changes."))


func paint_palette() -> void:
	if selected < 0 or not %PaletteScroll.visible:
		return
	var index := colors.find(str(values[catalog[selected].name]).trim_prefix("0x"))
	skin.paint(%PaletteFrame, "palette", 2, 28330, index + 1 if index >= 0 else 337)
	update_skin_notice()


func list_fields() -> void:
	var query: String = %Search.text.strip_edges().to_lower()
	var previous := selected
	%Fields.clear()
	var row := 0
	for field: Dictionary in catalog:
		var label := "%s  ·  %s  [%d]" % [field.name, field.original, field.index]
		if (query.is_empty() and groups[field.index] != %Categories.current_tab) or (not query.is_empty() and not label.to_lower().contains(query)):
			continue
		var i: int = %Fields.add_item(field.name.capitalize())
		%Fields.set_item_tooltip_enabled(i, false)
		%Fields.set_item_metadata(i, field.index)
		if field.index == previous:
			row = i
	if %Fields.item_count:
		%Fields.select(row)
		%Fields.ensure_current_is_visible()
		choose_field(row)
	else:
		choose_field(-1)


func choose_field(row: int) -> void:
	selected = %Fields.get_item_metadata(row) if row >= 0 else -1
	var field: Dictionary = catalog[selected] if selected >= 0 else {}
	var kind: String = field.get("type", "")
	var rgb := kind == "rgb"
	var flag: bool = kind == "int" and field.name.begins_with("show") and field.min == 1 and field.max == 2
	%Selected.text = "%s · %s" % [tr(CATEGORIES[groups[selected]]), field.name.capitalize()] if selected >= 0 else tr("No matches")
	%Flag.visible = flag
	%Numbers.visible = kind == "int" and not flag
	%TextValue.visible = kind == "text"
	%ColorPreview.visible = rgb
	%PaletteScroll.visible = rgb
	%PaletteLabel.visible = rgb
	if selected < 0:
		return
	var v: Variant = values[field.name]
	syncing = true
	if rgb:
		if %Palette.get_child_count() == 0: build_palette()
		%PaletteLabel.text = "#" + v.substr(2)
		%ColorPreview.color = Color(v.substr(2))
		paint_palette()
	elif flag:
		%Flag.set_pressed_no_signal(v == 1)
	elif kind == "int":
		# Los extremos sin cota de botón conservan el dominio i32 de la API.
		%Number.min_value = field.min if field.min != null else -2147483648
		%Number.max_value = Bundle.field_max(selected,field.max) if field.max != null else 2147483647
		%Number.set_value_no_signal(v)
		%Previous.disabled = v <= %Number.min_value
		%Next.disabled = v >= %Number.max_value
		if %Number.value != v:
			%Selected.text += tr(" · imported: %d (outside the editing range)") % v
		if field.name == "poseId":
			%Selected.text += tr(" · Bank %d") % ceili(v / 25.0)
	else:
		%TextValue.text = v
	syncing = false


func build_palette() -> void:
	for rgb in colors:
		var button := Button.new()
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_EXPAND_FILL
		button.accessibility_name = "#" + rgb
		var swatch := StyleBoxFlat.new()
		swatch.bg_color = Color(rgb)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, swatch)
		button.pressed.connect(edit.bind("0x" + rgb))
		%Palette.add_child(button)


func edit(value: Variant) -> void:
	if syncing or selected < 0:
		return
	var field: Dictionary = catalog[selected]
	if values[field.name] == value: return
	var result: Dictionary = session.call(&"set_field", active, selected, value)
	if not result.ok:
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Could not update this character.")
		choose_field(%Fields.get_selected_items()[0])
		return
	controls_dirty = true
	values[field.name] = value
	if field.type == "rgb": audio.effect("ui_click")
	if field.name == "displayName":
		super.refresh_session()
	if field.type != "text":
		choose_field(%Fields.get_selected_items()[0])
	mark_slots_dirty()
	render_layers()
	export_code()


func export_code() -> void:
	var result: Dictionary = session.call(&"export_offline_code", active)
	%ExportText.text = result.code if result.ok else ""
	%Copy.disabled = not result.ok or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	%Paste.disabled = not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if not result.ok:
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Could not export this character.")


func panel_preset(code: String, mask: String, policy: int, remember := true) -> bool:
	if not finish_inline_fields(): return false
	if not session.has_method(&"apply_club_preset"):
		panel_feedback(tr("Update the native library to apply club presets.")); return false
	var before := ""
	if remember:
		var prior: Dictionary = session.export_offline_code(active)
		if not prior.ok:
			panel_feedback(PlayerMessage.problem(str(prior.error),"Could not update this character.")); return false
		before = prior.code
	var reply: Dictionary = session.apply_club_preset(active,code,mask,policy)
	if not reply.ok:
		panel_feedback(PlayerMessage.problem(str(reply.error),"Could not update this character.")); return false
	undo_fields.clear()
	undo_adjust.clear()
	undo_preset_code = before
	save(false)
	refresh_session()
	refresh_skin()
	render_layers()
	return true


func import_code() -> bool:
	if not finish_inline_fields(): return false
	var previous: String = session.call(&"get_scene_state").mode
	var mode: String = %Mode.get_item_text(%Mode.selected).to_lower()
	var result: Dictionary = session.call(&"set_compat_mode", mode)
	if result.ok:
		result = session.call(&"import_offline_code", active, %ImportText.text, MASKS[%Mask.selected], 1)
	if not result.ok:
		session.call(&"set_compat_mode", previous)
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Import rejected: check the character code.")
		return false
	var issue := save(false)
	%SaveStatus.text = tr("Code imported. ") + (tr("Slots saved.") if issue.is_empty() else PlayerMessage.problem(issue,"Could not save changes."))
	undo_fields.clear(); undo_adjust.clear()
	undo_preset_code = ""
	refresh_session()
	refresh_skin()
	render_layers()
	return true


func _exit_tree() -> void:
	# Los controles de la paleta y las pestañas son hijos exclusivos de la escena.
	panel_controls.release()
	controls_text_bank = null
	values.clear()
	catalog.clear()
	groups.clear()
	super()
