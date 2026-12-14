extends RefCounted
# Módulo opcional `fonts` del bundle: índice v1 y fuentes de los roles tipográficos.
# Contrato y roles: spec/fonts.md y spec/fonts-manifest.schema.json.

const Data = preload("res://scripts/draw_data.gd")
const SOURCE := "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
# Rol del port -> CharacterID acreditado para el SWF auditado.
const ROLES := {"title": 24513, "label": 20, "counter": 20, "body": 24499}
const COUNTS := ["DefineFont", "DefineFont2", "DefineFont3", "DefineFont4", "DefineFontInfo", "DefineFontInfo2",
	"DefineFontName", "DefineFontAlignZones", "CSMTextSettings", "DefineText", "DefineText2", "DefineEditText"]
const FIELDS := ["id", "tag", "symbol", "name", "bold", "italic", "glyph_count", "layout", "static_text_refs", "edit_text_refs"]
const FILE_FIELDS := ["format", "file", "sha256", "units_per_em", "codepoints", "unmapped_codes"]
const DIAGNOSTICS := ["unsupported_tag", "no_glyphs", "cmap_overflow"]
const TABLES := ["cmap", "glyf", "head", "hhea", "hmtx", "loca", "maxp"]
var fonts: Dictionary[String, FontFile] = {}
var by_id := {}
var definitions := {}
var directory := ""
var issue := ""


static func in_range(value: Variant, low: int, high: int) -> bool:
	return Data.integer(value) and value >= low and value <= high


static func word(bytes: PackedByteArray, at: int, width: int) -> int:
	var value := 0
	for i in width: value = value << 8 | bytes[at + i]
	return value


# Unidades por em de un sfnt TrueType con firma, directorio y tablas obligatorias dentro del
# archivo; 0 si no lo es. Así un archivo dañado no llega a FreeType.
static func sfnt_units(bytes: PackedByteArray) -> int:
	if bytes.size() < 12 or word(bytes, 0, 4) != 0x00010000: return 0
	var count := word(bytes, 4, 2)
	var body := 12 + count * 16
	if count == 0 or body > bytes.size(): return 0
	var tables := {}
	for i in count:
		var at := 12 + i * 16
		var start := word(bytes, at + 8, 4)
		var length := word(bytes, at + 12, 4)
		if start < body or start + length > bytes.size(): return 0
		tables[bytes.slice(at, at + 4).get_string_from_ascii()] = Vector2i(start, length)
	if not tables.has_all(TABLES) or tables.head.y < 54 or word(bytes, tables.head.x + 12, 4) != 0x5F0F3CF5: return 0
	return word(bytes, tables.head.x + 18, 2)


# Sólo se cargan los archivos con rol. Con cualquier problema no queda ninguna fuente a medias.
func read_index(path: String, source: String) -> String:
	fonts.clear()
	by_id.clear()
	definitions.clear()
	directory = ""
	issue = check_index(path, source)
	if not issue.is_empty(): fonts.clear()
	return issue


func check_index(path: String, source: String) -> String:
	var reader := Data.new()
	var index := reader.read_object(path)
	if not reader.error.is_empty(): return tr("The font index is unreadable.")
	if index.size() != 5 or index.get("schema_version") != 1 or index.get("source_swf_sha256") != source \
			or not index.get("fonts") is Array or not index.get("roles") is Dictionary or not index.get("tag_counts") is Dictionary:
		return tr("The font index header is invalid.")
	var counts: Dictionary = index.tag_counts
	if counts.size() != COUNTS.size() or not COUNTS.all(func(k): return Data.integer(counts.get(k)) and counts[k] >= 0):
		return tr("The font tag counts are invalid.")
	var rows := {}
	var tags := {}
	for row: Variant in index.fonts:
		if not row is Dictionary or not row.has_all(FIELDS) or not in_range(row.id, 1, 65535) or rows.has(int(row.id)) \
				or not row.tag is String or row.tag not in COUNTS.slice(0, 4) or not row.bold is bool or not row.italic is bool:
			return tr("Invalid font definition or repeated ID.")
		var exported: bool = row.has("file")
		if row.size() != FIELDS.size() + (FILE_FIELDS.size() if exported else 1) \
				or (exported and not row.has_all(FILE_FIELDS)) or (not exported and row.get("diagnostic") not in DIAGNOSTICS):
			return tr("Invalid font entry for ID %d.") % int(row.id)
		rows[int(row.id)] = row
		tags[row.tag] = tags.get(row.tag, 0) + 1
	for tag: String in COUNTS.slice(0, 4):
		if int(counts[tag]) != tags.get(tag, 0): return tr("The font inventory is incomplete.")
	var loaded := {}
	for role: Variant in index.roles:
		var id: Variant = index.roles[role]
		# Un rol sólo vale para el SWF auditado y con el CharacterID acreditado.
		if source != SOURCE or not role is String or not in_range(id, 1, 65535) or ROLES.get(role) != int(id) or not rows.has(int(id)):
			return tr("Unrecognized font role: %s.") % str(role)
		if not loaded.has(int(id)):
			var reason := load_font(path.get_base_dir(), rows[int(id)], loaded)
			if not reason.is_empty(): return reason
		fonts[role] = loaded[int(id)]
	by_id = loaded
	definitions = rows
	directory = path.get_base_dir()
	return ""


func load_text_fonts(ids: Dictionary) -> String:
	for id: int in ids:
		var row: Dictionary = definitions.get(id, {})
		if not by_id.has(id) and row.has("file"):
			var reason := load_font(directory, row, by_id)
			if not reason.is_empty(): return reason
	return ""


func font_for_id(id: int, role: String) -> Font:
	if by_id.has(id): return by_id[id]
	if id == 18 and role == "top_bar" and fonts.has("counter"): return fonts.counter
	return ThemeDB.fallback_font


func load_font(folder: String, row: Dictionary, loaded: Dictionary) -> String:
	var id := int(row.id)
	var file := "%d.ttf" % id
	if row.get("file") != file or row.get("format") != "ttf" or not row.get("sha256") is String \
			or not in_range(row.get("codepoints"), 1, 65535) or not in_range(row.get("units_per_em"), 16, 16384):
		return tr("Invalid font file entry for ID %d.") % id
	var missing := Data.check_file(folder, file)
	if not missing.is_empty(): return missing
	var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if bytes.is_empty() or hash.update(bytes) != OK or hash.finish().hex_encode() != row.sha256:
		return tr("SHA-256 mismatch: ") + file
	if sfnt_units(bytes) != int(row.units_per_em):
		return tr("Unreadable font: ") + file
	# Sin importación del editor: FreeType lee en tiempo de ejecución los bytes ya comprobados.
	var font := FontFile.new()
	font.data = bytes
	if font.get_supported_chars().length() != int(row.codepoints):
		return tr("Unreadable font: ") + file
	# Los signos que la fuente no trae se dibujan con la tipografía nativa.
	var chain: Array[Font] = [ThemeDB.fallback_font]
	font.fallbacks = chain
	loaded[id] = font
	return ""
