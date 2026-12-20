extends Control

signal changed
signal closed

const Bundle = preload("res://common/bundle.gd")
const UIClips = preload("res://common/ui_clips.gd")
const STAGE := Rect2(0, 0, 900, 500)
const BG_REGISTER := Vector2(1067.8, 65.65)
const TAB_KEYS := ["mainbt", "subbt", "outlinebt", "extrabt"]
const TAB_MARKERS := [1, 2, 4, 164]
const BATCH_TINT := &"stage_picker_batch_tint"
const BATCH_CAPTIONS := {"tintallcolorbt":"RGB", "tintalldownbt":"", "tintallupbt":"",
	"tintallcharbt":"Tint\ncharacter", "tintallpetsbt":"Tint\npets", "tintallobjectsbt":"Tint\nobjects",
	"outlineallcharbt":"Outline\ncharacter", "outlineallpetsbt":"Outline\npets", "outlineallobjectsbt":"Outline\nobjects"}
const COLOR_BUTTONS := {"tintcolorbt":440, "bgcolorbt1":441, "bgcolorbt2":442, "fgtintcolorbt":443}
const COLOR_CHIPS := {"tintcolorx":440, "colorx1":441, "colorx2":442, "fgtintcolorx":443}
const STEPS := {
	"moveleftbt":[241,-1,-300,300], "moverightbt":[241,1,-300,300],
	"moveupbt":[242,-1,-200,200], "movedownbt":[242,1,-200,200],
	"scaleleftbt":[243,-1,1,20], "scalerightbt":[243,1,1,20],
	"scaleupbt":[244,1,1,20], "scaledownbt":[244,-1,1,20],
	"tintdownbt":[245,-1,0,20], "tintupbt":[245,1,0,20],
	"fgtintdownbt":[247,-1,0,20], "fgtintupbt":[247,1,0,20],
}
const TITLES := {"closebt":"Close", "closebta":"Close", "bgbt":"Background", "fgbt":"Foreground",
	"pageleftbt":"Previous page", "fgpageleftbt":"Previous page", "pagerightbt":"Next page", "fgpagerightbt":"Next page",
	"moveleftbt":"Move left", "moverightbt":"Move right", "moveupbt":"Move up", "movedownbt":"Move down",
	"scaleleftbt":"Narrower", "scalerightbt":"Wider", "scaleupbt":"Taller", "scaledownbt":"Shorter",
	"tintdownbt":"Less tint", "tintupbt":"More tint", "fgtintdownbt":"Less tint", "fgtintupbt":"More tint",
	"tintcolorbt":"Tint color", "fgtintcolorbt":"Tint color", "bgcolorbt1":"Main color", "bgcolorbt2":"Secondary color"}

# Ordinales (desde 1) de los dos bloqueos de la rueda; no son los RGB admitidos por el importador.
const BLOCK_A := [10,11,12,13,14,15,16,17,18,32,33,34,35,36,37,38,39,56,57,58,59,77,78,79,80,98,99,100,119,120,121,140,141,142,161,162,163,220,221,222,223,224,225,226,227,228,243,244,245,246,247,248,267,268]
const BLOCK_B := [39,60,80,81,101,102,122,123,143,144,164,165,182,183,184,185,186,203,204,205,206,207,243,249,264,269,270,285,288,289,290,291,306,309,310,311,312,327,330,331,332,333]
const CLOTHING := [346,349,364,367]

var bundle: Bundle
var session: RefCounted
var clips := UIClips.new()
var art: Control
var targets: Control
var tree := {}
var members := {}
var buttons := {}
var fields := {}
var catalog: Array
var colors := PackedStringArray()
var slot := 0
var bg_frame := 2
var bg_page := 1
var palette := false
var return_to_bg := false
var channels: Array = []
var tab := 0
var blocked := 3
var closing := false
var previous_focus: WeakRef
var notice: Label
var batch_rgb := "0x020202"
var batch_step := 0
var batch_palette := false


func open_background(source: Bundle, _skin: UIClips, state: RefCounted) -> void:
	if not begin(source, state): return
	set_mode(2, true)


