extends Control

const IOS = preload("res://common/ios_policy.gd")
const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Geometry = preload("res://customizer/panel_geometry.gd")
const Batch = preload("res://customizer/preset_card_batch.gd")
const FilesWriter = preload("res://common/ios_png.gd")
const Store = Batch.Store
const LIMIT := 40
const LEFT := [6,132,257,383,508]
const TOP := [5,185.5]
const ROOM := Vector2(118,144)
const UPLOAD_US := 4000

var source: Bundle
var baker: Control
var backing: Texture2D
var backing_region: Rect2
var cache := {}
var page := Vector2i.ZERO
var pixels := Vector2i.ZERO
var cards := {}
var work: Array[int] = []
var issue := ""
var stats := {}

var stamp := ""
var initialized := false
var blank_job := {}
var persistent := false
var keys_by_cell := {}
var staged := {}
var loads: Batch
var operation := ""
var retired: Array[Batch] = []
var writer: Batch
var actors := {}
var planning: Array[int] = []
var needed := {}
var requests := []
var leaf_pool := {}
var mod_pool := {}
var leaf_folder := ""
var leaf_id := ""
var decode_started := 0
var upload := 0
var in_flight := -1
var to_store := {}

# Serialize producers across overlapping screens. The latest page replaces queued
# work while the previous worker drains; no new lanes or readbacks until it joins.
var _retry: Button
var _ios_pending := false
var _ios_resume_page := Vector2i.ZERO
var _readback_bytes := 0


func _ready() -> void:
	if IOS.enabled:
		IOS.watch(self)
		var mods := Bundle.mod_manager()
		if mods: mods.catalog_changed.connect(_mods_changed)
	mouse_filter = MOUSE_FILTER_IGNORE
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_notify_transform(true)
	get_viewport().size_changed.connect(refresh_extent,CONNECT_DEFERRED)
	set_process(false)


static func aperture(cell: int) -> Rect2:
	return Rect2(Vector2(LEFT[cell%5],TOP[cell/5]),ROOM)


func physical_extent() -> Vector2i:
	var t := get_screen_transform()
	return Vector2i((ROOM * Vector2(t.x.length(),t.y.length())).round()).max(Vector2i(2,2))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready() and page != Vector2i.ZERO:
		refresh_extent.call_deferred()
	if IOS.enabled and what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_OS_MEMORY_WARNING]:
		ios_resume.call_deferred()


func _mods_changed() -> void:
	var next := page
	var mods := Bundle.mod_manager()
	persistent = not mods or mods.catalog.get("entries",[]).is_empty()
	cache.clear()
	if next != Vector2i.ZERO: start_page(next)


func ios_trim() -> void:
	var next := page if page != Vector2i.ZERO else _ios_resume_page
	cancel_page()
	_ios_resume_page = next
	for job in retired: job.discard()
	retired.clear(); _release_owner(); set_process(false)


func ios_resume() -> void:
	if _ios_resume_page != Vector2i.ZERO and is_inside_tree(): start_page(_ios_resume_page)


func _release_owner() -> void:
	if FilesWriter.prefetch and FilesWriter.prefetch.get_ref() == self: FilesWriter.prefetch = null


func refresh_extent() -> void:
	if page != Vector2i.ZERO and pixels != physical_extent(): start_page(page)


