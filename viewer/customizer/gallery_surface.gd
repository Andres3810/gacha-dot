extends Control

const Visuals = preload("res://customizer/item_visuals.gd")
const ModArt = preload("res://customizer/mod_art.gd")
const Clips = Visuals.Clips
const Bundle = Visuals.Bundle
const Geometry = Visuals.Geometry
const STAGE := Rect2(0,0,900,500)
const IDS := {"opencustom":27315,"avataropen":28000,"chooseclub":26532,"aboutpreset":26618}

signal picked(value: int)
signal paged(delta: int)
signal dismissed

var source: Bundle
var tree := {}
var symbol: int
var frame: int
var members := {}
var buttons := {}
var slots: int
var group: int
var colors := []
var mod_ink := {}
var replacements := []
var clips := Clips.new()
var picture: Clips.DrawView
var targets: Control
var numeric := {}
var page_text := ""
var current_page := 1


func prepare(host: Control, bundle: Bundle, section: int, member: String, state: int) -> bool:
	source = bundle
	tree = source.ui_tree("customizer")
	var placement := Geometry.named(tree,28001,section,member)
	if placement.get("symbolId") != IDS[member] or placement.get("visible") == false: return false
	symbol = int(placement.symbolId)
	frame = state
	var xf := Bundle.placement_matrix(placement)
	# Work in panel units, including its registration and scale, not window pixels.
	set_transform_from(xf)
	slots = 20
	if symbol == 26532: slots = 40
	elif symbol == 28000: slots = {2:18,3:24,4:20}[frame]
	return load_members(host) and members.has("closebt") and members.has("usepresetbt" if symbol == 26618 else cell_name(1))


func set_transform_from(xf: Transform2D) -> void:
	position = xf.origin
	rotation = xf.get_rotation()
	scale = xf.get_scale()


func load_members(host: Control) -> bool:
	for p: Dictionary in Bundle.placements(tree,symbol,frame):
		if p.instanceName != null and p.get("visible") != false: members[str(p.instanceName)] = p
	if members.is_empty(): return false
	name = "Gallery"; mouse_filter = MOUSE_FILTER_IGNORE
	host.add_child(self)
	clips.bind(source)
	targets = Control.new()
	targets.name = "Receivers"; targets.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(targets)
	return true


func cell_name(n: int) -> String:
	if symbol == 27315: return "itemx%d" % n
	if symbol == 28000 and frame == 2: return "avatarbt%d" % n
	if symbol == 28000 and frame == 3: return "titlebt%d" % n
	return "clubbt%d" % n


func target(key: String, box: Rect2, title: String, callback: Callable) -> void:
	if not box.has_area(): return
	var b := Button.new()
	b.name = key; b.position = box.position; b.size = box.size
	Clips.hitbox(b); b.clip_text = true
	b.accessibility_name = title
	b.pressed.connect(callback)
	targets.add_child(b)
	buttons[key] = b


func direct_target(key: String, title: String, callback: Callable) -> void:
	if members.has(key): target(key,source.hit_rect(tree,members[key]),title,callback)


func setup(removable: bool, maximum: int) -> void:
	for i in range(1,slots+1):
		var key := cell_name(i)
		if not members.has(key): continue
		if symbol == 27315:
			var tile: Dictionary = members[key]
			var button := Geometry.named(tree,int(tile.symbolId),1,"itembt")
			if not button.is_empty(): target(key,Bundle.placement_matrix(tile)*source.hit_rect(tree,button),"",picked.emit.bind(i))
		else: direct_target(key,"",picked.emit.bind(i))
	var suffix := str(frame-1) if symbol == 28000 and frame > 2 else ""
	if maximum > slots:
		direct_target("leftbt"+suffix,tr("Previous page"),paged.emit.bind(-1))
		direct_target("rightbt"+suffix,tr("Next page"),paged.emit.bind(1))
	if removable: direct_target("removebt",tr("Remove"),picked.emit.bind(0))
	direct_target("closebt",tr("Close"),dismissed.emit)
	if symbol == 28000 and frame == 2:
		for i in range(1,9):
			var dest := 2*i-1
			direct_target("pagebt%d"%i,tr("Page %d")%dest,func(): paged.emit(dest-current_page))


func state(edits: Array, key: String, n: int) -> void:
	var p: Dictionary = members.get(key,{})
	if not p.is_empty() and n > 0 and n <= int(tree.frames.get(int(p.symbolId),0)):
		edits.append({"path":[int(p.depth)],"frame":n})


func hide_member(inks: Dictionary, key: String) -> void:
	var p: Dictionary = members.get(key,{})
	if not p.is_empty(): Visuals.leaves(tree,int(p.symbolId),1,Bundle.placement_matrix(p),{},"",Color.TRANSPARENT,inks)


func item_art(tile: Dictionary, n: int, edits: Array, inks: Dictionary) -> bool:
	var bank := Geometry.named(tree,int(tile.symbolId),1,"itemx")
	if bank.is_empty(): return false
	var xf := Bundle.placement_matrix(tile)*Bundle.placement_matrix(bank)
	if bank.get("symbolId") != Visuals.BANK or Geometry.named(tree,Visuals.BANK,Visuals.family(group,false),"itemx").is_empty():
		# A partial bank may contain art for a different family in its default frame.
		Visuals.leaves(tree,int(bank.symbolId),1,xf,{},"",Color.TRANSPARENT,inks)
		return false
	return Visuals.parts(tree,group,n,colors,false,{"xf":xf,"path":[int(tile.depth),int(bank.depth)]},edits,inks)