func open_palette(source: Bundle, _skin: UIClips, state: RefCounted, indices: Array) -> void:
	if begin(source, state): show_palette(indices)


func begin(source: Bundle, state: RefCounted) -> bool:
	if source == null or state == null or art != null:
		close()
		return false
	bundle = source
	session = state
	clips.bind(bundle)
	slot = session.call(&"get_active_slot")
	catalog = session.call(&"get_field_catalog")
	var result: Dictionary = session.call(&"get_all_fields", slot)
	if not result.ok:
		close()
		return false
	fields = result.fields
	var batch: Dictionary = session.get_meta(BATCH_TINT, {})
	batch_rgb = batch.get("rgb", value(434))
	batch_step = clampi(batch.get("step", value(95)), 0, 20)
	colors = session.call(&"get_ui_palette").ui
	position = STAGE.position
	size = STAGE.size
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	if get_parent(): get_parent().move_child(self, -1)
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus: previous_focus = weakref(focus)
	focus_mode = FOCUS_ALL
	art = Control.new()
	art.name = "Registro"
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	targets = Control.new()
	targets.name = "Receptores"
	targets.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(targets)
	notice = Label.new()
	notice.mouse_filter = MOUSE_FILTER_IGNORE
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override("font_size", 14)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("191c30f5")
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: panel.set_content_margin(side, 4)
	notice.add_theme_stylebox_override("normal", panel)
	add_child(notice)
	notice.hide()
	if is_inside_tree(): grab_focus()
	return true


func load_surface(role: String, frame: int, origin: Vector2) -> bool:
	notice.hide()
	for b: Control in targets.get_children():
		targets.remove_child(b)
		b.queue_free()
	buttons.clear()
	members.clear()
	art.position = origin
	targets.position = origin
	tree = bundle.ui_tree(role)
	if not tree.is_empty():
		for p: Dictionary in Bundle.placements(tree, tree.root, frame):
			if p.instanceName is String and p.get("visible") != false: members[p.instanceName] = p
	if members.is_empty():
		close()
		return false
	return true


func button(key: String, title: String, callback: Callable) -> void:
	var box := bundle.hit_rect(tree, members[key])
	box = box.intersection(Rect2(-art.position, STAGE.size))
	if not box.has_area(): return
	var b := Button.new()
	b.name = key
	UIClips.hitbox(b)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.accessibility_name = title
	b.position = box.position
	b.size = box.size
	b.pressed.connect(callback)
	targets.add_child(b)
	buttons[key] = b


func set_mode(frame: int, reset_page: bool) -> void:
	palette = false
	bg_frame = frame
	if not load_surface("background_picker", frame, BG_REGISTER): return
	if reset_page: bg_page = clampi(ceili(float(scene_id()) / page_size()), 1, page_count())
	for key: String in members:
		var n := ordinal(key, "bgbt" if frame == 2 else "fgbt")
		if n > 0 and n <= page_size(): button(key, "", choose_scene.bind(n))
		elif TITLES.has(key): button(key, TITLES[key], bg_action.bind(key))
		elif BATCH_CAPTIONS.has(key):
			var label: String = tr(BATCH_CAPTIONS[key]).replace("\n", " ")
			if key == "tintalldownbt": label = "Lower the strength of the tint to apply"
			if key == "tintallupbt": label = "Raise the strength of the tint to apply"
			if key == "tintallcolorbt": label = "Choose the color of the tint to apply"
			button(key, label, batch_action.bind(key))
	refresh_background()


static func ordinal(key: String, prefix: String) -> int:
	if not key.begins_with(prefix): return 0
	var suffix := key.trim_prefix(prefix)
	return suffix.to_int() if suffix.is_valid_int() else 0


func page_size() -> int:
	return 15 if bg_frame == 2 else 20


func scene_id() -> int:
	var state: Dictionary = session.call(&"get_scene_state")
	return state.background if bg_frame == 2 else maxi(1, state.foreground)


func scene_count() -> int:
	if bg_frame == 3: return mini(40, tree.frames.get(25648, 40))
	return mini(495, int(tree.frames.get(28247, 33)) * page_size())


