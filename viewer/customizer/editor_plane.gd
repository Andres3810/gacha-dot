extends Control

const Bundle = preload("res://common/bundle.gd")
const Clips = preload("res://common/ui_clips.gd")
const ModArt = preload("res://customizer/mod_art.gd")
const Stage = preload("res://common/editor_stage.gd")
const SafeArea = preload("res://common/safe_area.gd")
const NOMINAL := Stage.HOME_SIZE
const ROOTS := {"free_gems":Vector2(85,46), "editor_slot":Vector2(-227.05,82),
	"tool_strip":Vector2(298,252.95), "navigation":Vector2(450.1,466.1), "customizer":Vector2(776.4,198.7)}
const TOOLS := {"slotsbt":"View slots", "bgbt":"Background and foreground", "visiblebt":"Hide interface",
	"zoominbt":"Zoom in", "zoomoutbt":"Zoom out", "adbt":"Rewards", "leftbt":"Previous slot", "rightbt":"Next slot",
	"studiobts":"Studio", "undobt":"Undo", "standbt":"Stand", "savebt":"Export PNG"}
const CHANNELS := {"head":"skinRgb1", "eye1":"eye1Rgb1", "eye2":"eye2Rgb1", "c1":"rearHairRgb1",
	"c2":"rearHairRgb2", "c3":"hairTipsRgb", "c5":"rearHairRgb3"}
signal action(key: String)
var hosts := {}
var buttons := {}
var name_label: Label
var active_bundle: Bundle
var restore: Button
var status: Label
var timer: Timer


func _ready() -> void:
	size = NOMINAL
	for role: String in ROOTS:
		var host := Control.new()
		host.name = role
		host.mouse_filter = MOUSE_FILTER_IGNORE
		host.position = ROOTS[role]
		if role == "customizer": host.scale = Vector2.ONE * (71862.0/65536.0)
		add_child(host)
		hosts[role] = host
	status = Label.new()
	status.mouse_filter = MOUSE_FILTER_IGNORE
	status.position = Vector2(6, 62)
	status.size = Vector2(246, 28)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 14)
	Clips.caption(status, true)
	add_child(status)
	status.hide()
	timer = Timer.new()
	timer.one_shot = true
	timer.timeout.connect(status.hide)
	add_child(timer)
	restore = Button.new()
	restore.name = "Restore"
	if SafeArea.IOS.enabled:
		restore.position = Vector2(12, 12)
		restore.text = "Show interface"
	else:
		restore.size = NOMINAL
		Clips.hitbox(restore)
	restore.accessibility_name = "Show interface"
	restore.pressed.connect(action.emit.bind("visiblebt"))
	add_child(restore)
	restore.hide()


func fit(window: Vector2) -> void:
	var k := minf(window.x/NOMINAL.x, window.y/NOMINAL.y)
	scale = Vector2.ONE * k
	position = (window - NOMINAL * k) / 2


func notify(message: String) -> void:
	status.text = message
	if active_bundle != null and active_bundle.source_hash == Bundle.FontBank.SOURCE:
		print(message)
		return
	status.show()
	timer.start(4)


func clean(on: bool) -> void:
	for host: Control in hosts.values(): host.visible = not on
	status.hide()
	restore.visible = on


func bind_button(role: String, key: String, rect: Rect2) -> void:
	if not rect.has_area(): return
	var button := Button.new()
	button.name = key
	button.position = rect.position
	button.size = rect.size
	Clips.hitbox(button)
	button.accessibility_name = TOOLS[key]
	button.pressed.connect(action.emit.bind(key))
	hosts[role].add_child(button)
	buttons[key] = button


func bind(bundle: Bundle) -> void:
	if active_bundle == bundle: return
	for key: String in buttons.keys():
		buttons[key].free()
		buttons.erase(key)
	if is_instance_valid(name_label): name_label.free()
	active_bundle = bundle
	for role: String in ["editor_slot", "navigation", "tool_strip", "free_gems"]:
		var tree := bundle.ui_tree(role)
		var frame: int = {"editor_slot":2, "navigation":3}.get(role, 1)
		for p: Dictionary in Bundle.placements(tree, tree.get("root",0), frame):
			var key := str(p.instanceName)
			if p.visible == false: continue
			if key == "charx" and role == "editor_slot":
				var xf := Bundle.placement_matrix(p)
				var arrows := Rect2()
				for q: Dictionary in Bundle.placements(tree, int(p.symbolId)):
					if q.instanceName not in ["leftbt","rightbt"]: continue
					var r := xf * bundle.hit_rect(tree,q)
					bind_button(role,q.instanceName,r)
					arrows = arrows.merge(r) if arrows.has_area() else r
				if bundle.texts != null and bundle.texts.entries.has(25840) and 25840 in tree.leaves: continue
				name_label = Label.new()
				name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				name_label.theme_type_variation = &"UserLabel"
				name_label.mouse_filter = MOUSE_FILTER_IGNORE
				name_label.position = Vector2(arrows.position.x, xf.origin.y + 13)
				name_label.size = Vector2(arrows.size.x, 20)
				name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				name_label.max_lines_visible = 1
				name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				name_label.add_theme_font_size_override("font_size", 12)
				Clips.caption(name_label,true)
				hosts[role].add_child(name_label)
			elif TOOLS.has(key): bind_button(role,key,bundle.hit_rect(tree,p))


