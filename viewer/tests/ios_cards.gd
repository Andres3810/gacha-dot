extends SceneTree

const IOS = preload("res://common/ios_policy.gd")
const Checks = preload("res://tests/preset_card_cache_checks.gd")
const Store = Checks.Store
const Thumbs = Checks.Thumbs
const Batch = Checks.Batch
const Bundle = Thumbs.Bundle
const FOLDER := "user://GameData"
const INPUTS := ["bundle.json","index.json","actor.json","presets.json"]
const MATRIX := {"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0}
var failures := 0
var bundle: Bundle
var layout := {}
var stamp := ""


class TestCompositor:
	var modded := false

	func apply_club_preset(_slot, _code, _mode, _frame) -> Dictionary: return {"ok":true}

	func get_anim_part_anchors(_slot, _frame) -> Dictionary:
		return {"ok":true,"anchors":{"head":{"box":[0,0,32,32]}}}

	func compose_character(_slot) -> Dictionary:
		var ink := {"symbol_id":1,"z":0,"is_image":true,"visible":true,"matrix":MATRIX,"masks":[0],
			"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]}}
		var mask := ink.duplicate(); mask.symbol_id = 2; mask.masks = []
		if modded: ink.symbol_id = 0; ink.mod_resource = "fixture:piece/image"
		return {"ok":true,"draw_list":{"schemaVersion":1,"parameters":{"pose":0,"shirt":0},
			"items":[ink],"masks":[[mask]],"warnings":[],"draw_calls":1}}


func _initialize() -> void:
	IOS.enabled = true
	bundle = Bundle.new()
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures += 1; push_error(message)
	return ok


func image(size: Vector2i) -> Image:
	var img := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	img.fill(Color.CORAL)
	return img


func disk(dir: DirAccess) -> void:
	var size := Vector2i(7,9); var png := image(size).save_png_to_buffer()
	var key := Store.key(stamp,2,size,Vector2i.ONE,0)
	var name := key+"-"+Store.digest(png)+".png"
	var part := name.get_basename()+".part"
	var path := dir.get_current_dir()
	check(Store.commit(dir,key,png) and Store.read(dir,[name],size) != null,"Committed PNG with matching digest and IHDR")
	check(Store.read(dir,[name],size+Vector2i.ONE) == null,"Wrong extent is a miss")
	check(Checks.bytes_at(path.path_join(name),png.slice(0,48)) and Store.read(dir,[name],size) == null,"Torn PNG is a miss")
	check(Store.commit(dir,key,png) and Store.read(dir,[name],size) != null,"Repair corrupt cache file")
	for other in [part,"v1-private.png","v1-999999-0-0.part"]:
		check(Checks.bytes_at(path.path_join(other),png),"Seed partial and unrelated files")
	Store._ios_disk.lock()
	var other_dir := Store.directory(false)
	var task := WorkerThreadPool.add_task(func(): Store.prune(other_dir,0,0))
	WorkerThreadPool.wait_for_task_completion(task); Store._ios_disk.unlock()
	check(dir.file_exists(part) and dir.file_exists(name),"Busy writer excludes prune")
	Store.prune(dir,0,0)
	check(not dir.file_exists(part) and not dir.file_exists(name) and dir.file_exists("v1-private.png") and dir.file_exists("v1-999999-0-0.part"),"Only owned files and expired staging are pruned")
	for i in 256:
		var sibling := Store.key(stamp,2,size,Vector2i(1,i+2),0)+"-"+Store.digest(png)+".png"
		check(Checks.bytes_at(path.path_join(sibling),png),"Seed full file quota")
	check(Store.commit(dir,key,png) and Store.list_entries(dir).size() == 256 and dir.file_exists(name),"Make a free slot before rename")
	Store.prune(dir,0,0)
	var block := PackedByteArray(); block.resize(8*IOS.MIB)
	var suffix := "-"+Store.digest(block)+".png"
	for i in 4:
		check(Checks.bytes_at(path.path_join(Store.key(stamp,2,size,Vector2i(1,i+2),0)+suffix),block),"Seed full byte quota")
	check(Store.commit(dir,key,png) and dir.file_exists(name) and Store.list_entries(dir).size() == 4,"Reserve space using actual on-disk lengths")
	block.append(0)
	check(not Store.commit(dir,key,block),"Reject PNG larger than 8 MiB")
	Store.prune(dir,0,0)


func fixture() -> void:
	check(DirAccess.make_dir_recursive_absolute(FOLDER) == OK,"Private fixture directory")
	for file: String in INPUTS: check(Checks.bytes_at(FOLDER.path_join(file),"{}".to_utf8_buffer()),"Fingerprint input")
	bundle.folder = FOLDER; bundle.source_hash = "test"; bundle.scale_factor = 2
	stamp = Store.fingerprint(FOLDER,bundle.source_hash,INPUTS)
	var index := Batch.DrawData.new(); index.raster_scale = 2
	for id in [1,2,3]:
		var size := Vector2i(64,64) if id == 1 else (Vector2i(16,32) if id == 2 else Vector2i(128,160))
		var file := str(id)+(".webp" if id == 1 else ".png")
		var img := image(size)
		check(Checks.bytes_at(FOLDER.path_join(file),img.save_webp_to_buffer() if id == 1 else img.save_png_to_buffer()),"Synthetic leaf")
		index.assets[str(id)] = {"type":"shape" if id == 1 else "bitmap","png":file,"offset_x":0,"offset_y":0,
			"width":32 if id == 1 else size.x,"height":32 if id == 1 else size.y}
	bundle.modules = {"character":{"leaf_assets":INPUTS[1],"timelines":{"actor":INPUTS[2]}},
		"ui":{"leaf_assets":INPUTS[1]},"presets":{"catalog":INPUTS[3]}}
	bundle.indices[INPUTS[1]] = index; bundle.preset_compositor = TestCompositor.new()
	var rows := []
	for i in 40: rows.append({"code":str(i)} if i < 32 else {})
	bundle.preset_clubs = [{"entries":rows}]
	var sheet := []; sheet.resize(9); sheet[8] = [{"symbolId":3,"matrix":MATRIX}]
	layout = {"layout":{28001:[{"symbolId":26423,"instanceName":"allpresets","matrix":MATRIX}]},"frame_layout":{26423:sheet}}


func seed_pages(dir: DirAccess, size: Vector2i, pages: int) -> void:
	var png := image(size).save_png_to_buffer()
	var suffix := "-"+Store.digest(png)+".png"
	for n in pages:
		for cell in 10:
			var name := Store.key(stamp,2,size,Vector2i(1,n+1),cell)+suffix
			check(Checks.bytes_at(dir.get_current_dir().path_join(name),png),"Seed synthetic warm page")


func wait_page(tiles: Thumbs, count: int) -> void:
	var deadline := Time.get_ticks_msec()+10000
	while (tiles.cards.size() != count or tiles.writer) and tiles.issue.is_empty() and Time.get_ticks_msec() < deadline:
		if not check(tiles.cards.size() in [0,count] and tiles.retired.size() <= 1 and not (tiles.writer and tiles.in_flight != -1),"Atomic page and single readback/writer"): break
		await process_frame
	check(tiles.cards.size() == count and tiles.stats.presentations == 1 and tiles.issue.is_empty(),
		"Complete page: %s page=%s paused=%s active=%s op=%s ready=%s stats=%s" % [tiles.issue,tiles.page,paused,tiles.is_processing(),tiles.operation,tiles.loads != null and tiles.loads.ready(),tiles.stats])
	check(not tiles.baker and not tiles.loads and not tiles.writer and IOS.scratch == 0,"Release targets, jobs and scratch after presentation")


func warm(dir: DirAccess, tiles: Thumbs) -> void:
	seed_pages(dir,tiles.physical_extent(),3)
	tiles.configure(bundle,layout,1,1,1)
	var first: WeakRef = weakref(tiles.loads)
	for i in 80:
		tiles.start_page(Vector2i(1,1+i%3))
		check(tiles.retired.size() == 1 and not tiles.loads and tiles.cards.is_empty(),"Replace queued pages without new workers")
	IOS.trim(); IOS.trim()
	check(not first.get_ref() and IOS.scratch == 0 and tiles.retired.is_empty() and not tiles.is_processing(),"Trim drains without another frame")
	Thumbs.FilesWriter.busy = true; tiles.ios_resume(); tiles._process(0)
	check(not tiles.loads and IOS.scratch == 0,"No prefetch during export")
	Thumbs.FilesWriter.busy = false
	await wait_page(tiles,10)
	check(tiles.page == Vector2i(1,2) and tiles.stats.disk_hits == 10 and not tiles.stats.leaf_decodes,"Resume only the latest page")
	if failures: return
	var cold: WeakRef = weakref(tiles.cards[0])
	tiles.start_page(Vector2i(1,3)); tiles.loads.join()
	var stale: WeakRef = weakref(tiles.loads.results[0][0])
	for i in 31: tiles.start_page(Vector2i(1,1+i%3))
	await wait_page(tiles,10)
	check(not stale.get_ref() and tiles.page == Vector2i.ONE and tiles.stats.disk_hits == 10,"Discard a completed, unconsumed read before switching pages")
	tiles.start_page(Vector2i(1,3)); await wait_page(tiles,10)
	check(tiles.cache.size() == 20 and not cold.get_ref() and IOS.metrics().cards == 20*IOS.rgba(tiles.pixels),"Evict obsolete textures before the 21st admission")
	tiles.start_page(Vector2i.ONE)
	check(tiles.stats.ram_hits == 10 and not tiles.loads,"Warm hit needs no job")
	tiles.scale = Vector2(4,4)
	seed_pages(dir,tiles.physical_extent(),2)
	tiles.start_page(Vector2i.ONE); await wait_page(tiles,10)
	tiles.start_page(Vector2i(1,2)); await wait_page(tiles,10)
	check(tiles.cache.size() == (24*IOS.MIB)/IOS.rgba(tiles.pixels) and IOS.metrics().cards <= 24*IOS.MIB,"Byte ceiling wins at high density")
	tiles.cancel_page(); tiles.scale = Vector2.ONE
	check(IOS.metrics().cards == 0 and not tiles.backing,"Leaving the panel drops hidden cards")


# Advance only the workers, without allowing a rendered frame to finish.
func advance(tiles: Thumbs) -> void:
	for step in 12:
		if tiles.in_flight != -1 or not tiles.issue.is_empty(): break
		if tiles.loads: tiles.loads.join()
		for job in tiles.retired: job.join()
		tiles._process(0)


func cold(tiles: Thumbs) -> void:
	check(IOS.reserve(96*IOS.MIB),"Occupy scratch")
	tiles.configure(bundle,layout,1,1,4)
	check(not tiles.loads and tiles.issue == IOS.PRESSURE and IOS.scratch == 96*IOS.MIB,"Refusal starts no worker and steals no reservation")
	IOS.release(96*IOS.MIB)
	var limit := IOS.leaf_limit
	IOS.leaf_limit = IOS.rgba(Vector2i(128,160))+IOS.rgba(Vector2i(64,64))
	tiles._retry.pressed.emit(); advance(tiles)
	check(tiles.issue == IOS.PRESSURE and not tiles.baker and tiles.cards.is_empty() and bundle.indices[INPUTS[1]].missing.is_empty(),"Cannot admit mask: refuse whole page, no negative entry")
	IOS.leaf_limit = limit; IOS.trim()
	tiles.configure(bundle,layout,1,1,4); advance(tiles)
	if not check(tiles.in_flight == 0 and tiles.baker and tiles.stats.lanes == 2,"Two leaf lanes reach a single pending readback"): return
	check(tiles.baker.mask_views.size() == 1 and tiles.leaf_pool.size() == 2 and tiles.actors.size() == 1,"Pin only this actor and mask")
	check(IOS.metrics().leaves == IOS.rgba(Vector2i(128,160))+IOS.rgba(Vector2i(64,64))+IOS.rgba(Vector2i(16,32)),"Count backing, HD shape and bitmap mask including mips")
	var old: WeakRef = weakref(tiles.baker)
	IOS.trim()
	check(not old.get_ref() and not RenderingServer.frame_post_draw.is_connected(tiles.readback) and IOS.scratch == 0 and IOS.metrics().leaves == 0,"Cancel readback and release mask pins synchronously")
	if DisplayServer.get_name() == "headless": return
	tiles.ios_resume(); await wait_page(tiles,2)
	if not check(tiles.stats.bakes == 2 and tiles.cards.size() == 2,"Cold bake"): return
	var frame: Image = tiles.cards[0].get_image()
	check(frame.has_mipmaps() and frame.get_size() == tiles.pixels and frame.get_pixel(32,48).a8 == 255 and frame.get_pixel(90,48).a8 == 0,"Physical size, mipmaps, mask coverage and transparent area")
	IOS.trim(); tiles.ios_resume(); await wait_page(tiles,2)
	check(tiles.stats.disk_hits == 2 and tiles.stats.bakes == 0 and tiles.cards[0].get_image().get_data() == frame.get_data(),"Written PNG restores exact pixels after trim")
	IOS.trim(); Store.prune(Store.directory(false),0,0); tiles.ios_resume()
	var deadline := Time.get_ticks_msec()+10000
	while not _writer_ref(tiles) and tiles.issue.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	var writing := _writer_ref(tiles)
	if not check(writing != null and tiles.cards.is_empty() and IOS.scratch > 0,"Writer holds reserved image, not a partial page"): return
	IOS.trim()
	check(not writing.get_ref() and IOS.scratch == 0 and tiles.staged.is_empty() and not tiles.baker,
		"Trim joins an active writer and drops incomplete work: writer=%s scratch=%d staged=%d baker=%s retired=%d" % [writing.get_ref(),IOS.scratch,tiles.staged.size(),tiles.baker,tiles.retired.size()])


# Do not retain a strong reference to the writer on the coroutine stack.
func _writer_ref(tiles: Thumbs) -> WeakRef:
	return weakref(tiles.writer) if tiles.writer else null


func mods(tiles: Thumbs) -> void:
	IOS.trim()
	var manager := root.get_node("ViewerMods"); var saved: Dictionary = manager.catalog
	var path := "user://mods/card-test"
	check(DirAccess.make_dir_recursive_absolute(path) == OK and Checks.bytes_at(path+"/piece.png",image(Vector2i(80,60)).save_png_to_buffer()),"Private mod fixture")
	manager.catalog = {"entries":[{}],"refs":{"fixture:piece":{"folder":"card-test","files":{"image":"piece.png"},"crops":{"image":Rect2i(1,2,9,11)}}}}
	bundle.preset_compositor.modded = true
	manager.catalog_changed.emit()
	tiles.configure(bundle,layout,1,1,1); advance(tiles)
	check(not tiles.persistent and tiles.stats.disk_hits == 0 and tiles.in_flight == 0 and not tiles.writer,"Active mods ignore disk cache")
	check(tiles.mod_pool.has("fixture:piece/image") and tiles.mod_pool.values()[0].get_size() == Vector2(9,11) and tiles.stats.decode_peak >= 80*60*4,"Charge full mod decode and preserve crop")
	check(IOS.metrics().leaves == IOS.rgba(Vector2i(128,160))+IOS.rgba(Vector2i(16,32))+9*11*4,"Charge an unmipped mod once with the mipmapped backing and mask")
	manager.catalog = saved; bundle.preset_compositor.modded = false; manager.catalog_changed.emit()
	check(tiles.persistent and not tiles.baker and tiles.mod_pool.is_empty() and not RenderingServer.frame_post_draw.is_connected(tiles.readback),"Catalog change invalidates a pending mod readback")
	IOS.trim()


func run() -> void:
	if not check(Checks.isolated(),"Use a marked, isolated case profile"): quit(1); return
	var dir := Store.directory(true)
	if not check(dir != null and dir.get_files().is_empty() and not DirAccess.dir_exists_absolute(FOLDER),"Empty private profile required"): quit(1); return
	fixture(); disk(dir)
	# Background Windows test windows lose focus. Drive only this fixture while
	# the audio coordinator has paused the tree; trim is exercised explicitly.
	var tiles := Thumbs.new(); tiles.process_mode = Node.PROCESS_MODE_ALWAYS; root.add_child(tiles)
	if not failures: await warm(dir,tiles)
	if not failures: await cold(tiles)
	if not failures: mods(tiles)
	tiles.free(); IOS.trim(); await process_frame
	check(IOS.scratch == 0 and IOS.metrics().cards == 0 and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0,"No leaked scratch, cards or orphan nodes")
	print("IOS_CARDS renderer=%s failures=%d peak=%d" % [DisplayServer.get_name(),failures,IOS.scratch_peak])
	quit(1 if failures else 0)
