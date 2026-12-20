extends Control

const Bundle = preload("res://common/bundle.gd")
const Clips = preload("res://common/ui_clips.gd")
const Numbers = preload("res://common/number_format.gd")
const NEWS_HEADLINE = preload("res://home/news_headline.tscn")
const NOMINAL := Vector2(900, 500)
# Registration, fixed16 scale and display order from the frame-11 stage contract.
const ROOTS := {
	"home_beats": [Vector2(90,41.15),59266,1], "top_bar": [Vector2(8,6.5),65536,3],
	"news_banner": [Vector2(682.1,75.9),60721,4], "gift_button": [Vector2(582.5,73.4),60721,5],
	"tool_strip": [Vector2(514,252.95),65536,6], "free_gems": [Vector2(87,414),65536,8],
	"slots": [Vector2(55.65,262.4),63587,9], "navigation": [Vector2(450.1,466.1),65536,10],
	"customizer": [Vector2(776.4,198.7),71862,11]}
const CARDS := {"cpresetsbt":"Presets", "cbodybt":"Body", "cheadbt":"Head", "cclothesbt":"Clothes",
	"cpropsbt":"Props", "cchatbt":"Chat", "cpetsbt":"Pets", "cobjectsbt":"Objects", "cprofilebt":"Profile"}
const TOOLS := {"slotsbt":"Slots", "bgbt":"Scene", "visiblebt":"Hide interface", "zoominbt":"Zoom in", "zoomoutbt":"Zoom out"}
const COUNTERS := {21:"gems",25:"gems",22:"level",26:"level",24:"gold",31:"gold",29:"xp_remaining"}
const WINDOWS := {"gift_panel":Vector2(1000.9,203.8), "news_panel":Vector2(1007.6,87.6),
	"slot_exchange":Vector2(1050.65,394), "player_profile":Vector2(1004.9,118.9)}
signal action(key: String, button: Button)
var hosts := {}
var controls := {}
var fields_ui := {}
var xp_placement := {}
var windows := {}
var source: Bundle
var news_frame := 1
var beats_frame := 1


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = NOMINAL
	for role: String in ROOTS:
		var node := Control.new()
		node.name = role
		node.mouse_filter = MOUSE_FILTER_IGNORE
		node.position = ROOTS[role][0]
		node.scale = Vector2.ONE * (ROOTS[role][1] / 65536.0)
		node.z_index = ROOTS[role][2]
		if role == "home_beats": node.modulate.a = 100.0/256
		add_child(node)
		hosts[role] = node
	# The native substitute for 25549 belongs above its tablet, at the same stage depth.
	move_child($Heading, -1)
	for role: String in WINDOWS:
		var host := Control.new()
		host.name = role
		host.position = WINDOWS[role]
		host.z_index = 13
		host.mouse_filter = MOUSE_FILTER_IGNORE
		host.hide()
		add_child(host)
		windows[role] = host


func fit(window: Vector2) -> void:
	if window.x <= 0 or window.y <= 0: return
	var k := minf(window.x / NOMINAL.x, window.y / NOMINAL.y)
	scale = Vector2.ONE * k
	position = (window - NOMINAL * k) / 2


static func matrix(p: Dictionary) -> Transform2D:
	var m: Dictionary = p.matrix
	return Transform2D(Vector2(m.a,m.b), Vector2(m.c,m.d), Vector2(m.tx,m.ty))


func target_rect(tree: Dictionary, p: Dictionary) -> Rect2:
	var box := Rect2()
	var index: Bundle.DrawData = source.indices[source.modules.ui.leaf_assets]
	for leaf: Dictionary in tree.layout.get(int(p.symbolId), []):
		var entry: Dictionary = index.assets.get(str(int(leaf.symbolId)), {})
		if not entry.is_empty():
			var r := matrix(leaf) * Rect2(entry.offset_x, entry.offset_y, entry.width, entry.height)
			box = box.merge(r) if box.has_area() else r
	return matrix(p) * box


