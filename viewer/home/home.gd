extends "res://common/editor_screen.gd"

const ProfileEconomy = preload("res://common/profile_economy.gd")
const Language = preload("res://common/i18n.gd")
const MediaPage = preload("res://common/media_page.gd")
const BottomBar = preload("res://hub/bottom_bar.gd")
const SafeArea = preload("res://common/safe_area.gd")
const CARD_ENTRY := {"cpresetsbt":[0,"",2], "cbodybt":[1,"",6], "cheadbt":[2,"",11],
	"cclothesbt":[4,"",39], "cpropsbt":[5,"nearPropId",77], "cchatbt":[0,"chatStyleId",90],
	"cpetsbt":[5,"equippedPetSlot",94], "cobjectsbt":[5,"objectPoseId",100], "cprofilebt":[0,"",108]}

var opener: Button
var tray_close: Button
var tray_box := Rect2()
var stage_return := false
var clean_view := false
var nominal_controls := {}
var pending_copy := -1
var scene_picker: Control
var options_outside_press := false
var options_hidden: Array[CanvasItem] = []
var advanced: MediaPage
var mods_page: Control
var popovers_index := 0
var news := preload("res://home/news_catalog.gd").new()
var economy: ProfileEconomy
var arcade_hidden: Array[CanvasItem] = []
var arcade_was_animating := false
var closing_arcade_to_options := false
var translating := false
var locale_queued := false
var editor_loading := false
var options_navigation: BottomBar
@onready var language: Language = get_node("/root/I18n")
@onready var plane := $Plane
@onready var picker: OptionButton = $Popovers/SlotPanel/Fields/Pick


func _ready() -> void:
	if Navigation.inspector_at_launch(get_tree()):
		set_process(false)
		hide()
		Navigation.open_inspector.call_deferred(get_tree())
		return
	economy = ProfileEconomy.for_tree(get_tree())
	var entry: String = get_meta(Navigation.ENTRY_TAB,"")
	var resume_menu := has_meta(Navigation.RETURN_ARCADE) or entry == "minigames"
	if not resume_menu and entry != "options": economy.enter_home()
	var args := Navigation.launch_args(get_tree())
	if args.size() == 2 and args[0] == "--bundle": launch_bundle = args[1]
	%Clear.pressed.connect(clear_folder)
	if Sandbox.IOS.enabled:
		%Clear.text = "Use built-in"
		%FirstChoose.text = "Reload"
		%FirstChoose.pressed.connect(select_folder.bind(Sandbox.DATA))
	else:
		%FirstChoose.pressed.connect(func(): $Folder.popup_centered_ratio(0.75))
	%ExtraFallback.pressed.connect(open_native_slots)
	%ReserveSwap.pressed.connect(swap_native_reserve)
	%Customizer.pressed.connect(func():
		if stage.nominal: close_panel()
		else: open_editor(CUSTOMIZER))
	%Scenery.pressed.connect(func():
		if session == null or stage.nominal or bundle.modules.has("studio"):
			audio.effect("ui_click")
			open_editor(Navigation.STUDIO)
		else: scenery(%Scenery))
	%Minigames.pressed.connect(open_arcade_menu)
	%GamePanel.closed.connect(close_arcade_menu)
	%GamePanel.tab_selected.connect(route_from_panel)
	options_navigation = BottomBar.new()
	%OptionsPanel.add_child(options_navigation)
	options_navigation.selected.connect(route_from_panel)
	popovers_index = %Popovers.get_index()
	%Options.pressed.connect(open_options)
	%Advanced.pressed.connect(open_advanced)
	%OptionsClose.pressed.connect(close_panel)
	%BackToTitle.pressed.connect(return_title.call_deferred)
	%Reload.pressed.connect(func():
		if Sandbox.IOS.enabled and bundle.folder.is_empty(): select_folder(Sandbox.DATA)
		else: select_folder(bundle.folder,false))
	%PauseAnimation.toggled.connect(func(_paused): refresh_options_art.call_deferred())
	get_viewport().gui_focus_changed.connect(options_focus)
	for channel: String in ["bgm", "sfx"]:
		var slider: Slider = get_node("%" + channel.to_upper())
		var mute: CheckButton = get_node("%Mute" + channel.to_upper())
		slider.set_value_no_signal(audio.prefs[channel])
		mute.set_pressed_no_signal(audio.prefs["mute_" + channel])
		slider.value_changed.connect(func(value: float): audio.set_level(channel, int(value), mute.button_pressed); audio_status())
		mute.toggled.connect(func(on: bool): audio.set_level(channel, int(slider.value), on); audio_status())
	# Los nombres de idioma se muestran en su propio idioma y no pasan por el catálogo.
	%Language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for code: String in language.LANGUAGES:
		%Language.add_item(language.LANGUAGES[code])
		%Language.set_item_metadata(%Language.item_count - 1, code)
		if code == language.language: %Language.select(%Language.item_count - 1)
	%Language.item_selected.connect(func(index: int): language.choose(%Language.get_item_metadata(index)))
	for cap: int in Language.FPS_LIMITS:
		%FPSLimit.add_item("Unlimited" if cap == 0 else str(cap), cap)
	%FPSLimit.select(%FPSLimit.get_item_index(language.fps_limit))
	%FPSLimit.item_selected.connect(func(index: int): language.choose_fps(%FPSLimit.get_item_id(index)))
	language.preference_result.connect(preference_status)
	language.sandbox_changed.connect(sandbox_changed)
	# Los nombres de slot son datos del usuario: nunca se traducen.
	%Title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	picker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	picker.theme_type_variation = &"UserOption"
	picker.get_popup().theme_type_variation = &"UserMenu"
	%Units.pressed.connect(units)
	%ProfileFallback.pressed.connect(plane_action.bind("profilebt", %ProfileFallback))
	%Gacha.pressed.connect(open_capsule)
	%Popovers.gui_input.connect(outside_input)
	%InfoClose.pressed.connect(close_panel)
	$ToastTimer.timeout.connect(%Toast.hide)
	%Background.item_selected.connect(change_frame.bind(%Background, &"set_background"))
	%Foreground.item_selected.connect(change_frame.bind(%Foreground, &"set_foreground"))
	plane.action.connect(plane_action)
	stage.zoom_step = home_zoom
	news.read()
	$NewsFallback/Headline.pressed.connect(plane_action.bind("bannerbt", $NewsFallback/Headline))
	$NewsFallback/Next.pressed.connect(plane_action.bind("newsrightbt", $NewsFallback/Next))
	%Slots.sort_children.connect(align_targets)
	%Actions.sort_children.connect(align_targets)
	SafeArea.mount(self, SafeArea.STAGE)
	if SafeArea.IOS.enabled:
		$Restore.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		$Restore.position = Vector2(12, 12)
		$Restore.text = "Show interface"
		$Restore.flat = false
		SafeArea.action(%ScenePanel.get_node("Fields"), "Close", close_panel)
		$ConfirmCopy.cancel_button_text = "Cancel"
	$Restore.pressed.connect(set_clean.bind(false))
	resized.connect(fit_plane)
	$Popovers/SlotPanel/Fields/Activate.pressed.connect(func(): select_slot(picker.selected); close_panel())
	$Popovers/SlotPanel/Fields/Copy.pressed.connect(request_copy)
	$Popovers/SlotPanel/Fields/Close.pressed.connect(close_panel)
	$ConfirmCopy.confirmed.connect(copy_slot)
	Navigation.load_native_if_present()
	for title: String in Navigation.GAMES:
		var button: Button = %Combat if title == "Battle" else Button.new()
		button.text = title
		button.pressed.connect(open_game.bind(title))
		if button != %Combat: %Games.add_child(button)
	for button: Button in %Actions.get_children():
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		var caption := Label.new()
		caption.name = "Caption"
		caption.text = button.text
		button.accessibility_name = button.text
		button.text = ""
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 14)
		caption.anchor_top = 0.55
		caption.anchor_bottom = 0.83
		caption.anchor_right = 1
		button.add_child(caption)
	super()
	if resume_menu: open_arcade_menu()
	elif entry == "options": open_options()
	if not economy.issue.is_empty(): notify(PlayerMessage.problem(economy.issue,"Account progress and records are unavailable."))


