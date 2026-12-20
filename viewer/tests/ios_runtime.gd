extends "res://tests/embedded_webp.gd"

const IOS = preload("res://common/ios_policy.gd")
const Nav = preload("res://hub/navigation.gd")
const Clips = preload("res://common/ui_clips.gd")
const Draw = Bundle.DrawData
const Checks = preload("res://tests/preset_card_cache_checks.gd")
var watched: Array[WeakRef] = []


func config() -> void:
	var ini := ConfigFile.new()
	if not check(ini.load("res://export_presets.cfg") == OK, "Read export presets"): return
	check(ini.get_value("preset.2", "platform") == "iOS" and ini.get_value("preset.2", "name") == "iOS", "Third preset")
	var options := "preset.2.options"
	check(ini.get_value(options, "application/export_project_only") and ini.get_value(options, "architectures/arm64"), "Device archive inputs")
	check(ini.get_value(options, "application/bundle_identifier") == "com.gachadot.app", "Bundle identifier")
	for flag in ["user_data/accessible_from_files_app", "user_data/accessible_from_itunes_sharing"]:
		check(ini.get_value(options,flag) == true, flag)
	check(not ini.has_section_key(options,"application/additional_plist_content"), "Do not duplicate template plist keys")
	check(ProjectSettings.get_setting("display/window/handheld/orientation.ios") == DisplayServer.SCREEN_SENSOR_LANDSCAPE, "Landscape rotations")
	check(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile") == "gl_compatibility", "Renderer")
	for key in ini.get_section_keys(options):
		check(not ("sign" in key or "team" in key or "provision" in key), "No signing inputs")
	check(ini.load(Nav.EXTENSION) == OK and ini.get_value("configuration", "entry_symbol") == "gdext_rust_init", "Descriptor syntax")
	check(ini.get_value("libraries", "ios.release.arm64") == "res://native/ios/Chara.xcframework" and not ini.has_section("dependencies"), "Static selector once")


func native_smoke() -> void:
	for kind in Nav.NATIVE_CLASSES:
		var session: RefCounted = ClassDB.instantiate(kind)
		watched.append(weakref(session))
		if kind == &"CharaEditorSession":
			var reply: Dictionary = session.call("export_save_payload")
			check(reply.ok and session.call("import_save_payload",reply.payload).ok,"Round trip slots")
	var bundle := Bundle.new()
	watched.append(weakref(bundle))
	if not check(bundle.open(Bundle.EMBEDDED),"Validated PCK: " + bundle.error): return
	var tree: Dictionary = bundle.trees["trees/20.json"]
	var skin := Clips.new()
	skin.bind(bundle)
	for entry in 2:
		var data := skin.compose("ui",tree,1,[])
		if not check(data.error == "" and data.items.size() == 2 and data.textures.size() == 2,"Recompose after trim: " + data.error): return
		watched.append(weakref(data))
		watched.append(weakref(tree.engine))
		for i in 20: IOS.cache(skin,"frames",i,data,"clips",16)
		check(skin.frames.size() == 16 and not skin.frames.has(3) and skin.frames.has(19),"Oldest clip evicted")
		check(IOS.metrics().native_movies == 1,"One live native movie")
		IOS.trim()
		check(skin.frames.is_empty() and tree.engine == null and skin.engines.is_empty(),"Retire idle movies and commands")
	skin.clear()


func command(id: int, masks: Array) -> Dictionary:
	return {"symbol_id":id,"visible":true,"is_image":false,"z":0,"masks":masks,
		"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0},
		"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]}}


func residency() -> void:
	var index := Draw.new()
	if not check(index.load_index(Bundle.EMBEDDED + "/art.json",true),index.error): return
	for n in range(3,8): index.assets[str(n)] = index.assets["1"]
	var cost := 84 # 4x4, 2x2 and 1x1 RGBA8
	IOS.leaf_limit = 4 * cost
	IOS.low_water = 3 * cost
	var draw := {"schemaVersion":1,"draw_calls":1,"items":[command(1,[0])],"masks":[[command(2,[])]],"warnings":[],"parameters":{"pose":1,"shirt":1}}
	var batch := Draw.new()
	batch.use_index(index)
	if not check(batch.prepare_draw_list(Bundle.EMBEDDED,draw,true),batch.error): return
	var view := Clips.VIEW.instantiate()
	root.add_child(view)
	view.size = Vector2(128,128)
	view.display(batch)
	watched.append(weakref(view))
	watched.append(weakref(batch))
	var mask: WeakRef = weakref(batch.textures["2"])
	watched.append(mask)
	check(view.mask_views.size() == 1 and view.mask_status(0) == "applied", "Live mask")
	var first: WeakRef = weakref(index.direct_leaf(Bundle.EMBEDDED,"3"))
	var victim: WeakRef = weakref(index.direct_leaf(Bundle.EMBEDDED,"4"))
	check(index.direct_leaf(Bundle.EMBEDDED,"3") == first.get_ref(),"Hit promotes leaf")
	var fifth := index.direct_leaf(Bundle.EMBEDDED,"5")
	check(fifth != null and victim.get_ref() == null and first.get_ref() != null and IOS.evictions > 0,"Real LRU eviction")
	var fourth := index.direct_leaf(Bundle.EMBEDDED,"4")
	check(fourth != null and first.get_ref() == null and index.missing.is_empty(),"Evicted leaf reloads")
	check(index.direct_leaf(Bundle.EMBEDDED,"6") == null and index.error == IOS.PRESSURE and index.missing.is_empty(),"Refuse overcommitted pinned set without negative cache")
	check(IOS.metrics().leaves == 4 * cost and IOS.leaves.peak <= IOS.leaf_limit, "Exact mip ceiling")
	check(IOS.metrics().pinned == 4, "Two visible leaves and two borrowed textures held against the ceiling")
	check(mask.get_ref() == index.direct_leaf(Bundle.EMBEDDED,"2") and view.mask_views[0].get_child(0).texture == mask.get_ref(),"Pinned mask survives churn by identity")
	if DisplayServer.get_name() != "headless":
		var image: Image = mask.get_ref().get_image()
		check(image.has_mipmaps() and image.get_size() == Vector2i(4,4) and image.get_pixel(1,1).a8 == 2, "HD alpha and mip chain")
		check(await render_mask(mask.get_ref()) == await render_mask(batch.textures["1"]),"Rendered stencil parity")
	view.hide()
	check(view.view.size == Vector2i(2,2) and view.mask_views[0].size == Vector2i(2,2),"Hidden targets retired")
	view.show()
	check(view.view.size == Vector2i(128,128) and view.mask_views[0].size == view.view.size,"Physical targets restored")
	root.get_node("ViewerAudio").notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
	check(mask.get_ref() != null and view.mask_status(0) == "applied", "Pressure cannot free active mask")
	view.free()
	check(not IOS.reserve(96 * IOS.MIB + 1) and IOS.scratch == 0, "Scratch admission")
	print("IOS_MEMORY ", IOS.metrics())


func run() -> void:
	if not check(Checks.isolated() and FileAccess.file_exists(OS.get_environment("TEMP").path_join(".embedded-qa")), "Use an isolated marked MATRIX_CASE, TEMP and APPDATA"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	IOS.enabled = true
	config()
	Nav.load_native_if_present()
	var fallback := "--without-dll" in OS.get_cmdline_user_args()
	check(Nav.native_ready() != fallback,"Expected native availability")
	if not check(pack_fixture() and Draw.apk_assets(Bundle.EMBEDDED + "/leaves") and not Draw.apk_assets(Bundle.EMBEDDED + "/../other"),"Embedded root only"): quit(1); return
	await residency()
	# frame_post_draw resumes inline, before the shader and caller release their pins.
	await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	IOS.trim()
	check(IOS.metrics().leaves == 0 and IOS.targets.bytes == 0,"Release pins and targets")
	IOS.leaf_limit = 192 * IOS.MIB
	IOS.low_water = 144 * IOS.MIB
	if fallback:
		var title := load(Nav.TITLE).instantiate() as Control
		root.add_child(title)
		watched.append(weakref(title))
		check(title.get_node("%Welcome").visible and "iOS" in title.get_node("%Status").text,"Visible native error, not missing data")
		title.free()
	elif Nav.native_ready(): native_smoke()
	var loose := Draw.new()
	loose.load_index(Bundle.EMBEDDED + "/art.json")
	var unused: WeakRef = weakref(loose.direct_leaf(Bundle.EMBEDDED,"1"))
	check(unused.get_ref() != null,"Warm cache before navigation")
	if check(Nav.begin(self) and Nav.switch_to(self,Control.new()) == OK,"Scene transition"):
		await scene_changed
		check(unused.get_ref() == null,"Automatic trim on navigation")
		current_scene.free()
	IOS.trim()
	await process_frame
	await process_frame
	for ref in watched: check(ref.get_ref() == null,"WeakRef released")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Orphans")
	print("IOS_RUNTIME failures=%d fallback=%s weak=%d orphans=%d->%d" % [failures,fallback,watched.size(),before,after])
	quit(int(failures != 0))
