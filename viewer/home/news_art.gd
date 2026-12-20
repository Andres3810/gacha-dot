extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const AREA := Rect2(0,0,900,500)
var skin := Clips.new()
var host: Control
var hits: Array[Button] = []
var captions: Array[Label] = []
var close_hit: Button
var reader
var page := 0
var marker_depth := -1
var inks := {}


func mount(panel: Control, source: Bundle, registration: Vector2) -> bool:
	reader = panel
	var tree := source.ui_tree("news_panel")
	if tree.get("frames",{}).get(28117,0) < 2 or source.texts == null: return false
	var placements := Bundle.placements(tree,28117,2)
	var receivers := {}; var body := Rect2()
	for p: Dictionary in placements:
		var id := int(p.symbolId); var xf := Bundle.placement_matrix(p)
		if p.instanceName is String: receivers[p.instanceName] = source.hit_rect(tree,p)
		if p.instanceName == "pageon": marker_depth=int(p.depth)
		if id==28086:
			body = source.edit_box(id,xf); inks[id]=[[xf,{"text_value":""}]]
		if id in [25560,25562,25563,25564,25565,25566,28085]: inks.get_or_add(id,[]).append([xf,{"hide":true}])
	if not body.has_area() or not receivers.has("closebt"): return false
	for i in 6:
		if not receivers.has("newsbt%d"%(i+1)): return false
	size = AREA.size; clip_contents = true; host = Control.new()
	host.position = registration; host.mouse_filter = MOUSE_FILTER_IGNORE; add_child(host)
	skin.bind(source)
	if not paint(): return false
	var scroll: ScrollContainer = reader.get_node("%Scroll")
	reader.get_node("%Headline").hide()
	scroll.get_node("Article/Rule").hide(); scroll.reparent(host,false)
	scroll.position = body.position; scroll.size = body.size
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	for i in 6:
		var rect: Rect2 = receivers["newsbt%d"%(i+1)]
		var hit := button_at(rect); hits.append(hit); hit.pressed.connect(select.bind(i))
		var label := Label.new(); label.mouse_filter=MOUSE_FILTER_IGNORE; label.clip_text=true
		label.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED; label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; label.add_theme_font_size_override("font_size",15)
		hit.add_child(label); label.set_anchors_and_offsets_preset(PRESET_FULL_RECT); captions.append(label)
	close_hit = button_at(receivers.closebt); close_hit.accessibility_name=tr("Close"); close_hit.pressed.connect(reader.close)
	reader.resized.connect(fit); fit(); return true


func button_at(rect: Rect2) -> Button:
	var button := Button.new(); Clips.hitbox(button); button.position=rect.position; button.size=rect.size
	host.add_child(button); return button


func fit() -> void:
	var k := minf(reader.size.x/AREA.size.x,reader.size.y/AREA.size.y)
	scale=Vector2.ONE*k; position=(reader.size-AREA.size*k)/2


func paint() -> bool:
	var rows: Array = reader.catalog.entries
	var text: String = rows[reader.selected][reader.language.language].title if reader.selected>=0 else reader.catalog.empty_caption()
	var overrides := []
	if marker_depth >= 0:
		overrides.append({"path":[marker_depth],"frame":1+maxi(0,reader.selected)%(4 if rows.size()>6 else 6)})
	return skin.registered_ui(host,"news_panel",Rect2(-host.position,AREA.size),overrides,null,2,{"titlex":text},inks)


func refresh() -> void:
	paint()
	var rows: Array = reader.catalog.entries
	var more := rows.size() > 6
	var page_size := 4 if more else 6
	for i in 6:
		var idx := page*page_size+i
		var label := ""
		if more and i>=4: label = "‹" if i==4 else "›"
		elif idx < rows.size(): label = rows[idx][reader.language.language].title
		hits[i].disabled = label.is_empty(); hits[i].accessibility_name=label; captions[i].text=label
		captions[i].modulate = Color("8ee8ff") if idx==reader.selected and i<page_size else Color.WHITE
	if rows.is_empty():
		for key in ["%Meta","%Summary","%Body"]: reader.get_node(key).text=""
	else: reader.show_article()
	var order: Array[Control] = []; order.assign(hits.filter(func(b): return not b.disabled))
	order.append(reader.get_node("%Scroll")); order.append(close_hit)
	for i in order.size():
		order[i].focus_next=order[i].get_path_to(order[(i+1)%order.size()]); order[i].focus_previous=order[i].get_path_to(order[i-1])


func select(i: int) -> void:
	var total: int = reader.catalog.entries.size()
	if total>6 and i>=4:
		page=posmod(page+(-1 if i==4 else 1),ceili(total/4.0)); i=0
	reader.selected=page*4+i; reader.get_node("%Scroll").scroll_vertical=0; refresh()


func _exit_tree() -> void:
	skin.clear()