func configure(bundle: Bundle, tree: Dictionary, frame: int, family: int, number: int) -> void:
	var mount := Geometry.named(tree,28001,frame,"allpresets")
	if mount.get("symbolId") != 26423: cancel_page(); return
	if source != bundle:
		cancel_page(); source = bundle; initialized = false; backing = null; cache.clear()
		leaf_id = source.modules.character.leaf_assets
		leaf_folder = source.folder.path_join(leaf_id).get_base_dir()
		# The unused page supplies only the blank interior behind the transparent portrait.
		var blank := Bundle.placements(tree,26423,9)
		if blank.size() != 1: fail("Missing empty preset sheet"); return
		var id := str(int(blank[0].symbolId)); var relative: String = source.modules.ui.leaf_assets
		var index: Bundle.DrawData = source.indices[relative]
		var entry: Dictionary = index.assets[id]
		var folder := source.folder.path_join(relative).get_base_dir()
		blank_job = {"folder":folder,"entry":entry,"density":index.density(entry)}
		if IOS.enabled: blank_job.identity = _leaf_key(index,folder,id,blank_job.density)
		else: backing = index.textures.get(id)
		backing_region = (Bundle.placement_matrix(blank[0])*index.leaf_transform(id)).affine_inverse()*aperture(0)
		var mods := Bundle.mod_manager()
		# Mod files can change independently of the accredited bundle. Keep those cards in RAM only.
		persistent = not mods or mods.catalog.get("entries",[]).is_empty()
	var xf := Bundle.placement_matrix(mount)
	position = xf.origin; scale = xf.get_scale(); rotation = xf.get_rotation()
	if page != Vector2i(family,number) or pixels != physical_extent(): start_page(Vector2i(family,number))


func start_page(next: Vector2i) -> void:
	cancel_page(false); page = next; pixels = physical_extent(); issue = ""
	stats = {"bakes":0,"disk_hits":0,"ram_hits":0,"leaf_decodes":0,"offscreen_items":0,"presentations":0,"compose_ms":0.0,"decode_wall_ms":0.0,"upload_ms":0.0,"stage_ms":0.0,"readback_ms":0.0}
	show(); _begin_page()


func _begin_page() -> void:
	if IOS.enabled:
		var owner: Object = FilesWriter.prefetch.get_ref() if FilesWriter.prefetch else null
		if not can_process() or FilesWriter.busy or not retired.is_empty() or (owner and owner != self):
			_ios_pending = true; set_process(true); return
		_ios_pending = false; FilesWriter.prefetch = weakref(self)
	if not initialized:
		var job := {"folder":source.folder,"swf":source.source_hash,"inputs":["bundle.json",leaf_id,source.modules.character.timelines.actor,source.modules.presets.catalog]}
		var bytes := 0
		if IOS.enabled:
			for relative: String in job.inputs:
				var error := Batch.DrawData.check_file(source.folder,relative)
				if not error.is_empty(): fail(error); return
			bytes = 65536 # Streaming SHA-256.
			if not backing: backing = IOS.lookup(blank_job.identity)
		if not backing:
			job.blank = blank_job.duplicate()
			job.blank.dir = null if Batch.DrawData.apk_assets(blank_job.folder) else DirAccess.open(blank_job.folder)
			if IOS.enabled:
				var cost := Batch.leaf_cost(job.blank,blank_job.folder)
				if cost <= 0: fail("Invalid empty preset sheet"); return
				bytes += cost
		if not start_batch("prepare",[job],Batch.prepare,bytes): fail(IOS.PRESSURE)
	else: lookup()


func lookup() -> void:
	var from_disk := {}
	for cell in 10:
		var row: Dictionary = source.preset_clubs[page.x-1].entries[(page.y-1)*10+cell]
		if not row.has("code"): continue
		var key := Store.key(stamp,source.scale_factor,pixels,page,cell)
		keys_by_cell[cell] = key
		if cache.has(key):
			var texture: Texture2D = cache[key]; cache.erase(key); cache[key] = texture
			staged[cell] = texture; stats.ram_hits += 1
		else: from_disk[cell] = key
	if IOS.enabled and not _make_card_room(): fail(IOS.PRESSURE); return
	if from_disk.is_empty(): present(); return
	if persistent:
		var bytes := Store.MAX_PNG + (from_disk.size()+2)*IOS.rgba(pixels) if IOS.enabled else 0
		if start_batch("read",[{"dir":Store.directory(false),"pixels":pixels,"keys_by_cell":from_disk}],Batch.read_page,bytes): return
	plan_actors({})


