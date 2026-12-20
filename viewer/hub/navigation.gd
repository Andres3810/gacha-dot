extends Button

const IOS = preload("res://common/ios_policy.gd")
const NATIVE_CLASSES := [&"CharaEngine", &"CharaEditorSession", &"CombatSession", &"GachaSession",
	&"UnitsSession", &"MemoryMatchSession", &"MascotWhackSession", &"LemoYuniDanceSession", &"UsagiVsNekoSession"]
const HUB := "res://hub/hub.tscn"
const HOME := "res://home/home.tscn"
const STUDIO := "res://studio/studio.tscn"
const GACHA := "res://gacha/gacha.tscn"
const UNITS := "res://units/units.tscn"
const BATTLE := "res://combat/combat.tscn"
const COMBAT_CONTEXT := &"viewer_combat_session"
const TITLE := "res://title/title.tscn"
const RETURN_HOME := &"viewer_return_home"
const RETURN_ARCADE := &"viewer_return_arcade"
const EXTENSION := "res://native/chara.gdextension"
const GAMES := {
	"Mascot Whack!": ["res://minigames/mascot_whack.tscn", &"MascotWhackSession"],
	"Lemo & Yuni Dance!": ["res://minigames/lemo_yuni_dance.tscn", &"LemoYuniDanceSession"],
	"Memory Match": ["res://minigames/memory_match.tscn", &"MemoryMatchSession"],
	"Usagi vs. Neko": ["res://minigames/usagi_vs_neko.tscn", &"UsagiVsNekoSession"],
	"Battle": [BATTLE, &"CombatSession"],
}
const INSPECTOR := "res://scenes/main.tscn"
const INSPECTOR_FLAGS := ["--timelines", "--leaves", "--offline-code", "--offline-file", "--compat"]
const FROM_MENU := &"viewer_navigated"
const TRANSITION := &"viewer_scene_pending"
const ENTRY_TAB := &"viewer_entry_tab"
const TABS := {"home":"Home", "studio":"Studio", "units":"Units", "gacha":"Gacha", "battle":"Battle", "minigames":"Mini Games", "options":"Options"}
const TAB_PATHS := {"home":HOME,"studio":STUDIO,"units":UNITS,"gacha":GACHA,"battle":BATTLE,"minigames":HOME,"options":HOME}

@export_file("*.tscn") var destination := HUB
var from_home := false


static func tab_fields() -> Dictionary:
	var fields := {}
	for key: String in TABS:
		for suffix in ["text","textx"]:
			fields["tex."+("games" if key == "minigames" else key)+suffix] = str(TranslationServer.translate(TABS[key]))
	return fields


static func tab_available(bundle: RefCounted, key: String) -> bool:
	match key:
		"units": return can_use(&"UnitsSession") and bundle.modules.has_all(["units","units_data","combat_data"])
		"gacha": return can_use(&"GachaSession") and not bundle.gacha_data.is_empty()
		"battle": return can_use(&"CombatSession")
	return TABS.has(key)


static func open_tab(source: Node, key: String) -> void:
	if not is_instance_valid(source) or not source.is_inside_tree() or not TABS.has(key): return
	var tree := source.get_tree()
	if source != tree.current_scene or tree.has_meta(TRANSITION): return
	match source.scene_file_path:
		GACHA:
			if source.phase not in ["selector","unavailable"] or source.busy or source.rates or source.notice_frame: return
		UNITS:
			if source.busy or source.modal != "": return
		BATTLE:
			if source.plane == null:
				if source.board.get("phase","") not in ["menu","card"]: return
			elif source.plane.stage_frame not in [32,37,40,43,46,47] or source.plane.modal_key != "" or source.board.get("phase") == "fighting": return
		HOME: pass
		_: return # Studio, round, results, editor and title screens have their own exit flows.
	if not tab_available(source.bundle,key): return
	var path: String = TAB_PATHS[key]
	if source.scene_file_path == path:
		if path == HOME: source.select_home_tab(key)
		return
	open_destination(tree,path,path not in [HOME,STUDIO],source.bundle,false,key)