func page_count() -> int:
	return maxi(1, ceili(float(scene_count()) / page_size()))


func scene_available(id: int) -> bool:
	if id < 1 or id > scene_count(): return false
	var role := "foreground" if bg_frame == 3 else ("base" if id >= 2 and id <= 30 else "backdrop")
	if not bundle.modules.get("backgrounds", {}).get("timelines", {}).has(role): return false
	var bank := bundle.tree_for(role)
	return id <= int(bank.frames.get(25648 if bg_frame == 3 else bank.root, 0))


func override_frame(overrides: Array, key: String, frame: int) -> void:
	if members.has(key): overrides.append({"path":[int(members[key].depth)], "frame":frame})


func refresh_background() -> void:
	var overrides := []
	var start := (bg_page - 1) * page_size()
	var selected := scene_id() - start
	if bg_frame == 2: override_frame(overrides, "overpic", bg_page)
	var marker := "selectx" if bg_frame == 2 else "fgselectx"
	if members.has(marker):
		var empty: int = tree.frames.get(int(members[marker].symbolId), 1)
		override_frame(overrides, marker, selected if selected > 0 and selected <= page_size() else empty)
	for n in range(1, page_size() + 1):
		var id := start + n
		var key := ("bgbt" if bg_frame == 2 else "fgbt") + str(n)
		if buttons.has(key):
			var b: Button = buttons[key]
			b.disabled = not scene_available(id)
			b.accessibility_name = (tr("Background %d") if bg_frame == 2 else tr("Foreground %d")) % id
		var sample := "fg%d" % n
		if bg_frame != 3 or not members.has(sample): continue
		if id == 1 or id > scene_count():
			override_frame(overrides, sample, 2)
		else:
			var p: Dictionary = members[sample]
			for q: Dictionary in Bundle.placements(tree, int(p.symbolId)):
				if q.instanceName == "fgx": overrides.append({"path":[int(p.depth),int(q.depth)], "frame":id})
	var values := {"pagenum":"%d / %d" % [bg_page,page_count()],"movetext":"X %d   Y %d" % [value(241),value(242)],"scaletext":"X %d%%   Y %d%%" % [scale_percent(value(243)),scale_percent(value(244))]}
	var tint_key := "tinttext" if bg_frame == 2 else "fgtinttext"
	values[tint_key] = tr("Tint %d%%") % (int(value(245 if bg_frame == 2 else 247))*5)
	paint("background_picker", bg_frame, overrides, values)
	for key: String in ["bgbt", "fgbt"]:
		if buttons.has(key): caption(buttons[key], TITLES[key])
	for key: String in BATCH_CAPTIONS:
		if buttons.has(key): caption(buttons[key], BATCH_CAPTIONS[key])
	if buttons.has("tintallupbt"):
		buttons.tintallupbt.accessibility_name = tr("More tint (%d%%)") % (batch_step * 5)
	if buttons.has("tintalldownbt"):
		buttons.tintalldownbt.accessibility_name = tr("Less tint (%d%%)") % (batch_step * 5)
	for key: String in ["pagenum", "movetext", "scaletext", "tinttext", "fgtinttext"]:
		if bundle.source_hash == Bundle.FontBank.SOURCE: break
		if not members.has(key): continue
		var p: Dictionary = members[key].matrix
		var label: Label = targets.get_node_or_null(key)
		if not label:
			label = Label.new()
			label.name = key
			label.position = Vector2(p.tx, p.ty)
			label.mouse_filter = MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", 14)
			UIClips.caption(label, true)
			targets.add_child(label)
		match key:
			"pagenum":
				label.text = "%d / %d" % [bg_page, page_count()]
				var arrow: Button = buttons.get("pageleftbt" if bg_frame == 2 else "fgpageleftbt")
				if arrow:
					label.position.x = arrow.position.x
					label.size.x = arrow.size.x
					label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			"movetext": label.text = "X %d   Y %d" % [value(241), value(242)]
			"scaletext": label.text = "X %d%%   Y %d%%" % [scale_percent(value(243)), scale_percent(value(244))]
			_: label.text = tr("Tint %d%%") % (int(value(245 if bg_frame == 2 else 247)) * 5)


