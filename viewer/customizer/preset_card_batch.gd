extends RefCounted

const IOS = preload("res://common/ios_policy.gd")
const Store = preload("res://customizer/preset_card_cache.gd")
const DrawData = preload("res://scripts/draw_data.gd")
const Mods = preload("res://common/mod_manager.gd")
const READERS := 4

var id := -1
var results := []
var jobs: Array
var scratch := 0
var lanes := 0
var _cancellation: Cancellation


# A worker may retain its Callable after reporting group completion. Do not
# capture the batch or the owner that must be released synchronously on pause.
class Cancellation:
	var stop := false
	var lock := Mutex.new()

	func cancelled() -> bool:
		lock.lock(); var stopped := stop; lock.unlock()
		return stopped

	func cancel() -> void:
		lock.lock(); stop = true; lock.unlock()


# Scratch stays charged through upload, or through the last cancelled worker.
func reserve(bytes: int) -> bool:
	if bytes <= 0 or not IOS.reserve(bytes): return false
	scratch += bytes
	return true


func cancel() -> void:
	if _cancellation: _cancellation.cancel()


func discard() -> void:
	join()
	if _cancellation:
		jobs.clear()
		results.clear()
	jobs = []; results = []
	if scratch:
		IOS.release(scratch); scratch = 0


func start(input: Array, operation: Callable) -> void:
	jobs = input
	results.resize(jobs.size())
	if not jobs.is_empty():
		lanes = mini(1 if IOS.enabled else READERS,jobs.size())
		if IOS.enabled: _cancellation = Cancellation.new()
		id = WorkerThreadPool.add_group_task(_run.bind(jobs,results,operation,_cancellation),jobs.size(),lanes,false,"Preset PNGs")


static func _run(i: int, input: Array, output: Array, operation: Callable, cancellation: Cancellation) -> void:
	if cancellation and cancellation.cancelled(): return
	var job: Dictionary = input[i]
	if cancellation:
		job = job.duplicate(); job.cancelled = cancellation.cancelled
	output[i] = operation.call(job)


func start_leaves(input: Array, folder: String) -> void:
	jobs = input; results.resize(input.size())
	var count := mini(2 if IOS.enabled else READERS,input.size())
	lanes = count
	if count == 0: return
	# Opening/changing a DirAccess alters the Windows process CWD. Each lane
	# gets a fixed absolute root on main; workers stat paths without chdir.
	var roots: Array[DirAccess] = []
	for i in count: roots.append(null if DrawData.apk_assets(folder) else DirAccess.open(folder))
	if IOS.enabled: _cancellation = Cancellation.new()
	id = WorkerThreadPool.add_group_task(_lane.bind(jobs,results,roots,folder,_cancellation),count,count,false,"Preset leaf lanes")


static func _lane(lane: int, input: Array, output: Array, roots: Array[DirAccess], folder: String, cancellation: Cancellation) -> void:
	for i in range(lane,input.size(),roots.size()):
		if cancellation and cancellation.cancelled(): break
		output[i] = decode(input[i],roots[lane],folder)


func ready() -> bool:
	return id == -1 or WorkerThreadPool.is_group_task_completed(id)


func join() -> void:
	if id != -1: WorkerThreadPool.wait_for_group_task_completion(id); id = -1


# Run on main. Charge the encoded buffer, decode/convert and mipmapped upload.
# A tiny mod crop can still require decoding the entire source PNG.
static func leaf_cost(job: Dictionary, folder: String) -> int:
	var mod := job.has("mod")
	if not mod and not DrawData.check_file(folder,job.entry.png).is_empty(): return -1
	var path: String = job.mod.path if mod else folder.path_join(job.entry.png)
	if path.begins_with("user://") and not Mods.Media.Files.safe(path): return -1
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() <= 0: return -1
	job.encoded = file.get_length()
	if mod:
		job.root = DirAccess.open("user://")
		if not job.root or job.encoded > Mods.Media.IMAGE_LIMIT: return -1
		var full := Mods.Media.dimensions(file.get_buffer(24),"png")
		var crop: Vector2i = job.mod.crop.size if job.mod.has("crop") else full
		if not Mods.Media.allowed_size(full) or not Mods.Media.allowed_size(crop): return -1
		job.full = full
		return job.encoded + 2*maxi(IOS.rgba(full,false),IOS.rgba(crop,false))
	var size := Vector2(ceilf(job.entry.width*job.density),ceilf(job.entry.height*job.density))
	if not size.is_finite() or size.x <= 0 or size.y <= 0 or size.x > 16384 or size.y > 16384: return -1
	job.full = Vector2i(size)
	return job.encoded + 2*IOS.rgba(job.full) + IOS.rgba(job.full,false)


