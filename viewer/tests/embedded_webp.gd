extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Frame = preload("res://tests/gdext_parity.gd")
const Card = preload("res://gacha/card_mask.gdshader")
const SOURCE := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	if not ok: failures += 1; push_error(detail)
	return ok

func pack_fixture() -> bool:
	var pack := PCKPacker.new()
	if not check(pack.pck_start(OS.get_environment("TEMP").path_join("synthetic.pck")) == OK, "Start synthetic PCK"): return false
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color8(171, 83, 64, 2)); image.set_pixel(0, 0, Color8(1, 2, 3, 1))
	var assets := {}
	var files := {}
	for ext: String in ["png", "webp"]:
		var id := str(assets.size() + 1); var name := "leaves/mask." + ext
		files[name] = image.save_png_to_buffer() if ext == "png" else image.save_webp_to_buffer(false)
		assets[id] = {"type":"shape", "png":name, "width":2, "height":2, "offset_x":0, "offset_y":0}
	var tree := {"schemaVersion":2, "swfSha256":SOURCE, "rootSymbolId":20, "timelines":[Frame.timeline(20, [[Frame.placed(1, 1), Frame.placed(2, 2)]])]}
	var leaf := {"schemaVersion":1, "scale":2, "swfSha256":SOURCE, "assets":assets, "unsupported":{}}
	var packet := PackedByteArray([255,251,144,0]); packet.resize(417)
	var sound := PackedByteArray()
	for i in 96: sound.append_array(packet)
	files["audio/1.mp3"] = sound
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(sound)
	var counts := {}
	for key: String in Bundle.AudioBank.COUNTS: counts[key] = int(key == "DefineSound")
	var audio := {"schema_version":1,"source_swf_sha256":SOURCE,"tag_counts":counts,"stream_status":"absent","sounds":[
		{"id":1,"symbol":null,"category":null,"role":null,"codec_id":2,"sample_rate":44100,"bits":16,"channels":2,"sample_count":110592,
		"timeline_ref":false,"format":"mp3","file":"1.mp3","sha256":hash.finish().hex_encode()}]}
	var bundle := {"schema_version":1, "scale":2, "source_swf_sha256":SOURCE, "modules":{"ui":{"leaf_assets":"art.json", "timelines":{"slots":"trees/20.json"}},"audio":{"index":"audio/index.json"}}}
	for row: Array in [["bundle.json",bundle], ["art.json",leaf], ["trees/20.json",tree], ["audio/index.json",audio]]:
		files[row[0]] = JSON.stringify(row[1]).to_utf8_buffer()
	for name: String in files:
		var temp := OS.get_environment("TEMP").path_join(name.get_file())
		var file := FileAccess.open(temp, FileAccess.WRITE)
		if not check(file != null and file.store_buffer(files[name]), "Write synthetic input"): return false
		file.close()
		if not check(pack.add_file(Bundle.EMBEDDED.path_join(name), temp) == OK, "Add synthetic entry"): return false
	return check(pack.flush() == OK and ProjectSettings.load_resource_pack(OS.get_environment("TEMP").path_join("synthetic.pck")), "Mount synthetic data")

func render_mask(texture: Texture2D) -> PackedByteArray:
	var ink := Image.create_empty(4,4,false,Image.FORMAT_RGBA8); ink.fill(Color.WHITE)
	var view := SubViewport.new(); view.size = Vector2i(16,16); view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := TextureRect.new(); rect.texture = ImageTexture.create_from_image(ink); rect.size = view.size
	var mat := ShaderMaterial.new(); mat.shader = Card
	mat.set_shader_parameter("mask_count",1); mat.set_shader_parameter("outer_mask",texture)
	mat.set_shader_parameter("outer_u",Vector3.RIGHT); mat.set_shader_parameter("outer_v",Vector3.UP)
	rect.material = mat; view.add_child(rect); root.add_child(view)
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image(); check(img.get_pixel(12,12).a8 == 255,"2/255 mask fully covers the card")
	view.free(); return img.get_data()

