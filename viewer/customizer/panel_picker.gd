extends RefCounted

const Geometry = preload("res://customizer/panel_geometry.gd")
const Surface = preload("res://customizer/gallery_surface.gd")
const EntityPalette = preload("res://customizer/gallery_palette.gd")

const TouchEditor = preload("res://common/ios_editor.gd")

var window: Node
var box: VBoxContainer
var grid: GridContainer
var page_label: Label
var selection_label: Label
var page := 1
var per_page := 20
var maximum := 0
var chosen := 0
var choose: Callable
var preview: Callable
var surface: Surface
var palette: EntityPalette
var gallery_title := ""
var can_remove := false


func close() -> void:
	for overlay in [surface,palette]:
		if is_instance_valid(overlay):
			overlay.hide()
			overlay.queue_free()
	surface = null
	palette = null
	if is_instance_valid(window):
		window.hide()
		window.queue_free()
	window = null
	choose = Callable()
	preview = Callable()
	grid = null; page_label = null; selection_label = null; box = null


func open(host: Control, title: String, extent := Vector2i(490, 400)) -> void:
	close()
	if TouchEditor.SafeArea.IOS.enabled:
		var sheet := TouchEditor.new()
		window = sheet
		sheet.name = "Selector"
		sheet.mount(host, extent)
		box = VBoxContainer.new()
		sheet.panel.add_child(box)
		return
	window = Window.new()
	window.name = "Selector"
	window.title = title
	window.transient = true
	window.exclusive = true
	window.wrap_controls = false
	window.close_requested.connect(close)
	window.window_input.connect(func(event):
		if event.is_action_pressed("ui_cancel"): close())
	var inset := MarginContainer.new()
	window.add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]: inset.add_theme_constant_override("margin_" + side, 8)
	box = VBoxContainer.new()
	inset.add_child(box)
	host.add_child(window)
	var room: Vector2i = host.get_viewport_rect().size
	window.popup_centered(extent.min(room))


