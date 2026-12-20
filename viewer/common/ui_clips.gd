extends RefCounted

const Bundle = preload("res://common/bundle.gd")
const DrawView = preload("res://scripts/stage.gd")
const VIEW = preload("res://scenes/draw_list_view.tscn")
const GachaTheme = preload("res://common/gacha_dot_theme.gd")

# Ventanas locales del cromado (no la unión de todos los hitboxes del árbol).
# Reconocer la hoja de registro permite usar también árboles de otro diseño.
const WINDOWS := {
	"slots": [25681, Rect2(-53.5, -195.8, 133.3, 309.85)],
	"top_bar": [25167, Rect2(-10.86, -8.53, 541.04, 76.11)],
	"navigation": [25843, Rect2(-501, -40, 1007.5, 93)],
	"customizer": [25959, Rect2(-414, -200, 520, 490)],
	"background_picker": [28181, Rect2(-1119.45, -83, 1002.8, 539.25)],
	"palette": [28310, Rect2(322.6, 3.4, 575.55, 495)],
}

var bundle: Bundle
var engines := {}
var views := {}
var requests := {}
var issues := {}
var frames := {}
var scale_bindings := {}


func clear() -> void:
	for view in views.values():
		if is_instance_valid(view):
			view.clear_batch()
			view.free()
	views.clear()
	requests.clear()
	issues.clear()
	frames.clear()
	scale_bindings.clear()
	engines.clear()
	bundle = null


func ios_trim() -> void:
	frames.clear()
	engines.clear()
	requests.clear()
	scale_bindings.clear()


func bind(source: Bundle) -> void:
	if Bundle.DrawData.IOS.enabled: Bundle.DrawData.IOS.watch(self)
	if source != bundle:
		clear()
		bundle = source


func release_view(host: Control) -> void:
	if views.has(host):
		views[host].free(); views.erase(host)
	requests.erase(host); scale_bindings.erase(host)


func fail(host: Control, role: String, message: String) -> bool:
	issues[role] = message
	release_view(host)
	return false


func paint(host: Control, role: String, frame := 1, selector := 0, state := 1) -> bool:
	if bundle == null or bundle.modules.is_empty():
		return false
	var path: String = bundle.modules.get("ui", {}).get("timelines", {}).get(role, "")
	if path.is_empty():
		return fail(host, role, tr("missing ui.") + role)
	var tree: Dictionary = bundle.trees[path]
	var id: int = tree.root
	var count: int = tree.frames.get(id, 0)
	if count == 0:
		return fail(host, role, tr("missing clip %d") % id)
	if frame > count:
		frame = 1 # Un árbol con un único estado aún puede vestir controles nativos.
	var overrides := []
	var depth: int = tree.selectors.get(Vector2i(frame, selector), 0)
	if depth and state <= tree.frames.get(selector, 0):
		overrides.append({"path": [depth], "frame": state})
	var request := [path, id, frame, overrides]
	if requests.get(host) == request:
		return true
	var data := compose("ui", tree, frame, overrides)
	if not data.error.is_empty():
		return fail(host, role, data.error)
	if role == "navigation" and id == 25905 and frame == 1 and tree.leaves.has(25843):
		# La cápsula (25874) y el anillo (25878) conservan sus pasadas de luz y sombra.
		# Home los presenta en orden Gacha / Slots, inverso al registro del clip.
		for cmd: Dictionary in data.items:
			if cmd.symbol_id == 25874: cmd.matrix.tx -= 126.2
			elif cmd.symbol_id == 25878: cmd.matrix.tx += 126.2
	var view := view_for(host)
	data.text_role = role
	view.display(data)
	if not view.has_bounds:
		return fail(host, role, tr("ui.%s has nothing to draw") % role)
	var window: Array = WINDOWS[role]
	view.shared_bounds = window[1] if tree.leaves.has(window[0]) else view.bounds
	view.fit()
	requests[host] = request
	issues.erase(role)
	return true