func inspect_cache(path: String, files: Array) -> void:
	for name in DirAccess.get_files_at(path): files.append(path.path_join(name))
	for name in DirAccess.get_directories_at(path): inspect_cache(path.path_join(name),files)

func exercise() -> void:
	var data := Bundle.new()
	if not check(data.recalled_folder().is_empty() and not FileAccess.file_exists("user://home_bundle.json"),"No embedded data or preference on startup"): return
	if not pack_fixture(): return
	if not check(data.recalled_folder() == Bundle.EMBEDDED and data.open(Bundle.EMBEDDED),"Auto-detection / native timeline: " + data.error): return
	check(data.audio != null and data.audio.streams.has(1) and data.audio.streams[1].get_length()>0,"Decoded MP3 directly from PCK: "+data.audio_issue)
	var source := Bundle.EMBEDDED + "/trees/20.json"; var cache: String = data.trees["trees/20.json"].path
	var actual := ProjectSettings.globalize_path("user://embedded_meta").replace("\\","/")
	check(cache.begins_with(actual+"/") and FileAccess.get_sha256(cache)==FileAccess.get_sha256(source),"Only the native timeline needs a physical path")
	var index = data.indices["art.json"]
	for id: String in ["1", "2"]: index.load_leaf(Bundle.EMBEDDED,id)
	if not check(index.textures.size()==2,"Load both codecs from PCK: "+str(index.missing)): return
	var a: Image=index.textures["1"].get_image(); var b: Image=index.textures["2"].get_image()
	check(a.has_mipmaps() and a.get_data()==b.get_data() and b.get_pixel(1,1).a8==2,"Identical premultiplied mip chain")
	if DisplayServer.get_name()!="headless":
		var pixels := await render_mask(index.textures["1"]); check(pixels==await render_mask(index.textures["2"]), "Identical card framebuffer")
	var paths := []; inspect_cache("user://",paths)
	check(not paths.any(func(s): return s.get_extension() in ["png","webp","mp3","ttf"]), "No duplicate media")
	var meta := []; inspect_cache("user://embedded_meta",meta); check(meta.size()==1,"Exactly one cached timeline")
	var stamp := str(FileAccess.get_modified_time(cache)); var witness := OS.get_environment("TEMP").path_join("stamp")
	if "reopen" in OS.get_cmdline_user_args():
		check(FileAccess.get_file_as_string(witness)==stamp,"New process reused original timeline")
		check(Bundle.LocalStore.write_text(cache,"{}").is_empty() and data.open(Bundle.EMBEDDED) and FileAccess.get_sha256(cache)==FileAccess.get_sha256(source),"Repair damaged cache")
	else:
		check(Bundle.LocalStore.write_text(witness,stamp).is_empty(),"First process witness")
		await create_timer(1.1).timeout
		var output := []; var args := ["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","reopen"]
		check(OS.execute(OS.get_executable_path(),args,output,true)==0 and "EMBEDDED_OK" in str(output),"Reopen: "+str(output))
	check(data.remember("C:/explicit").is_empty() and data.recalled_folder()=="C:/explicit","Explicit preference wins")
	check(data.remember("").is_empty() and data.recalled_folder()==Bundle.EMBEDDED,"Clearing preference restores built-in")

func run() -> void:
	var base := OS.get_environment("APPDATA").replace("\\","/")
	if not FileAccess.file_exists(OS.get_environment("TEMP").path_join(".embedded-qa")) or not OS.get_user_data_dir().replace("\\","/").begins_with(base+"/"):
		push_error("Synthetic embedded test requires an isolated marked TEMP and APPDATA"); quit(1); return
	preload("res://hub/navigation.gd").load_native_if_present()
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await exercise(); await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before==0 and after==0,"Orphans %d -> %d" % [before,after])
	if not failures: print("EMBEDDED_OK orphans=%d->%d" % [before,after])
	quit(1 if failures else 0)