func button(parent: Control, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.accessibility_name = text
	if window is TouchEditor: b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func label(text: String, parent := box) -> Label:
	var caption := Label.new()
	caption.text = text
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(caption)
	return caption


func keyboard(entry: TextEdit, row: Control) -> void:
	if not window is TouchEditor: return
	entry.virtual_keyboard_show_on_focus = true
	window.input = entry
	button(row, "Move", window.move)


func text_input(host: Control, title: String, before: String, callback: Callable) -> void:
	open(host, title, Vector2i(430, 225))
	label(title)
	var entry := TextEdit.new()
	entry.text = before
	entry.size_flags_vertical = Control.SIZE_EXPAND_FILL
	entry.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(entry)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	keyboard(entry, buttons)
	button(buttons, "Apply", func():
		if window is TouchEditor and entry.has_ime_text(): return
		if callback.call(entry.text): close()
		elif window is TouchEditor: entry.grab_focus())
	button(buttons, "Cancel", close)
	entry.grab_focus()


func gallery(host: Control, title: String, count: int, current: int, removable: bool, callback: Callable,
		art := Callable(), slots := 20) -> void:
	if count <= 0: return
	open(host, title)
	maximum = count
	can_remove = removable
	per_page = slots
	chosen = current
	page = clampi(ceili(float(current) / slots), 1, ceili(float(count) / slots))
	choose = callback
	preview = art
	selection_label = label(tr("Selected: %d / %d") % [chosen,maximum])
	selection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grid = GridContainer.new()
	grid.columns = 6 if slots == 18 or slots == 24 else 5
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	button(bar, "Previous", turn.bind(-1))
	page_label = Label.new()
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(page_label)
	button(bar, "Next", turn.bind(1))
	if removable: button(bar, "Remove", apply.bind(0))
	button(bar, "Close", close)
	show_page()


func registered(host: Control, bundle: Geometry.Bundle, section: int, member: String, frame: int, title: String,
		count: int, current: int, removable: bool, callback: Callable, group := 0, colors := [], mod_ink := {}) -> bool:
	close()
	var next := Surface.new()
	if not next.prepare(host,bundle,section,member,frame):
		next.free(); return false
	surface = next
	maximum = count; chosen = current; choose = callback; gallery_title = title; can_remove = removable
	surface.group = group; surface.colors = colors; surface.mod_ink = mod_ink; per_page = surface.slots
	page = clampi(ceili(float(current)/per_page),1,ceili(float(count)/per_page))
	surface.picked.connect(func(i): apply((page-1)*per_page+i if i else 0))
	surface.paged.connect(turn); surface.dismissed.connect(close)
	surface.setup(removable,count)
	if not surface.render(page,maximum,chosen,title,removable):
		close(); return false
	surface.activate()
	return true


func entity_colors(host: Control, bundle: Geometry.Bundle, channel: int, colors: PackedStringArray, record: Dictionary, change: Callable) -> bool:
	close()
	var next := EntityPalette.new()
	if not next.open(host,bundle,channel,colors,record,change):
		next.free(); return false
	palette = next
	palette.dismissed.connect(close)
	palette.activate()
	return true


func preset_info(host: Control, bundle: Geometry.Bundle, section: int, pick: int, confirm: Callable) -> bool:
	close()
	var next := Surface.new()
	if not next.prepare(host,bundle,section,"aboutpreset",2):
		next.free(); return false
	surface = next
	surface.direct_target("closebt",tr("Close"),close)
	surface.direct_target("usepresetbt",tr("Apply"),func(): close(); confirm.call())
	var edits := []
	surface.state(edits,"aboutx",pick)
	if not surface.buttons.has_all(["closebt","usepresetbt"]) or not surface.paint(edits,{},{}):
		close(); return false
	surface.dismissed.connect(close)
	surface.activate()
	return true


func turn(delta: int) -> void:
	if not is_instance_valid(surface) and not is_instance_valid(grid): return
	page = wrapi(page + delta, 1, ceili(float(maximum) / per_page) + 1)
	if is_instance_valid(surface):
		if not surface.render(page,maximum,chosen,gallery_title,can_remove): close()
		return
	show_page()


func show_page() -> void:
	for old in grid.get_children():
		grid.remove_child(old)
		old.queue_free()
	page_label.text = "%d / %d" % [page, ceili(float(maximum) / per_page)]
	for i in per_page:
		var n := (page - 1) * per_page + i + 1
		var b := button(grid, str(n) if n <= maximum else "", apply.bind(n))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.disabled = n > maximum
		b.toggle_mode = true
		b.set_pressed_no_signal(n == chosen)
		b.accessibility_name = tr("Option %d") % n
		if n <= maximum and preview.is_valid():
			preview.call(b, n)
			if b.get_child_count():
				b.text = ""
				var tag := Label.new()
				tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tag.text = str(n)
				tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				tag.add_theme_font_size_override("font_size", 12)
				b.add_child(tag)
				tag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				tag.offset_top = -18


func apply(value: int) -> void:
	if value < 0 or value > maximum or (value == 0 and not can_remove): return
	if is_instance_valid(surface):
		var opened := surface
		var focus := opened.get_viewport().gui_get_focus_owner()
		if not choose.is_valid(): return
		var applied: bool = choose.call(value)
		if opened != surface: return
		if not applied:
			opened.render(page,maximum,chosen,gallery_title,can_remove)
			return
		chosen = value
		if opened.symbol == 26532 or (opened.symbol == 28000 and opened.frame != 4): close()
		else:
			opened.get_parent().move_child(opened,-1)
			if not opened.render(page,maximum,chosen,gallery_title,can_remove): close(); return
			if is_instance_valid(focus) and opened.is_ancestor_of(focus): focus.grab_focus()
		return
	var current := window
	if choose.is_valid() and choose.call(value) and current == window: close()
