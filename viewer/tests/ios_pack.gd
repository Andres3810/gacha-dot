extends "res://tests/embedded_webp.gd"

const Files = preload("res://common/ios_files.gd")
const Checks = preload("res://tests/preset_card_cache_checks.gd")


func run() -> void:
	if not check(Checks.isolated(), "Requires an isolated profile"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var data := Bundle.new()
	check(data.recalled_folder().is_empty(), "Desktop ignores the adjacent iOS sidecar")
	var news := FileAccess.get_sha256("res://data/news.json")
	Files.IOS.enabled = true
	if not check(data.recalled_folder() == Bundle.EMBEDDED, "Auto-mount next to the executable"): quit(1); return
	check(Files.ensure(Files.DATA) and Checks.bytes_at(Files.DATA + "/bundle.json", "{}".to_utf8_buffer()), "Local fixture")
	check(data.remember(Files.DATA).is_empty() and data.recalled_folder() == Files.DATA, "Explicit Files preference still wins")
	check(data.remember("").is_empty() and data.recalled_folder() == Bundle.EMBEDDED, "Use built-in after clearing preference")
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://embedded_data/bundle.json"))
	check(doc is Dictionary and doc.get("scale") == 2 and doc.get("source_swf_sha256") == SOURCE, "Read mounted manifest")
	var image := Image.new()
	var pixel := FileAccess.get_file_as_bytes("res://embedded_data/leaves/sample.webp")
	check(image.load_webp_from_buffer(pixel) == OK and image.get_size() == Vector2i(2,2), "Read and decode mounted WebP")
	check(not news.is_empty() and FileAccess.get_sha256("res://data/news.json") == news, "Public resource preserved")
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0, "Orphans")
	print("IOS_PACK failures=%d orphans=%d->%d" % [failures,before,after])
	quit(int(failures != 0))