func prepare_editor() -> void:
	if editor_loading: return
	editor_loading = ResourceLoader.load_threaded_request(CUSTOMIZER,"PackedScene") == OK


func take_editor_scene() -> PackedScene:
	if not editor_loading: return null
	editor_loading = false
	return ResourceLoader.load_threaded_get(CUSTOMIZER) as PackedScene


func slot_caption(button: Button, index: int, slot_name: String) -> void:
	super(button, index, slot_name)
	if button.button_pressed: %Title.text = slot_name


func open_game(title: String) -> void:
	if not is_inside_tree(): return
	var route: Array = Navigation.GAMES[title]
	if Navigation.can_use(&"CharaEngine") and Navigation.can_use(route[1]):
		if title == "Battle" and stage.nominal: Navigation.open_tab(self,"battle")
		else: Navigation.open_destination(get_tree(), route[0], true, bundle)
	else:
		var reason := tr("%s is unavailable.") % tr(title)
		if %GamePanel.visible: %GamePanel.notice.text = reason
		else: notify(reason)


func open_capsule() -> void:
	if not is_inside_tree() or get_tree().has_meta(Navigation.TRANSITION): return
	close_panel()
	audio.effect("ui_click")
	if not Navigation.can_use(&"GachaSession"):
		notify(tr("Gacha is unavailable.")); return
	if bundle.gacha_data.is_empty() or bundle.gacha_tree("banner").is_empty():
		notify(tr("Select game data that includes Gacha.")); return
	Navigation.open_tab(self,"gacha")


func open_arcade_menu() -> void:
	if not is_inside_tree() or %GamePanel.visible: return
	if not flush_pending_saves_sync():
		notify(%SaveStatus.text); return
	if not language.flush_pending():
		notify(PlayerMessage.problem(language.preference_issue,"Could not save settings.")); return
	close_panel()
	arcade_was_animating = is_processing()
	set_process(false)
	set_meta(Navigation.RETURN_ARCADE, true)
	for node in get_children():
		if node is CanvasItem and node != %GamePanel and node.visible:
			arcade_hidden.append(node)
			node.hide()
	move_child(%GamePanel, -1)
	%GamePanel.open(bundle, economy)
	audio.play_context("arcade","title")


func play_editor_music() -> void:
	if %GamePanel.visible or has_meta(Navigation.RETURN_ARCADE) or get_meta(Navigation.ENTRY_TAB,"") == "minigames": audio.play_context("arcade","title")
	else: super()


