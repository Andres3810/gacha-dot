extends "res://common/save_screen.gd"

const Navigation = preload("res://hub/navigation.gd")
const Bundle = preload("res://common/bundle.gd")
const Sandbox = Bundle.Sandbox
const Clips = preload("res://common/ui_clips.gd")
const Language = preload("res://common/i18n.gd")
const SIZE := Vector2(900, 500)
const SafeArea = preload("res://common/safe_area.gd")

var bundle := Bundle.new()
var skin := Clips.new()
var issue := ""
var slot_issue := ""
var native_missing := false
var passing := false
var from_home := false
var elapsed := 0.0
var exiting := 0
@onready var language: Language = get_node("/root/I18n")


func _ready() -> void:
	super()
	SafeArea.mount(self, SIZE)
	if SafeArea.IOS.enabled: %Welcome.resized.connect(fit)
	set_process(false)
	if Navigation.inspector_at_launch(get_tree()):
		hide()
		Navigation.open_inspector.call_deferred(get_tree())
		return
	Navigation.load_native_if_present()
	native_missing = Navigation.IOS.enabled and not Navigation.native_ready()
	if not native_missing and session == null and Navigation.can_use(&"CharaEditorSession") and Navigation.can_use(&"CharaEngine"):
		session = ClassDB.instantiate(&"CharaEditorSession")
		slot_issue = store.restore(session)
	if not from_home:
		var args := Navigation.launch_args(get_tree())
		var path := args[1] if not Sandbox.IOS.enabled and args.size() == 2 and args[0] == "--bundle" else bundle.recalled_folder()
		issue = bundle.error
		if not path.is_empty() and session != null: load_folder(path, false)
	%Language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for code: String in language.LANGUAGES: %Language.add_item(language.LANGUAGES[code])
	%Language.select(language.LANGUAGES.keys().find(language.language))
	%Language.item_selected.connect(func(index: int): language.choose(language.LANGUAGES.keys()[index]); update_status())
	language.preference_result.connect(update_status)
	%Choose.disabled = session == null
	if Sandbox.IOS.enabled:
		Sandbox.ensure(Sandbox.DATA)
		%Choose.pressed.connect(func(): load_folder(Sandbox.DATA,true); update_status())
		if not Bundle.built_in().is_empty():
			var builtin := Button.new(); builtin.name = "BuiltIn"; builtin.text = "Use built-in"
			%Choose.add_sibling(builtin); builtin.disabled = session == null
			builtin.pressed.connect(func(): load_folder(Bundle.EMBEDDED,true); update_status())
	else:
		%Choose.pressed.connect(func(): $Folder.popup_centered_ratio(0.75))
		$Folder.dir_selected.connect(func(path: String): load_folder(path, true); update_status())
	%Continue.pressed.connect(finish_welcome)
	%Start.pressed.connect(start_home)
	%Setup.pressed.connect(show_welcome)
	resized.connect(fit)
	fit()
	if native_missing or (not from_home and (not language.welcome_seen or bundle.modules.is_empty())): show_welcome()
	else: show_title()


func fit() -> void:
	var k := minf(size.x / SIZE.x, size.y / SIZE.y)
	$Plane.scale = Vector2.ONE * k
	$Plane.position = (size - SIZE * k) / 2.0
	if SafeArea.IOS.enabled:
		%Welcome.pivot_offset = %Welcome.size * 0.5
		%Welcome.scale = Vector2.ONE * minf(size.x / maxf(1, %Welcome.size.x), size.y / maxf(1, %Welcome.size.y))


func load_folder(path: String, remember: bool) -> void:
	var candidate := Bundle.new()
	candidate.config_path = bundle.config_path
	var next: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	issue = get_node("/root/ViewerMods").bind_native(next)
	if not issue.is_empty(): return
	var result: Dictionary = session.call(&"export_save_payload")
	var original: String = result.get("payload", "")
	if result.ok: result = next.call(&"import_save_payload", result.payload)
	if not result.ok:
		issue = str(result.error)
		return
	if not (Sandbox.open_data(candidate,path,next) if Sandbox.IOS.enabled else candidate.open(path,next)):
		issue = candidate.error
		return
	LocalStore.Entities.inherit(session,next)
	issue = store.seed_candidate(next,original,candidate.initial_slots,candidate.reserve_template)
	if not issue.is_empty(): return
	issue = candidate.remember(path) if remember else ""
	if not issue.is_empty(): return
	bundle = candidate
	accept_seeded_session(next,original,not candidate.reserve_template.is_empty())