static func scale_percent(step: int) -> int:
	return 100 + (step - (1 if step <= 11 else 21)) * 5


func choose_scene(n: int) -> void:
	var id := (bg_page - 1) * page_size() + n
	if not scene_available(id): return
	var fg := bg_frame == 3
	var key := 246 if fg else 240
	var setter := &"set_foreground" if fg else &"set_background"
	var old: Dictionary = session.call(&"get_scene_state")
	var target := 0 if fg and id == 1 else id
	if old["foreground" if fg else "background"] == target and value(key) == id: return
	var reply: Dictionary = session.call(setter, target)
	if not reply.ok: return
	if not write_fields([key], id):
		session.call(setter, old.foreground if fg else old.background)
		return
	refresh_background()
	changed.emit()


func bg_action(key: String) -> void:
	if key == "closebt": close(); return
	if key in ["bgbt", "fgbt"]: set_mode(2 if key == "bgbt" else 3, true); return
	if "page" in key:
		bg_page = wrapi(bg_page + (1 if "right" in key else -1), 1, page_count() + 1)
		refresh_background()
	elif COLOR_BUTTONS.has(key):
		return_to_bg = true
		show_palette([COLOR_BUTTONS[key]])
	elif STEPS.has(key):
		var s: Array = STEPS[key]
		var next := int(value(s[0])) + int(s[1])
		next = wrapi(next, s[2], s[3]+1) if s[0] in [243,244] else clampi(next, s[2], s[3])
		if value(s[0]) != next and write_fields([s[0]], next):
			refresh_background()
			changed.emit()


func batch_action(key: String) -> void:
	match key:
		"tintallcolorbt":
			batch_palette = true
			return_to_bg = true
			show_palette([434])
		"tintalldownbt", "tintallupbt":
			batch_step = clampi(batch_step + (1 if key == "tintallupbt" else -1), 0, 20)
			session.set_meta(BATCH_TINT, {"rgb":batch_rgb, "step":batch_step})
			refresh_background()
			feedback(tr("Tint ready: %d%%. Choose “Tint character” to apply it to the active slot.") % (batch_step * 5))
		"tintallcharbt":
			if (value(434) != batch_rgb or value(95) != batch_step) and assign({434:batch_rgb, 95:batch_step}):
				feedback(tr("Tint applied to the character in slot %d (%d%%). Other slots are unchanged.") % [slot+1, batch_step*5])
				changed.emit()
		"outlineallcharbt":
			var on := int(value(96)) != 1
			if write_fields([96], 1 if on else 2):
				feedback(tr("Outline of the character in slot %d: %s. Other slots are unchanged.") % [slot+1, "visible" if on else tr("hidden")])
				changed.emit()
		_:
			var entities := tr("all pets") if "pets" in key else tr("all objects")
			var edit := tr("The outline") if "outline" in key else tr("The tint")
			feedback(tr("%s cannot be applied to %s from this picker.") % [edit, entities])


func feedback(message: String) -> void:
	if bundle.source_hash == Bundle.FontBank.SOURCE:
		print(message)
		return
	notice.position = Vector2(10,64) if palette else Vector2(70,403)
	notice.size = Vector2(300 if palette else 760, 0)
	notice.text = message
	notice.show()


func value(index: int) -> Variant:
	return fields[catalog[index].name]


func write_fields(indices: Array, v: Variant) -> bool:
	var edits := {}
	for i: int in indices: edits[i] = v
	return assign(edits)


func assign(edits: Dictionary) -> bool:
	var reply: Dictionary = session.call(&"set_fields", slot, edits)
	if not reply.ok:
		feedback(preload("res://common/player_message.gd").problem(str(reply.error),"Could not update this character."))
		return false
	for i: int in edits: fields[catalog[i].name] = edits[i]
	return true


