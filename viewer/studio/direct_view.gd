extends "res://scripts/stage.gd"

const FLAT = preload("res://scenes/draw_list_view.tscn")

class Tile extends "res://scripts/stage.gd":
	func resize_target() -> void:
		if view == null: return
		view.size_2d_override = Vector2i(size).max(Vector2i.ONE)
		view.size = Vector2i(size*2).max(Vector2i(2,2))
		fit()

var flat: Array[Sprite2D] = []
var volatile_ids := {}
var pending := false
var generation := 0
var tiles := {}
var baked_scale := true
var cache_runs := true


# Unmasked leaves belong to the stage canvas, not to a private render target.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layers = Node2D.new()
	layers.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	add_child(layers)
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSFORM_CHANGED or not is_node_ready(): return
	var xf := get_screen_transform()
	var use_baked := maxf(xf.x.length(),xf.y.length()) <= 2.0
	if baked_scale == use_baked: return
	baked_scale = use_baked
	for cached in flat:
		cached.visible = baked_scale
		for sprite: Sprite2D in cached.get_meta(&"leaves"): sprite.visible = not baked_scale


func invalidate() -> void:
	pass # CanvasItem retains draw commands; there is no texture to invalidate.


# Bake consecutive, unchanged leaves once, in authored Z order. The stage
# keeps only the HD texture, not a live render target for each character.
func display_combat(data: DrawData) -> void:
	var same := batch != null and batch.items.size() == data.items.size()
	var rebuild := not same
	if same:
		for i in mini(data.items.size(),batch.items.size()):
			var cmd: Dictionary = data.items[i]; var old: Dictionary = batch.items[i]
			if not same_leaf(data,cmd,batch,old): same = false; rebuild = true; continue
			if sprites[i] == null or (sprites[i] is TextLeaf and cmd != old): same = false; rebuild = true
			if cmd != old and not volatile_ids.has(cmd.symbol_id):
				volatile_ids[cmd.symbol_id] = true; rebuild = true
	if rebuild:
		generation += 1
		for cached in flat: cached.free()
		flat.clear()
		for sprite in sprites:
			if sprite: sprite.show()
	if same:
		var previous := batch; batch = data
		for i in sprites.size():
			var cmd: Dictionary = data.items[i]; var old: Dictionary = previous.items[i]
			if sprites[i] == null or cmd == old: continue
			if cmd.matrix != old.matrix: move_leaf(i,command_matrix(cmd.matrix))
			if cmd.color_transform != old.color_transform: tint_material(sprites[i].material,cmd)
		refresh_combat_bounds()
	if not same: super.display_combat(data)
	if rebuild and cache_runs and not DrawData.IOS.enabled and DisplayServer.get_name() != "headless" and not pending:
		pending = true; bake.call_deferred()


func bake() -> void:
	pending = false
	if not is_inside_tree(): return
	var version := generation
	var jobs := []
	var first := 0
	for i in sprites.size()+1:
		if i < sprites.size() and sprites[i] != null and not sprites[i] is TextLeaf and not batch.items[i].has("mod_resource") and not volatile_ids.has(batch.items[i].symbol_id): continue
		if i-first >= 3:
			var source := DrawData.new(); source.use_index(batch); source.items = batch.items.slice(first,i)
			# The same run recurs after a blink. Z is relative to the run, not
			# its previous index among all the leaves of this actor.
			var signature := []
			for cmd: Dictionary in source.items: signature.append([cmd.symbol_id,cmd.matrix,cmd.color_transform])
			if tiles.has(signature):
				show_tile(tiles[signature],first,i); first = i+1; continue
			var tile: Control = FLAT.instantiate(); tile.set_script(Tile); add_child(tile); tile.hide()
			var box := Rect2()
			for j in range(first,i):
				var rect := sprites[j].transform * sprites[j].get_rect()
				box = rect if j==first else box.merge(rect)
			box = Rect2(box.position.floor()-Vector2.ONE,box.end.ceil()-box.position.floor()+Vector2.ONE*2)
			# Avoid a giant bake for a zoomed/offstage decoration; direct drawing is lossless.
			if box.size.x*2 <= 2048 and box.size.y*2 <= 2048:
				tile.size = box.size; tile.shared_bounds = box; tile.display(source)
				tile.invalidate()
				jobs.append([tile,box,first,i,signature])
			else: tile.free()
		first = i+1
	if jobs.is_empty(): return
	# A scene switch can free this view and its child tiles before the next draw.
	# An instance-bound signal connection then disconnects without resuming a dead coroutine.
	RenderingServer.frame_post_draw.connect(finish_bake.bind(version,jobs),CONNECT_ONE_SHOT)


func finish_bake(version: int, jobs: Array) -> void:
	for job: Array in jobs:
		var tile = job[0]
		if version == generation:
			var image: Image = tile.view.get_texture().get_image()
			if image == null or image.is_empty(): push_error("Studio: could not cache HD leaves")
			else:
				var mipmaps := image.generate_mipmaps()
				if mipmaps != OK:
					push_error("Studio HD mipmaps: "+error_string(mipmaps)); tile.free(); continue
				var entry := [ImageTexture.create_from_image(image),tile.get_node("Container").material,job[1]]
				if tiles.size() >= 12: tiles.erase(tiles.keys().front())
				tiles[job[4]] = entry; show_tile(entry,job[2],job[3])
		tile.free()


func show_tile(entry: Array, first: int, end: int) -> void:
	var cached := Sprite2D.new(); cached.centered = false; cached.texture = entry[0]; cached.material = entry[1]
	cached.scale = entry[2].size/cached.texture.get_size(); cached.position = entry[2].position
	layers.add_child(cached); layers.move_child(cached,sprites[first].get_index()); flat.append(cached)
	cached.set_meta(&"leaves",sprites.slice(first,end)); cached.visible = baked_scale
	for j in range(first,end): sprites[j].visible = not baked_scale