func compose(module: String, tree: Dictionary, frame: int, overrides: Array) -> Bundle.DrawData:
	var data := Bundle.DrawData.new()
	if not engines.has(tree.path):
		var engine := bundle.clip_engine(tree)
		if engine == null:
			data.error = bundle.error
			return data
		engines[tree.path] = engine
	var result: Dictionary = engines[tree.path].call(&"compose_clip", tree.root, frame, overrides)
	if not result.ok:
		data.error = result.error
		return data
	if (module == "minigames" and tree.root == 30355) or (module == "arcade_play" and tree.root == 30328):
		# 30287 codifica cobertura geométrica en el intervalo alfa 0..2/255.
		for mask: Array in result.draw_list.masks:
			for cmd: Dictionary in mask:
				if cmd.symbol_id == 30287: cmd.color_transform.multipliers[3] *= 255.0 / 2.0
	return bundle.prepare_module(module, result.draw_list)


# Only immutable topology crosses scenes. Text recipients and per-instance ink mutate commands.
func panel_batch(tree: Dictionary, frame: int, overrides: Array) -> Bundle.DrawData:
	var key := [tree.root,frame,overrides]
	var base: Bundle.DrawData = bundle.panel_batches.get(key)
	if base != null and base.text_bank != bundle.texts:
		bundle.panel_batches.erase(key)
		base = null
	if base == null:
		base = compose("ui",tree,frame,overrides)
		if not base.error.is_empty(): return base
		if Bundle.DrawData.IOS.enabled:
			Bundle.DrawData.IOS.cache(bundle,"panel_batches",key.duplicate(true),base,"panel",4)
		else:
			if bundle.panel_batches.size() >= Bundle.PANEL_CACHE_LIMIT:
				bundle.panel_batches.erase(bundle.panel_batches.keys().front())
			bundle.panel_batches[key.duplicate(true)] = base
	var data := Bundle.DrawData.new()
	data.use_index(base)
	data.items = base.items.duplicate(true)
	data.masks = base.masks
	data.parameters = base.parameters
	data.hash_mismatch = base.hash_mismatch
	data.warnings = base.warnings
	data.text_bank = bundle.texts
	data.font_bank = bundle.fonts
	return data


func view_for(host: Control, registered := false) -> DrawView:
	if views.has(host): return views[host]
	var view: DrawView = VIEW.instantiate()
	view.name = "Clip"
	view.stretch_to_bounds = not registered
	host.add_child(view)
	host.move_child(view, 0)
	if not registered: view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	views[host] = view
	return view


# Home hosts sit at the registration point, not at a fitted bounding-box corner.
func has_text(role: String, id := 0) -> bool:
	if bundle == null or bundle.texts == null: return false
	var tree := bundle.ui_tree(role)
	if tree.is_empty(): return false
	if id != 0: return bundle.texts.entries.has(id) and id in tree.leaves
	return tree.leaves.any(func(leaf): return bundle.texts.entries.has(leaf))


# A repeated symbol is not an instance key. Resolve only the named recipients of
# this frame, using their authored transforms in the root's coordinate system.
func place_text(values: Dictionary, tree: Dictionary, frame: int, data: Bundle.DrawData) -> String:
	var receivers := {}
	for p: Dictionary in Bundle.placements(tree, tree.root, frame):
		if p.visible == false: continue
		var xf := Bundle.placement_matrix(p)
		var parent := str(p.instanceName) if p.instanceName != null else ""
		if values.has(parent): add_receiver(receivers, int(p.symbolId), xf, values[parent])
		for q: Dictionary in Bundle.placements(tree, int(p.symbolId)):
			if q.visible == false or q.instanceName == null: continue
			var key := (parent + "." if not parent.is_empty() else "") + str(q.instanceName)
			if values.has(key): add_receiver(receivers, int(q.symbolId), xf * Bundle.placement_matrix(q), values[key])
	for cmd: Dictionary in data.items:
		var candidates: Array = receivers.get(int(cmd.symbol_id), [])
		if candidates.is_empty(): continue
		var xf := Bundle.placement_matrix(cmd)
		var matches := candidates.filter(func(r): return xf.is_equal_approx(r[0]))
		if matches.size() > 1: return tr("Ambiguous text placement: %d") % int(cmd.symbol_id)
		if matches.size() == 1: cmd.text_value = matches[0][1]
	return ""