func update_status() -> void:
	if native_missing:
		%Status.text = tr("The iOS native module is missing. Reinstall the app.")
		return
	var integrated := bundle.folder == Bundle.EMBEDDED and not bundle.modules.is_empty()
	%Choose.visible = Sandbox.IOS.enabled or not integrated
	if Sandbox.IOS.enabled:
		%Choose.text = "Reload" if Bundle.built_in().is_empty() or bundle.folder == Sandbox.DATA else "Use local data"
	$Welcome/Margin/Fields/About.text = tr("An independent, offline clean-room client under MPL-2.0. Not affiliated with Lunime.") if integrated else tr("An independent, offline clean-room client under MPL-2.0. Not affiliated with Lunime. Game art and audio are not included.")
	var lines := PackedStringArray([tr("Game Data") + ": " + (tr("Not selected") if bundle.modules.is_empty() else tr("Loaded"))])
	if session == null: lines.append(tr("Character editing is unavailable."))
	if Sandbox.IOS.enabled:
		if not bundle.modules.is_empty(): lines[0] += " · " + (tr("Built-in") if integrated else "GameData")
		lines.append(tr(Sandbox.DATA_HINT) if %Choose.text == "Reload" else tr("Files → Gacha Dot: copy the complete bundle into GameData, then tap Use local data."))
	if not issue.is_empty(): lines.append(PlayerMessage.problem(issue,"Could not load game data. Your selection was kept." if Sandbox.IOS.enabled else "Could not load game data. Select another folder."))
	if slot_issue in ["Unsaved changes.","Slots saved.",LocalStore.PROTECTED_NOTICE]: lines.append(tr(slot_issue))
	elif not slot_issue.is_empty(): lines.append(PlayerMessage.problem(slot_issue,LocalStore.PROTECTED_NOTICE if store.protected_save else "Could not save changes."))
	if not language.preference_issue.is_empty(): lines.append(PlayerMessage.problem(language.preference_issue,"Could not save settings."))
	%Status.text = "\n".join(lines)


func save_status(message: String) -> void:
	slot_issue = message
	if has_node("%Status"): update_status()


func show_welcome() -> void:
	set_process(false)
	$Plane.hide()
	%Welcome.show()
	%Language.select(language.LANGUAGES.keys().find(language.language))
	update_status()
	%Continue.grab_focus()


func finish_welcome() -> void:
	if not language.persist(true):
		update_status()
		return
	show_title()


func show_title() -> void:
	%Welcome.hide()
	$Plane.show()
	get_node("/root/ViewerFonts").bind(bundle.fonts)
	var audio := get_node("/root/ViewerAudio")
	audio.bind(bundle.audio)
	audio.play_context("title","title")
	skin.bind(bundle)
	var art: bool = $Plane/Art.reset(skin)
	$Plane/Art.visible = art
	$Plane/Brand.visible = not art
	%Setup.visible = not art
	exiting = 0; elapsed = 0.0
	set_process(art)
	if art:
		%Start.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		%Start.text = ""; %Start.accessibility_name = "Tap to start"
		for state: String in ["normal","focus","hover","pressed","hover_pressed","disabled"]: %Start.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	else:
		%Start.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		%Start.position = Vector2(324,375); %Start.size = Vector2(252,55); %Start.text = "Tap to start"
		for state: String in ["normal","focus","hover","pressed","hover_pressed","disabled"]: %Start.remove_theme_stylebox_override(state)
	%Start.grab_focus()


func start_home() -> void:
	if passing or exiting != 0 or %Welcome.visible: return
	get_node("/root/ViewerAudio").effect("ui_click")
	if $Plane/Art.visible and not bundle.audited_tree("screens","title_exit_fade",Bundle.SCREENS).is_empty():
		exiting = 2
		%Setup.disabled = true
	else: enter_home()


func _process(delta: float) -> void:
	elapsed += delta * 24.0
	var steps := floori(elapsed)
	if steps < 1: return
	elapsed -= steps
	if exiting > 0:
		exiting += steps
		if exiting >= 9:
			set_process(false)
			enter_home()
			return
	if not $Plane/Art.paint($Plane/Art.phase + steps,exiting):
		issue = "; ".join(skin.issues.values())
		show_welcome()


func enter_home() -> void:
	if passing or not is_inside_tree(): return
	var tree := get_tree()
	if not Navigation.begin(tree):
		if not language.preference_issue.is_empty(): show_welcome()
		return
	var next := Navigation.instance_for(tree,Navigation.HOME)
	if next == null: return
	next.session = session
	next.bundle = bundle
	next.store = store
	passing = true
	var error := Navigation.switch_to(tree,next)
	if error == OK: tree.set_meta(Navigation.FROM_MENU, true)
	else:
		passing = false
		issue = tr("Could not change scene: ") + error_string(error)
		show_welcome()


func _unhandled_key_input(event: InputEvent) -> void:
	if $Plane.visible and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		start_home()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and %Welcome.visible:
		%Language.select(language.LANGUAGES.keys().find(language.language))
		update_status()


func _exit_tree() -> void:
	if language.preference_result.is_connected(update_status): language.preference_result.disconnect(update_status)
	super()
	skin.clear()
	if not passing and session != null:
		get_node("/root/ViewerAudio").clear()
		get_node("/root/ViewerFonts").clear()
