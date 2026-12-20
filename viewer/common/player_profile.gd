extends Control

const Identity = preload("res://common/player_identity.gd")
const Economy = preload("res://common/profile_economy.gd")
const Numbers = preload("res://common/number_format.gd")
const Language = preload("res://common/i18n.gd")
const Navigation = preload("res://hub/navigation.gd")
const Labels = preload("res://customizer/control_labels.gd")
const InlineField = preload("res://common/inline_field.gd")
const Art = preload("res://common/player_profile_art.gd")
const STAGE := Vector2(900, 500)
const EXTENT := Vector2(766, 458)
const GAMES := {"dance":"Dance", "whack":"Whack", "usagi":"Runners", "memory":"Pairs"}

var identity: Identity
var economy: Economy
var session: RefCounted
var active := -1
var inspected := -1
var notice := ""
var origin: WeakRef
var origin_path: NodePath
var outside_press := false
var sheet_fields := {}
var draft := {}
var identity_dirty := false
var art_mode := false
var editor: InlineField
@onready var plane: Art = $Plane
@onready var language: Language = get_node("/root/I18n")


func open(screen, opener: Control, characters := false) -> void:
	if Identity.Store.IOS.enabled: add_to_group(&"ios_documents")
	if opener != null:
		origin = weakref(opener)
		origin_path = opener.get_path()
	session = screen.session
	economy = Economy.for_tree(get_tree())
	identity = Identity.new(economy.path.get_base_dir().path_join(Identity.FILE_NAME))
	identity.restore()
	draft = identity.data.duplicate()
	notice = identity.issue
	%SaveIdentity.disabled = not identity.issue.is_empty()
	var fields := {}
	if session != null and not screen.store.protected_save:
		active = session.call(&"get_active_slot")
		inspected = active
		var result: Dictionary = session.call(&"get_all_fields", active)
		if result.ok: fields = result.fields
		else: active = -1; inspected = -1
	if not characters and screen.stage.nominal:
		art_mode = plane.mount(screen.bundle, fields, screen.plane.WINDOWS.player_profile)
	if not identity.exists and identity.issue.is_empty():
		draft.name = fields.get("displayName", "")
		draft.bio = fields.get("biography", "")
	if not art_mode and not fields.is_empty(): %Portrait.show_slot(screen.bundle, fields)
	for key: String in Art.NAMES:
		var button: Button = field_button(key)
		button.disabled = %SaveIdentity.disabled
		button.pressed.connect(begin_edit.bind(key,button))
	if art_mode:
		for key: String in Art.INPUTS:
			if not plane.buttons.has(key): continue
			var button: Button = plane.buttons[key]
			button.pressed.connect(begin_edit.bind(key,button))
		plane.buttons.dismiss.pressed.connect(close)
	economy.changed.connect(refresh)
	%Overview.pressed.connect(show_page.bind(false))
	%Characters.pressed.connect(show_page.bind(true))
	%Language.pressed.connect(toggle_language)
	%PreviousSlot.pressed.connect(inspect_step.bind(-1))
	%NextSlot.pressed.connect(inspect_step.bind(1))
	%SaveIdentity.pressed.connect(save_identity)
	%Dismiss.pressed.connect(close)
	get_viewport().gui_focus_changed.connect(confine_focus)
	resized.connect(fit)
	$Card.minimum_size_changed.connect(fit,CONNECT_DEFERRED)
	fit()
	show_page(characters)
	refresh()
	(plane.buttons.dismiss if art_mode else (%Characters if characters else %Overview)).grab_focus()


func field_button(key: String) -> Button:
	return {"name":%NameField,"title":%TitleField,"bio":%BioField}[key]


