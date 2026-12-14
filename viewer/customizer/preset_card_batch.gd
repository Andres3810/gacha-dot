extends RefCounted

const Store = preload("res://customizer/preset_card_cache.gd")
const DrawData = preload("res://scripts/draw_data.gd")
const Mods = preload("res://common/mod_manager.gd")
const READERS := 4

var id := -1
var results := []
var jobs: Array


func start(input: Array, operation: Callable) -> void:
	jobs = input
	results.resize(jobs.size())
	if not jobs.is_empty():
		id = WorkerThreadPool.add_group_task(func(i: int): results[i] = operation.call(jobs[i]),jobs.size(),mini(READERS,jobs.size()),false,"Preset PNGs")


func start_leaves(input: Array, folder: String) -> void:
	jobs = input; results.resize(input.size())
	var count := mini(READERS,input.size())
	if count == 0: return
	# Opening/changing a DirAccess alters the Windows process CWD. Each lane
	# gets a fixed absolute root on main; workers stat paths without chdir.
	var roots: Array[DirAccess] = []
	for i in count: roots.append(null if DrawData.apk_assets(folder) else DirAccess.open(folder))
	id = WorkerThreadPool.add_group_task(func(lane: int):
		for i in range(lane,jobs.size(),count): results[i] = decode(jobs[i],roots[lane],folder),
		count,count,false,"Preset leaf lanes")


func ready() -> bool:
	return id == -1 or WorkerThreadPool.is_group_task_completed(id)


func join() -> void:
	if id != -1: WorkerThreadPool.wait_for_group_task_completion(id); id = -1


static func decode(job: Dictionary, root: DirAccess, folder: String) -> Dictionary:
	if job.has("mod"):
		var img := Mods.cropped_image(job.mod)
		return {"image":img} if img else {"error":"Mod image unavailable: "+str(job.key)}
	if DrawData.apk_assets(folder): return DrawData.read_leaf_image(folder,job.entry,job.density)
	if not root: return {"error":"Missing preset leaf directory"}
	var path := root.get_current_dir(); var relative: String = job.entry.png
	# The index already checked the relative syntax. Recheck every path component
	# (including the final file) just before reading, without opening directories.
	for segment in relative.split("/"):
		path = path.path_join(segment)
		if root.is_link(path): return {"error":DrawData.T("Links are not allowed: ")+relative}
	if not FileAccess.file_exists(path): return {"error":DrawData.T("File not found: ")+relative}
	return DrawData.decode_leaf_image(path,job.entry,job.density)


static func prepare(job: Dictionary) -> Dictionary:
	var result := decode(job.blank,job.blank.dir,job.blank.folder) if job.has("blank") else {}
	result.stamp = Store.fingerprint(job.folder,job.swf,job.inputs)
	return result


static func read_page(job: Dictionary) -> Dictionary:
	var dir: DirAccess = job.dir
	var hits := {}
	if dir:
		var entries := Store.list_entries(dir)
		for cell: int in job.keys_by_cell:
			var image := Store.read(dir,entries.get(job.keys_by_cell[cell],[]),job.pixels)
			if image: hits[cell] = image
	return hits


static func write_page(job: Dictionary) -> bool:
	Store.save_page(job.dir,job.images); return true
