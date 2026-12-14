extends RefCounted

const Store = preload("res://customizer/preset_card_cache.gd")
const Batch = preload("res://customizer/preset_card_batch.gd")
const Thumbs = preload("res://customizer/preset_thumbnails.gd")


static func norm(path: String) -> String:
	return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


static func isolated() -> bool:
	var base := norm(OS.get_environment("MATRIX_CASE"))
	if not base.is_absolute_path() or not FileAccess.file_exists(base.path_join(".gacha-qa")): return false
	for path in [OS.get_environment("APPDATA"),OS.get_environment("LOCALAPPDATA"),OS.get_environment("TEMP"),OS.get_environment("TMP"),OS.get_user_data_dir(),OS.get_temp_dir()]:
		if norm(path) != base and not norm(path).begins_with(base+"/"): return false
	return true


static func bytes_at(path: String, data: PackedByteArray) -> bool:
	var f := FileAccess.open(path,FileAccess.WRITE)
	return f != null and f.store_buffer(data)


static func verify(tree: SceneTree, check: Callable) -> void:
	var index := Batch.DrawData.new()
	index.assets = {"1":{"type":"shape","width":5,"height":5,"offset_x":0,"offset_y":0}}
	var a := {"symbol_id":1,"z":0,"masks":[],"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":100,"ty":100}}
	var b := a.duplicate(true); b.z = 1; b.matrix.tx = 0; b.matrix.ty = 0; b.masks = [1]
	var original := {"items":[a,b],"masks":[[],[a]],"draw_calls":2}; var crop := Rect2(-1,-1,7,7)
	var visible := Thumbs.visible_draw(original,index,crop)
	check.call(visible.draw_calls==1 and visible.items[0].z==0 and visible.items[0].masks==[0] and visible.masks==[[a]] and b.z==1 and b.masks==[1],"Cull only outside geometry, preserve source and referenced mask")
	check.call(Thumbs.visible_draw(original,index,Rect2())==original,"Anchorless actors keep full drawing for automatic framing")
	var cache := Store.directory(true)
	if not check.call(cache != null and cache.get_files().is_empty(),"Cache test needs an empty isolated cache"): return
	var fixture := cache.get_current_dir().path_join("source")
	if not check.call(cache.make_dir("source")==OK,"Create private source fixture"): return
	var manifest := fixture.path_join("bundle.json")
	var input := ["bundle.json"]
	bytes_at(manifest,"first bundle".to_utf8_buffer())
	var stamp := Store.fingerprint(fixture,"swf",input)
	bytes_at(manifest,"second bundle".to_utf8_buffer())
	var changed := Store.fingerprint(fixture,"swf",input)
	var page := Vector2i.ONE; var size := Vector2i(7,9)
	var key := Store.key(stamp,2,size,page,1)
	var image := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8); image.fill(Color.CORNFLOWER_BLUE)
	var png := image.save_png_to_buffer(); var name := key+"-"+Store.digest(png)+".png"
	check.call(Store.commit(cache,key,png),"Committed PNG")
	var entries := Store.list_entries(cache)
	var cached := Store.read(cache,entries.get(key,[]),size)
	check.call(cached != null and cached.has_mipmaps() and cached.get_pixel(0,0) == image.get_pixel(0,0),"Reloaded exact pigment and mipmaps")
	for k in [Store.key(changed,2,size,page,1),Store.key(stamp,1,size,page,1),Store.key(stamp,2,size+Vector2i.ONE,page,1),Store.key(stamp,2,size,Vector2i(2,1),1),Store.key(stamp,2,size,Vector2i(1,2),1),Store.key(stamp,2,size,page,2)]:
		check.call(not entries.has(k),"No sibling or stale cache alias: "+k)
	check.call(Store.read(cache,[name],size+Vector2i.ONE)==null,"Wrong physical dimensions are rejected")
	var partial := "%s-%d-0-0.part" % [Store.VERSION,OS.get_process_id()]
	bytes_at(cache.get_current_dir().path_join(partial),png.slice(0,30))
	check.call(Store.list_entries(cache)==entries and Store.read(cache,[name],size)!=null,"Staged partial never hides committed PNG")
	# An occupied destination makes rename fail after staging; neither the previous
	# entry nor the occupying directory may be deleted to force a successful write.
	image.fill(Color.CORAL); var next := image.save_png_to_buffer(); var blocked := key+"-"+Store.digest(next)+".png"
	cache.make_dir(blocked)
	check.call(not Store.commit(cache,key,next) and cache.dir_exists(blocked) and cache.get_files().size()==2 and Store.read(cache,[name],size)!=null,"Atomic failure preserves previous entry and cleans staging")
	cache.remove(blocked); cache.remove(partial)
	var damaged := png.duplicate(); damaged[32] ^= 1
	bytes_at(cache.get_current_dir().path_join(name),damaged)
	check.call(Store.read(cache,[name],size)==null and Store.commit(cache,key,png) and Store.read(cache,[name],size)!=null,"Corrupt PNG quietly missed and atomically replaced")
	Store.commit(cache,key+"-2",next); Store.commit(cache,key+"-3",png)
	Store.prune(cache,Store.BYTE_LIMIT,2); check.call(cache.get_files().size()==2,"File count bound")
	Store.prune(cache,1,512); check.call(cache.get_files().is_empty(),"Byte bound")
	var entry := {"type":"bitmap","png":"leaf.png","width":size.x,"height":size.y}
	bytes_at(fixture.path_join("leaf.png"),png)
	var jobs := []; jobs.resize(128); jobs.fill({"entry":entry,"density":1.0})
	var missing := entry.duplicate(); missing.png = "missing.png"
	jobs.append({"entry":missing,"density":1.0})
	var mods := tree.root.get_node("ViewerMods"); var mod_folder := "card-worker-fixture"
	var mod_path := "user://mods/"+mod_folder; var old: Dictionary = mods.catalog
	if not check.call(not DirAccess.dir_exists_absolute(mod_path) and DirAccess.make_dir_recursive_absolute(mod_path)==OK,"Create private mod fixture"): return
	bytes_at(mod_path.path_join("leaf.png"),png)
	var ref_id := "fixture:piece/image"
	mods.catalog = {"refs":{"fixture:piece":{"folder":mod_folder,"files":{"image":"leaf.png"},"crops":{"image":Rect2i(1,1,3,5)}}}}
	var mod_job: Dictionary = mods.image_job(ref_id)
	var live: Texture2D = mods.texture(ref_id)
	mods.catalog = old
	jobs.append({"key":ref_id,"mod":mod_job})
	var cwd := DirAccess.open(".").get_current_dir(); var stable := true
	var batch := Batch.new(); batch.start_leaves(jobs,fixture)
	while not batch.ready():
		for i in 24:
			var current := DirAccess.open(".")
			stable = stable and current != null and current.get_current_dir()==cwd
		await tree.process_frame
	batch.join()
	var mod: Dictionary = batch.results.pop_back()
	check.call(mod.has("image") and mod.image.get_size()==Vector2i(3,5) and live!=null and live.get_size()==Vector2(3,5),"Mod crop kept in sync for bulk decode and live texture")
	check.call(batch.results.pop_back().get("error","").ends_with("missing.png"),"Absent source must not reach the image decoder")
	check.call(stable,"Worker file access must not change Windows process CWD")
	check.call(batch.results.all(func(r): return r.has("image") and r.image.get_size()==size and r.image.has_mipmaps()),"PNG reads/decodes completed on pool workers")
	var writer := Batch.new(); writer.start([{"dir":Store.directory(true),"images":{key:image}}],Batch.write_page)
	writer.join()
	var reader := Batch.new(); reader.start([{"dir":Store.directory(false),"keys_by_cell":{1:key},"pixels":size}],Batch.read_page)
	reader.join()
	check.call(reader.results[0].has(1) and reader.results[0][1].get_pixel(0,0)==image.get_pixel(0,0),"Independent prepared cache directories survive worker handoff")
	Store.prune(cache,0,0)
	DirAccess.remove_absolute(mod_path.path_join("leaf.png")); DirAccess.remove_absolute(mod_path)
	DirAccess.remove_absolute(fixture.path_join("leaf.png")); DirAccess.remove_absolute(manifest); cache.remove("source")