func begin_edit(key: String, target: Button) -> void:
	if is_instance_valid(editor) or not identity.issue.is_empty(): return
	var parent: Control = plane if art_mode else $Card
	var rect := parent.get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,target.size)
	var submit := func(accepted: bool,value: String) -> bool:
		var restore_focus := editor.input.has_focus() or get_viewport().gui_get_focus_owner() == null
		if art_mode and accepted and value != draft[key]:
			var next := draft.duplicate(); next[key] = value
			var issue := identity.save(next)
			if not issue.is_empty():
				editor.input.accessibility_description = tr(issue)
				if get_parent().has_method("notify"): get_parent().notify(tr(issue))
				return false
		if Identity.Store.IOS.enabled and not art_mode and accepted and value != draft[key]:
			if value.length() > Identity.LIMITS[key]:
				notice = "Player identity is too long. Shorten the text before saving."
				%Notice.text = tr(notice)
				return false
			identity_dirty = true
		editor = null
		if accepted: draft[key] = value; notice = ""
		refresh()
		if restore_focus and target.is_visible_in_tree(): target.grab_focus()
		return true
	if art_mode: editor = InlineField.begin_leaf(parent,rect,draft[key],key == "bio",plane.field_leaf(key),submit)
	else:
		if key != "bio": target.text = ""
		editor = InlineField.begin(parent,rect,draft[key],key == "bio",16,submit,%BioPreview if key == "bio" else null)
	if editor == null: return
	editor.input.accessibility_name = tr(Art.NAMES[key])
	if editor.input is LineEdit:
		editor.input.max_length = Identity.LIMITS[key]
		editor.input.select_all()


func toggle_language() -> void:
	language.choose("en" if language.language == "es" else "es")


func fit() -> void:
	var k := minf(size.x / STAGE.x, size.y / STAGE.y)
	$Card.scale = Vector2.ONE * k
	$Card.size = EXTENT
	$Card.position = (size - EXTENT*k) * 0.5
	plane.scale = Vector2.ONE*k
	plane.position = (size - STAGE*k)*0.5


func show_page(characters: bool) -> void:
	plane.visible = art_mode
	$Card.visible = not art_mode
	$Shade.visible = not art_mode
	if art_mode: return
	%Overview.set_pressed_no_signal(not characters)
	%Characters.set_pressed_no_signal(characters)
	%Summary.visible = not characters
	%Sheet.visible = characters
	%SaveIdentity.visible = not characters
	fit.call_deferred()


func refresh() -> void:
	if art_mode:
		plane.update_profile(draft,economy.progress() if economy.issue.is_empty() else {},%SaveIdentity.disabled)
		return
	%Language.text = language.LANGUAGES["en" if language.language == "es" else "es"]
	%PortraitState.text = tr("Active slot %d · portrait") % active if %Portrait.portrait != null else tr("Slot portrait unavailable")
	for key: String in Art.NAMES:
		var b := field_button(key)
		b.accessibility_name = tr(Art.NAMES[key])
		if key == "bio": %BioPreview.text = draft.bio
		else: b.text = draft[key]
	%Notice.text = tr(notice) if not notice.is_empty() else tr("Closing discards unsaved changes.")
	var valid := economy.issue.is_empty()
	%XP.visible = valid
	%Wallet.visible = valid
	%Records.visible = valid
	if valid:
		var p := economy.progress()
		%Level.text = tr("Level %d · Total XP %d") % [p.level, p.account_xp] + "\n" + (tr("Maximum level") if p.level >= 200 else tr("%d XP to next level") % maxi(0, p.xp_remaining))
		%XP.value = clampf(p.xp_ratio, 0.0, 1.0)
		%Wallet.text = tr("Gems %s · Gold %s\nTickets %s · Bits %s") % [Numbers.grouped(p.gems), Numbers.grouped(p.gold), Numbers.grouped(p.tickets), Numbers.grouped(p.bits)]
		clear_children(%Records)
		for title: String in ["Personal bests", "Easy", "Hard"]: cell(%Records, title)
		for game: String in Economy.GAMES:
			cell(%Records, GAMES[game])
			for mode: String in ["easy", "hard"]: cell(%Records, str(economy.data.records[game][mode]))
	else: %Level.text = tr("Account progress and records are unavailable.")
	%BattleState.text = tr("Battle practice is available. No battle history is stored.") if Navigation.can_use(&"CharaEngine") and Navigation.can_use(&"CombatSession") else tr("Battle practice is unavailable.")
	refresh_sheet()