func button_at(role: String, key: String, title: String, rect: Rect2, caption := false) -> void:
	var button: Button = NEWS_HEADLINE.instantiate() if key == "bannerbt" else Button.new()
	button.name = key
	Clips.hitbox(button)
	button.accessibility_name = title
	button.position = rect.position
	button.size = rect.size
	button.pressed.connect(func(): action.emit(key, button))
	hosts[role].add_child(button)
	controls[key] = button
	if caption:
		var label := Label.new()
		label.text = title
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 13)
		Clips.caption(label, true)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -22


func counter_rect(tree: Dictionary, p: Dictionary, foreground: int, extent: Vector2) -> Rect2:
	var placements := Bundle.placements(tree, tree.root)
	var origin := matrix(p).origin
	for sibling: Dictionary in placements:
		if int(sibling.depth) == foreground:
			origin = matrix(sibling).origin
			break
	for sibling: Dictionary in placements:
		var blocker := Rect2()
		if int(sibling.symbolId) in [24413,24414,25539]:
			blocker = source.hit_rect(tree, sibling)
		elif int(sibling.depth) in [25,26,27,29,31] and int(sibling.depth) != foreground:
			blocker = Rect2(matrix(sibling).origin, Vector2(1,18))
		if not blocker.has_area(): continue
		if blocker.end.x > origin.x and blocker.position.x < origin.x + extent.x and blocker.position.y >= origin.y + 9:
			extent.y = minf(extent.y, blocker.position.y - origin.y - 2)
		elif blocker.end.y > origin.y and blocker.position.y < origin.y + extent.y and blocker.position.x > origin.x:
			extent.x = minf(extent.x, blocker.position.x - origin.x - 3)
	return Rect2(matrix(p).origin, extent.max(Vector2.ONE))


func status_font_size(label: Label, text: String, area: Vector2) -> int:
	var font := label.get_theme_font("font")
	for font_size in range(13, 9, -1):
		if font.get_height(font_size) <= area.y and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 4 <= area.x:
			return font_size
	return 9


func bind(bundle: Bundle) -> void:
	if source == bundle: return
	for host: Control in windows.values(): host.hide()
	for button: Button in controls.values(): button.free()
	controls.clear()
	for label: Label in fields_ui.values(): label.free()
	fields_ui.clear()
	xp_placement.clear()
	source = bundle
	beats_frame = 1
	var news := source.ui_tree("news_banner")
	var count: int = news.get("frames", {}).get(25568, 0)
	news_frame = news.get("labels", {}).get(25568, {}).get("start", mini(count, 12) if count >= 11 else 1)
	for role: String in ["customizer", "tool_strip", "news_banner", "gift_button", "free_gems", "top_bar"]:
		var tree := source.ui_tree(role)
		if tree.is_empty(): continue
		for p: Dictionary in Bundle.placements(tree, tree.root, news_frame if role == "news_banner" else 1):
			if role == "top_bar" and int(p.depth) == 32 and int(p.symbolId) == 25539:
				xp_placement = p.duplicate()
			var is_name: bool = role == "top_bar" and p.instanceName is String and p.instanceName.to_lower().contains("name")
			var covered := bundle.texts != null and bundle.texts.entries.has(int(p.symbolId))
			if role == "top_bar" and not covered and (is_name or COUNTERS.has(int(p.depth))):
				var label := Label.new()
				label.name = "Field%d" % int(p.depth)
				label.theme_type_variation = &"UserLabel" if is_name else &"CounterLabel"
				label.position = Vector2(p.matrix.tx,p.matrix.ty)
				label.mouse_filter = MOUSE_FILTER_IGNORE
				label.add_theme_font_size_override("font_size", 16 if is_name else 13)
				label.max_lines_visible = 1
				if int(p.depth) in [21,22,23,24]: label.add_theme_color_override("font_color", Color.BLACK)
				else: Clips.caption(label, true)
				if int(p.depth) in [22,26,29]:
					var level: bool = int(p.depth) != 29
					var box := counter_rect(tree, p, 26 if level else 29, Vector2(74 if level else 106, 19))
					label.add_theme_constant_override("outline_size", 1)
					label.custom_minimum_size = box.size
					label.add_theme_font_size_override("font_size", status_font_size(label, "", box.size))
					label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					label.clip_text = true
				if is_name:
					label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
					label.size.x = counter_rect(tree, p, 27, Vector2(150,19)).size.x
					label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				hosts.top_bar.add_child(label)
				fields_ui[int(p.depth)] = label
			var gift := role == "gift_button" and int(p.symbolId) in [4277,24589]
			if not gift and not p.instanceName is String: continue
			var key: String = "gift" if gift else p.instanceName
			var names: Dictionary = CARDS if role == "customizer" else (TOOLS if role == "tool_strip" else {
				"bannerbt":"News", "newsrightbt":"Next news item", "adbt":"Rewards", "profilebt":"Player profile", "gembt":"Gem balance"})
			if not names.has(key) and not gift: continue
			var rect := target_rect(tree, p)
			var card_id := 25925 + CARDS.keys().find(key)
			var caption: bool = role == "customizer" and not (bundle.texts != null and bundle.texts.entries.has(card_id) and card_id in tree.leaves)
			if rect.has_area(): button_at(role, key, "Gifts" if gift else names[key], rect, caption)
	# Un registro parcial conserva la franja de lectura a la derecha del regalo.
	if not controls.has("bannerbt"): button_at("news_banner", "bannerbt", "News", Rect2(-75, -41, 243, 82))
	if not controls.has("newsrightbt"): button_at("news_banner", "newsrightbt", "Next news item", Rect2(169, -41, 52, 82))