func add_receiver(receivers: Dictionary, id: int, xf: Transform2D, value: String) -> void:
	if bundle.texts.entries.has(id): receivers.get_or_add(id, []).append([xf, value])


static func apply_leaf_colors(data: Bundle.DrawData, inks: Dictionary, bindings := {}) -> void:
	if inks.is_empty(): return
	for i in data.items.size():
		var cmd: Dictionary = data.items[i]
		var candidates: Array = inks.get(int(cmd.symbol_id), [])
		if candidates.is_empty(): continue
		var xf := Bundle.placement_matrix(cmd)
		for target: Array in candidates:
			if not xf.is_equal_approx(target[0]): continue
			if target[1] is Dictionary:
				if target[1].has("binding"):
					var b: Array = target[1].binding
					bindings.get_or_add(b[0],[]).append([i,b[1],b[2],b[3]*xf])
				apply_instance_style(cmd,xf,target[1])
				break
			var color: Color = target[1]
			var transform: Dictionary = cmd.color_transform
			transform.multipliers = [0,0,0,transform.multipliers[3] * color.a]
			transform.offsets = [color.r8,color.g8,color.b8,transform.offsets[3] * color.a]
			break


static func apply_instance_style(cmd: Dictionary, xf: Transform2D, style: Dictionary) -> void:
	if style.has("move"):
		xf = style.move * xf
		cmd.matrix = {"a":xf.x.x,"b":xf.x.y,"c":xf.y.x,"d":xf.y.y,"tx":xf.origin.x,"ty":xf.origin.y}
	var ct: Dictionary = cmd.color_transform
	for i in 3:
		if style.get("rgb") is Color:
			ct.multipliers[i] = 0.0
			ct.offsets[i] = roundi(style.rgb[i]*255)
		if style.has("strength"):
			var t: float = style.strength
			ct.multipliers[i] *= 1.0-t
			ct.offsets[i] = ct.offsets[i]*(1.0-t)+roundi(style.tint[i]*255*t)
	if style.get("hide",false):
		ct.multipliers[3] = 0.0
		ct.offsets[3] = 0.0
	for key in ["text_value","font_id","font_height"]:
		if style.has(key): cmd[key] = style[key]


func registered_ui(host: Control, role: String, aperture: Rect2, overrides: Array, session: RefCounted = null, frame := 1, values := {}, inks := {}, subclip := 0, decorate := Callable(), revision := []) -> bool:
	var tree := bundle.ui_tree(role)
	if tree.is_empty(): return false
	if subclip:
		if int(tree.frames.get(subclip,0)) < frame: return false
		tree = tree.duplicate(false)
		tree.root = subclip
	var data: Bundle.DrawData
	var slot_icons: bool = session != null and role == "slots" and tree.frames.has(25831)
	if slot_icons:
		var engine := bundle.clip_engine(tree)
		if engine == null: return fail(host, role, bundle.error)
		var reply: Dictionary = session.call(&"compose_slot_bar", engine)
		if not reply.ok: return fail(host, role, reply.error)
		data = bundle.prepare_module("ui", reply.draw_list)
	else:
		var key := [role, frame, overrides, values, aperture, bundle.texts]
		if subclip: key.append(subclip)
		if not inks.is_empty(): key.append(inks)
		if decorate.is_valid(): key.append(revision)
		if requests.get(host) == key: return true
		data = panel_batch(tree,frame,overrides) if role == "customizer" else compose("ui", tree, frame, overrides)
		apply_leaf_colors(data, inks)
		if data.error.is_empty() and decorate.is_valid(): data.error = decorate.call(data)
		if data.error.is_empty(): requests[host] = key
	if not data.error.is_empty(): return fail(host, role, data.error)
	data.text_role = role
	if bundle.texts != null and not values.is_empty():
		var reason := place_text(values, tree, frame, data)
		if not reason.is_empty(): return fail(host, role, reason)
	var view := view_for(host, true)
	if role == "customizer":
		# The target already matches screen pixels. Don't bilinearly filter the
		# flattened preset sheet a second time at its fractional registration.
		var presets := subclip in [26532, 26618] or (subclip == 0 and frame in range(2, 6))
		view.get_node("Container").texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if presets else CanvasItem.TEXTURE_FILTER_LINEAR
	view.home_masks = role in ["top_bar", "news_banner", "customizer", "home_profile", "player_profile"]
	if role == "slot_exchange": view.display_combat(data)
	else: view.display(data)
	if not view.has_bounds: return fail(host, role, tr("ui.%s has nothing to draw") % role)
	var box := view.bounds.intersection(aperture)
	if box.has_area():
		view.position = box.position.floor()
		view.size = box.end.ceil() - view.position
		view.shared_bounds = Rect2(view.position, view.size)
		view.fit()
	view.visible = box.has_area()
	issues.erase(role)
	return true