# indices son los destinos de UN canal (incluidas réplicas bilaterales o por lote),
# no los números de pestaña. Conservar la misma réplica al cambiar de canal.
func select_family(indices: Array) -> bool:
	channels.clear()
	tab = 0
	if indices.is_empty(): return false
	for i in indices:
		if not i is int or i < 0 or i >= catalog.size() or catalog[i].type != "rgb": return false
	var first: int = indices[0]
	var name_field: String = catalog[first].name
	var order: Array = [0]
	if first in range(436, 440):
		order = [436-first, 437-first, 438-first, 439-first]
	elif first in [441,442]: order = [441-first, 442-first]
	elif name_field.right(1) in ["1", "2", "3"] and "Rgb" in name_field:
		var suffix := name_field.right(1).to_int()
		var base := first - suffix + 1
		var third: bool = base + 2 < catalog.size() and catalog[base+2].name == name_field.left(-1) + "3"
		order = [1-suffix,3-suffix,2-suffix] if third else [1-suffix,2-suffix]
	for delta: int in order:
		if delta == 0: tab = channels.size()
		var destinations := []
		for i: int in indices:
			var target := i + delta
			if target < 0 or target >= catalog.size() or catalog[target].type != "rgb": return false
			destinations.append(target)
		channels.append(destinations)
	return true


func show_palette(indices: Array) -> void:
	if not select_family(indices) or colors.size() != 336:
		close()
		return
	palette = true
	if not load_surface("palette", 2, Vector2.ZERO): return
	for key: String in members:
		var n := ordinal(key, "colorbt")
		if n > 0 and n <= colors.size(): button(key, "#" + colors[n-1], choose_rgb.bind(n))
		elif key == "closebta": button(key, TITLES[key], back)
		elif key == "removebt":
			button(key, "Remove: this color field cannot be empty", feedback.bind("This field stores a color. The palette cannot remove the piece or clear the channel."))
			if buttons.has(key): caption(buttons[key], "Remove")
		elif key in TAB_KEYS:
			var i := TAB_KEYS.find(key)
			if i < channels.size(): button(key, tr("Channel %d") % (i+1), select_tab.bind(i))
			else:
				var title: String = ["Main", "Sec.", "Border", "Extra"][i]
				var reason := tr("This swatch has no extra “%s” tab.") % tr(title)
				button(key, reason, feedback.bind(reason))
				if buttons.has(key):
					caption(buttons[key], tr(title) + " —")
					buttons[key].modulate = Color("afb3c6")
	select_tab(tab)


func block_frame() -> int:
	var index: int = channels[tab][0]
	var other := CLOTHING if index == 279 else ([279] if index in CLOTHING else [])
	var result := 3
	for i: int in other:
		var n := colors.find(str(value(i)).trim_prefix("0x")) + 1
		if n in BLOCK_A: return 1
		if n in BLOCK_B: result = 2
	return result


func select_tab(i: int) -> void:
	notice.hide()
	tab = i
	blocked = block_frame()
	for n in range(1, colors.size()+1):
		var b: Button = buttons.get("colorbt%d" % n)
		if b: b.disabled = (blocked == 1 and n in BLOCK_A) or (blocked == 2 and n in BLOCK_B)
	refresh_palette()


func refresh_palette() -> void:
	var overrides := []
	var selected := colors.find(palette_rgb(tab).trim_prefix("0x"))
	override_frame(overrides, "coloron", selected + 1 if selected >= 0 else 337)
	override_frame(overrides, "selectx", TAB_MARKERS[tab])
	var layout := int([3,4,1,7][channels.size()-1])
	if channels.size() == 2 and int(channels[0][0]) not in [326,441]: layout = 2
	override_frame(overrides, "colorsx", layout)
	override_frame(overrides, "blockcolor", blocked)
	paint("palette", 2, overrides)
	for i in channels.size():
		var b: Button = buttons.get(TAB_KEYS[i])
		if not b: continue
		var field_name: String = catalog[channels[i][0]].name
		b.accessibility_name = "%s · %s" % [tr("Tint to apply") if batch_palette else field_name, palette_rgb(i)]
		var text := ["Main", "Sec.", "Border", "Extra"][i] as String
		if layout == 2 and i == 1: text = "Border"
		if layout == 7: text = ["Name", "Text", "Bubble", "Bubble 2"][i]
		caption(b, text)


