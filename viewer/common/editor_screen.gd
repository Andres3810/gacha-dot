extends "res://common/save_screen.gd"

const Bundle = preload("res://common/bundle.gd")
const Sandbox = Bundle.Sandbox
const AudioManager = preload("res://common/audio_manager.gd")
const Typography = preload("res://common/typography.gd")
const Navigation = preload("res://hub/navigation.gd")
const Stage = preload("res://common/editor_stage.gd")
const SLOT = preload("res://home/slot.tscn")
const UIClips = preload("res://common/ui_clips.gd")
const ExtraSlots = preload("res://common/extra_slots.gd")
const CUSTOMIZER := "res://customizer/customizer.tscn"
const ANIMATION_STEP := 1.0 / 24.0 # Cadencia del visor; FPS del original NO VERIFICADO.

var bundle := Bundle.new()
var skin := UIClips.new()
# El estado del bundle se rehace al cambiar de idioma: se guarda cómo componerlo, no el texto.
var bundle_note := Callable()
var animation_time := 0.0
var incoming_layers: Array = []
var passing_audio := false
var hub_assets: Bundle
var account := {}
var home_zoom := 0
var launch_bundle := ""
var extra_slots: ExtraSlots
var reserve_hidden: Array[CanvasItem] = []
@onready var audio: AudioManager = get_node("/root/ViewerAudio")
@onready var fonts: Typography = get_node("/root/ViewerFonts")
@onready var stage: Stage = %Stage


func _ready() -> void:
	super()
	set_process(false)
	%PauseAnimation.toggled.connect(pause_animation)
	for i in 10:
		var button: Button = SLOT.instantiate()
		button.toggle_mode = true
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 14)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_EXPAND_FILL
		button.pressed.connect(select_slot.bind(i))
		%Slots.add_child(button)
	Navigation.load_native_if_present()
	var mods := Bundle.mod_manager()
	if mods: mods.catalog_changed.connect(mod_catalog_changed)
	var available := Navigation.can_use(&"CharaEditorSession") and Navigation.can_use(&"CharaEngine")
	%Save.disabled = not available
	if Sandbox.IOS.enabled:
		Sandbox.ensure(Sandbox.DATA)
		%Choose.text = "Use local data" if has_node("%Reload") or not Bundle.built_in().is_empty() else "Reload"
		%Choose.disabled = not available
		%Choose.pressed.connect(select_folder.bind(Sandbox.DATA))
	else:
		%Choose.pressed.connect(func(): $Folder.popup_centered_ratio(0.75))
		$Folder.dir_selected.connect(select_folder)
	%Save.pressed.connect(save.bind(true))
	if available and session == null:
		session = ClassDB.instantiate(&"CharaEditorSession")
		var message := store.restore(session)
		if store.protected_save:
			%SaveStatus.text = PlayerMessage.problem(message,"Your save is unavailable.") + " " + tr(LocalStore.PROTECTED_NOTICE)
	elif store.protected_save:
		%SaveStatus.text = LocalStore.PROTECTED_NOTICE
	if not bundle.modules.is_empty():
		bundle_changed()
		return
	var path := launch_bundle if not Sandbox.IOS.enabled and not launch_bundle.is_empty() else bundle.recalled_folder()
	if path.is_empty() or session == null:
		refresh_session()
		empty_view(bundle.error)
	else:
		var original := session
		select_folder(path, false)
		hub_assets = null
		if session == original: refresh_session() # Rejected candidate; show the restored slots.


func can_pass_actor_batch() -> bool:
	return true


func slot_caption(button: Button, index: int, slot_name: String) -> void:
	button.get_node("Badge").text = str(index)
	button.get_node("Badge").modulate = Color.GOLD if button.button_pressed else Color.WHITE
	button.get_node("Caption").text = slot_name


func refresh_session() -> void:
	for button: Button in %Slots.get_children():
		var i := button.get_index()
		var name_text := "—"
		button.disabled = session == null
		if session != null:
			var summary: Dictionary = session.call(&"get_slot_summary", i)
			if not summary.ok:
				%SaveStatus.text = PlayerMessage.problem(str(summary.error),"Character slots are unavailable.")
				return
			name_text = summary.displayName if not summary.displayName.is_empty() else tr("Unnamed")
			button.set_pressed_no_signal(summary.active)
		slot_caption(button, i, name_text)
		button.accessibility_name = "%d · %s" % [i, name_text]


func refresh_skin() -> void:
	skin.bind(bundle)
	var active: int = session.call(&"get_active_slot") if session != null else 0
	var on := skin.paint(%SlotRack, "slots", 1, 25836, active + 1)
	for button: Button in %Slots.get_children():
		UIClips.caption(button, on)


func bundle_changed() -> void:
	refresh_session() # The committed session may have been seeded by select_folder.
	audio.bind(bundle.audio)
	fonts.bind(bundle.fonts)
	play_editor_music()
	if not bundle.home_issue().is_empty():
		empty_view(bundle.home_issue())
		return
	refresh_skin()
	render_layers()