func route_from_panel(key: String) -> void:
	if %OptionsPanel.visible and %OptionsPanel.get_node("Art").dismiss_choices(): return
	if is_inside_tree(): Navigation.open_tab(self,key)


func select_home_tab(key: String) -> void:
	if (%GamePanel.visible and key == "minigames") or (%OptionsPanel.visible and key == "options"): return
	var tree := get_tree()
	if not Navigation.begin(tree): return
	var from_menu: bool = %GamePanel.visible
	if from_menu:
		closing_arcade_to_options = key == "options"
		%GamePanel.close()
		closing_arcade_to_options = false
	if %OptionsPanel.visible: close_panel()
	if key == "home" and not from_menu: economy.enter_home(); refresh_skin()
	if key == "options": open_options()
	elif key == "minigames": open_arcade_menu()
	tree.process_frame.connect(tree.remove_meta.bind(Navigation.TRANSITION),CONNECT_ONE_SHOT)


func close_arcade_menu() -> void:
	audio.play_context("home","title")
	remove_meta(Navigation.RETURN_ARCADE)
	if has_meta(Navigation.ENTRY_TAB): remove_meta(Navigation.ENTRY_TAB)
	for node in arcade_hidden: node.show()
	arcade_hidden.clear()
	set_process(arcade_was_animating)
	if not closing_arcade_to_options: economy.enter_home()
	refresh_skin()
	%Minigames.grab_focus()


func notify(message: String) -> void:
	%Toast.text = message
	%Toast.show()
	$ToastTimer.start()


func close_panel() -> void:
	if %OptionsPanel.visible and %OptionsPanel.get_node("Art").dismiss_choices(): return
	if is_instance_valid(tray_close):
		tray_close.hide(); tray_close.queue_free(); tray_close = null
		move_child(%Popovers,popovers_index); %Popovers.z_index = 14 if stage.nominal else 0
	var closing_slots: bool = $Popovers/SlotPanel.visible
	if %OptionsPanel.visible:
		%OptionsPanel.hide()
		if mods_page: mods_page.queue_free(); mods_page = null
		if advanced: advanced.queue_free(); advanced = null
		restore_options_background()
		move_child(%Popovers, popovers_index)
		%Popovers.z_index = 14 if stage.nominal else 0
		options_outside_press = false
	if opener != null: audio.effect("ui_close")
	plane.show_window(skin)
	%Popovers.hide()
	for panel in %Popovers.get_children(): panel.hide()
	if opener != null: opener.grab_focus()
	opener = null
	if stage.nominal:
		plane.visible = not clean_view
		%SlotRack.visible = not clean_view
		%TopBar.visible = not clean_view
		%NavBar.visible = not clean_view
		if closing_slots: refresh_skin()
		stage.views[1].show()
		stage.actor_x = 317.0 if stage_return else 311.7
		stage.frame_layers()


func open_options() -> void:
	if %OptionsPanel.visible:
		close_panel()
		return
	if not flush_pending_saves_sync() or not language.flush_pending(): return
	toggle_panel(%OptionsPanel, %Options)
	move_child(%Popovers, -1)
	%Popovers.z_index = 30
	refresh_options_art()
	fit_options()
	options_initial_focus()


func options_initial_focus() -> void:
	if mods_page: mods_page.buttons.Back.grab_focus(); return
	if advanced: advanced.buttons.Back.grab_focus(); return
	var art = %OptionsPanel.get_node("Art")
	if art.art_mode: art.hits.Language.grab_focus()
	else: %Language.grab_focus()


func options_focus(control: Control) -> void:
	if is_instance_valid(tray_close) and tray_close.is_visible_in_tree() and control != tray_close:
		tray_close.grab_focus(); return
	if %OptionsPanel.is_visible_in_tree() and not %OptionsPanel.is_ancestor_of(control) and not $Folder.visible:
		options_initial_focus()


func fit_options() -> void:
	var k := minf(size.x / 900.0, size.y / 500.0)
	%OptionsPanel.scale = Vector2.ONE * k
	var art: bool = advanced != null or %OptionsPanel.get_node("Art").art_mode
	%OptionsPanel.size = Vector2(900,500) if art else Vector2(864,492)
	%OptionsPanel.mouse_filter = Control.MOUSE_FILTER_IGNORE if art else Control.MOUSE_FILTER_STOP
	%OptionsPanel.position = (size - Vector2(900,500)*k)/2 + (Vector2.ZERO if art else Vector2(18,8))*k


func refresh_options_art() -> void:
	if not is_inside_tree() or not %OptionsPanel.visible or advanced: return
	skin.bind(bundle)
	if %OptionsPanel.get_node("Art").render(skin,audio.prefs,%PauseAnimation.button_pressed) and stage.nominal:
		for control: CanvasItem in [plane,%SlotRack,%TopBar,%NavBar,stage.views[1],stage.views[2]]:
			if control.visible and not options_hidden.has(control): options_hidden.append(control)
			control.hide()
	else:
		restore_options_background()
	var illustrated: bool = %OptionsPanel.get_node("Art").art_mode
	options_navigation.paint(skin,"options",not illustrated)
	options_navigation.position = Vector2.ZERO if illustrated else Vector2(0,-8)
	options_navigation.scale = Vector2.ONE if illustrated else Vector2(864.0/900.0,1)
	fit_options()


