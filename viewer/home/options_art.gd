extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const LAYERS := [
	["options_beats",667.15,247.95,65536], ["options_toggle",284.8,131.1,62280],
	["options_toggle",284.8,191.95,62280], ["options_toggle",284.8,253.1,62280],
	["options_toggle",284.8,313.9,62280], ["options_panel",538.9,235.95,72272],
	["options_header_plate",712.7,36.8,50925], ["options_header",711.1,34.6,65536],
	["options_labels",447.7,251.95,72272]]
const STATUS_FIELDS := ["FolderPath","BundleStatus","SaveStatus","AudioStatus","InterfaceStatus"]
var hits := {}
var art_mode := false
var phase := 0
var layers: Array[Control] = []
var status_ink: Array[Sprite2D] = []
var status_stamp := []
var choices := ""
var choice_hits: Array[Button] = []
var drag_start := Vector2.ZERO
var dragged := false


func _ready() -> void:
	for layer: Array in LAYERS:
		var node := Control.new(); node.mouse_filter = MOUSE_FILTER_IGNORE
		node.position = Vector2(layer[1],layer[2]); node.scale = Vector2.ONE * (layer[3]/65536.0)
		add_child(node); layers.append(node)
	for row in [["MuteBGM","BGM"],["MuteSFX","SFX"],["PauseAnimation"],["Language"],["FPSLimit"]]:
		var y: int = {"MuteBGM":131,"MuteSFX":192,"PauseAnimation":253,"Language":314,"FPSLimit":375}[row[0]]
		if row.size() == 2:
			add_hit(row[0],Rect2(136,y-24,151,48)); add_hit(row[1],Rect2(287,y-24,76,48)); add_hit(row[1]+"Up",Rect2(363,y-24,72,48))
			for key: String in [row[1],row[1]+"Up"]: hits[key].gui_input.connect(volume_drag.bind(hits[key],row[1]))
		else: add_hit(row[0],Rect2(136,y-24,299,48))
	for pair in [["Choose","Reload"],["Clear","Save"],["BackToTitle","BackToHub"]]:
		var y: int = {"Choose":131,"Clear":192,"BackToTitle":314}[pair[0]]
		add_hit(pair[0],Rect2(463,y-24,152,48)); add_hit(pair[1],Rect2(615,y-24,150,48))
	add_hit("OptionsClose",Rect2(463,351,302,48))
	add_hit("Advanced",Rect2(463,229,302,48))
	for i in 5:
		var b := Button.new(); b.position = Vector2(136,107+61*i); b.size = Vector2(299,48)
		Clips.hitbox(b); add_child(b); choice_hits.append(b); b.hide(); b.pressed.connect(select_choice.bind(i))
	visibility_changed.connect(func(): if not is_visible_in_tree(): choices = "")


func add_hit(key: String, area: Rect2) -> void:
	var b := Button.new(); b.name = key; b.position = area.position; b.size = area.size
	Clips.hitbox(b); add_child(b); hits[key] = b
	b.pressed.connect(activate.bind(key))