func _make_card_room() -> bool:
	# Pin all hits first. Predict the entire new page, not just the next upload.
	var count := keys_by_cell.size(); var bytes := count*IOS.rgba(pixels)
	var keep := keys_by_cell.values()
	var old := []
	for key: String in cache:
		if key in keep: continue
		old.append(key); count += 1; bytes += IOS.rgba(Vector2i(cache[key].get_size()))
	for key: String in old:
		if count <= 20 and bytes <= 24*IOS.MIB: break
		bytes -= IOS.rgba(Vector2i(cache[key].get_size())); count -= 1
		cache.erase(key); stats["evictions"] = stats.get("evictions",0)+1
	return bytes <= 24*IOS.MIB


func _stage(cell: int, image: Image) -> bool:
	var texture := ImageTexture.create_from_image(image)
	if IOS.enabled:
		if not texture: fail(IOS.PRESSURE); return false
		var cost := IOS.rgba(image.get_size(),image.has_mipmaps())
		if not IOS.card(texture,cost):
			cache.clear() # Other screens may still pin cards; staged keeps our visible hits.
			if not IOS.card(texture,cost): fail(IOS.PRESSURE); return false
	staged[cell] = texture
	return true


func start_batch(kind: String, input: Array, fn: Callable, bytes := 0) -> bool:
	var batch := Batch.new()
	if IOS.enabled and not batch.reserve(bytes): return false
	operation = kind; loads = batch; loads.start(input,fn); set_process(true)
	return true


func cancel_page(drop_cache := true) -> void:
	if loads: retired.append(loads); loads = null
	if IOS.enabled:
		_ios_pending = false; _ios_resume_page = Vector2i.ZERO
		if _retry: _retry.hide(); _retry.queue_free(); _retry = null
		if writer: retired.append(writer); writer = null
		for job in retired: job.cancel()
		if retired.is_empty(): _release_owner()
		if _readback_bytes: IOS.release(_readback_bytes); _readback_bytes = 0
		if drop_cache: cache.clear(); backing = null; initialized = false
		decode_started = 0; operation = ""; queue_redraw()
	if RenderingServer.frame_post_draw.is_connected(readback): RenderingServer.frame_post_draw.disconnect(readback)
	if baker: baker.free(); baker = null
	work.clear(); actors.clear(); planning.clear(); needed.clear(); requests = []; leaf_pool.clear(); mod_pool.clear(); keys_by_cell.clear(); staged.clear(); cards.clear(); to_store.clear()
	page = Vector2i.ZERO; in_flight = -1; hide(); set_process(not retired.is_empty() or writer != null)


func _exit_tree() -> void:
	if IOS.enabled: ios_trim(); return
	if loads: loads.join()
	if writer: writer.join()
	for job in retired: job.join()


func fail(message: String) -> void:
	var next := page
	issue = message; cancel_page()
	if IOS.enabled and message == IOS.PRESSURE and next != Vector2i.ZERO:
		_retry = Button.new(); _retry.text = tr(message)
		_retry.position = aperture(0).position; _retry.size = Vector2(620,48)
		_retry.pressed.connect(start_page.bind(next)); add_child(_retry); show()
	else: push_error("Preset thumbnail: "+message)


func _process(_delta: float) -> void:
	for i in range(retired.size()-1,-1,-1):
		if retired[i].ready(): retired[i].discard(); retired.remove_at(i)
	if writer and writer.ready(): writer.discard(); writer = null
	if IOS.enabled:
		if writer or not retired.is_empty(): return
		if _ios_pending: _begin_page(); return
	if loads:
		if not loads.ready(): return
		loads.join()
		if operation == "upload":
			if decode_started:
				stats.decode_wall_ms += (Time.get_ticks_usec()-decode_started)/1000.0; decode_started = 0
			upload_batch(); return
		var completed := loads; loads = null
		if operation == "prepare":
			_prepare(completed.results[0]); completed.discard()
			if initialized: lookup()
		else:
			plan_actors(completed.results[0]); completed.discard()
		return
	if not planning.is_empty(): compose_batch(); return
	if in_flight == -1 and not work.is_empty(): paint_actor(); return
	if IOS.enabled and in_flight == -1: _release_owner()
	set_process(not retired.is_empty() or writer != null)