static func can_use(type: StringName) -> bool:
	return ClassDB.class_exists(type) and ClassDB.can_instantiate(type)


static func native_ready() -> bool:
	return NATIVE_CLASSES.all(can_use)


static func load_native_if_present() -> void:
	# On device only the packaged, statically registered extension is valid.
	# The XCFramework is a link input, never a path to open at runtime.
	if IOS.enabled and (native_ready() or OS.has_feature("ios")): return
	if GDExtensionManager.is_extension_loaded(EXTENSION) or not FileAccess.file_exists(EXTENSION):
		return
	var descriptor := ConfigFile.new()
	var error := descriptor.load(EXTENSION)
	if error != OK:
		push_error("Could not read %s: %s" % [EXTENSION, error_string(error)])
		return
	for features in descriptor.get_section_keys("libraries"):
		if Array(features.split(".")).all(OS.has_feature):
			var library: String = descriptor.get_value("libraries", features)
			# Android loads the shared object from the APK's lib/<ABI>, not res://.
			if OS.has_feature("android") or FileAccess.file_exists(library):
				var result := GDExtensionManager.load_extension(EXTENSION)
				if result not in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED]:
					push_error("Could not load %s (LoadStatus %d)." % [EXTENSION, result])
			return


static func add_games(parent: Control, available: bool, return_home := false) -> void:
	for title: String in GAMES:
		var button := new()
		button.text = title
		button.destination = GAMES[title][0]
		button.from_home = return_home
		button.disabled = not available or not can_use(GAMES[title][1])
		parent.add_child(button)


static func launch_args(tree: SceneTree) -> PackedStringArray:
	# Los argumentos pertenecen al arranque, no a las escenas elegidas después.
	return PackedStringArray() if tree.has_meta(FROM_MENU) else OS.get_cmdline_user_args()


static func begin(tree: SceneTree) -> bool:
	if tree == null or tree.has_meta(TRANSITION): return false
	tree.set_meta(TRANSITION,true)
	var source := tree.current_scene
	var prefs := tree.root.get_node("I18n")
	if source != null and source.has_method("flush_pending_saves_sync") and not source.flush_pending_saves_sync():
		tree.remove_meta(TRANSITION)
		return false
	if not prefs.flush_pending():
		if source != null and source.has_node("%SaveStatus"): source.get_node("%SaveStatus").text = preload("res://common/player_message.gd").problem(prefs.preference_issue,"Could not save settings.")
		else: push_error(prefs.preference_issue)
		tree.remove_meta(TRANSITION)
		return false
	return true


static func instance_for(tree: SceneTree, path: String, scene: PackedScene = null) -> Node:
	if scene == null and ResourceLoader.exists(path,"PackedScene"): scene = load(path) as PackedScene
	var next := scene.instantiate() if scene else null
	if next == null:
		tree.remove_meta(TRANSITION)
		push_error("Could not open %s" % path)
	return next


static func switch_to(tree: SceneTree, next: Node) -> Error:
	var err := tree.change_scene_to_node(next)
	if err == OK:
		if IOS.enabled: IOS.trim()
		tree.scene_changed.connect(tree.remove_meta.bind(TRANSITION),CONNECT_ONE_SHOT)
	else:
		push_error("Could not open %s: %s" % [next.scene_file_path,error_string(err)])
		next.free()
		tree.remove_meta(TRANSITION)
	return err


static func change_scene(tree: SceneTree, path: String) -> Error:
	if not begin(tree): return ERR_BUSY
	var next := instance_for(tree,path)
	return switch_to(tree,next) if next else ERR_CANT_OPEN


static func inspector_at_launch(tree: SceneTree) -> bool:
	if IOS.enabled: return false
	var args := launch_args(tree)
	for i in range(0, args.size(), 2):
		if args[i] in INSPECTOR_FLAGS:
			return true
	return false