func game_paint(host: Control, role: String, frame := 1, overrides := [], registered := false) -> bool:
	return paint_module("minigames", bundle.game_tree(role), host, role, frame, overrides, registered)


# Screen layers keep their stage registration. No cache of DrawLists per animation tick.
func screen_layer(host: Control, role: String, frame := 1, overrides := [], values := {}, module := "screens", subclip := 0, styles := {}, decorate := Callable(), revision := []) -> bool:
	var roots: Dictionary = {"screens":Bundle.SCREENS,"arcade_menu":Bundle.ARCADE_MENU,"arcade_play":Bundle.ARCADE_PLAY,
		"minigames":Bundle.MINIGAMES,"ui":Bundle.UI_ROOTS,"memory_match":{"board":30526},
		"combat":Bundle.COMBAT,"combat_ui":Bundle.COMBAT_UI,"combat_secret":Bundle.COMBAT_SECRET,"studio":Bundle.STUDIO,"gacha":Bundle.GACHA,"units":Bundle.UNITS}[module]
	var tree := bundle.audited_tree(module, role, roots)
	if tree.is_empty(): return false
	if subclip:
		if tree.frames.get(subclip, 0) < frame: return false
		tree = tree.duplicate(false)
		tree.root = subclip
	var key := [module, role, subclip, frame, overrides, values, styles]
	if decorate.is_valid(): key.append(revision)
	var last: Variant = requests.get(host)
	if last == key: return true
	var combat := module in ["combat","combat_ui"] or role in ["memory_hud","usagi_hud","usagi_controls"]
	if combat and last is Array and last.slice(0,6) == key.slice(0,6) and update_scales(host,last[6],styles):
		requests[host] = key
		return true
	var data := compose(module, tree, frame, overrides)
	if not data.error.is_empty(): return fail(host, role, data.error)
	if bundle.texts != null and not values.is_empty():
		if module in ["combat", "combat_ui", "studio", "gacha", "units"]:
			var fields := {}
			for address: String in values:
				var recipient := resolve_address(tree, frame, address, overrides)
				if not recipient.is_empty() and bundle.texts.entries.has(recipient.id):
					fields.get_or_add(recipient.id, []).append([recipient.xf, {"text_value":str(values[address])}])
			apply_leaf_colors(data,fields)
		else:
			var reason := place_text(values, tree, frame, data)
			if not reason.is_empty(): return fail(host, role, reason)
	if combat: scale_bindings[host] = {}
	if not styles.is_empty():
		var inks := {}
		for address: Variant in styles:
			var style: Dictionary = styles[address]
			var bar: bool = combat and style.size() == 1 and (style.has("scale_x") or style.has("scale_y"))
			# A parked or occluded recipient has no affected commands in this pose.
			if bar: scale_bindings[host][address] = []
			# Anonymous artwork (for example a button's parked plate) has only a depth.
			var keys: Array = [address] if address is int else Array(str(address).split("."))
			var id: int = tree.root
			var state := frame
			var path := []
			var parent_xf := Transform2D.IDENTITY
			for i in keys.size():
				var matches := Bundle.placements(tree,id,state).filter(func(p): return p.depth == keys[i] if keys[i] is int else p.instanceName == keys[i])
				if matches.is_empty(): break
				var p: Dictionary = matches[0]
				var local := Bundle.placement_matrix(p)
				var xf := parent_xf * local
				id = int(p.symbolId); path.append(int(p.depth)); state = 1
				for override: Dictionary in overrides:
					if override.path == path: state = override.frame; break
				if i == keys.size()-1:
					var authored := local
					local = scaled(local,style)
					if style.has("x"): local.origin.x = style.x
					if style.has("y"): local.origin.y = style.y
					var change := {"move":parent_xf * local * xf.affine_inverse(),"hide":not style.get("visible",true)}
					if style.has("rgb"): change.rgb = style.rgb
					if bar:
						change.binding = [address,parent_xf,authored,xf.affine_inverse()]
					style_leaves(inks,tree,id,state,xf,path,overrides,change)
				parent_xf = xf
		apply_leaf_colors(data,inks,scale_bindings.get(host,{}))
	if decorate.is_valid():
		var issue: String = decorate.call(data)
		if not issue.is_empty(): return fail(host,role,issue)
	data.text_role = role
	var view := view_for(host, true)
	view.home_masks = module in ["combat","combat_ui","studio","gacha","units"] or role in ["exchange","top_bar","results","board"]
	if combat or module in ["studio","gacha","units"]: view.display_combat(data)
	else: view.display(data)
	frame_layer(host,view,module)
	requests[host] = key
	issues.erase(role)
	return true