func open_advanced() -> void:
	if advanced: return
	advanced = MediaPage.new()
	for child: Control in %OptionsPanel.get_children(): child.hide()
	%OptionsPanel.add_child(advanced)
	advanced.back_requested.connect(back_to_options)
	advanced.close_requested.connect(back_to_options if SafeArea.IOS.enabled else close_panel)
	advanced.mods_requested.connect(open_mods)
	advanced.setup(bundle,audio.media,false); fit_options()


func open_mods() -> void:
	if not advanced or mods_page: return
	advanced.hide()
	mods_page = preload("res://home/mods_page.gd").new(); %OptionsPanel.add_child(mods_page)
	mods_page.back_requested.connect(back_to_advanced)
	mods_page.close_requested.connect(back_to_advanced if SafeArea.IOS.enabled else close_panel)
	mods_page.open(bundle,session != null and not bundle.modules.is_empty())


func back_to_advanced() -> void:
	mods_page.hide(); mods_page.queue_free(); mods_page = null
	advanced.show(); advanced.buttons.Mods.grab_focus()


func mod_catalog_changed() -> void:
	super()
	if %OptionsPanel.visible and %OptionsPanel.get_node("Art").art_mode:
		for node in options_hidden: node.hide()
	elif %OptionsPanel.visible: refresh_options_art()


func back_to_options() -> void:
	var old := advanced; advanced = null; old.hide(); old.queue_free()
	refresh_options_art()
	var art = %OptionsPanel.get_node("Art")
	if art.art_mode: art.hits.Advanced.grab_focus()
	else: %Advanced.grab_focus()


func restore_options_background() -> void:
	for control in options_hidden: control.show()
	options_hidden.clear()
	plane.visible = stage.nominal and not clean_view


func return_title() -> void:
	if not is_inside_tree(): return
	var tree := get_tree()
	if not Navigation.begin(tree): return
	var next := Navigation.instance_for(tree,Navigation.TITLE)
	if next == null: return
	next.bundle = bundle
	next.session = session
	next.store = store
	next.from_home = true
	passing_audio = true
	var err := Navigation.switch_to(tree,next)
	if err != OK:
		passing_audio = false
		%SaveStatus.text = PlayerMessage.problem(error_string(err),"Could not open this screen.")


func toggle_panel(panel: Control, button: Button) -> void:
	var opening := not panel.is_visible_in_tree()
	close_panel()
	if opening:
		opener = button
		%Popovers.show()
		panel.show()
		button.grab_focus()


func outside_input(event: InputEvent) -> void:
	if is_instance_valid(tray_close):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			%Popovers.accept_event()
			if event.pressed:
				var point: Vector2 = %Popovers.get_global_transform() * event.position if SafeArea.IOS.enabled else event.position
				options_outside_press = not plane.get_global_rect().has_point(point)
			elif options_outside_press: options_outside_press = false; close_panel()
		return
	if %OptionsPanel.visible and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		%Popovers.accept_event()
		if event.pressed: options_outside_press = true
		elif options_outside_press:
			if SafeArea.IOS.enabled and mods_page: back_to_advanced()
			elif SafeArea.IOS.enabled and advanced: back_to_options()
			else: close_panel()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		%Popovers.accept_event()
		close_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	if clean_view and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		set_clean(false)
	elif %Popovers.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if mods_page: back_to_advanced()
		elif advanced: back_to_options()
		else: close_panel()


func empty_view(reason: String) -> void:
	super(reason)
	audio_status()
	%Banner.visible = bundle.audio == null
	%ExtraFallback.visible = bundle.modules.is_empty()
	%ExtraFallback.disabled = session == null or not session.has_method(&"swap_reserve")
	%Hint.text = %BundleStatus.text
	for selector: OptionButton in [%Background, %Foreground]:
		selector.clear()
		selector.disabled = true


func clear_folder() -> void:
	if session == null:
		notify(tr("Not selected"))
		return
	var built_in := Bundle.built_in()
	if not built_in.is_empty():
		select_folder(built_in)
		return
	if Sandbox.IOS.enabled:
		notify(tr("Built-in data is unavailable."))
		return
	var empty := Bundle.new()
	empty.config_path = bundle.config_path
	var next := session
	if session != null and not bundle.modules.is_empty():
		var payload: Dictionary = session.call(&"export_save_payload")
		next = ClassDB.instantiate(&"CharaEditorSession")
		var binding := Bundle.bind_native(next)
		if not binding.is_empty(): save_status(PlayerMessage.problem(binding,"Character editing is unavailable.")); return
		if payload.ok:
			payload = next.call(&"import_save_payload", payload.payload)
		if not payload.ok:
			%SaveStatus.text = PlayerMessage.problem(str(payload.error),"Could not update this character.")
			return
	var issue := bundle.remember("")
	if not issue.is_empty():
		%BundleStatus.text = PlayerMessage.problem(issue,"Could not save settings.")
		return
	if next != null and session != null: LocalStore.Entities.inherit(session,next)
	session = next
	bundle = empty
	empty_view("")


