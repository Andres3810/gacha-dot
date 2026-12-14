extends ColorRect

const Catalog = preload("res://home/news_catalog.gd")
const Language = preload("res://common/i18n.gd")
const NewsArt = preload("res://home/news_art.gd")
var catalog: Catalog
var selected := -1
var opener: WeakRef
var outside_press := false
var art: NewsArt
@onready var language: Language = get_node("/root/I18n")


func open(data: Catalog, index: int, button: Button) -> void:
	catalog = data
	selected = mini(index, data.entries.size() - 1)
	opener = weakref(button)
	%Topics.item_selected.connect(select_article)
	%Close.pressed.connect(close)
	%Language.pressed.connect(func(): language.choose("es" if language.language == "en" else "en"))
	var home = get_parent()
	if home.stage.nominal:
		art = NewsArt.new(); add_child(art)
		if art.mount(self,home.bundle,home.plane.WINDOWS.news_panel):
			$Paper.hide(); color=Color.TRANSPARENT; refresh()
			(art.hits[selected % 6] if selected >= 0 else art.close_hit).grab_focus()
			return
		art.free(); art=null
	refresh()
	var stops: Array[Control] = [%Language, %Close]
	if selected >= 0:
		stops.push_front(%Scroll)
		stops.push_front(%Topics)
	for i in stops.size():
		var control := stops[i]
		var next := control.get_path_to(stops[(i + 1) % stops.size()])
		var prev := control.get_path_to(stops[i - 1])
		control.focus_next = next
		control.focus_previous = prev
		control.focus_neighbor_left = prev
		control.focus_neighbor_top = prev
		control.focus_neighbor_right = next
		control.focus_neighbor_bottom = next
	%Scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	(%Topics if selected >= 0 else %Close).grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and catalog != null: refresh.call_deferred()


func refresh() -> void:
	if art != null: art.refresh(); return
	var lang := language.language
	%Language.text = Language.LANGUAGES["en" if lang == "es" else "es"]
	%Language.accessibility_name = "%s: %s" % [tr("Language"), %Language.text]
	%Topics.accessibility_name = tr("News list")
	%Topics.clear()
	%Notice.visible = selected < 0
	%Pages.visible = selected >= 0
	if selected < 0:
		%Notice.text = catalog.empty_caption() if catalog.issue.is_empty() else tr("Invalid news catalog: %s") % catalog.issue
		return
	for row: Dictionary in catalog.entries:
		var index: int = %Topics.add_item(row[lang].title)
		%Topics.set_item_tooltip_enabled(index, false)
	%Topics.select(selected)
	%Topics.ensure_current_is_visible()
	show_article()


func select_article(index: int) -> void:
	selected = index
	%Scroll.scroll_vertical = 0
	show_article()


func show_article() -> void:
	var row := catalog.entries[selected]
	var lang := language.language
	%Meta.text = "%s  ·  %s" % [Catalog.date_caption(row.date, lang), row[lang].tag]
	%Headline.text = row[lang].title
	%Summary.text = row[lang].summary
	%Body.text = row[lang].body


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed: outside_press = true
		elif outside_press:
			outside_press = false
			if not (art.get_global_rect() if art != null else $Paper.get_global_rect()).has_point(get_global_transform_with_canvas()*event.position): close()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or catalog == null: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif %Scroll.has_focus() and event is InputEventKey and event.pressed:
		var delta: int
		match event.keycode:
			KEY_DOWN: delta = 32
			KEY_UP: delta = -32
			KEY_PAGEDOWN, KEY_SPACE: delta = int(%Scroll.size.y)
			KEY_PAGEUP: delta = -int(%Scroll.size.y)
			KEY_HOME: delta = -int(%Scroll.get_v_scroll_bar().max_value)
			KEY_END: delta = int(%Scroll.get_v_scroll_bar().max_value)
			_: return
		%Scroll.scroll_vertical += delta
		get_viewport().set_input_as_handled()


func close() -> void:
	hide()
	var previous: Button = opener.get_ref()
	if is_instance_valid(previous) and previous.is_visible_in_tree(): previous.grab_focus()
	queue_free()