func render(page: int, maximum: int, chosen: int, title: String, removable: bool) -> bool:
	replacements.clear()
	current_page = page
	var offset := (page-1)*slots
	var pages := ceili(float(maximum)/slots)
	var selected := chosen-offset if chosen > offset and chosen <= offset+slots else slots+1
	var edits := []; var inks := {}; var values := {}
	page_text = "%d/%d" % [page,pages]
	if symbol == 27315:
		state(edits,"showbt",1 if pages > 1 else 2)
		state(edits,"itemon",selected)
		if not removable: hide_member(inks,"removebt")
		values = {"namex":title,"pagex":page_text}
	elif symbol == 28000:
		var suffix := "" if frame == 2 else str(frame-1)
		state(edits,"selectx"+suffix,selected)
		values["pagenum"+suffix] = page_text
		if frame == 2:
			state(edits,"eleselectx",ceili(page/2.0))
			state(edits,"soonx",page)
		elif frame == 4:
			state(edits,"clubxx",page)
			state(edits,"biglogo",chosen)
			values["clubnamex"] = "%s %d" % [tr("Club"),chosen]
	for i in range(1,slots+1):
		var n := offset+i
		var key := cell_name(i)
		var b: Button = buttons.get(key)
		if not b: continue
		var has_art := true
		if symbol == 27315:
			if n > maximum: state(edits,key,2)
			elif not Bundle.mod_entry(Visuals.PIECES[group][1],n).is_empty():
				item_art(members[key],1,edits,inks)
				replacements.append({"path":key+".itemx","field":Visuals.PIECES[group][1],"model":n,"ink":mod_ink,"room":b.get_rect()})
			else: has_art = item_art(members[key],n,edits,inks)
		elif symbol == 28000 and frame != 4: state(edits,("avatarx" if frame == 2 else "titlex")+str(i),n)
		b.disabled = n > maximum
		b.toggle_mode = true; b.set_pressed_no_signal(n == chosen and not b.disabled)
		b.accessibility_name = tr("Option %d") % n
		if symbol == 26532 and not source.preset_clubs.is_empty() and n <= maximum:
			b.accessibility_name = source.preset_clubs[n-1].get("name",b.accessibility_name)
		b.text = str(n) if not has_art and not b.disabled and source.source_hash != Bundle.FontBank.SOURCE else ""
	return paint(edits,inks,values)


func paint(edits: Array, inks: Dictionary, values: Dictionary) -> bool:
	var aperture: Rect2 = ((get_parent() as Control).get_transform()*get_transform()).affine_inverse()*STAGE
	var is_palette := symbol == 28343
	var decorate := Callable()
	if not replacements.is_empty(): decorate = ModArt.replace.bind(source,"ui",tree.merged({"root":symbol},true),frame,edits,replacements)
	if not clips.registered_ui(self,"palette" if is_palette else "customizer",aperture,edits,null,frame,values,inks,0 if is_palette else symbol,decorate,replacements.duplicate(true)): return false
	picture = clips.views[self]
	if not picture.visible: return false
	for key: String in values:
		if not members.has(key): continue
		var p: Dictionary = members[key]
		if source.texts != null and source.texts.entries.has(int(p.symbolId)): continue
		var fallback: Label = numeric.get(key)
		if not fallback:
			fallback = Label.new(); fallback.mouse_filter = MOUSE_FILTER_IGNORE
			fallback.position = Bundle.placement_matrix(p).origin
			targets.add_child(fallback); numeric[key] = fallback
		fallback.text = values[key]
	picture.view.render_target_update_mode = SubViewport.UPDATE_ONCE
	# The hit backdrop absorbs clicks in the gaps; the character remains visible beside the gallery.
	var blocker := get_node_or_null("BackdropHit") as Control
	if not blocker:
		blocker = Control.new(); blocker.name = "BackdropHit"; add_child(blocker); move_child(blocker,0)
	if Bundle.Sandbox.IOS.enabled:
		var bounds: Rect2 = (get_parent().get_transform() * get_transform()).affine_inverse() * STAGE
		blocker.position = bounds.position
		blocker.size = bounds.size
	else:
		blocker.position = picture.position; blocker.size = picture.size
	for mask: int in picture.mask_views:
		picture.mask_views[mask].render_target_update_mode = SubViewport.UPDATE_ONCE
		var commands: Array = picture.batch.masks[mask]
		# 27304 stores binary cell coverage with interior alpha 2/255.
		for i in commands.size():
			if int(commands[i].symbol_id) == 27304: picture.mask_views[mask].get_child(i).material.set_shader_parameter("geometry_mask",true)
	return true


func activate() -> void:
	get_parent().move_child(self,-1)
	var close: Button = buttons.get("closebt",buttons.get("closebta"))
	if close: close.grab_focus()
	elif Bundle.Sandbox.IOS.enabled:
		var area: Rect2 = (get_parent().get_transform() * get_transform()).affine_inverse() * Rect2(10,10,130,42)
		preload("res://common/safe_area.gd").action(self, "Cancel", dismissed.emit, area)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled(); dismissed.emit()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var order := buttons.values().filter(func(b): return b.visible and not b.disabled)
		if order.is_empty(): return
		var at := order.find(get_viewport().gui_get_focus_owner())
		order[posmod(at + (-1 if event.is_action_pressed("ui_focus_prev") else 1),order.size())].grab_focus()
		get_viewport().set_input_as_handled()