func choose_rgb(n: int) -> void:
	if (blocked == 1 and n in BLOCK_A) or (blocked == 2 and n in BLOCK_B): return
	notice.hide()
	if batch_palette:
		batch_rgb = "0x" + colors[n-1]
		session.set_meta(BATCH_TINT, {"rgb":batch_rgb, "step":batch_step})
		refresh_palette()
	elif channels[tab].any(func(i): return value(i) != "0x" + colors[n-1]) and write_fields(channels[tab], "0x" + colors[n-1]):
		refresh_palette()
		changed.emit()


func palette_rgb(i: int) -> String:
	return batch_rgb if batch_palette else value(channels[i][0])


func paint(role: String, frame: int, overrides: Array, values := {}) -> void:
	var painted := clips.registered_ui(art, role, Rect2(-art.position, STAGE.size), overrides, session, frame, values)
	if Bundle.Sandbox.IOS.enabled and (not painted or not buttons.has("closebta" if palette else "closebt")):
		if not targets.has_node("Cancel"):
			var area := Rect2(Vector2(10,10) - targets.position, Vector2(160,42))
			preload("res://common/safe_area.gd").action(targets, "Cancel", back, area).name = "Cancel"
	if not painted: return
	var view: UIClips.DrawView = clips.views[art]
	# La cobertura interior de la máscara de miniatura es 2/255, no su opacidad.
	for mask: int in view.mask_views:
		var mask_view: SubViewport = view.mask_views[mask]
		for j in view.batch.masks[mask].size():
			if int(view.batch.masks[mask][j].symbol_id) == 28298:
				view.set_ink(mask_view.get_child(j),"geometry_mask",true)
	var chips := {}
	if palette:
		for i in channels.size():
			var b: Button = buttons.get(TAB_KEYS[i])
			if b: chips[TAB_KEYS[i]] = [b.get_rect(), palette_rgb(i)]
	else:
		for key: String in COLOR_CHIPS:
			if members.has(key): chips[key] = [bundle.hit_rect(tree, members[key]), value(COLOR_CHIPS[key])]
		if buttons.has("tintallcolorbt"): chips["batch"] = [buttons.tintallcolorbt.get_rect(), batch_rgb]
	for i in view.sprites.size():
		var sprite: Sprite2D = view.sprites[i]
		if sprite == null: continue
		var cmd: Dictionary = view.batch.items[i]
		if int(cmd.symbol_id) == (28316 if palette else 26514):
			for chip_key: String in chips:
				var chip_data: Array = chips[chip_key]
				if not chip_data[0].has_point(Vector2(cmd.matrix.tx,cmd.matrix.ty)): continue
				var c := Color(str(chip_data[1]).trim_prefix("0x"))
				view.set_ink(sprite,"color_mul",Vector4(0,0,0,cmd.color_transform.multipliers[3]))
				view.set_ink(sprite,"color_add",Vector4(c.r8,c.g8,c.b8,cmd.color_transform.offsets[3]))
				break


func caption(b: Button, text: String) -> void:
	if bundle.source_hash == Bundle.FontBank.SOURCE: return
	b.text = text
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 14)
	UIClips.caption(b, true)


func _input(event: InputEvent) -> void:
	if closing or not art or not is_visible_in_tree(): return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var focus := get_viewport().gui_get_focus_owner()
		var order := buttons.values().filter(func(b: Button): return not b.disabled)
		if order.is_empty(): return
		var step := -1 if event.is_action_pressed("ui_focus_prev") else 1
		order[posmod(order.find(focus) + step, order.size())].grab_focus()
		get_viewport().set_input_as_handled()


func back() -> void:
	if palette and return_to_bg:
		return_to_bg = false
		batch_palette = false
		set_mode(bg_frame, false)
	else: close()


func close() -> void:
	if closing: return
	closing = true
	clips.clear()
	hide()
	if previous_focus and is_instance_valid(previous_focus.get_ref()) and previous_focus.get_ref().is_visible_in_tree():
		previous_focus.get_ref().grab_focus()
	queue_free()
	closed.emit()


func _exit_tree() -> void:
	# También se puede desalojar toda la pantalla sin pulsar Cerrar.
	clips.clear()
