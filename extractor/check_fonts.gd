extends SceneTree

const SIZE := Vector2i(48, 0)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Indicar la ruta absoluta al indice de fuentes tras --")
		quit(1)
		return
	var index = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not index is Dictionary or not index.get("fonts") is Array or not index.get("roles") is Dictionary:
		push_error("Indice de fuentes ilegible")
		quit(1)
		return
	var loaded := {}
	for row in index.fonts:
		if row.has("diagnostic"):
			continue
		var path: String = args[0].get_base_dir().path_join(row.file)
		var font := FontFile.new()
		if font.load_dynamic_font(path) != OK:
			push_error("No se pudo cargar: " + path)
			quit(1)
			return
		var chars := font.get_supported_chars()
		if chars.length() != int(row.codepoints):
			push_error("Cobertura distinta del indice (%d): %s" % [chars.length(), path])
			quit(1)
			return
		if not rasterizes(font, chars):
			push_error("Ningun glifo produjo cobertura: " + path)
			quit(1)
			return
		loaded[int(row.id)] = true
	for role in index.roles:
		if not loaded.has(int(index.roles[role])):
			push_error("Rol sin fuente cargada: " + role)
			quit(1)
			return
	print("Fuentes: %d cargadas y rasterizadas, %d roles" % [loaded.size(), index.roles.size()])
	quit(0)


# FreeType draws into the cache of the font: no window, theme or import step is involved.
func rasterizes(font: FontFile, chars: String) -> bool:
	for i in chars.length():
		var glyph := font.get_glyph_index(SIZE.x, chars.unicode_at(i), 0)
		font.render_glyph(0, SIZE, glyph)
		var area := Rect2i(font.get_glyph_uv_rect(0, SIZE, glyph))
		if area.size.x <= 0 or area.size.y <= 0:
			continue
		var image := font.get_texture_image(0, SIZE, font.get_glyph_texture_idx(0, SIZE, glyph))
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				if image.get_pixel(x, y).a > 0.5:
					return true
	return false
