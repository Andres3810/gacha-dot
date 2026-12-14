extends RefCounted

const Data = preload("res://scripts/draw_data.gd")
const TAGS := ["DefineText", "DefineText2", "DefineEditText"]
const EDIT := ["font_id", "font_height", "color", "align", "left_margin", "right_margin", "indent", "leading",
	"initial_text", "variable_name", "word_wrap", "multiline", "read_only", "html"]
var entries := {}
var font_ids := {}
var source_hash := ""


static func unsigned(value: Variant, high: int) -> bool:
	return Data.integer(value) and value >= 0 and value <= high


static func numbers(value: Variant, count: int) -> bool:
	return value is Array and value.size() == count and value.all(Data.number)


static func rgba(value: Variant) -> bool:
	return value is Array and value.size() == 4 and value.all(func(v): return unsigned(v, 255))


static func font_id(value: Variant) -> bool:
	return value == null or (unsigned(value, 65535) and value > 0)


static func height(value: Variant) -> bool:
	return value == null or (Data.number(value) and value >= 0 and value <= 65535.0 / 20.0)


static func valid_run(run: Variant) -> bool:
	if not run is Dictionary or not run.has_all(["text", "font_id", "font_height", "color", "x_offset", "y_offset", "glyphs"]): return false
	if not run.text is String or not font_id(run.font_id) or not height(run.font_height) or not rgba(run.color): return false
	if not Data.number(run.x_offset) or not Data.number(run.y_offset) or not run.glyphs is Array: return false
	for pair: Variant in run.glyphs:
		if not pair is Array or pair.size() != 2 or not unsigned(pair[0], 65535) or not Data.number(pair[1]): return false
	return true


static func valid_row(row: Dictionary) -> bool:
	if not numbers(row.get("bounds"), 4): return false
	var inverted: bool = row.bounds[2] < row.bounds[0] or row.bounds[3] < row.bounds[1]
	if inverted != (row.get("diagnostic") == "inverted_bounds"): return false
	if row.tag != "DefineEditText":
		return numbers(row.get("text_matrix"), 6) and row.get("runs") is Array and row.runs.all(valid_run)
	if not row.has_all(EDIT) or not font_id(row.font_id) or not height(row.font_height) or (row.color != null and not rgba(row.color)): return false
	if row.align not in ["left", "right", "center", "justify"] or not row.variable_name is String or not (row.initial_text == null or row.initial_text is String): return false
	for key: String in ["left_margin", "right_margin", "indent", "leading"]:
		if not Data.number(row[key]): return false
	for key: String in ["word_wrap", "multiline", "read_only", "html"]:
		if not row[key] is bool: return false
	return true


func read_index(path: String, source: String) -> String:
	entries.clear()
	font_ids.clear()
	source_hash = ""
	var reader := Data.new()
	var doc := reader.read_object(path)
	if not reader.error.is_empty(): return reader.error
	if doc.size() != 4 or doc.get("schema_version") != 1 or doc.get("source_swf_sha256") != source or not doc.get("texts") is Array or not doc.get("tag_counts") is Dictionary:
		return tr("Invalid text index.")
	var counts := {"DefineText": 0, "DefineText2": 0, "DefineEditText": 0}
	if doc.tag_counts.size() != 3: return tr("Invalid text index.")
	var rows := {}; var fonts := {}
	for row: Variant in doc.texts:
		if not row is Dictionary or not unsigned(row.get("id"), 65535) or row.id < 1 or rows.has(int(row.id)) or row.get("tag") not in TAGS or not valid_row(row):
			return tr("Invalid text index.")
		rows[int(row.id)] = row
		counts[row.tag] += 1
		for run: Dictionary in (row.runs if row.tag != "DefineEditText" else [row]):
			if run.font_id != null: fonts[int(run.font_id)] = true
	for tag: String in TAGS:
		if not unsigned(doc.tag_counts.get(tag), 65535) or counts[tag] != doc.tag_counts[tag]: return tr("Invalid text index.")
	entries = rows
	font_ids = fonts
	source_hash = source
	return ""


func check_leaves(index: Data) -> String:
	for id: int in entries:
		var key := str(id)
		if index.assets.has(key) or (index.unsupported.has(key) and index.unsupported[key] != entries[id].tag):
			return tr("Text and leaf indexes disagree at ID %d.") % id
	for key: String in index.unsupported:
		if index.unsupported[key] in TAGS and not entries.has(int(key)):
			return tr("Text and leaf indexes disagree at ID %d.") % int(key)
	return ""