static func scaled(local: Transform2D, style: Dictionary) -> Transform2D:
	if style.has("scale_x"): local.x = local.x.normalized() * float(style.scale_x)
	if style.has("scale_y"): local.y = local.y.normalized() * float(style.scale_y)
	return local


# Only the current pose owns bindings. Cooldown/HP bars change their transform,
# never the clip topology, registration, mask geometry, or material.
func update_scales(host: Control, previous: Dictionary, styles: Dictionary) -> bool:
	if previous.size() != styles.size(): return false
	var changed := []
	for address: Variant in styles:
		if not previous.has(address): return false
		if styles[address] == previous[address]: continue
		if not scale_bindings[host].has(address): return false
		var old: Dictionary = previous[address]; var next: Dictionary = styles[address]
		if next.size() != 1 or old.keys() != next.keys(): return false
		if not scale_bindings[host][address].is_empty(): changed.append(address)
	if changed.is_empty(): return true
	var view: DrawView = views[host]
	for address: Variant in changed:
		for binding: Array in scale_bindings[host][address]:
			var xf: Transform2D = binding[1] * scaled(binding[2],styles[address]) * binding[3]
			view.batch.items[binding[0]].matrix = {"a":xf.x.x,"b":xf.x.y,"c":xf.y.x,"d":xf.y.y,"tx":xf.origin.x,"ty":xf.origin.y}
			view.move_leaf(binding[0],xf)
	view.refresh_combat_bounds()
	frame_layer(host,view,"combat")
	return true


func frame_layer(host: Control, view: DrawView, module: String) -> void:
	if view.has_bounds:
		var box := view.bounds
		if module not in ["minigames", "arcade_play", "memory_match"] or host.has_meta(&"fixed_arcade_clip"):
			box = box.intersection(host.get_transform().affine_inverse() * Rect2(Vector2.ZERO,Vector2(900,500)))
		view.visible = box.has_area()
		if view.visible:
			view.position = box.position.floor()
			view.size = box.end.ceil() - view.position
			view.shared_bounds = Rect2(view.position, view.size)
			view.fit()
	else: view.hide()