func refresh_skin() -> void:
	if extra_slots != null: return
	account = economy.progress() if economy.issue.is_empty() else {}
	skin.bind(bundle)
	var slots := bundle.ui_tree("slots")
	if not translating: %ProfileFallback.show()
	var registered: bool = slots.get("frames", {}).has(25831) or bundle.ui_tree("top_bar").get("frames", {}).has(25447)
	for role: String in ["tool_strip", "news_banner", "gift_button", "free_gems", "home_beats"]:
		registered = registered or not bundle.ui_tree(role).is_empty()
	if registered != stage.nominal:
		skin.clear()
		skin.bind(bundle)
		stage.nominal = registered
		setup_controls(registered)
	plane.visible = registered and not clean_view
	%EconomyText.visible = not registered or bundle.ui_tree("top_bar").is_empty()
	%EconomyBar.visible = %EconomyText.visible and not account.is_empty()
	if account.is_empty(): %EconomyText.text = PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.")
	else:
		%EconomyText.text = tr("Gems %s · Gold %s\nLevel %d · %d XP to go") % [plane.grouped(account.gems), plane.grouped(account.gold), account.level, account.xp_remaining]
		%EconomyBar.value = account.xp_ratio
	if registered and session != null:
		var active: int = session.call(&"get_active_slot")
		var result: Dictionary = session.call(&"get_all_fields", active)
		if not result.ok:
			%BundleStatus.text = PlayerMessage.problem(str(result.error),"Could not update this character.")
			return
		plane.paint(skin, session, active, result.fields, account, translating)
		$NewsFallback.hide()
		refresh_headline(plane.controls.bannerbt, plane.controls.newsrightbt)
		plane.show_economy(skin, account, %Title.text)
		if translating: return
		%ProfileFallback.visible = not plane.controls.has("profilebt")
		$Plane/Heading.visible = not bundle.ui_tree("news_banner").is_empty() and not skin.has_text("news_banner",25549)
		$Plane/Heading.scale = Vector2.ONE * (60721.0/65536.0) * (63307.0/65536.0)
		stage.actor_x = 317.0 if stage_return else 311.7
		configure_background(result.fields)
		fit_plane()
		for button: Button in %Slots.get_children():
			UIClips.caption(button, skin.views.has(plane.hosts.slots))
			button.get_node("Caption").visible = not skin.has_text("slots",25832)
			button.get_node("Badge").visible = not skin.has_text("slots",25832)
		var actions: Array = [%Customizer, %Scenery, %Units, %Gacha, %Combat, %Minigames, %Options]
		for i in actions.size(): %Actions.move_child(actions[i], i)
		for button: Button in %Actions.get_children():
			var painted := skin.views.has(plane.hosts.navigation)
			UIClips.caption(button, painted)
			UIClips.caption(button.get_node("Caption"), painted)
			button.get_node("Caption").visible = not (painted and skin.has_text("navigation",25850 + button.get_index() if button.get_index() < 6 else 25857))
		return
	$NewsFallback.show()
	refresh_headline($NewsFallback/Headline, $NewsFallback/Next)
	if translating and skin.issues.is_empty(): return
	super()
	var top := skin.paint(%TopBar, "top_bar")
	UIClips.caption(%Title, top)
	var nav := skin.paint(%NavBar, "navigation", 1, 25886, 1)
	for button: Button in %Actions.get_children():
		UIClips.caption(button, nav)
		var label: Label = button.get_node("Caption")
		UIClips.caption(label, nav)


func setup_controls(on: bool) -> void:
	# Keep the legacy native layout for standalone artwork and bundles without Home registration.
	for node: Control in [%SlotRack, %Slots, %NavBar, %Actions, %TopBar, %Title]:
		if on:
			nominal_controls[node] = [node.anchor_left,node.anchor_top,node.anchor_right,node.anchor_bottom,node.offset_left,node.offset_top,node.offset_right,node.offset_bottom]
			node.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		else:
			var old: Array = nominal_controls[node]
			for side in 4:
				node.set_anchor(side, old[side])
				node.set_offset(side, old[side+4])
			node.scale = Vector2.ONE
	%TopBar.z_index = 12 if on else 0
	for pair: Array in [[%Customizer,"Home","Edit"], [%Scenery,"Studio","Studio"], [%Units,"Units","Slots"]]:
		var button: Button = pair[0]
		button.accessibility_name = pair[1] if on else pair[2]
		button.get_node("Caption").text = button.accessibility_name
	%SlotRack.z_index = 12 if on else 0
	%NavBar.z_index = 15 if on else 0
	%Popovers.z_index = 14 if on else 0
	%Toast.z_index = 16 if on else 0
	stage.views[1].z_index = 2 if on else 0
	stage.views[2].z_index = 7 if on else 0
	if not on:
		for button: Button in %Slots.get_children():
			button.get_node("Caption").show()
			button.get_node("Badge").show()
		for button: Button in %Actions.get_children(): button.get_node("Caption").show()
		%ScenePanel.anchor_top = 0.875
		%ScenePanel.anchor_bottom = 0.875
		%Actions.move_child(%Gacha, 2)
		plane.bind(bundle)
		nominal_controls.clear()
		stage.views[0].stretch_to_bounds = false
		stage.zoom_step = 0
		for button: Button in %Slots.get_children(): button.custom_minimum_size = Vector2.ZERO
		%Slots.add_theme_constant_override("h_separation", 1)
		%Slots.add_theme_constant_override("v_separation", 1)
		%Title.show()