func cell(parent: Container, text: String, literal := false) -> Label:
	var value := Label.new()
	value.theme_type_variation = &"UserLabel" if literal else &"BodyLabel"
	if literal: value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	value.text = text
	value.size_flags_horizontal = SIZE_EXPAND_FILL
	value.add_theme_font_size_override("font_size", 15)
	parent.add_child(value)
	return value


func clear_children(parent: Node) -> void:
	for child in parent.get_children(): child.free()


func inspect_step(direction: int) -> void:
	if active < 0: return
	inspected = posmod(inspected + direction, 10)
	%Scroll.scroll_vertical = 0
	refresh_sheet()


func refresh_sheet() -> void:
	clear_children(%Details)
	sheet_fields.clear()
	%PreviousSlot.disabled = active < 0
	%NextSlot.disabled = active < 0
	if active < 0:
		%SlotIndex.text = tr("Character slots are unavailable.")
		return
	%SlotIndex.text = (tr("Slot %d · active · read only") if inspected == active else tr("Slot %d · read only")) % inspected
	var result: Dictionary = session.call(&"get_all_fields", inspected)
	if not result.ok:
		cell(%Details, "Character slots are unavailable.")
		return
	var catalog: Array = session.call(&"get_field_catalog")
	for i in Labels.PROFILE.size():
		var key: String = catalog[i].name
		var label := cell(%Details, "%s: %s" % [tr(Labels.PROFILE[i]), str(result.fields[key])], true)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sheet_fields[key] = label


func save_identity() -> void:
	if is_instance_valid(editor) and not editor.finish(true) and Identity.Store.IOS.enabled: return
	commit_identity()


func commit_identity() -> void:
	var error := identity.save(draft)
	if error.is_empty(): identity_dirty = false
	notice = "Player identity saved." if error.is_empty() else error
	if not Identity.Store.IOS.enabled or not is_instance_valid(editor): refresh()


func ios_checkpoint() -> bool:
	if identity_dirty and is_visible_in_tree(): commit_identity()
	return not identity_dirty


func ios_revision_ok() -> bool:
	return identity.check_revision().is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and identity != null and is_node_ready(): refresh.call_deferred()


func confine_focus(control: Control) -> void:
	if is_visible_in_tree() and not is_ancestor_of(control):
		(plane.buttons.dismiss if art_mode else %Dismiss).grab_focus()


func _input(event: InputEvent) -> void:
	if identity == null or not is_visible_in_tree(): return
	if is_instance_valid(editor):
		if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
			if not editor.finish(true): get_viewport().set_input_as_handled(); return
		else: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var controls: Array = plane.buttons.values() if art_mode else [%Overview, %Characters, %Language, %NameField, %TitleField, %BioField, %PreviousSlot, %NextSlot, %SaveIdentity, %Dismiss]
		var order := controls.filter(func(c): return c.is_visible_in_tree() and not c.disabled)
		var step := -1 if event.is_action_pressed("ui_focus_prev") else 1
		order[posmod(order.find(get_viewport().gui_get_focus_owner()) + step, order.size())].grab_focus()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var surface: Control = plane if art_mode else $Card
		if event.pressed: outside_press = not surface.get_global_rect().has_point(event.position)
		if outside_press:
			get_viewport().set_input_as_handled()
			if not event.pressed:
				outside_press = false
				close()


func close() -> void:
	hide()
	var button: Control = origin.get_ref() if origin else null
	if (not is_instance_valid(button) or not button.is_inside_tree()) and not origin_path.is_empty(): button = get_node_or_null(origin_path)
	if is_instance_valid(button) and button.is_inside_tree() and button.is_visible_in_tree(): button.grab_focus()
	queue_free()
