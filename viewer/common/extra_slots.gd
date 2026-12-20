extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Visuals = preload("res://customizer/item_visuals.gd")
const ROLE := "slot_exchange"
const AREA := Rect2(0,0,900,500)
const PER_PAGE := 45
const MODES := ["swap", "full", "clothes", "hair", "colors"]
const BUTTONS := ["swapbt", "copybt", "copyclothesbt", "copyhairbt", "copycolorsbt"]
const CAPTIONS := ["Swap with reserve", "Copy character", "Copy clothes", "Copy hair", "Copy colors"]
signal closed

var role := ROLE
var page := 0
var mode := 0
var colors := 1
var selected := -1
var art := Control.new()
var clips := Clips.new()
var ui: Control
var tree := {}
var hits := {}
var bar_items := []
var bar_textures := {}
var bar_revision := 0
var static_bar_size := 0
var issue := ""
var closing := false


func open(screen: Control) -> bool:
	ui = screen
	name = "ExtraSlots"
	size = AREA.size
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	z_index = 20
	art.position = preload("res://home/home_plane.gd").WINDOWS.slot_exchange
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	if ui.session == null or not ui.session.has_method(&"swap_reserve"):
		issue = tr("Update the native library to use extra slots."); return false
	tree = ui.bundle.ui_tree(ROLE)
	if ui.bundle.texts == null or tree.get("frames",{}).get(28161,0) != 2:
		issue = tr("This bundle lacks the extra slots screen."); return false
	clips.bind(ui.bundle)
	if not add_hit("closebt","closebt",close) or not add_hit("pagebt","pagebt",turn_page): return false
	for i in BUTTONS.size():
		if not add_hit(BUTTONS[i],BUTTONS[i],change_mode.bind(i)): return false
	for i in 10:
		var key := "slotbt%d" % (i+1)
		if not add_hit(key,"charbar."+key,choose_active.bind(i)): return false
	for i in PER_PAGE:
		var key := "extraslot%d" % (i+1)
		if not add_hit(key,key+".bt",choose_reserve.bind(i)): return false
	if not read_active_bar() or not paint(): return false
	get_viewport().gui_focus_changed.connect(keep_focus)
	hits.closebt.grab_focus()
	return true


func add_hit(key: String, path: String, action: Callable) -> bool:
	var members := path.split(".")
	var parent := {"id":28161,"xf":Transform2D.IDENTITY}
	if members.size() > 1: parent = Visuals.locate(tree,2,".".join(members.slice(0,-1)))
	var p := Visuals.Geometry.named(tree,parent.id,2 if members.size() == 1 else 1,members[-1]) if not parent.is_empty() else {}
	var box: Rect2 = parent.xf * ui.bundle.hit_rect(tree,p) if not p.is_empty() else Rect2()
	if not box.has_area():
		issue = tr("This bundle lacks the extra slots screen.") + " " + path; return false
	var button := Button.new(); button.name = key
	Clips.hitbox(button)
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.position = box.position; button.size = box.size
	button.pressed.connect(action); art.add_child(button); hits[key] = button
	return true


func read_active_bar() -> bool:
	var bar := Visuals.locate(tree,2,"charbar")
	var slots: Dictionary = ui.bundle.ui_tree("slots")
	if slots.is_empty() or bar.get("id") != 25837:
		issue = tr("This bundle lacks the extra slots screen."); return false
	var engine: RefCounted = ui.bundle.clip_engine(slots)
	if engine == null: issue = ui.bundle.error; return false
	if static_bar_size == 0:
		var nominal: Dictionary = engine.compose_clip(25837,1,[])
		if not nominal.ok: issue = str(nominal.error); return false
		static_bar_size = nominal.draw_list.items.size()
	var live: Dictionary = ui.session.compose_slot_bar(engine)
	if not live.ok: issue = str(live.error); return false
	var data: Bundle.DrawData = ui.bundle.prepare_module("ui",live.draw_list)
	if not data.error.is_empty(): issue = data.error; return false
	var names := {}
	for i in 10:
		var result: Dictionary = ui.session.get_slot_summary(i)
		if not result.ok: issue = str(result.error); return false
		var character_name := str(result.displayName).get_slice("\n",0)
		names["charslot%d.namex" % (i+1)] = character_name
		hits["slotbt%d" % (i+1)].accessibility_name = "%d · %s" % [i+1,character_name]
	issue = clips.place_text(names,slots,1,data)
	if not issue.is_empty(): return false
	for cmd: Dictionary in data.items:
		var xf: Transform2D = bar.xf * Bundle.placement_matrix(cmd)
		cmd.matrix = {"a":xf.x.x,"b":xf.x.y,"c":xf.y.x,"d":xf.y.y,"tx":xf.origin.x,"ty":xf.origin.y}
	bar_items = data.items; bar_textures = data.mod_textures; bar_revision += 1
	return true