func show_window(skin: Clips, role := "") -> void:
	for host: Control in windows.values(): host.hide()
	if role.is_empty() or not windows.has(role) or source == null: return
	var tree := source.ui_tree(role)
	if tree.is_empty() or tree.frames.get(tree.root, 0) < 2: return
	var host: Control = windows[role]
	host.visible = skin.registered_ui(host, role, Rect2(-host.position,NOMINAL), [], null, 2)


static func grouped(n: int) -> String:
	return Numbers.grouped(maxi(n, 0))


func show_economy(skin: Clips, values: Dictionary, slot_name: String) -> void:
	for depth: int in fields_ui:
		var key: String = COUNTERS.get(depth, "name")
		if key == "name": fields_ui[depth].text = slot_name
		elif values.is_empty(): fields_ui[depth].text = "—"
		elif key in ["gems", "gold"]: fields_ui[depth].text = grouped(values[key])
		else:
			var label: Label = fields_ui[depth]
			label.text = (tr("Level %d") if key == "level" else tr("XP: %d")) % values[key]
			label.add_theme_font_size_override("font_size", status_font_size(label, label.text, label.custom_minimum_size))
			label.reset_size()
	var view: Clips.DrawView = skin.views.get(hosts.top_bar)
	if xp_placement.is_empty() or view == null: return
	var authored := matrix(xp_placement)
	var live := authored
	live.x = Vector2(values.get("xp_ratio", 0.0), 0)
	var bounds := view.bounds
	# El DrawList ya está aplanado. Reemplazar sólo las hojas colocadas por 25539,
	# desde su matriz original en cada repintado (nunca reescalar el último sprite).
	for leaf: Dictionary in source.ui_tree("top_bar").layout.get(25539, []):
		var relative := matrix(leaf)
		for i in view.sprites.size():
			var cmd: Dictionary = view.batch.items[i]
			if view.sprites[i] != null and int(cmd.symbol_id) == int(leaf.symbolId) and matrix(cmd).is_equal_approx(authored * relative):
				var sprite := view.sprites[i]
				var xf := live * relative * view.batch.leaf_transform(str(int(cmd.symbol_id)))
				if sprite.transform != xf:
					sprite.transform = xf
					view.invalidate()
				bounds = bounds.merge(sprite.transform * Rect2(Vector2.ZERO,view.framing_size(cmd)))
	var host: Control = hosts.top_bar
	var box := bounds.intersection(Rect2(-host.position / host.scale, NOMINAL / host.scale))
	if box.has_area():
		view.position = box.position.floor()
		view.size = box.end.ceil() - view.position
		view.shared_bounds = Rect2(view.position,view.size)
		view.fit()