func paint(ui, panel_frame: int) -> void:
	bind(ui.bundle)
	for role: String in ROOTS:
		var tree := active_bundle.ui_tree(role)
		var host: Control = hosts[role]
		var frame: int = {"editor_slot":2, "navigation":3, "customizer":panel_frame}.get(role,1)
		host.visible = tree.get("frames",{}).get(tree.get("root",0),0) >= frame
		if not host.visible: continue
		var overrides := []
		if role == "customizer": overrides = ui.panel_controls.clip_overrides(ui, panel_frame)
		if role == "navigation" and ui.standing:
			for p: Dictionary in Bundle.placements(tree,25905,3):
				if p.instanceName == "standbt" and tree.frames.get(int(p.symbolId),0) >= 2:
					overrides.append({"path":[int(p.depth)],"frame":2})
		if role == "editor_slot":
			for p: Dictionary in Bundle.placements(tree,25842,2):
				if int(p.symbolId) != 25841: continue
				for q: Dictionary in Bundle.placements(tree,25841):
					if int(q.symbolId) != 25831: continue
					var path := [int(p.depth), int(q.depth)]
					var icon := clampi(ui.values.iconId, 1, tree.frames[25831])
					overrides.append({"path":path, "frame":icon})
					for channel: Dictionary in Bundle.placements(tree,25831,icon):
						if channel.instanceName == "c3" and channel.visible != false and tree.frames.has(int(channel.symbolId)):
							overrides.append({"path":path+[int(channel.depth)], "frame":clampi(ui.values.hairHighlightFrame,1,tree.frames[int(channel.symbolId)])})
		var aperture := Rect2(-host.position / host.scale, NOMINAL / host.scale)
		var text_values := {}
		if active_bundle.texts != null:
			if role == "editor_slot": text_values["charx.namex"] = str(ui.values.displayName).get_slice("\n",0)
			elif role == "customizer": text_values = ui.panel_controls.counters.values(ui.panel_controls)
		var inks := {}
		if role == "customizer": inks = ui.panel_controls.item_inks(ui,tree,frame,overrides)
		var objects := []; var decorate := Callable()
		if role == "customizer" and ui.panel_controls.section == 100 and active_bundle.source_hash == Bundle.FontBank.SOURCE:
			for i in range(1,31): objects.append(ui.panel_controls.object_record(i).duplicate())
			decorate = preload("res://customizer/object_grid.gd").draw.bind(ui.panel_controls,objects)
		elif role == "customizer":
			objects = ui.panel_controls.mod_previews(frame)
			if not objects.is_empty(): decorate = ModArt.replace.bind(active_bundle,"ui",tree,frame,overrides,objects)
		var painted: bool = ui.skin.registered_ui(host, role, aperture, overrides, null, frame, text_values, inks, 0, decorate, objects)
		if painted and role == "customizer" and ui.panel_controls.section in [100,103] and active_bundle.source_hash == Bundle.FontBank.SOURCE:
			preload("res://customizer/object_preview.gd").apply_masks(ui.skin.views[host])
		if painted and role == "editor_slot" and tree.frames.has(25831):
			var depths := {}
			for entry: Dictionary in overrides: depths[entry.path] = entry.frame
			var view = ui.skin.views[host]
			var channels := []
			portrait_leaves(tree,25842,frame,[],depths,"",channels)
			if channels.size() != view.batch.items.size():
				notify("The portrait color channels could not be resolved.")
				continue
			for i in channels.size():
				if channels[i] == "" or view.sprites[i] == null: continue
				var color := Color(str(ui.values[channels[i]]).trim_prefix("0x"))
				var cmd: Dictionary = view.batch.items[i]
				var mul: Array = cmd.color_transform.multipliers
				var add: Array = cmd.color_transform.offsets
				view.set_ink(view.sprites[i],"color_mul",Vector4(0,0,0,mul[3]))
				view.set_ink(view.sprites[i],"color_add",Vector4(color.r8,color.g8,color.b8,add[3]))
	if is_instance_valid(name_label): name_label.text = str(ui.values.displayName).get_slice("\n",0)


# 25842/25831 has no masks. Carry the named receiver through its own subtree;
# symbol IDs alone cannot distinguish the two instances of the same eye.
static func portrait_leaves(tree: Dictionary, id: int, frame: int, path: Array, states: Dictionary, channel: String, out: Array) -> void:
	for p: Dictionary in Bundle.placements(tree,id,frame):
		if p.visible == false: continue
		var child := int(p.symbolId)
		var current: String = CHANNELS.get(str(p.instanceName), "") if id == 25831 else channel
		if tree.frames.has(child):
			var branch := path + [int(p.depth)]
			portrait_leaves(tree,child,states.get(branch,1),branch,states,current,out)
		else: out.append(current)