# Insert the same native portraits Home renders at charbar's authored depth, not in ten viewports.
func embed_bar(data: Bundle.DrawData) -> String:
	var first := data.items.find_custom(func(cmd): return int(cmd.symbol_id) == 25681)
	var end := first+static_bar_size
	if first < 0 or end >= data.items.size() or data.items[end].symbol_id != 28157:
		return tr("This bundle lacks the extra slots screen.") + " charbar"
	data.items = data.items.slice(0,first) + bar_items + data.items.slice(end)
	data.mod_textures.merge(bar_textures,true)
	return ""


func paint() -> bool:
	var result: Dictionary = ui.session.get_reserve_summaries()
	if not result.ok: issue = str(result.error); return false
	var overrides := []
	for pair: Array in [["textmode",mode+1],["selectx",mode+1],["copycol",colors]]:
		var at := Visuals.locate(tree,2,pair[0])
		if at.is_empty(): issue = tr("This bundle lacks the extra slots screen.") + " " + str(pair[0]); return false
		overrides.append({"path":at.path,"frame":pair[1]})
	var values := {"pagexx": (tr("Page %d") % (page+1) + "/2") if issue.is_empty() else player_issue()}
	var inks := {}
	for i in PER_PAGE:
		var key := "extraslot%d" % (i+1)
		var index := PER_PAGE*page+i
		var label := str(result.summaries[index].label).get_slice("\n",0)
		values[key+".namex"] = label
		hits[key].accessibility_name = tr("Reserve %d") % (index+1) + " · " + label
		if index == selected:
			var tile := Visuals.locate(tree,2,key)
			for p: Dictionary in Bundle.placements(tree,tile.id):
				if p.symbolId == 28158: inks.get_or_add(28158,[]).append([tile.xf*Bundle.placement_matrix(p),{"strength":0.45,"tint":Color.GOLD}])
	hits.closebt.accessibility_name = tr("Close"); hits.pagebt.accessibility_name = tr("Next page")
	for i in BUTTONS.size(): hits[BUTTONS[i]].accessibility_name = tr(CAPTIONS[i])
	if not clips.registered_ui(art,ROLE,art.get_transform().affine_inverse()*AREA,overrides,null,2,values,inks,0,embed_bar,[bar_revision]):
		issue = clips.issues.get(ROLE,tr("This bundle lacks the extra slots screen.")); return false
	return true


func refresh() -> void:
	if not paint(): ui.save_status(player_issue())


func player_issue() -> String:
	return preload("res://common/player_message.gd").problem(issue,"Could not update this character.")


func choose_active(i: int) -> void:
	issue = ""
	var result: Dictionary = ui.session.set_active_slot(i)
	if not result.ok: issue = str(result.error)
	else:
		ui.refresh_reserve_actor()
		if not read_active_bar(): ui.save_status(player_issue())
		else: issue = ui.save(false)
	ui.audio.effect("ui_click")
	refresh()


func choose_reserve(cell: int) -> void:
	var reserve := page*PER_PAGE+cell
	issue = ui.transfer_reserve(ui.session.get_active_slot(),reserve,MODES[mode],colors)
	if issue.is_empty():
		selected = reserve
		ui.refresh_reserve_actor()
		if not read_active_bar(): ui.save_status(player_issue())
	else: ui.save_status(player_issue())
	ui.audio.effect("ui_click")
	refresh()


func change_mode(i: int) -> void:
	issue = ""
	if i == 4:
		colors = colors % 3 + 1
		if colors == 3: mode = 4
		elif colors == 1: mode = 0
	else: mode = i
	ui.audio.effect("ui_click"); refresh()


func turn_page() -> void:
	issue = ""; page = 1-page
	refresh()


func keep_focus(control: Control) -> void:
	if not closing and is_visible_in_tree() and control != self and not is_ancestor_of(control): hits.closebt.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled(); close()


func close() -> void:
	if closing: return
	closing = true; hide(); ui.audio.effect("ui_close"); closed.emit(); queue_free()


func _exit_tree() -> void:
	clips.clear()