func fit_plane() -> void:
	if not is_node_ready() and not is_instance_valid(plane): return
	if %OptionsPanel.visible: fit_options()
	if not stage.nominal: return
	if size.x <= 0 or size.y <= 0: return
	plane.fit(size)
	if is_instance_valid(tray_close):
		var rect: Rect2 = %Popovers.get_global_transform_with_canvas().affine_inverse()*plane.get_global_transform_with_canvas()*tray_box
		tray_close.position=rect.position; tray_close.size=rect.size
	var k: float = plane.scale.x
	var s := 63587.0 / 65536.0
	var slot_scale := 0.8358612060546875
	var slot_box := Vector2(77.1, 72.53) * slot_scale * s
	var pitch := Vector2(64.8,61.5) * s
	var first := Vector2(55.65,262.4) + Vector2(-19.45,-162.9)*s
	%SlotRack.position = plane.position + (first - slot_box/2) * k
	%SlotRack.scale = Vector2.ONE * k
	%SlotRack.size = slot_box + pitch * Vector2(1,4)
	%Slots.size = %SlotRack.size
	%Slots.add_theme_constant_override("h_separation", roundi(pitch.x-slot_box.x))
	%Slots.add_theme_constant_override("v_separation", roundi(pitch.y-slot_box.y))
	%TopBar.position = plane.position + Vector2(8,6.5)*k
	%TopBar.scale = Vector2.ONE * k
	%TopBar.size = Vector2(530,66)
	var top := bundle.ui_tree("top_bar")
	%Title.visible = top.is_empty()
	%Title.size = Vector2(150,23)
	var nav := bundle.ui_tree("navigation")
	var areas := []
	for p: Dictionary in nav.get("layout", {}).get(25905, []):
		if int(p.symbolId) == 24589:
			var rect: Rect2 = plane.target_rect(nav, p)
			if rect.has_area(): areas.append(rect)
	# All seven controls share a strip; foreign/absent geometry keeps accessible native targets.
	var strip := Rect2(0,435,900,65)
	if areas.size() == 7:
		strip = areas[0]
		for rect: Rect2 in areas: strip = strip.merge(rect)
		strip.position += Vector2(450.1,466.1)
		strip = strip.intersection(Rect2(Vector2.ZERO, plane.NOMINAL))
	%NavBar.position = plane.position + strip.position*k
	%NavBar.scale = Vector2.ONE*k
	%NavBar.size = strip.size
	%Actions.size = strip.size
	%ScenePanel.anchor_top = %NavBar.position.y/size.y
	%ScenePanel.anchor_bottom = %ScenePanel.anchor_top
	align_targets()


func align_targets() -> void:
	if not is_instance_valid(stage) or not stage.nominal or not is_instance_valid(plane) or plane.source != bundle: return
	for role: String in ["navigation", "slots"]:
		var tree := bundle.ui_tree(role)
		if tree.is_empty(): continue
		var host: Control = plane.hosts[role]
		var container: Container = %Actions if role == "navigation" else %Slots
		var map: Transform2D = container.get_global_transform().affine_inverse() * host.get_global_transform()
		var i := 0
		for p: Dictionary in tree.layout.get(tree.root, []):
			if int(p.symbolId) != 24589 or i >= container.get_child_count(): continue
			var rect: Rect2 = map * plane.target_rect(tree,p)
			if SafeArea.IOS.enabled:
				var bounds: Rect2 = container.get_global_transform().affine_inverse() * plane.get_global_transform() * Rect2(Vector2.ZERO, plane.size)
				rect = rect.intersection(bounds)
			if rect.has_area():
				var button: Button = container.get_child(i)
				if role == "navigation":
					var names := {"homebt":%Customizer,"studiobt":%Scenery,"unitsbt":%Units,"gachabt":%Gacha,"battlebt":%Combat,"minigamesbt":%Minigames,"optionsbt":%Options}
					button = names.get(p.instanceName,button)
				button.position = rect.position
				button.size = rect.size
			i += 1


func units() -> void:
	if not is_inside_tree() or get_tree().has_meta(Navigation.TRANSITION): return
	close_panel()
	audio.effect("ui_click")
	if not stage.nominal and not bundle.modules.has_all(["units","units_data","combat_data"]):
		%SlotRack.visible = not %SlotRack.visible
	if not Navigation.can_use(&"UnitsSession"):
		notify(tr("Units is unavailable.")); return
	if not bundle.modules.has_all(["units","units_data","combat_data"]):
		notify(tr("Select game data that includes Units.")); return
	Navigation.open_tab(self,"units")


func scenery(button: Button) -> void:
	var tree := bundle.ui_tree("background_picker")
	if stage.nominal and tree.get("frames",{}).get(28303,0) >= 3:
		if is_instance_valid(scene_picker): return
		close_panel()
		scene_picker = preload("res://common/stage_picker.gd").new()
		for host: Control in plane.hosts.values(): host.hide()
		$Plane/Heading.hide()
		%TopBar.hide()
		%SlotRack.hide()
		%NavBar.hide()
		stage.views[1].hide()
		plane.add_child(scene_picker)
		scene_picker.connect(&"changed",func():
			mark_slots_dirty()
			var result: Dictionary = session.get_all_fields(session.get_active_slot())
			if result.ok: configure_background(result.fields)
			render_layers())
		scene_picker.connect(&"closed",func():
			scene_picker = null
			%TopBar.show()
			%SlotRack.show()
			%NavBar.show()
			stage.views[1].show()
			refresh_skin())
		scene_picker.call(&"open_background",bundle,skin,session)
		return
	toggle_panel(%ScenePanel, button)
	if stage.nominal: stage.views[1].visible = not %ScenePanel.visible