func empty_view(reason: String) -> void:
	audio.bind(bundle.audio if session != null else null)
	fonts.bind(bundle.fonts if session != null else null)
	play_editor_music()
	configure_animation(false)
	stage.clear()
	refresh_skin()
	var extras: bool = bundle.audio != null or bundle.fonts != null or not bundle.initial_slots.is_empty()
	var native := session == null
	bundle_note = func() -> String:
		if Sandbox.IOS.enabled: return (tr("Character editing is unavailable.") + " " if native else "") + tr(Sandbox.DATA_HINT)
		if native: return tr("Character editing is unavailable.")
		if extras: return PlayerMessage.problem(reason,"Stage unavailable.")
		if not reason.is_empty(): return PlayerMessage.problem(reason,"Could not load game data. Select another folder.")
		return tr("Select a game data folder to get started.")
	show_bundle_note()


func play_editor_music() -> void:
	audio.play_context("home","title")


func select_folder(path: String, remember := true) -> void:
	if session == null:
		empty_view("")
		return
	var candidate := Bundle.new()
	candidate.config_path = bundle.config_path
	var next: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var binding := Bundle.bind_native(next)
	if not binding.is_empty(): save_status(PlayerMessage.problem(binding,"Character editing is unavailable.")); return
	var result: Dictionary = session.call(&"export_save_payload")
	var original: String = result.get("payload", "")
	if result.ok:
		result = next.call(&"import_save_payload", result.payload)
	if not result.ok:
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Could not update this character.")
		return
	var opened := Sandbox.open_data(candidate,path,next) if Sandbox.IOS.enabled else candidate.open(path,next,hub_assets)
	if not opened or (not candidate.home_issue().is_empty() and candidate.audio == null and candidate.fonts == null and candidate.initial_slots.is_empty()):
		var issue := candidate.error if not candidate.error.is_empty() else candidate.home_issue()
		if bundle.modules.is_empty():
			bundle.audio_issue = candidate.audio_issue
			bundle.fonts_issue = candidate.fonts_issue
			bundle.texts_issue = candidate.texts_issue
			empty_view(issue)
		else:
			bundle_note = func() -> String: return PlayerMessage.problem(issue,"Could not load game data. Your selection was kept.")
			show_bundle_note()
		return
	LocalStore.Entities.inherit(session,next)
	var seed_issue := store.seed_candidate(next,original,candidate.initial_slots,candidate.reserve_template)
	if not seed_issue.is_empty():
		%SaveStatus.text = PlayerMessage.problem(seed_issue,"Could not update this character.")
		return
	if remember:
		var issue := candidate.remember(path)
		if not issue.is_empty():
			%BundleStatus.text = PlayerMessage.problem(issue,"Could not save settings.")
			return
	bundle = candidate
	accept_seeded_session(next,original,not candidate.reserve_template.is_empty())
	if not Sandbox.IOS.enabled and not Bundle.DrawData.apk_assets(path): $Folder.current_dir = path
	bundle_changed()


func select_slot(i: int) -> void:
	if i not in range(10): return
	if not finish_inline_fields(): return
	var previous: int = session.call(&"get_active_slot")
	var reply: Dictionary = session.call(&"set_active_slot", i)
	if not reply.ok:
		%SaveStatus.text = PlayerMessage.problem(str(reply.error),"Could not update this character.")
		return
	if previous != i:
		audio.effect("ui_click")
		store.dirty = true
	save(false)
	refresh_session()
	refresh_skin()
	render_layers()


func open_extra_slots(button: Control) -> bool:
	if extra_slots != null or not finish_inline_fields(): return false
	var panel := ExtraSlots.new(); add_child(panel)
	if not panel.open(self):
		save_status(PlayerMessage.problem(panel.issue,"Extra slots are unavailable."))
		panel.free(); return false
	extra_slots = panel
	for child in get_children():
		if child is CanvasItem and child != panel and child != stage and child.visible:
			reserve_hidden.append(child); child.hide()
	if stage.views[2].visible:
		reserve_hidden.append(stage.views[2]); stage.views[2].hide()
	stage.zoom_step = 0; stage.actor_x = 107; stage.frame_layers()
	fit_extra_slots(); resized.connect(fit_extra_slots)
	panel.closed.connect(func():
		resized.disconnect(fit_extra_slots)
		extra_slots = null
		for item in reserve_hidden: item.show()
		reserve_hidden.clear()
		return_from_extra_slots()
		if is_instance_valid(button) and button.is_visible_in_tree(): button.grab_focus())
	audio.effect("ui_click")
	return true


func fit_extra_slots() -> void:
	var factor := minf(size.x / ExtraSlots.AREA.size.x,size.y / ExtraSlots.AREA.size.y)
	extra_slots.scale = Vector2.ONE * factor
	extra_slots.position = (size - ExtraSlots.AREA.size * factor) / 2


func refresh_reserve_actor() -> void:
	refresh_session()
	var fields: Dictionary = session.get_all_fields(session.get_active_slot())
	if not fields.ok: save_status(PlayerMessage.problem(str(fields.error),"Could not update this character.")); return
	configure_background(fields.fields)
	render_layers()


