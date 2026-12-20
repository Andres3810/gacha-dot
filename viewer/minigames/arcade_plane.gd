extends Node2D

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Nav = preload("res://hub/navigation.gd")
const SafeArea = preload("res://common/safe_area.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const Numbers = preload("res://common/number_format.gd")
const TINT = preload("res://shaders/color_transform.gdshader")
const SIZE := Vector2(900,500)
const FRAMES := {"dance":70,"whack":72,"usagi":74,"memory":76}
const ROOTS := {"arcade_play":Bundle.ARCADE_PLAY,"minigames":Bundle.MINIGAMES,
	"memory_match":{"board":30526},"arcade_menu":Bundle.ARCADE_MENU,"ui":Bundle.UI_ROOTS,"screens":Bundle.SCREENS}

# Each row holds a monotone quadratic edge of the transparent pad sector, in twips.
class PadHit extends Control:
	const EDGES := [[1397,1360,1397,1381,1383,1396],[1383,1396,1368,1410,1347,1410],
		[-1346,1410,-1367,1410,-1381,1396],[-1381,1396,-1396,1381,-1396,1360],
		[-1396,1360,-1396,213,-585,-599],[-585,-599,217,-1400,1347,-1410],
		[1347,-1410,1367,-1410,1382,-1395],[1382,-1395,1397,-1381,1397,-1360]]
	func _has_point(point: Vector2) -> bool:
		var p := point*20 + Vector2(-1396,-1410)
		if p.x < -1396 or p.x > 1397 or p.y < -1410 or p.y > 1410: return false
		var inside := p.y >= -1360 and p.y < 1360 and p.x < 1397
		return contour(p,EDGES,inside)

	static func contour(p: Vector2, edges: Array, inside: bool) -> bool:
		for e: Array in edges:
			if (p.y < e[1]) == (p.y < e[5]): continue
			var lo := 0.0; var hi := 1.0
			for j in 24:
				var mid := (lo+hi)/2
				var y := lerpf(lerpf(e[1],e[3],mid),lerpf(e[3],e[5],mid),mid)
				if (y < p.y) == (e[1] < e[5]): lo = mid
				else: hi = mid
			if p.x < lerpf(lerpf(e[0],e[2],lo),lerpf(e[2],e[4],lo),lo): inside = not inside
		return inside

class DifficultyHit extends Control:
	const EDGES := [[1961,-565,2208,-565,2382,-391],[2382,-391,2556,-217,2556,30],
		[2556,30,2556,277,2382,450],[2382,450,2381.5,450.5,2381,451],[2381,451,2208,625,1961,625],
		[-1961,625,-2208,625,-2382,451],[-2382,451,-2556,277,-2556,30],
		[-2556,30,-2556,-217,-2382,-391],[-2382,-391,-2208,-565,-1961,-565]]
	var legend_boxes: Array[Rect2] = []
	func _has_point(point: Vector2) -> bool:
		var local := point+position
		return PadHit.contour(local*20,EDGES,false) or legend_boxes.any(func(box: Rect2): return box.has_point(local))

var skin := Clips.new()
var surface: Control
var pages := {}
var hosts := {}
var symbols := {}
var sources := {}
var hits := {}
var screen: Control
var leaving := false
var game := ""
var phase := ""
var dialog := false
var previous_best := 0
var result_frame := 0
var usagi_frames := {}
var usagi_ink := {}
var usagi_pose := {}
var shot_layer: Control


func setup(owner_screen: Control, bundle: Bundle, key: String) -> bool:
	if bundle.source_hash != Bundle.FontBank.SOURCE or not bundle.modules.has("arcade_play") or not Nav.can_use(&"CharaEngine"): return false
	var spec: Dictionary = preload("res://data/arcade_stage.json").data
	var selected := {"info":spec["54"],"play":spec[str(FRAMES[key])]}
	for module: String in ROOTS:
		for role: String in ROOTS[module]:
			if not bundle.audited_tree(module,role,ROOTS[module]).is_empty():
				sources[ROOTS[module][role]] = [module,role]
	for rows: Array in selected.values():
		for row: Array in rows:
			var id := int(row[2])
			if id in [29833,29834,29835]:
				continue # Optional text definitions are not missing sprite roots.
			elif id == Bundle.PLATE:
				if bundle.game_plate() == null: return false
			elif not sources.has(id): return false
	game = key; screen = owner_screen; name = "ArcadePlane"
	skin.bind(bundle)
	surface = Control.new()
	surface.name = "Stage"; surface.size = SIZE; surface.clip_contents = true
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(surface)
	for page: String in selected:
		var container := Control.new(); container.name = page.capitalize()
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE; container.size = SIZE
		surface.add_child(container); pages[page] = container
		for row: Array in selected[page]:
			var node := Control.new(); node.name = row[1]; node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if int(row[2]) in [30334,30482,30511]: node.set_meta(&"fixed_arcade_clip",true)
			container.add_child(node)
			var xf := Transform2D(Vector2(row[3],row[4])/65536,Vector2(row[5],row[6])/65536,Vector2(row[7],row[8])/20)
			node.rotation = xf.get_rotation(); node.scale = xf.get_scale(); node.position = xf.origin
			hosts[page+":"+row[1]] = node; symbols[node] = int(row[2])
	pages.play.hide(); screen.get_node("Column").hide()
	if SafeArea.IOS.enabled: screen.resized.connect(fit)
	else: get_viewport().size_changed.connect(fit)
	fit(); intro(); return true


func fit() -> void:
	if SafeArea.IOS.enabled:
		var room: Vector2 = get_parent().size
		scale = Vector2.ONE * minf(room.x/SIZE.x, room.y/SIZE.y)
		position = (room - SIZE * scale) / 2
		return
	var rect := get_viewport().get_visible_rect()
	var factor := minf(rect.size.x/SIZE.x, rect.size.y/SIZE.y)
	scale = Vector2.ONE*factor; global_position = rect.get_center()-SIZE*factor/2


func host(key: String) -> Control:
	return hosts.get(("info" if phase == "info" else "play")+":"+key)


func layer(key: String, frame := 1, overrides := [], values := {}, styles := {}) -> Control:
	var node := host(key)
	if node == null: return null
	var id: int = symbols[node]
	if game == "usagi" and id in [30358,30364,30384,30372]:
		return usagi_leaves(node,id,sources[id],frame,overrides)
	elif id == 30524 and skin.bundle.source_hash == Bundle.FontBank.SOURCE:
		if node.get_child_count() == 0:
			var tree := skin.bundle.audited_tree("arcade_menu","memory_stage",Bundle.ARCADE_MENU)
			var p: Dictionary = Bundle.placements(tree,id)[0]
			var index = skin.bundle.indices[skin.bundle.modules.arcade_menu.leaf_assets]
			var sprite := Sprite2D.new(); sprite.centered = false
			sprite.texture = skin.bundle.scene_leaf("arcade_menu",tree,int(p.symbolId))
			sprite.transform = Bundle.placement_matrix(p)*index.leaf_transform(str(int(p.symbolId)))
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
			sprite.material = mat
			node.add_child(sprite)
	elif sources.has(id):
		var src: Array = sources[id]
		if not skin.screen_layer(node,src[1],frame,overrides,values,src[0],0,styles):
			push_error("Arcade clip %s (%s:%d): %s" % [key,id,frame,skin.issues]); return null
	elif id == Bundle.PLATE and node.get_child_count() == 0:
		var index := skin.bundle.game_plate()
		if not index: return null
		var sprite := Sprite2D.new(); sprite.centered = false; sprite.texture = index.textures[str(id)]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.transform = index.leaf_transform(str(id)); node.add_child(sprite)
		var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA; sprite.material = mat
	elif id in [29833,29834,29835] and node.get_child_count() == 0 and skin.bundle.texts != null and skin.bundle.texts.entries.has(id):
		var text := TextLeaf.new(); node.add_child(text)
		text.configure(skin.bundle.texts.entries[id],{"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}},skin.bundle.fonts,"info",true)
	return node


# The camera, runners and shot have only unmasked bitmap/shape leaves. All ten
# instances share the finite clip poses; placement never enters the cache key.
func usagi_leaves(node: Control, id: int, src: Array, frame: int, overrides: Array) -> Control:
	var key := [id,frame,overrides]
	if usagi_pose.get(node) == key: return node
	var leaves: Array = usagi_frames.get(key, [])
	if not usagi_frames.has(key):
		var tree := skin.bundle.audited_tree(src[0],src[1],ROOTS[src[0]])
		var data := skin.compose(src[0],tree.merged({"root":id},true),frame,overrides)
		if not data.error.is_empty() or not data.masks.is_empty():
			push_error("Usagi world %d:%d: %s"%[id,frame,data.error if not data.error.is_empty() else "unexpected mask"]); return null
		for cmd: Dictionary in data.items:
			var ct: Dictionary = cmd.color_transform
			if ct.multipliers[3] == 0 and ct.offsets[3] == 0: continue
			var symbol := str(int(cmd.symbol_id))
			if not data.textures.has(symbol): push_error("Usagi world missing texture "+symbol); return null
			if not usagi_ink.has(ct):
				var mat := ShaderMaterial.new(); mat.shader = TINT
				Clips.DrawView.tint_material(mat,cmd); usagi_ink[ct] = mat
			leaves.append([data.textures[symbol],Bundle.placement_matrix(cmd)*data.leaf_transform(symbol),usagi_ink[ct]])
		if Bundle.DrawData.IOS.enabled: Bundle.DrawData.IOS.cache(self,"usagi_frames",key,leaves,"arcade",16)
		else: usagi_frames[key] = leaves
	for i in maxi(leaves.size(),node.get_child_count()):
		var sprite: Sprite2D
		if i < node.get_child_count(): sprite = node.get_child(i)
		else:
			sprite = Sprite2D.new(); sprite.centered = false; sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; node.add_child(sprite)
		sprite.visible = i < leaves.size()
		if sprite.visible:
			sprite.texture = leaves[i][0]; sprite.transform = leaves[i][1]; sprite.material = leaves[i][2]
	usagi_pose[node] = key
	return node


func shot(frame: int) -> void:
	var hud := host("ladoui2")
	if shot_layer == null:
		var p := child_placement("ladoui2","laserx",1)
		if p.get("symbolId") != 30492: push_error("Missing Usagi shot registration"); return
		shot_layer = Control.new(); shot_layer.name = "Shot"; shot_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(shot_layer)
		var xf := Bundle.placement_matrix(p)
		shot_layer.position = xf.origin; shot_layer.rotation = xf.get_rotation(); shot_layer.scale = xf.get_scale()
		# laserx is the first placement, behind the composed controls and text.
		shot_layer.show_behind_parent = true; hud.move_child(shot_layer,0)
	usagi_leaves(shot_layer,30492,sources[30511],frame,[])


func intro() -> void:
	phase = "info"; pages.info.show(); pages.play.hide()
	for key in ["bghome","id29789","minigamebackbt","startgamebt","id29833","id29834","id29835","id28771"]: layer(key)
	layer("minitext2",1,[],{"textx":tr("Mini Games")})
	layer("miniinfo",screen.economy.GAMES.find(game)+1)
	layer("botnav",1,[{"path":[child_depth("botnav","selectx",1)],"frame":6}])
	var account: Dictionary = screen.economy.progress(); var fields := {}
	var display_name := ""; var poses := []
	if screen.has_meta(Nav.RETURN_HOME):
		var editor = screen.get_meta(Nav.RETURN_HOME).session
		if editor != null:
			var summary: Dictionary = editor.call(&"get_slot_summary",editor.call(&"get_active_slot"))
			if summary.get("ok",false):
				display_name = str(summary.displayName).get_slice("\n",0)
				for pair in [["avatars","avatarId"],["titlex","titleId"]]:
					if summary.has(pair[1]): poses.append({"path":[child_depth("topbar",pair[0],1)],"frame":summary[pair[1]]})
	for key: String in ["gems","gold","level","name"]:
		var value := display_name if key == "name" else (tr("Lv.%d") % account.level if key == "level" else Numbers.grouped(account[key]))
		fields[key+"x"] = value; fields[key+"xx"] = value
	fields.xpx = tr("XP: %s") % Numbers.grouped(maxi(0, account.xp_remaining))
	layer("topbar",1,poses,fields,{"xpbar":{"scale_x":account.xp_ratio}})
	refresh_info()
	hit("hardbt",toggle_mode); hit_child("startgamebt","startx",1,start)
	var back := leave.bind(true,false)
	ensure_exit(hit("minigamebackbt", back), "Back to Mini Games", back)


func ensure_exit(target: Control, title: String, callback: Callable) -> void:
	if not SafeArea.IOS.enabled: return
	var recovery := surface.get_node_or_null("Recovery") as Button
	if not callback.is_valid() or (target and target.is_visible_in_tree() and skin.issues.is_empty()):
		if recovery: recovery.hide()
		return
	if not recovery:
		recovery = SafeArea.action(surface, title, recover, Rect2(12,12,228,42))
		recovery.name = "Recovery"
	recovery.text = title
	recovery.set_meta(&"action", callback)
	recovery.show()


func recover() -> void:
	if not leaving: surface.get_node("Recovery").get_meta(&"action").call()


func toggle_mode() -> void:
	var picker: OptionButton = screen.get_node("%Difficulty")
	picker.select(1-picker.selected); picker.item_selected.emit(picker.selected); refresh_info()


func refresh_info() -> void:
	var mode: int = screen.get_node("%Difficulty").selected
	var id: int = screen.economy.GAMES.find(game)+1
	var record: int = screen.economy.data.records[game]["hard" if mode else "easy"]
	layer("hardbt",mode+1); layer("gamerewards",id+10*mode)
	layer("showhigh",mode+1,[],{"scorex":tr("%s best: %d") % [tr("Hard" if mode else "Easy"),record]})


func start() -> void:
	var button: Button = screen.get_node("%Start")
	if not button.disabled: button.pressed.emit()


func play() -> void:
	phase = "play"; dialog = false; result_frame = 0
	previous_best = screen.economy.data.records[game]["hard" if screen.get_node("%Difficulty").selected else "easy"]
	pages.info.hide(); pages.play.show()
	if game == "usagi":
		for node: Control in pages.info.get_children(): skin.release_view(node)
	for node: Control in pages.play.get_children():
		var id: int = symbols[node]; node.show()
		if id in [30277,30328,30334,30267,30513,30522,30542,30239,30249]: node.hide(); continue
		if id in [199,30241,28654,30526]: continue
		if id == 30511: layer(str(node.name),1,[{"path":[1],"frame":11}])
		else: layer(str(node.name))
	var pause := hit("pausebt%d" % (screen.economy.GAMES.find(game)+1),open_confirm)
	ensure_exit(pause, "Pause", open_confirm)


func open_confirm() -> void:
	if phase != "play" or dialog: return
	if game in ["memory","usagi"]: screen.get_node("%Finish").pressed.emit()
	confirmation(true)


func confirmation(on: bool) -> void:
	if phase != "play" or dialog == on: return
	dialog = on; host("gameconfirmx").visible = on
	if on:
		layer("gameconfirmx",2)
		hit_child("gameconfirmx","yesbt",2,answer.bind(true)); hit_child("gameconfirmx","nobt",2,answer.bind(false))
		var cancel := hit_child("gameconfirmx","closebt",2,answer.bind(false))
		ensure_exit(cancel, "Cancel", answer.bind(false))
	elif SafeArea.IOS.enabled:
		var key := "pausebt%d" % (screen.economy.GAMES.find(game)+1)
		ensure_exit(hits.get(key+":"+key), "Pause", open_confirm)


func answer(yes: bool) -> void:
	confirmation(false)
	if game in ["memory","usagi"]: screen.get_node("%Yes" if yes else "%No").pressed.emit()
	elif yes and game == "dance": screen.get_node("%Finish").pressed.emit()
	elif yes: screen.call(&"confirm_plane_exit")


func results(frame: int, score: int, best: int, bits: int, gems: int) -> void:
	if frame < 2: return
	if phase != "results": ensure_exit(null, "", Callable())
	phase = "results"; dialog = false; result_frame = frame
	host("gameconfirmx").hide(); host("getready").hide(); host("minigameover").show()
	var values := {}; var poses := []; var styles := {}
	if frame >= 37:
		values = {"resultsx.scorex":str(score),"resultsx.highscorex":str(best),"resultsx.bitsx":"+"+Numbers.grouped(bits) if bits else "0",
			"resultsx.gemsx":"+"+Numbers.grouped(gems),"resultsx.totalgemsx":Numbers.grouped(screen.economy.data.gems),"resultsx.totalbitsx":Numbers.grouped(screen.economy.data.bits)}
		poses = [{"path":[5,1],"frame":screen.economy.GAMES.find(game)+1}]
		styles = {"resultsx.newhigh":{"visible":score > previous_best}}
	layer("minigameover",frame,poses,values,styles)
	if frame >= 37:
		hit_child("minigameover","retrybt",frame,retry)
		var games := hit_child("minigameover","gamesbt",frame,leave.bind(true,true))
		ensure_exit(games, "Back to Mini Games", leave.bind(true,true))
		hit_child("minigameover","homebt",frame,leave.bind(false,true))


func retry() -> void:
	var button: Button = screen.get_node_or_null("%Retry")
	if button == null: start()
	elif not button.disabled: button.pressed.emit()


func leave(menu: bool, settled: bool) -> void:
	if leaving or not is_inside_tree(): return
	leaving = true
	if settled: screen.enter_home()
	if not menu and screen.has_meta(Nav.RETURN_ARCADE): screen.remove_meta(Nav.RETURN_ARCADE)
	elif menu: screen.set_meta(Nav.RETURN_ARCADE,true)
	return_from_game.call_deferred()


func return_from_game() -> void:
	if is_inside_tree(): Nav.open_destination(get_tree(),Nav.HOME,false,skin.bundle if screen.has_meta(Nav.RETURN_HOME) else null)
	leaving = false


func child_placement(key: String, child: String, frame: int) -> Dictionary:
	var id: int = symbols[host(key)]; var src: Array = sources[id]
	var tree := skin.bundle.audited_tree(src[0],src[1],ROOTS[src[0]])
	for p: Dictionary in Bundle.placements(tree,id,frame):
		if p.instanceName == child: return p
	return {}


func child_depth(key: String, child: String, frame: int) -> int:
	return int(child_placement(key,child,frame).get("depth",0))


func hit_child(key: String, child: String, frame: int, down: Callable, up := Callable()) -> Control:
	var p := child_placement(key,child,frame)
	if p.is_empty(): return null
	return receptor(key,child,int(p.symbolId),Bundle.placement_matrix(p),down,up)


func hit(key: String, down: Callable, up := Callable()) -> Control:
	return receptor(key,key,symbols[host(key)],Transform2D.IDENTITY,down,up)


func receptor(key: String, child: String, id: int, xf: Transform2D, down: Callable, up: Callable) -> Control:
	var parent := host(key); var tag := "%s:%s" % [key,child]
	var src: Array = sources[symbols[parent]]
	var tree := skin.bundle.audited_tree(src[0],src[1],ROOTS[src[0]])
	var geometry := {"symbolId":id,"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}}
	var box := skin.bundle.hit_rect(tree,geometry,1,[],src[0])
	var legends: Array[Rect2] = []
	if id == 29821 and skin.bundle.texts != null:
		for state in [1,2]:
			for p: Dictionary in Bundle.placements(tree,id,state):
				var row: Dictionary = skin.bundle.texts.entries.get(int(p.symbolId),{})
				if row.is_empty(): continue
				var b: Array = row.bounds
				var legend := Bundle.placement_matrix(p) * Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
				box = box.merge(legend); legends.append(legend)
	if not box.has_area(): return null
	var control: Control = hits.get(tag)
	if control == null:
		match id:
			30241: control = PadHit.new()
			29821:
				control = DifficultyHit.new(); control.legend_boxes = legends
			_: control = Control.new()
		control.name = "Hit_"+child; hits[tag] = control
		control.gui_input.connect(on_pointer.bind(key,down,up)); control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		parent.add_child(control)
	control.position = xf*box.position; control.size = box.size
	control.rotation = xf.get_rotation(); control.scale = xf.get_scale()
	return control


func on_pointer(event: InputEvent, key: String, down: Callable, up: Callable) -> void:
	if phase == "results" and key != "minigameover" or dialog and key != "gameconfirmx": return
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT or event is InputEventScreenTouch:
		if event.canceled: return
		var action := down if event.pressed else up
		if action.is_valid(): action.call()


func _exit_tree() -> void:
	skin.clear()
