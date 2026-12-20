extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Store = preload("res://common/local_store.gd")
const Fonts = preload("res://tests/fonts_theme_gdext.gd")
const HASH := "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func write(path: String, data: Dictionary) -> void:
	check(Store.write_text(path, JSON.stringify(data)).is_empty(), "Fixture: " + path.get_file())


func _initialize() -> void:
	var temp := DirAccess.create_temp("text-bank-")
	if temp == null: push_error("No temporary directory"); quit(1); return
	var dir := temp.get_current_dir()
	var manifest := {"schema_version":1,"source_swf_sha256":HASH,"scale":1,"modules":{"texts":{"index":"texts.json"}}}
	var doc := {"schema_version":1,"source_swf_sha256":HASH,"tag_counts":{"DefineText":1,"DefineText2":0,"DefineEditText":0},
		"texts":[{"id":99,"tag":"DefineText","bounds":[-1,-2,14,8],"text_matrix":[1,0,0,1,-1,2],"runs":[
			{"font_id":17,"font_height":8,"color":[1,2,3,255],"text":"A","x_offset":2,"y_offset":6,"glyphs":[[1,3.5]]}]}]}
	var path := dir.path_join("texts.json")
	write(dir.path_join("bundle.json"),manifest); write(path,doc)
	var bundle := Bundle.new()
	check(bundle.open(dir) and bundle.texts != null and bundle.texts.entries.has(99) and bundle.fonts == null,"Standalone texts without fonts or native compositor: " + bundle.error)
	var leaves := Bundle.DrawData.new()
	leaves.unsupported = {"99":"DefineText", "73":"DefineButton2"}
	check(bundle.texts.check_leaves(leaves).is_empty(),"Non-text leaves do not require a text entry")
	leaves.unsupported["99"] = "DefineEditText"
	check(not bundle.texts.check_leaves(leaves).is_empty(),"Reject conflicting tag types")
	leaves.unsupported = {"56":"DefineEditText"}
	check(not bundle.texts.check_leaves(leaves).is_empty(),"Do not hide fallback UI for an incomplete text inventory")
	var previous: WeakRef = weakref(bundle.texts)
	var fonts := {"schema_version":1,"source_swf_sha256":HASH,"roles":{},"fonts":[],"tag_counts":{}}
	for tag: String in Bundle.FontBank.COUNTS: fonts.tag_counts[tag] = 0
	fonts.tag_counts.DefineFont3 = 1
	var bytes := Fonts.block_font(500)
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(bytes)
	fonts.fonts.append({"id":17,"tag":"DefineFont3","symbol":null,"name":"Fixture","bold":false,"italic":false,"glyph_count":3,
		"layout":null,"static_text_refs":1,"edit_text_refs":0,"format":"ttf","file":"17.ttf","sha256":hash.finish().hex_encode(),
		"units_per_em":1000,"codepoints":95,"unmapped_codes":[]})
	var file := FileAccess.open(dir.path_join("17.ttf"),FileAccess.WRITE); file.store_buffer(bytes); file.close()
	manifest.modules.fonts = {"index":"fonts.json"}; write(dir.path_join("fonts.json"),fonts); write(dir.path_join("bundle.json"),manifest)
	check(bundle.open(dir) and bundle.fonts != null and bundle.fonts.font_for_id(17,"") != ThemeDB.fallback_font and bundle.fonts.font_for_id(18,"slots") == ThemeDB.fallback_font,"Text font by ID, without theme roles")
	check(previous.get_ref() == null,"Bundle replacement retained the text index")
	var font_ref: WeakRef = weakref(bundle.fonts.font_for_id(17,""))
	for key: String in ["duplicate", "color", "bounds", "glyph", "hash", "counts"]:
		var bad := doc.duplicate(true)
		match key:
			"duplicate": bad.texts.append(bad.texts[0]); bad.tag_counts.DefineText = 2
			"color": bad.texts[0].runs[0].color[2] = 256
			"bounds": bad.texts[0].bounds[0] = 20
			"glyph": bad.texts[0].runs[0].glyphs[0] = [1,"3.5"]
			"hash": bad.source_swf_sha256 = "0".repeat(64)
			"counts": bad.tag_counts.DefineText = 0
		write(path,bad)
		check(bundle.open(dir) and bundle.texts == null and not bundle.texts_issue.is_empty() and bundle.fonts != null,"A damaged text module must not invalidate fonts: " + key)
	check(font_ref.get_ref() == null,"Old font retained by ID cache")
	manifest.modules.erase("texts"); write(dir.path_join("bundle.json"),manifest)
	check(bundle.open(dir) and bundle.texts == null and bundle.texts_issue.is_empty(),"Legacy manifest must not report a text error")
	print("Text module: %d failure(s)" % failures)
	quit(1 if failures else 0)