func refresh_headline(button: Button, arrow: Button) -> void:
	var title: String = news.empty_caption()
	var date := ""
	if not news.entries.is_empty():
		var row := news.entries[0]
		title = row[language.language].title
		date = news.date_caption(row.date, language.language)
	button.get_node("Lines/Title").text = title
	button.get_node("Lines/Date").text = date
	button.get_node("Lines/Date").visible = not date.is_empty()
	button.accessibility_name = "%s · %s" % [tr("News"), title] + (" · " + date if not date.is_empty() else "")
	arrow.disabled = news.entries.size() < 2
	arrow.accessibility_name = "" if arrow.disabled else "Next news item"


func plane_action(key: String, button: Button) -> void:
	if CARD_ENTRY.has(key):
		var entry: Array = CARD_ENTRY[key]
		open_editor(CUSTOMIZER, entry[0], entry[1], entry[2])
		return
	match key:
		"zoominbt", "zoomoutbt":
			stage.zoom_step = posmod(stage.zoom_step + (1 if key == "zoominbt" else -1), 5)
			stage.frame_layers()
		"visiblebt": set_clean(true)
		"bgbt": scenery(button)
		"slotsbt":
			close_panel()
			open_extra_slots(button)
		"gift": show_info("gift_panel", "Gifts", "There are no local gifts. Opening this tray does not grant rewards.", button)
		"bannerbt", "newsrightbt":
			if has_node("NewsPanel"): return
			if %Popovers.visible: close_panel()
			var panel := preload("res://home/news_panel.tscn").instantiate()
			add_child(panel)
			panel.open(news, 1 if key == "newsrightbt" else 0, button)
		"adbt": notify("Ads are not available.")
		"gembt": notify(PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.") if account.is_empty() else tr("Balance: %s gems.") % plane.grouped(account.gems))
		"profilebt":
			if has_node("PlayerProfile"): return
			if %Popovers.visible: close_panel()
			var profile := preload("res://common/player_profile.tscn").instantiate()
			add_child(profile)
			profile.open(self, button)
		_: notify(tr("%s: coming soon.") % tr(button.accessibility_name))


func show_info(role: String, title: String, message: String, button: Button) -> void:
	%InfoTitle.text = title
	%InfoMessage.text = message
	toggle_panel(%InfoPanel, button)
	if %InfoPanel.visible:
		plane.show_window(skin, role)
		if plane.windows.has(role) and plane.windows[role].visible:
			var tree := bundle.ui_tree(role)
			var placed := Bundle.placements(tree,tree.root,2).filter(func(row): return row.instanceName=="closebt")
			if placed.size() == 1:
				tray_box = plane.windows[role].get_transform() * bundle.hit_rect(tree,placed[0])
				if tray_box.has_area():
					move_child(%Popovers,-1); %Popovers.z_index = 30
					%InfoPanel.hide(); tray_close=Button.new(); UIClips.hitbox(tray_close); tray_close.accessibility_name=tr("Close")
					%Popovers.add_child(tray_close); tray_close.pressed.connect(close_panel); fit_plane(); tray_close.grab_focus(); return
		%InfoClose.grab_focus()


func return_from_extra_slots() -> void:
	stage_return = true
	super()
	stage.frame_layers()


func open_native_slots() -> void:
	if not bundle.modules.is_empty() or session == null: return
	var result: Dictionary = session.get_reserve_summaries()
	if not result.ok: notify(PlayerMessage.problem(str(result.error),"Extra slots are unavailable.")); return
	picker.clear()
	for slot: Button in %Slots.get_children(): picker.add_item(slot.accessibility_name)
	picker.select(session.get_active_slot())
	%ReservePick.clear()
	for row: Dictionary in result.summaries:
		%ReservePick.add_item("%d · %s" % [%ReservePick.item_count+1,row.label])
	toggle_panel($Popovers/SlotPanel,%ExtraFallback)


func swap_native_reserve() -> void:
	var issue := transfer_reserve(picker.selected,%ReservePick.selected,"swap",1)
	if not issue.is_empty(): notify(PlayerMessage.problem(issue,"Could not update this character.")); return
	refresh_session(); close_panel()


func set_clean(on: bool) -> void:
	close_panel()
	clean_view = on
	plane.visible = not on
	%SlotRack.visible = not on
	%TopBar.visible = not on
	%NavBar.visible = not on
	%Toast.hide()
	$Restore.visible = on
	stage.actor_x = 451.0 if on else (317.0 if stage_return else 311.7)
	stage.frame_layers()
	if on: $Restore.grab_focus()
	elif stage.nominal: plane.advance_beats(skin, 0)


func advance_ambient(ticks: int) -> String:
	if %OptionsPanel.visible and %OptionsPanel.get_node("Art").art_mode:
		%OptionsPanel.get_node("Art").phase += ticks
		refresh_options_art()
		return ""
	return plane.advance_beats(skin, ticks) if stage.nominal else ""


func request_copy() -> void:
	pending_copy = picker.selected
	if pending_copy == session.call(&"get_active_slot"):
		notify("Pick a different destination slot.")
		return
	$ConfirmCopy.dialog_text = tr("Replace %s with the active slot.") % picker.get_item_text(pending_copy)
	$ConfirmCopy.popup_centered()


func copy_slot() -> void:
	var reply: Dictionary = session.call(&"copy_slot", session.call(&"get_active_slot"), pending_copy)
	if not reply.ok:
		notify(PlayerMessage.problem(str(reply.error),"Could not update this character."))
		return
	refresh_session()
	refresh_skin()
	close_panel()
	save(false)


func bundle_changed() -> void:
	if bundle.modules.has_all(["units","units_data","combat_data"]):
		var initialized := economy.units_open(bundle)
		if not initialized.ok: notify(PlayerMessage.problem(str(initialized.error),"Units is unavailable."))
	audio_status()
	if not bundle.home_issue().is_empty():
		super()
		return
	%Banner.hide()
	%Hint.text = ""
	%Background.clear()
	%Foreground.clear()
	var state: Dictionary = session.call(&"get_scene_state")
	for frame in range(1, 496):
		var tree := bundle.tree_for("base" if frame >= 2 and frame <= 30 else "backdrop")
		if frame <= tree.frames[tree.root]:
			%Background.add_item(str(frame), frame)
	var count: int = bundle.tree_for("foreground").frames.get(25648, 0)
	%Foreground.add_item("Hidden", 0)
	for frame in range(1, mini(count, 40) + 1):
		%Foreground.add_item(str(frame), frame)
	%Background.select(%Background.get_item_index(state.background))
	%Foreground.select(%Foreground.get_item_index(state.foreground))
	%Background.disabled = false
	%Foreground.disabled = false
	super()
	if stage.nominal: prepare_editor()


func audio_status() -> void:
	%FolderPath.text = tr("Not selected") if bundle.modules.is_empty() else tr("Loaded")
	%Reload.disabled = bundle.folder.is_empty() or session == null
	%Clear.disabled = session == null or bundle.folder == Bundle.EMBEDDED
	if Sandbox.IOS.enabled:
		%FirstChoose.disabled = session == null
		%Reload.disabled = session == null
		%Clear.disabled = %Clear.disabled or Bundle.built_in().is_empty()
		%FolderPath.text = tr("Built-in") if bundle.folder == Bundle.EMBEDDED else tr("Files → Gacha Dot → GameData")
	%MuteBGM.text = tr("Music %d%% · Mute") % int(audio.prefs.bgm)
	%MuteSFX.text = tr("Effects %d%% · Mute") % int(audio.prefs.sfx)
	var status := tr("Audio ready.") if bundle.audio != null and session != null else tr("Sound unavailable.")
	if not bundle.audio_issue.is_empty(): status = PlayerMessage.problem(bundle.audio_issue,"Sound unavailable.")
	%AudioStatus.text = status + (" " + PlayerMessage.problem(audio.preference_issue,"Could not save settings.") if not audio.preference_issue.is_empty() else "")
	preference_status()
	refresh_options_art()


func sandbox_changed(_enabled: bool) -> void:
	refresh_skin()
	for node in options_hidden: node.hide()


func preference_status() -> void:
	var typography := tr("Game font.") if session != null and bundle.fonts != null and not bundle.fonts.fonts.is_empty() else tr("Default font.")
	if not bundle.fonts_issue.is_empty(): typography = PlayerMessage.problem(bundle.fonts_issue,"Default font.")
	if not bundle.texts_issue.is_empty(): typography += " " + PlayerMessage.problem(bundle.texts_issue,"Some text is unavailable.")
	%InterfaceStatus.text = typography + (" " + PlayerMessage.problem(language.preference_issue,"Could not save settings.") if not language.preference_issue.is_empty() else "")


# Cambio de idioma en vivo: los textos fijos se traducen solos; aquí se rehacen los compuestos.
func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or locale_queued: return
	locale_queued = true
	refresh_locale.call_deferred()


func refresh_locale() -> void:
	locale_queued = false
	if not is_inside_tree() or bundle == null: return
	if extra_slots != null:
		extra_slots.refresh(); return
	%Language.select(language.LANGUAGES.keys().find(language.language))
	refresh_session()
	translating = true
	refresh_skin()
	translating = false
	show_bundle_note()
	update_skin_notice()
	# El aviso del primer acceso repite el estado del bundle sólo mientras no hay escenario.
	if not %Hint.text.is_empty(): %Hint.text = %BundleStatus.text
	audio_status()


func change_frame(index: int, selector: OptionButton, setter: StringName) -> void:
	var id := selector.get_item_id(index)
	var key := "background" if setter == &"set_background" else "foreground"
	if session.get_scene_state()[key] == id: return
	var reply: Dictionary = session.call(setter, id)
	if not reply.ok:
		notify(PlayerMessage.problem(str(reply.error),"Could not update this character."))
		return
	mark_slots_dirty()
	if stage.nominal:
		var result: Dictionary = session.call(&"get_all_fields", session.call(&"get_active_slot"))
		if result.ok: configure_background(result.fields)
	render_layers()


func _exit_tree() -> void:
	# Threaded get can dispatch a queued locale refresh after the controls have exited.
	opener = null
	if language.preference_result.is_connected(preference_status): language.preference_result.disconnect(preference_status)
	super()
	if editor_loading: take_editor_scene()