func paint(skin: Clips, session: RefCounted, active: int, fields: Dictionary, account := {}, language_only := false) -> void:
	bind(skin.bundle)
	for role: String in ROOTS:
		if language_only and role not in ["top_bar","navigation"]: continue
		var host: Control = hosts[role]
		var tree := source.ui_tree(role)
		host.visible = role == "news_banner" or not tree.is_empty()
		if tree.is_empty(): continue
		var overrides := []
		var root_frame := news_frame if role == "news_banner" else (beats_frame if role == "home_beats" else 1)
		for p: Dictionary in Bundle.placements(tree, tree.root, root_frame):
			var id := int(p.symbolId)
			var frame := 1
			if role == "top_bar" and id == 25447: frame = fields.avatarId
			elif role == "top_bar" and id == 25525: frame = fields.titleId
			elif role == "slots" and id == 25836: frame = active + 1
			elif role == "news_banner" and id == 25555:
				for child: Dictionary in tree.layout.get(id, []):
					if int(child.symbolId) == 25546:
						overrides.append({"path":[int(p.depth), int(child.depth)], "frame":fields.avatarId})
				continue
			else: continue
			overrides.append({"path":[int(p.depth)], "frame":frame})
		var aperture := Rect2(-host.position / host.scale, NOMINAL / host.scale)
		var values := preload("res://hub/navigation.gd").tab_fields() if role == "navigation" else {}
		if source.texts != null and role == "top_bar":
			var level := tr("Lv.%d") % int(account.level) if not account.is_empty() else "—"
			var xp := tr("XP: %s") % grouped(account.xp_remaining) if not account.is_empty() else "—"
			for key: String in ["gems", "gold", "name", "level"]:
				var value := str(fields.displayName).get_slice("\n",0) if key == "name" else level
				if key in ["gems","gold"]: value = grouped(account[key]) if not account.is_empty() else "—"
				values[key + "x"] = value
				values[key + "xx"] = value
			values.xpx = xp
		elif source.texts != null and role == "slots":
			for i in 10:
				var summary: Dictionary = session.call(&"get_slot_summary", i)
				if not summary.ok: skin.fail(host, role, str(summary.error)); return
				values["charslot%d.namex" % (i + 1)] = str(summary.displayName).get_slice("\n",0)
		skin.registered_ui(host, role, aperture, overrides, session, root_frame, values)
		if role == "news_banner" and skin.views.has(host): hide_carousel(skin.views[host])


func advance_beats(skin: Clips, ticks: int) -> String:
	var tree := source.ui_tree("home_beats")
	if tree.is_empty(): return ""
	var count: int = tree.frames[tree.root]
	if count < 2: return ""
	beats_frame = 1 + posmod(beats_frame - 1 + ticks, count)
	var host: Control = hosts.home_beats
	if not host.is_visible_in_tree(): return ""
	var aperture := Rect2(-host.position / host.scale, NOMINAL / host.scale)
	if not skin.registered_ui(host, "home_beats", aperture, [], null, beats_frame): return skin.issues.get("home_beats", "")
	return ""


func hide_carousel(view: Clips.DrawView) -> void:
	# Sólo el contenido bajo la máscara del carrusel; no la tableta, el título ni su avatar.
	for index in view.batch.masks.size():
		if not view.batch.masks[index].any(func(cmd): return int(cmd.symbol_id) == 25557): continue
		for i in view.batch.items.size():
			if view.enabled[i] and view.batch.items[i].masks.any(func(ref): return int(ref) == index):
				view.enabled[i] = false
				view.update_item(i)