# Mutable Files inputs must be decoded from the same bounded bytes whose
# header was checked, not by reopening a path after checking its size.
static func _decode_reserved(job: Dictionary, path: String, root: DirAccess) -> Dictionary:
	var error := {"error":"Invalid or changed preset image: "+path.get_file()}
	if path.begins_with("user://"):
		var current := ProjectSettings.globalize_path("user://")
		for part in path.trim_prefix("user://").split("/"):
			current = current.path_join(part)
			if root.is_link(current): return error
	var bytes := Mods.Media.read_bytes(path,job.encoded)
	var ext := path.get_extension()
	if bytes.size() != job.encoded or Mods.Media.dimensions(bytes,ext) != job.full: return error
	if job.has("mod"):
		var mod := Mods.Media.decode_picture(bytes,ext)
		if not mod: return error
		if job.mod.has("crop") and job.mod.crop != Rect2i(Vector2i.ZERO,job.full):
			mod.convert(Image.FORMAT_RGBA8)
			mod = mod.get_region(job.mod.crop)
		return {"image":mod}
	var image := Image.new()
	var decoded := image.load_webp_from_buffer(bytes) if ext == "webp" else image.load_png_from_buffer(bytes)
	if decoded != OK or image.get_size() != job.full: return error
	image.convert(Image.FORMAT_RGBA8); image.premultiply_alpha()
	return {"image":image} if image.generate_mipmaps() == OK else error


static func decode(job: Dictionary, root: DirAccess, folder: String) -> Dictionary:
	if job.has("mod"):
		if job.has("encoded"): return _decode_reserved(job,job.mod.path,job.root)
		var img := Mods.cropped_image(job.mod)
		return {"image":img} if img else {"error":"Mod image unavailable: "+str(job.key)}
	if DrawData.apk_assets(folder): return DrawData.read_leaf_image(folder,job.entry,job.density)
	if not root: return {"error":"Missing preset leaf directory"}
	var path := root.get_current_dir(); var relative: String = job.entry.png
	if job.has("encoded") and folder.begins_with("user://"):
		return _decode_reserved(job,folder.path_join(relative),root)
	# The index already checked the relative syntax. Recheck every path component
	# (including the final file) just before reading, without opening directories.
	for segment in relative.split("/"):
		path = path.path_join(segment)
		if root.is_link(path): return {"error":DrawData.T("Links are not allowed: ")+relative}
	if not FileAccess.file_exists(path): return {"error":DrawData.T("File not found: ")+relative}
	if job.has("encoded"): return _decode_reserved(job,path,root)
	return DrawData.decode_leaf_image(path,job.entry,job.density)


static func prepare(job: Dictionary) -> Dictionary:
	var result := decode(job.blank,job.blank.dir,job.blank.folder) if job.has("blank") else {}
	result.stamp = Store.fingerprint(job.folder,job.swf,job.inputs,job.get("cancelled",Callable()))
	return result


static func read_page(job: Dictionary) -> Dictionary:
	var dir: DirAccess = job.dir
	var hits := {}
	if dir:
		if IOS.enabled: Store.prune(dir)
		var entries := Store.list_entries(dir)
		for cell: int in job.keys_by_cell:
			if job.has("cancelled") and job.cancelled.call(): break
			var image := Store.read(dir,entries.get(job.keys_by_cell[cell],[]),job.pixels)
			if image: hits[cell] = image
	return hits


static func write_page(job: Dictionary) -> bool:
	Store.save_page(job.dir,job.images); return true