func _prepare(result: Dictionary) -> void:
	if result.has("error"): fail(result.error); return
	if result.has("image"):
		backing = _leaf_texture(result.image,blank_job)
		if not backing: fail(IOS.PRESSURE); return
	stamp = result.stamp; initialized = true; persistent = persistent and not stamp.is_empty()


# Use the same identity as DrawData.ios_leaf; a foreground draw may have
# populated the LRU between dispatch and upload.
static func _leaf_key(index: Bundle.DrawData, folder: String, key: String, density: float) -> Array:
	return [index.index_id if index.index_id else index.get_instance_id(),folder,key,density]


func _leaf_texture(image: Image, job: Dictionary) -> Texture2D:
	if not IOS.enabled: return ImageTexture.create_from_image(image)
	if job.has("identity"):
		var existing := IOS.lookup(job.identity)
		if existing: return existing
	var cost := IOS.rgba(image.get_size(),image.has_mipmaps())
	if not IOS.make_room(cost): return null
	var texture := ImageTexture.create_from_image(image)
	if not texture or not IOS.admit(texture,cost): return null
	if job.has("identity"): IOS.remember(job.identity,texture)
	return texture


func plan_actors(hits: Dictionary) -> void:
	for cell: int in keys_by_cell:
		if staged.has(cell): continue
		if hits.has(cell):
			if not _stage(cell,hits[cell]): return
			stats.disk_hits += 1; continue
		planning.append(cell)
	if planning.is_empty(): present()
	else: set_process(true)


static func portrait_box(anchors: Dictionary) -> Rect2:
	if not anchors.has("head"): return Rect2()
	var b: Array = anchors.head.box
	var head := Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
	if not head.has_area(): return Rect2()
	var w := maxf(head.size.x*1.04,head.size.y*0.96)
	return Rect2(head.get_center().x-w/2,head.position.y-0.02*w,w,w*ROOM.y/ROOM.x)


static func visible_draw(draw: Dictionary, index: Bundle.DrawData, box: Rect2) -> Dictionary:
	if not box.has_area(): return draw
	for group: Array in draw.masks:
		for ink: Dictionary in group:
			if not ink.masks.is_empty(): return draw
	var items := []; var masks := []; var mask_ids := {}
	for cmd: Dictionary in draw.items:
		var key := str(int(cmd.symbol_id))
		if not cmd.has("mod_resource") and index.assets.has(key):
			var entry: Dictionary = index.assets[key]; var density := index.density(entry)
			var size := Vector2(ceilf(entry.width*density),ceilf(entry.height*density))
			var xf := Bundle.placement_matrix(cmd)*index.leaf_transform(key)
			if not (xf*Rect2(Vector2.ZERO,size)).intersects(box,true): continue
		var ink := cmd.duplicate(); ink.z = items.size()
		var remapped := []
		for id in ink.masks:
			if not mask_ids.has(id): mask_ids[id]=masks.size(); masks.append(draw.masks[int(id)])
			remapped.append(mask_ids[id])
		ink.masks = remapped; items.append(ink)
	var result := draw.duplicate(); result.items = items; result.masks = masks; result.draw_calls = items.size()
	return result


