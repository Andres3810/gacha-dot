extends Node2D

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Nav = preload("res://hub/navigation.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const SafeArea = preload("res://common/safe_area.gd")
const STAGE := Vector2(900,500)
const LAYOUT = preload("res://data/combat_stage.json")
const ROOTS := {"combat":Bundle.COMBAT,"combat_ui":Bundle.COMBAT_UI,"combat_secret":Bundle.COMBAT_SECRET,"ui":Bundle.UI_ROOTS,
	"screens":Bundle.SCREENS,"arcade_menu":Bundle.ARCADE_MENU,"arcade_play":Bundle.ARCADE_PLAY}
const QUIET := [24496,28654,28347,28729,28734]
const DISC_ROW_SHIFT := Vector2(-16,0) # Keep the sixth plate clear of the boss disc.
const PULSE := 1.0 / 24
const MAX_PULSES_PER_FRAME := 3

var selectors = preload("res://combat/selectors.gd").new()
var battle_art = preload("res://combat/battle_art.gd").new()
var screen
var skin := Clips.new()
var sources := {}
var symbols := {}
var hosts := {}
var states := {}
var hits := {}
var surface: Control
var stage_frame := 0
var modal_key := ""
var frozen := false
var leaving := false
var clock := 0.0
var painting := false


func setup(owner_screen: Control, bundle: Bundle) -> bool:
	if bundle.source_hash != Bundle.FontBank.SOURCE or not bundle.modules.has_all(["combat", "combat_ui"]): return false
	for module: String in ROOTS:
		for role: String in ROOTS[module]:
			var tree := bundle.audited_tree(module,role,ROOTS[module])
			if not tree.is_empty(): sources[tree.root] = [module,role,tree]
	var leaves := PackedInt32Array(bundle.modules.combat_ui.get("leaf_roots",{}).values())
	for key: String in LAYOUT.data:
		if key == "21" and not bundle.modules.has("combat_secret"): continue
		var rows: Array = LAYOUT.data[key]
		for row: Array in rows:
			var id := int(row[2])
			if direct_text(id) and bundle.texts != null and not bundle.texts.entries.has(id):
				bundle.error = "combat_ui: missing text %d" % id
				return false
			if sources.has(id) or id in leaves or id in QUIET or direct_text(id): continue
			bundle.error = "combat_ui: missing stage symbol %d" % id
			return false
	screen = owner_screen; skin.bind(bundle)
	surface = Control.new(); surface.name = "Stage"; surface.size = STAGE
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE; surface.clip_contents = true; add_child(surface)
	if SafeArea.IOS.enabled: screen.resized.connect(fit)
	else: get_viewport().size_changed.connect(fit)
	fit()
	screen.get_node("Page").hide()
	return true


func fit() -> void:
	var rect := Rect2(Vector2.ZERO, get_parent().size) if SafeArea.IOS.enabled else get_viewport().get_visible_rect()
	scale = Vector2.ONE * minf(rect.size.x/STAGE.x,rect.size.y/STAGE.y)
	position = rect.get_center()-STAGE*scale/2


static func direct_text(id: int) -> bool:
	return id in range(29498,29510) or id in range(29511,29518) or id in range(29529,29535) or id in [31138,31139,31140]


func page(frame: int) -> void:
	screen.get_node("Backdrop/Sky/Art").texture = null
	skin.clear(); skin.bind(screen.bundle)
	for node in surface.get_children():
		node.hide(); surface.remove_child(node); node.queue_free()
	hosts.clear(); states.clear(); symbols.clear(); hits.clear(); modal_key = ""; frozen = false
	stage_frame = frame; clock = 0.0
	for row: Array in LAYOUT.data[str(frame)]:
		var key: String = row[1]; var id := int(row[2]); var node := Control.new()
		node.name = key; node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var xf := Transform2D(Vector2(row[3],row[4])/65536,Vector2(row[5],row[6])/65536,Vector2(row[7],row[8])/20)
		xf = framed_transform(key, xf)
		node.rotation = xf.get_rotation(); node.scale = xf.get_scale(); node.position = xf.origin
		if row[9] != null: node.modulate.a = float(row[9][3])/256
		surface.add_child(node); hosts[key] = node; symbols[key] = id
		if frame in [32,37,40,43,46,47] and id not in QUIET and id != 199: layer(key)
	if frame == 21:
		layer("fullpicx",2,{"char":147,"secretx":291},{"namex":"","artistnamex":""},{"closebt":{"visible":false}})
		hit("fullpicx","secretx.runbt",page.bind(32))
		hit("fullpicx","secretx.fightbt",selectors.illustration_choice.bind(self,147,true))
	elif frame < 84:
		selectors.show_page(self,frame)
		if frame == 37:
			var marker := host("miniusa")
			marker.position += (DISC_ROW_SHIFT if marker.position == selectors.MARKERS[5] else Vector2.ZERO) + Vector2(2,0)
	else:
		if frame == 90: layout_results(screen.board.outcome == "victory")
		battle_art.refresh(self,frame)


func layout_results(victory: bool) -> void:
	var heading := host("resultsd")
	var source: Array = sources[symbols.resultsd]
	var tree: Dictionary = source[2]
	var children := Bundle.placements(tree, tree.root, 1 if victory else 2)
	var plate: Dictionary = children[0]
	var box: Rect2 = heading.get_transform() * skin.bundle.hit_rect(tree,plate,1,[],source[0])
	var id := int(plate.symbolId)
	if tree.frames.has(id): id = int(Bundle.placements(tree,id)[0].symbolId)
	var texture := skin.bundle.scene_leaf(source[0],tree,id)
	if texture == null or not box.has_area():
		push_error("combat_ui: missing results plate %d" % id)
		return
	# The authored sheet covers only the awards column. Expand just its ink,
	# below the last-attack portrait; never scale the text, controls or hitboxes.
	var background := host("battlebg2")
	var sheet := TextureRect.new(); sheet.name = "ResultSheet"
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE; sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# Both vertical accents belong to the column, not to the stage. Overscan the
	# sides by the same bleed the authored plate already has above/below the stage.
	var bleed := box.size.y - STAGE.y
	sheet.texture = texture; sheet.position = Vector2(-bleed/2,box.position.y) - background.position
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sheet.size = Vector2(STAGE.x+bleed,box.size.y); background.add_child(sheet)
	var center_delta := STAGE.x/2 - box.get_center().x
	heading.position.x += center_delta
	if not victory:
		for key in ["resultsparty","xpobtained","resultsxp","djlvlx","levelupshow","resultxpbar","resultbts"]:
			host(key).position.x += center_delta


static func framed_transform(key: String, xf: Transform2D) -> Transform2D:
	# Adjust complete registrations, not individual leaves after the viewport has clipped them.
	match key:
		"lastatkani": # The tilted card occupies the column left of the result panel (x=262.25).
			return Transform2D(0, Vector2.ONE * 0.70, 0, Vector2(55.9,75)) * xf
		"resultsxp": # The bar ends at 134.05; portraits start at 160.
			return Transform2D(0,Vector2.ONE * 0.66,0,Vector2(578.6,147)) * Transform2D(0,-Vector2(578.6,145.6)) * xf
		"battleui": # Keep the entire occupied card, including its lower backing, above y=500.
			return Transform2D(0,Vector2.ONE * 0.90,0,Vector2(17,29.6)) * xf
		"buffside": xf.origin.x -= 3
		"stagediscs": xf.origin.x += 2
	return xf


func open_illustration(id: int) -> bool:
	if not sources.has(29255) or not selectors.offers_illustration(screen,id): return false
	page(21)
	return true


func redraw() -> void:
	if painting or leaving or screen.board.is_empty(): return
	painting = true
	var phase: String = screen.board.phase
	if stage_frame != 90 and (not screen.pending_save_error.is_empty() or (phase == "results" and not screen.resumed_campaign)): page(90)
	elif stage_frame == 90 and not screen.pending_save_error.is_empty(): battle_art.refresh(self,90)
	elif phase in ["fighting","fault"] and stage_frame != 84: page(84)
	elif stage_frame == 0 or (phase == "menu" and stage_frame >= 84): page(32)
	elif stage_frame >= 84: battle_art.refresh(self,stage_frame)
	painting = false


func host(key: String) -> Control:
	return hosts.get(key)


func hide_layer(key: String) -> void:
	if hosts.has(key): host(key).hide()


func layer(key: String, frame := 1, poses := {}, values := {}, styles := {}) -> Control:
	var node := host(key)
	if node == null: return null
	node.show()
	var id: int = symbols[key]
	if direct_text(id):
		if skin.bundle.texts == null: return node
		var request := [values, TranslationServer.get_locale()]
		if states.get(key) == request: return node
		states[key] = request
		for old in node.get_children(): old.free()
		var text := TextLeaf.new(); node.add_child(text)
		var cmd := {"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}}
		if values.has(""): cmd.text_value = str(values[""])
		text.configure(skin.bundle.texts.entries[id],cmd,skin.bundle.fonts,"combat",true)
	elif sources.has(id):
		var source: Array = sources[id]; var overrides: Array
		if key == "stagediscs":
			var disc := Clips.resolve_address(source[2],frame,"discx6",[])
			styles = styles.duplicate(); styles["discx6"] = {"x":disc.xf.origin.x + DISC_ROW_SHIFT.x}
		var state: Array = states.get(key,[])
		if not state.is_empty() and state[0] == frame and state[2] == poses:
			overrides = state[1]
		else:
			# A parent's pose selects the depth of its named children; values/ink do not.
			overrides = []
			var addresses := poses.keys(); addresses.sort_custom(func(a,b): return a.count(".") < b.count("."))
			for address: String in addresses:
				var placed := Clips.resolve_address(source[2],frame,address,overrides)
				if not placed.is_empty(): overrides.append({"path":placed.path,"frame":int(poses[address])})
			states[key] = [frame,overrides,poses]
		if not skin.screen_layer(node,source[1],frame,overrides,values,source[0],0,styles):
			push_error("combat_ui %s:%d: %s" % [key,frame,skin.issues]); return null
		if key in ["bghome","battlebg"]:
			screen.get_node("Backdrop/Sky/Art").texture = skin.views[node].view.get_texture()
	elif node.get_child_count() == 0:
		var bundle := skin.bundle
		var relative: String = bundle.modules.combat_ui.leaf_assets
		var index: Bundle.DrawData = bundle.indices[relative]; var leaf := str(id)
		var texture: Texture2D = index.direct_leaf(bundle.folder.path_join(relative).get_base_dir(), leaf)
		if not texture: push_error(str(index.missing.get(leaf,index.error))); return null
		var sprite := Sprite2D.new(); sprite.centered = false; sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.transform = index.leaf_transform(leaf); node.add_child(sprite)
		var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA; sprite.material = mat
	return node


func hit(key: String, child: String, action: Callable) -> Control:
	var target := receiver(key,child,action)
	if not SafeArea.IOS.enabled or target != null: return target
	# Use the same action (including confirmation/settlement guards) when
	# an optional clip lacks its receiver. Rebuilds retire these with the page.
	var title := ""
	match child:
		"homebt", "battlehomebt": title = "Back to Home"
		"backbt", "secretx.runbt": title = "Close"
		"menubt": title = "Menu"
		"turnoffbt": title = "Cancel repeat"
		"closebt":
			if key != "gameoptions" or not screen.confirming: title = "Close"
		"nobt":
			if key == "gameoptions" and screen.confirming: title = "Cancel"
	if title.is_empty() or not host(key): return null
	var fallback := host(key).get_node_or_null("Recovery") as Button
	if not fallback:
		var area := host(key).get_transform().affine_inverse() * Rect2(12,12,194,44)
		fallback = SafeArea.action(host(key), title, func():
			if not leaving and (modal_key.is_empty() or modal_key == key): host(key).get_node("Recovery").get_meta(&"action").call(), area)
		fallback.name = "Recovery"
	fallback.text = title
	fallback.set_meta(&"action",action)
	return fallback


func receiver(key: String, child: String, action: Callable) -> Control:
	var node := host(key)
	if node == null: return null
	var source: Array = sources[symbols[key]]; var tree: Dictionary = source[2]
	var state: Array = states.get(key,[1,[]])
	var tag := key+":"+child
	var button: Control = hits.get(tag)
	if button != null and is_same(button.get_meta(&"geometry_state",null),state):
		button.set_meta(&"action",action); button.show(); return button
	var placed := Clips.resolve_address(tree,state[0],child,state[1])
	if placed.is_empty():
		if hits.has(tag): hits[tag].hide()
		return null
	var geom := {"symbolId":placed.id,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}}
	var box := skin.bundle.hit_rect(tree,geom,placed.frame,[],source[0]); var xf: Transform2D = placed.xf
	if key == "stagediscs" and child == "discbt6": xf.origin += DISC_ROW_SHIFT
	if key == "batui":
		# The four authored receivers extend past their visible plates (and Menu past the stage).
		if child == "menubt":
			xf = Transform2D.IDENTITY
			box = Rect2(-33.05,-28.85,61,42) # Menu component of 30921; the other component is Wave.
		elif child in ["autobt","speedbt","repeatbt"]:
			var plate := Clips.resolve_address(tree,state[0],child.trim_suffix("bt")+"x",state[1])
			if plate.is_empty():
				if button != null: button.hide()
				return null
			geom.symbolId = plate.id
			xf = plate.xf
			box = skin.bundle.hit_rect(tree,geom,plate.frame,[],source[0])
	if not box.has_area():
		if button != null: button.hide()
		return null
	if button == null:
		var registration := Node2D.new(); node.add_child(registration)
		button = Control.new(); button.name = "Hit_"+child.replace(".","_"); hits[tag] = button
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.gui_input.connect(pointer.bind(key,button)); registration.add_child(button)
	button.get_parent().transform = xf; button.position = box.position; button.size = box.size
	button.set_meta(&"geometry_state",state); button.set_meta(&"action",action); button.show()
	return button


func pointer(event: InputEvent, key: String, target: Control) -> void:
	if leaving or (modal_key != "" and key != modal_key) or event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT or event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			target.accept_event(); target.get_meta(&"action").call()


func modal(key: String) -> void:
	modal_key = key


func leave() -> void:
	if leaving: return
	leaving = true
	if screen.board.phase == "results": screen.enter_home()
	if SafeArea.IOS.enabled: return_home.call_deferred()
	else: Nav.open_destination.call_deferred(get_tree(),Nav.HOME,false,skin.bundle if screen.has_meta(Nav.RETURN_HOME) else null)


func return_home() -> void:
	if not is_inside_tree(): return
	Nav.open_destination(get_tree(),Nav.HOME,false,skin.bundle if screen.has_meta(Nav.RETURN_HOME) else null)
	if is_inside_tree(): leaving = false


func select_tab(key: String) -> void:
	if leaving or stage_frame not in [32,37,40,43,46,47] or modal_key != "" or get_tree().has_meta(Nav.TRANSITION): return
	screen.audio.effect("ui_click")
	if key == "battle": page(32)
	else: Nav.open_tab(screen,key)


func _process(delta: float) -> void:
	if stage_frame < 84 or frozen or leaving or screen.confirming or screen.prep_error or not screen.pending_save_error.is_empty(): return
	clock += delta
	# Carry the unpaid time. A slow drawing frame cannot monopolize the next frame.
	for i in MAX_PULSES_PER_FRAME:
		if clock < PULSE or stage_frame < 84 or frozen or leaving or screen.confirming or screen.prep_error: break
		clock -= PULSE
		if stage_frame == 90:
			if screen.board.repeat_left != null: screen.repeat_tick()
		else: screen.presentation_tick()


func _exit_tree() -> void:
	skin.clear(); hits.clear(); screen = null