static func open_inspector(tree: SceneTree) -> void:
	if IOS.enabled: return
	if change_scene(tree, INSPECTOR) not in [OK, ERR_BUSY]:
		tree.quit(1)


func _ready() -> void:
	if destination == HUB and get_tree().has_meta(RETURN_HOME):
		destination = HOME
		text = "Back to Mini Games" if get_tree().has_meta(RETURN_ARCADE) else "Back to Home"
		accessibility_description = text
	pressed.connect(navigate)


func navigate() -> void:
	if is_inside_tree(): open_destination(get_tree(), destination, from_home)


static func open_destination(tree: SceneTree, path: String, return_home: bool, bundle: RefCounted = null, secret_fight := false, tab := "") -> void:
	if not begin(tree): return
	var source := tree.current_scene
	var next := instance_for(tree,path)
	if next == null: return
	var restoring := path in [HOME,STUDIO] and source != null and source.has_meta(RETURN_HOME)
	# Only a game's ordinary Back follows its launch origin. A tab is an explicit destination.
	var arcade := tab.is_empty() and source != null and source.has_meta(RETURN_ARCADE)
	if arcade and (path == HOME or return_home): next.set_meta(RETURN_ARCADE, true)
	if tab != "": next.set_meta(ENTRY_TAB,tab)
	var editor_hub := source != null and path == HUB and source.has_method("open_editor")
	var hub_home := source != null and source.scene_file_path == HUB and path == HOME
	if (editor_hub or hub_home) and source.session != null and not source.bundle.modules.is_empty():
		next.bundle = source.bundle
		next.session = source.session
		next.store = source.store
		next.animation_time = source.animation_time
		source.passing_audio = true
	elif hub_home and not source.bundle.hub_manifest.is_empty():
		next.hub_assets = source.bundle
		source.passing_audio = true
	elif bundle != null and "bundle" in next:
		next.bundle = bundle
	var context := {}
	if source != null and source.has_meta(RETURN_HOME): context = source.get_meta(RETURN_HOME)
	elif source != null and source.scene_file_path in [HOME,STUDIO] and (tab != "" or (bundle != null and not bundle.modules.is_empty())):
		context = {"session":source.session,"store":source.store,"animation_time":source.animation_time,"home_zoom":source.home_zoom,"account":source.account}
		if source.scene_file_path == HOME and source.stage.nominal: context.home_zoom = source.stage.zoom_step
	if not context.is_empty():
		if restoring or (tab != "" and path in [HOME,STUDIO]):
			next.bundle = source.bundle
			for property: String in context: next.set(property,context[property])
			if path == HOME: next.stage_return = true
		elif return_home: next.set_meta(RETURN_HOME,context)
	if path == UNITS and source != null and source.scene_file_path == GAMES.Battle[0] and source.real_party:
		next.set_meta(COMBAT_CONTEXT,source.session)
	if path == GAMES.Battle[0] and source != null and source.scene_file_path == UNITS:
		if source.has_meta(COMBAT_CONTEXT): next.set_meta(COMBAT_CONTEXT,source.get_meta(COMBAT_CONTEXT))
		next.secret_fight = secret_fight
	if source != null and "passing_audio" in source and (tab != "" or path in [GACHA,UNITS] or source.scene_file_path == UNITS): source.passing_audio = true
	if switch_to(tree,next) == OK:
		tree.set_meta(FROM_MENU, true)
		if arcade and return_home: tree.set_meta(RETURN_ARCADE, true)
		elif tree.has_meta(RETURN_ARCADE): tree.remove_meta(RETURN_ARCADE)
		if return_home:
			tree.set_meta(RETURN_HOME, true)
		elif tree.has_meta(RETURN_HOME):
			tree.remove_meta(RETURN_HOME)
	elif source != null and "passing_audio" in source: source.passing_audio = false