func return_from_extra_slots() -> void:
	refresh_session()
	refresh_skin()


func render_layers() -> void:
	if not bundle.home_issue().is_empty():
		return
	var issue := stage.display(bundle, session, incoming_layers)
	incoming_layers.clear()
	configure_animation(issue.is_empty())
	var slot: int = session.call(&"get_active_slot")
	bundle_note = func() -> String:
		return tr("Active slot %d") % slot if issue.is_empty() else PlayerMessage.problem(issue,"Stage unavailable.")
	update_skin_notice()


func mod_catalog_changed() -> void:
	if not session or not is_inside_tree(): return
	incoming_layers.clear()
	bundle.panel_batches.clear(); skin.requests.clear()
	if extra_slots:
		refresh_reserve_actor()
		if not extra_slots.read_active_bar(): save_status(PlayerMessage.problem(extra_slots.issue,"Extra slots are unavailable."))
		extra_slots.refresh(); return
	refresh_session(); refresh_skin(); render_layers()


func configure_animation(available: bool) -> void:
	var paused: bool = session != null and session.call(&"is_animation_paused")
	%PauseAnimation.disabled = not available
	%PauseAnimation.set_pressed_no_signal(paused)
	set_process(available and not paused)
	if not is_processing(): animation_time = 0.0


func pause_animation(paused: bool) -> void:
	if session == null: return
	var result: Dictionary = session.call(&"set_animation_paused", paused)
	if not result.ok:
		%SaveStatus.text = PlayerMessage.problem(str(result.error),"Could not update this character.")
	configure_animation(not %PauseAnimation.disabled)


func _process(delta: float) -> void:
	animation_time += delta
	var ticks := mini(floori(animation_time / ANIMATION_STEP), 65535)
	if ticks == 0: return
	animation_time -= ticks * ANIMATION_STEP
	var result: Dictionary = session.call(&"advance_animation_ticks", ticks)
	var issue := ""
	if not result.ok: issue = str(result.error)
	elif result.changed: issue = stage.display_actor(bundle, session)
	if issue.is_empty(): issue = advance_ambient(ticks)
	if not issue.is_empty():
		configure_animation(false)
		bundle_note = func() -> String: return PlayerMessage.problem(issue,"Animation stopped.")
		update_skin_notice()


func advance_ambient(_ticks: int) -> String:
	return ""


func show_bundle_note() -> void:
	if bundle_note.is_valid(): %BundleStatus.text = bundle_note.call()


func update_skin_notice() -> void:
	if not bundle_note.is_valid() or bundle == null or not bundle.home_issue().is_empty():
		return
	show_bundle_note()
	if not skin.issues.is_empty():
		%BundleStatus.text += " · " + PlayerMessage.problem(", ".join(skin.issues.values()),"Some artwork is unavailable.")


func configure_background(fields: Dictionary) -> void:
	if session.call(&"get_scene_state").base_frame != null:
		stage.background_register = Vector2(449,252)
		stage.background_scale = Vector2.ONE
	else:
		stage.background_register = Vector2(450 + fields.backgroundOffsetX, 250 + fields.backgroundOffsetY)
		var sx := clampi(fields.backgroundScaleStepX, 1, 20)
		var sy := clampi(fields.backgroundScaleStepY, 1, 20)
		stage.background_scale = Vector2(1 + ((sx-1) if sx <= 11 else (sx-21)) * 0.05, 1 + ((sy-1) if sy <= 11 else (sy-21)) * 0.05)


func take_editor_scene() -> PackedScene:
	return null


func open_editor(path: String, category := -1, field := "", frame := 0) -> void:
	if not is_inside_tree(): return
	var tree := get_tree()
	if not Navigation.begin(tree): return
	var next := Navigation.instance_for(tree,path,take_editor_scene() if path == CUSTOMIZER else null)
	if next == null:
		%SaveStatus.text = PlayerMessage.problem(path,"Could not open this screen.")
		return
	if category >= 0:
		next.entry_category = category
		next.entry_field = field
	if path == CUSTOMIZER and frame > 0: next.panel_frame = frame
	if path == Navigation.HOME:
		next.stage_return = true
		next.home_zoom = stage.zoom_step if stage.nominal else home_zoom
	elif path == CUSTOMIZER:
		next.home_zoom = stage.zoom_step
	next.account = account
	next.session = session
	next.bundle = bundle
	next.store = store
	next.animation_time = animation_time
	if not %PauseAnimation.disabled and path in [CUSTOMIZER,Navigation.HOME]:
		for view in stage.views: next.incoming_layers.append(view.batch)
		if not can_pass_actor_batch(): next.incoming_layers[1] = null
	passing_audio = true
	var err := Navigation.switch_to(tree,next)
	if err != OK:
		passing_audio = false
		%SaveStatus.text = PlayerMessage.problem(error_string(err),"Could not open this screen.")


func _exit_tree() -> void:
	super()
	if not passing_audio:
		if is_instance_valid(audio): audio.clear()
		if is_instance_valid(fonts): fonts.clear()
	set_process(false)
	skin.clear()
	bundle_note = Callable()
	bundle = null
	session = null