func volume_drag(event: InputEvent, hit: Button, key: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		drag_start = hit.position+event.position; dragged = false
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var point: Vector2 = hit.position+event.position
		if dragged or point.distance_to(drag_start) > 3:
			dragged = true
			get_node("%"+key).value = roundi(100 * clampf((point.x-287)/148,0,1))


func dismiss_choices() -> bool:
	if not Bundle.Sandbox.IOS.enabled or choices.is_empty(): return false
	var origin: Button = hits[choices]
	choices = ""
	owner.refresh_options_art()
	if origin.is_visible_in_tree(): origin.grab_focus()
	return true


func activate(key: String) -> void:
	if dismiss_choices(): return
	var base := key.trim_suffix("Up")
	var control: Control = get_node("%"+base)
	if Bundle.Sandbox.IOS.enabled and control is BaseButton and control.disabled: return
	if control is OptionButton:
		choices = base
	elif control is Slider:
		if dragged: dragged = false; return
		control.value = clampf(control.value + (1 if key.ends_with("Up") else -1),control.min_value,control.max_value)
	elif control is CheckButton: control.button_pressed = not control.button_pressed
	else: control.pressed.emit()
	if is_inside_tree() and visible: owner.refresh_options_art()
	if control is OptionButton: choice_hits[control.selected].grab_focus()


func select_choice(index: int) -> void:
	var control: OptionButton = get_node("%"+choices); var hit: Button = hits[choices]
	choices = ""; control.select(index); control.item_selected.emit(index)
	owner.refresh_options_art(); hit.grab_focus()


func render(skin: Clips, prefs: Dictionary, paused: bool) -> bool:
	var available := not skin.bundle.audited_tree("screens","options_panel",Bundle.SCREENS).is_empty()
	var lang = get_node("/root/I18n")
	var labels := {"bgmtxt":"BGM %s    |    −  %d%%  +" % [tr("Off" if prefs.mute_bgm else "On"),prefs.bgm],
		"sfxtxt":"SFX %s    |    −  %d%%  +" % [tr("Off" if prefs.mute_sfx else "On"),prefs.sfx],
		"lagtxt":tr("Pause animation")+": "+tr("On" if paused else "Off"),"lantext":tr("Language")+": "+str(lang.LANGUAGES[lang.language]),
		"returntext":tr("FPS limit")+": "+(str(lang.fps_limit) if lang.fps_limit else tr("Unlimited")),
		"datatext":tr("Select Folder")+"  |  "+tr("Reload"),"checktext":tr("Clear selection")+"  |  "+tr("Save slots"),
		"replaytext":tr("Advanced"),"creditstext":tr("Back to title")+"  |  "+tr("Hub and tools"),"exittext":tr("Close")}
	if Bundle.Sandbox.IOS.enabled:
		labels.datatext = tr("Use local data")+"  |  "+tr("Reload")
		labels.checktext = tr("Use built-in")+"  |  "+tr("Save slots")
	var selector := get_node("%"+choices) as OptionButton if not choices.is_empty() else null
	for i in choice_hits.size():
		var key: String = ["bgmtxt","sfxtxt","lagtxt","lantext","returntext"][i]
		choice_hits[i].visible = selector != null and i < selector.item_count
		if selector != null:
			labels[key] = tr(selector.get_item_text(i)) if i < selector.item_count else ""
			choice_hits[i].accessibility_name = labels[key]
	if available:
		for i in LAYERS.size():
			var role: String = LAYERS[i][0]; var tree := skin.bundle.audited_tree("screens",role,Bundle.SCREENS)
			if tree.is_empty(): continue
			var state := 1; var children := []
			if role == "options_beats" and tree.frames[tree.root] >= 2:
				state = 2
				for p: Dictionary in Bundle.placements(tree,tree.root,2):
					if p.symbolId == 24517: children.append({"path":[int(p.depth)],"frame":1 + phase % int(tree.frames[24517])})
			if i == 1 and not prefs.mute_bgm or i == 2 and not prefs.mute_sfx or i == 3 and not paused: state = mini(2,tree.frames[tree.root])
			var values := labels if role == "options_labels" else ({"textx":tr("Options")} if role == "options_header" else {})
			if not skin.screen_layer(layers[i],role,state,children,values): available = false; break
	visible = available; art_mode = available
	for group: String in ["Base","Settings","Library","Routes","ProfilerHint"]: get_parent().get_node(group).visible = not available
	if available:
		for key: String in hits:
			var source: Control = get_node("%"+key.trim_suffix("Up"))
			hits[key].visible = selector == null or hits[key].position.x >= 450
			var caption := str(source.accessibility_name)
			if caption.is_empty() and source is Button: caption = source.text
			if key == "FPSLimit": caption = "FPS limit"
			caption = tr(caption)
			if source is Slider: caption += " +" if key.ends_with("Up") else " −"
			hits[key].accessibility_name = caption
			hits[key].disabled = source.disabled if source is BaseButton else false
		show_status(skin.bundle)
	else: clear_status()
	return available


func clear_status() -> void:
	for ink in status_ink: ink.free()
	status_ink.clear(); status_stamp.clear()


func show_status(bundle: Bundle) -> void:
	if bundle.texts == null or not bundle.texts.entries.has(28752): return
	var lines := []; var stamp := [bundle.texts,TranslationServer.get_locale()]
	for key: String in STATUS_FIELDS:
		var value: String = get_node("%"+key).text
		lines.append(tr("Game Data") + ": " + value if key == "FolderPath" else value)
	stamp.append_array(lines)
	if status_stamp == stamp: return
	clear_status(); status_stamp = stamp
	var boxes := [Rect2(72,398,756,22),Rect2(20,8,500,23),Rect2(20,32,500,23),Rect2(20,57,246,23),Rect2(266,57,254,23)]
	for i in lines.size():
		if lines[i].is_empty(): continue
		var box: Rect2 = boxes[i]; var row: Dictionary = bundle.texts.entries[28752].duplicate()
		row.bounds = [0,0,box.size.x,box.size.y]; row.font_height = 16
		var ink := Clips.DrawView.TextLeaf.new(); add_child(ink); status_ink.append(ink)
		ink.configure(row,{"text_value":lines[i],"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":box.position.x,"ty":box.position.y}},bundle.fonts,"options_labels",true)