static func resolve_address(tree: Dictionary, frame: int, address: String, overrides: Array) -> Dictionary:
	var id: int = tree.root
	var xf := Transform2D.IDENTITY
	var path := []
	for key in address.split(".",false):
		var matches := Bundle.placements(tree,id,frame).filter(func(p): return p.instanceName == key)
		if matches.size() != 1: return {}
		var p: Dictionary = matches[0]
		xf = xf * Bundle.placement_matrix(p)
		id = int(p.symbolId); path.append(int(p.depth)); frame = 1
		for override: Dictionary in overrides:
			if override.path == path: frame = int(override.frame); break
	return {"path":path,"id":id,"xf":xf,"frame":frame}


func style_leaves(inks: Dictionary, tree: Dictionary, id: int, frame: int, xf: Transform2D, path: Array, overrides: Array, change: Dictionary) -> void:
	if not tree.frames.has(id):
		inks.get_or_add(id,[]).append([xf,change]); return
	for child: Dictionary in Bundle.placements(tree,id,frame):
		if child.visible == false: continue
		var child_path := path + [int(child.depth)]
		var state := 1
		for override: Dictionary in overrides:
			if override.path == child_path: state = override.frame; break
		style_leaves(inks,tree,int(child.symbolId),state,xf*Bundle.placement_matrix(child),child_path,overrides,change)


func combat_paint(host: Control, role: String, frame: int) -> bool:
	return paint_module("combat", bundle.combat_tree(role), host, role, frame, [], false)


func paint_module(module: String, tree: Dictionary, host: Control, role: String, frame: int, overrides: Array, registered: bool) -> bool:
	if tree.is_empty() or frame < 1 or frame > tree.frames[tree.root]:
		return fail(host, role, tr("%s.%s has no clip or state %d") % [module, role, frame])
	var key := "%s.%s:%d:%s" % [module, role, frame, overrides]
	if requests.get(host) == key: return true
	var data: Bundle.DrawData = frames.get(key)
	if not data:
		data = compose(module, tree, frame, overrides)
		if not Bundle.DrawData.IOS.enabled: frames[key] = data
		elif data.error.is_empty(): Bundle.DrawData.IOS.cache(self,"frames",key,data,"clips",16)
	if not data.error.is_empty(): return fail(host, role, data.error)
	var view := view_for(host, registered)
	view.display(data)
	if not view.has_bounds: return fail(host, role, tr("%s.%s has nothing to draw") % [module, role])
	if registered:
		# La caja sólo recorta el viewport: un píxel local sigue siendo una unidad del mundo.
		var start := view.bounds.position.floor()
		view.shared_bounds = Rect2(start, view.bounds.end.ceil() - start)
		view.position = start
		view.size = view.shared_bounds.size
	else:
		view.shared_bounds = view.bounds
		view.stretch_to_bounds = false
		# Las placas completas incluyen laterales y mira. En un encabezado sólo se
		# encuadra su franja superior; otros diseños conservan sus propios límites.
		if role == "usagi_hud" and tree.leaves.has(30386):
			view.shared_bounds = Rect2(-445, -59, 890, 157)
		elif role == "hud" and module == "combat" and tree.leaves.has(30915):
			view.shared_bounds = Rect2(-98, -52, 1024, 185)
	view.fit()
	requests[host] = key
	issues.erase(role)
	return true


static func hitbox(button: Button) -> void:
	button.flat = true
	button.tooltip_text = ""
	var blank := StyleBoxEmpty.new()
	for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: button.add_theme_stylebox_override(state,blank)


static func caption(control: Control, on: bool) -> void:
	if control is Button:
		if on: hitbox(control)
		elif control.flat:
			control.flat = false
			for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: control.remove_theme_stylebox_override(state)
	if on:
		# Texto sobre arte: contorno oscuro del tema para leerlo sobre fondos brillantes.
		control.add_theme_constant_override("outline_size", GachaTheme.OUTLINE_SIZE)
		control.add_theme_color_override("font_outline_color", GachaTheme.OUTLINE)
	else:
		control.remove_theme_constant_override("outline_size")
		control.remove_theme_color_override("font_outline_color")