func compose_batch() -> void:
	var start := Time.get_ticks_usec(); var deadline := start+UPLOAD_US
	var index: Bundle.DrawData = source.indices[leaf_id]
	while not planning.is_empty():
		var cell: int = planning.pop_front()
		var row: Dictionary = source.preset_clubs[page.x-1].entries[(page.y-1)*10+cell]
		var scratch := source.preset_compositor
		if not scratch: fail(source.error); return
		var result: Dictionary = scratch.apply_club_preset(0,row.code,"full",1)
		if not result.ok: fail(result.error); return
		result = scratch.compose_character(0)
		if not result.ok: fail(result.error); return
		var draw: Dictionary = result.draw_list
		result = scratch.get_anim_part_anchors(0,0)
		if not result.ok: fail(result.error); return
		var box := portrait_box(result.anchors)
		# Only the head aperture reaches the framebuffer. Keep a one-pixel margin
		# and don't decode/upload boots or other quads completely outside it.
		if box.has_area():
			var count: int = draw.items.size()
			draw = visible_draw(draw,index,box.grow(maxf(box.size.x/pixels.x,box.size.y/pixels.y)))
			stats.offscreen_items += count-draw.items.size()
		actors[cell] = {"draw":draw,"box":box}; work.append(cell)
		for list: Array in [draw.items]+draw.masks:
			for cmd: Dictionary in list:
				if cmd.has("mod_resource"):
					var ref_id: String = cmd.mod_resource
					if needed.has(ref_id): continue
					var mod: Dictionary = Bundle.mod_manager().image_job(ref_id)
					if mod.is_empty(): fail("Missing mod image: "+ref_id); return
					needed[ref_id] = true; requests.append({"mod":mod,"key":ref_id}); continue
				var key := str(int(cmd.symbol_id))
				if needed.has(key) or not index.assets.has(key): continue
				needed[key] = true
				var entry: Dictionary = index.assets[key]
				var job := {"key":key,"entry":entry,"density":index.density(entry)}
				if IOS.enabled:
					job.identity = _leaf_key(index,leaf_folder,key,job.density)
					var existing := IOS.lookup(job.identity)
					if existing: leaf_pool[key] = existing; continue
				elif index.textures.has(key): leaf_pool[key] = index.textures[key]; continue
				requests.append(job)
		if IOS.enabled or Time.get_ticks_usec() >= deadline: break
	stats.compose_ms += (Time.get_ticks_usec()-start)/1000.0
	if not IOS.enabled and not planning.is_empty(): return
	stats.leaf_decodes += requests.size(); needed.clear()
	_start_leaves()


func _start_leaves() -> void:
	var batch := Batch.new(); var input := requests
	if IOS.enabled:
		# Keep only one actor pinned. Split large actors at the first scratch
		# refusal, then continue after uploading and releasing this chunk.
		input = []
		while not requests.is_empty() and input.size() < 16:
			var cost := Batch.leaf_cost(requests.front(),leaf_folder)
			if cost <= 0:
				batch.discard(); fail("Invalid preset leaf: "+str(requests.front().key)); return
			if not batch.reserve(cost):
				if input.is_empty(): fail(IOS.PRESSURE); return
				break
			input.append(requests.pop_front())
	else: requests = []
	upload = 0; decode_started = Time.get_ticks_usec()
	operation = "upload"; loads = batch; loads.start_leaves(input,leaf_folder)
	if IOS.enabled:
		stats["lanes"] = maxi(stats.get("lanes",0),loads.lanes)
		stats["decode_peak"] = maxi(stats.get("decode_peak",0),loads.scratch)


func upload_batch() -> void:
	var start := Time.get_ticks_usec(); var deadline := start+UPLOAD_US
	while upload < loads.jobs.size():
		var result: Dictionary = loads.results[upload]
		if result.has("error"): fail(result.error); return
		var pool := mod_pool if loads.jobs[upload].has("mod") else leaf_pool
		var texture := _leaf_texture(result.image,loads.jobs[upload])
		if not texture: fail(IOS.PRESSURE); return
		pool[loads.jobs[upload].key] = texture
		loads.results[upload] = null; upload += 1
		if Time.get_ticks_usec() >= deadline: break
	stats.upload_ms += (Time.get_ticks_usec()-start)/1000.0
	if upload < loads.jobs.size(): return
	loads.discard(); loads = null
	if not requests.is_empty(): _start_leaves()
	else: paint_actor()


func paint_actor() -> void:
	var start := Time.get_ticks_usec()
	if IOS.enabled:
		var bytes := 2*IOS.rgba(pixels)
		if not IOS.reserve(bytes): fail(IOS.PRESSURE); return
		_readback_bytes = bytes
	if not baker:
		baker = Clips.VIEW.instantiate(); baker.size = ROOM; add_child(baker)
		# The iOS stage retires hidden targets to 2x2. Hide only its presentation.
		if IOS.enabled: baker.get_node("Container").hide()
		else: baker.hide()
		stats["baker_created"] = true
	in_flight = work.pop_front()
	var actor: Dictionary = actors[in_flight]
	var data := Bundle.DrawData.new(); data.use_index(source.indices[leaf_id])
	data.textures = leaf_pool; data.mod_textures = mod_pool; data.missing = {}
	if not data.prepare_draw_list(leaf_folder,actor.draw,false,null,true): fail(data.error); return
	baker.display_combat(data)
	if IOS.enabled and baker.has_node("MemoryNotice"): fail(IOS.PRESSURE); return
	var box: Rect2 = actor.box if actor.box.has_area() else baker.bounds
	if not box.has_area(): fail("Empty character bounds"); return
	baker.shared_bounds = box; baker.fit(); baker.invalidate()
	stats.stage_ms += (Time.get_ticks_usec()-start)/1000.0
	set_process(false); RenderingServer.frame_post_draw.connect(readback,CONNECT_ONE_SHOT)


func readback() -> void:
	if physical_extent() != pixels: start_page(page); return
	var start := Time.get_ticks_usec()
	var image: Image = baker.view.get_texture().get_image()
	if not image or image.get_size() != pixels: fail("Invalid thumbnail framebuffer"); return
	if image.generate_mipmaps() != OK: fail("Could not generate thumbnail mipmaps"); return
	if not _stage(in_flight,image): return
	stats.bakes += 1
	if IOS.enabled:
		# Transfer the CPU image reservation to the sole writer. Disk caching
		# is optional; the next actor never waits while holding decoded images.
		if persistent and IOS.reserve(Store.MAX_PNG):
			writer = Batch.new(); writer.scratch = _readback_bytes + Store.MAX_PNG
			writer.start([{"dir":Store.directory(true),"images":{keys_by_cell[in_flight]:image}}],Batch.write_page)
		else: IOS.release(_readback_bytes)
		_readback_bytes = 0
		actors.clear(); leaf_pool.clear(); mod_pool.clear()
		if not planning.is_empty(): baker.clear_batch()
	elif persistent: to_store[keys_by_cell[in_flight]] = image
	stats.readback_ms += (Time.get_ticks_usec()-start)/1000.0
	in_flight = -1
	if work.is_empty() and planning.is_empty():
		baker.free(); baker = null; actors.clear(); leaf_pool.clear(); mod_pool.clear(); present()
	else: set_process(true)


func present() -> void:
	for cell: int in staged:
		var key: String = keys_by_cell[cell]
		if not cache.has(key) and cache.size() >= LIMIT: cache.erase(cache.keys().front())
		cache[key] = staged[cell]
	cards = staged; staged = {}; stats.presentations += 1; queue_redraw()
	if IOS.enabled and not writer: _release_owner()
	if not to_store.is_empty():
		if writer: retired.append(writer)
		writer = Batch.new(); writer.start([{"dir":Store.directory(true),"images":to_store}],Batch.write_page); to_store = {}
	set_process(not retired.is_empty() or writer != null)


func _draw() -> void:
	for cell: int in cards: draw_texture_rect_region(backing,aperture(cell),backing_region)
	for cell: int in cards: draw_texture_rect(cards[cell],aperture(cell),false)
