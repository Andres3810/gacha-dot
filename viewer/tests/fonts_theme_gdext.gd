extends "res://tests/ui_clips_skin_gdext.gd"
# Tipografía del bundle y tema global (6.9a): módulo `fonts` sintético con FontFile reales,
# roles aplicados al tema, degradación sin módulo o con un módulo dañado, liberación,
# tema sin gris nativo ni cambios de medidas, 336/336 colores y layout en dos resoluciones.
# Con DLL: sin argumentos. En una copia sin DLL: -- --without-dll.

const Bank = preload("res://common/font_bank.gd")
const GachaTheme = preload("res://common/gacha_dot_theme.gd")
const Economy = preload("res://tests/economy_fixture.gd")
const SIZES := [Vector2i(1180, 760), Vector2i(1280, 720)]
# Avance de cada fuente sintética en unidades de un em de 1000: distingue qué archivo se aplicó.
const ADVANCE := {20: 500, 24499: 750, 24513: 1000}
const STATES := ["normal", "hover", "pressed", "disabled", "focus"]

var typography: Node
var index := {}


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func isolate(node: Node) -> void:
	if "bundle" in node and node.bundle != null: node.bundle.config_path = private_dir.path_join("config.json")
	if "store" in node and node.store != null: node.store.save_path = private_dir.path_join("slots.dat")


static func put(bytes: PackedByteArray, values: Array, width := 2) -> void:
	for value: int in values:
		for shift in range((width - 1) * 8, -8, -8): bytes.append((value >> shift) & 0xFF)


# TrueType mínimo generado aquí; no se guarda ninguna fuente en el repositorio. U+0020 queda
# vacío y U+0021–U+007E dibujan un bloque que llena la caja em, todos con el mismo avance.
static func block_font(advance: int) -> PackedByteArray:
	var glyph := PackedByteArray()
	put(glyph, [1, 0, -200, advance, 800, 3, 0])
	glyph.append_array([1, 1, 1, 1])
	put(glyph, [0, 0, advance, 0, -200, 1000, 0, -1000])
	glyph.resize(36)
	var cmap := PackedByteArray()
	put(cmap, [0, 1, 3, 1])
	put(cmap, [12], 4)
	put(cmap, [4, 228, 0, 6, 4, 1, 2, 0x20, 0x7E, 0xFFFF, 0, 0x20, 0x21, 0xFFFF, 2 - 0x20, 0, 1, 0, 4, 0])
	for i in 94: put(cmap, [1])
	var head := PackedByteArray()
	put(head, [0x00010000, 0x00010000, 0, 0x5F0F3CF5], 4)
	put(head, [3, 1000])
	put(head, [0, 0, 0, 0], 4)
	put(head, [0, -200, advance, 800, 0, 8, 2, 0, 0])
	var hhea := PackedByteArray()
	put(hhea, [0x00010000], 4)
	put(hhea, [800, -200, 0, advance, 0, 0, advance, 1, 0, 0, 0, 0, 0, 0, 0, 3])
	var hmtx := PackedByteArray()
	put(hmtx, [advance, 0, advance, 0, advance, 0])
	var loca := PackedByteArray()
	put(loca, [0, 0, 18, 18])
	var maxp := PackedByteArray()
	put(maxp, [0x00010000], 4)
	put(maxp, [3, 4, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0])
	var name := PackedByteArray()
	put(name, [0, 0, 6])
	var post := PackedByteArray()
	put(post, [0x00030000, 0], 4)
	put(post, [-100, 50])
	put(post, [1, 0, 0, 0, 0], 4)
	var tables := {"cmap": cmap, "glyf": glyph, "head": head, "hhea": hhea, "hmtx": hmtx, "loca": loca, "maxp": maxp, "name": name, "post": post}
	var file := PackedByteArray()
	put(file, [0x00010000], 4)
	put(file, [tables.size(), 128, 3, tables.size() * 16 - 128])
	var body := PackedByteArray()
	var start := 12 + tables.size() * 16
	for tag: String in tables:
		file.append_array(tag.to_ascii_buffer())
		put(file, [0, start + body.size(), tables[tag].size()], 4)
		body.append_array(tables[tag])
		body.resize((body.size() + 3) & ~3)
	file.append_array(body)
	return file


func sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


func write_bytes(relative: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(folder.path_join(relative), FileAccess.WRITE)
	return check(file != null and file.store_buffer(bytes), "No se pudo escribir " + relative)


func font_row(id: int, bytes: PackedByteArray) -> Dictionary:
	return {"id": id, "tag": "DefineFont3", "symbol": null, "name": "Bloque %d" % id, "bold": false, "italic": false,
		"glyph_count": 3, "layout": null, "static_text_refs": 0, "edit_text_refs": 0, "format": "ttf", "file": "%d.ttf" % id,
		"sha256": sha(bytes), "units_per_em": 1000, "codepoints": 95, "unmapped_codes": []}


# El bundle del arnés de UI, declarado con el hash auditado (sólo para él valen los roles)
# y con un módulo `fonts` de tres archivos.
func fixture() -> bool:
	if not super() or not declare(HASH, Bank.SOURCE): return false
	if not check(temp.make_dir("fonts") == OK, "Crear carpeta de fuentes"): return false
	var counts := {}
	for tag: String in Bank.COUNTS: counts[tag] = 0
	counts.DefineFont3 = ADVANCE.size()
	index = {"schema_version": 1, "source_swf_sha256": Bank.SOURCE, "tag_counts": counts, "fonts": [], "roles": Bank.ROLES.duplicate()}
	for id: int in ADVANCE:
		var bytes := block_font(ADVANCE[id])
		if not write_bytes("fonts/%d.ttf" % id, bytes): return false
		index.fonts.append(font_row(id, bytes))
	manifest.modules.fonts = {"index": "fonts/index.json"}
	return json("fonts/index.json", index) and json("bundle.json", manifest)


# Reescribe el hash del SWF en todos los documentos del bundle.
func declare(old: String, new: String) -> bool:
	for relative: String in ["", "art", "fonts"]:
		if not DirAccess.dir_exists_absolute(folder.path_join(relative)): continue
		for name in DirAccess.get_files_at(folder.path_join(relative)):
			if name.get_extension() != "json": continue
			var path := folder.path_join(relative).path_join(name)
			if not check(Store.write_text(path, FileAccess.get_file_as_string(path).replace(old, new)).is_empty(), "Declarar el hash " + new): return false
	manifest.source_swf_sha256 = new
	return true


# El tema instalado: sin estilos nativos grises, con las mismas medidas y con todos sus estados.
func check_theme() -> void:
	var theme: Theme = typography.theme
	var native := ThemeDB.get_default_theme()
	check(theme != null and root.theme == theme, "Tema global instalado en la raíz")
	check(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color") == Color(0.051, 0.063, 0.149, 1) and RenderingServer.get_default_clear_color().is_equal_approx(Color(0.051, 0.063, 0.149, 1)), "Fondo de ventana gris")
	var styled := 0
	for type: String in theme.get_stylebox_type_list():
		for name: String in theme.get_stylebox_list(type):
			var style := theme.get_stylebox(name, type)
			styled += 1
			if style is StyleBoxFlat:
				var gray: bool = style.draw_center and style.bg_color.a > 0 and is_equal_approx(style.bg_color.r, style.bg_color.g) and is_equal_approx(style.bg_color.g, style.bg_color.b)
				check(not gray, "Estilo gris en %s/%s" % [type, name])
			if not native.has_stylebox(name, type): continue
			var model := native.get_stylebox(name, type)
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				check(is_equal_approx(style.get_margin(side), model.get_margin(side)), "El tema cambia el margen de %s/%s" % [type, name])
			check(style.get_minimum_size().is_equal_approx(model.get_minimum_size()), "El tema cambia el tamaño mínimo de %s/%s" % [type, name])
	for type: String in theme.get_icon_type_list():
		for name: String in theme.get_icon_list(type):
			check(native.has_icon(name, type) and theme.get_icon(name, type).get_size() == native.get_icon(name, type).get_size(), "El tema cambia el icono %s/%s" % [type, name])
	for type: String in theme.get_constant_type_list():
		for name: String in theme.get_constant_list(type):
			check(name == "title_outline_size", "El tema cambia la constante de medida %s/%s" % [type, name])
	check(theme.default_font_size <= 0 and theme.get_font_size_type_list().is_empty(), "El tema no cambia tamaños de letra")
	for type: String in ["Button", "OptionButton"]:
		var seen := {}
		for state: String in STATES:
			var style := theme.get_stylebox(state, type) as StyleBoxFlat
			if check(style != null and style.corner_radius_top_left >= 6 and style.border_width_left >= 1, "%s/%s sin borde redondeado" % [type, state]):
				seen[[style.bg_color, style.border_color, style.draw_center]] = true
		check(seen.size() == STATES.size(), type + ": los estados normal, hover, pressed, disabled y focus no se distinguen")
	for item: Array in [["panel", "PanelContainer"], ["panel", "Panel"], ["panel", "PopupMenu"], ["panel", "PopupPanel"], ["panel", "TooltipPanel"],
			["panel", "SurfacePanel"], ["panel", "SurfaceTabs"], ["embedded_border", "Window"], ["normal", "LineEdit"], ["focus", "LineEdit"],
			["normal", "TextEdit"], ["panel", "ItemList"], ["panel", "Tree"], ["tab_selected", "TabBar"], ["tab_unselected", "TabBar"],
			["tab_hovered", "TabBar"], ["tab_disabled", "TabBar"], ["tab_selected", "TabContainer"], ["slider", "HSlider"],
			["grabber_area", "HSlider"], ["slider", "VSlider"], ["scroll", "VScrollBar"], ["grabber", "VScrollBar"],
			["grabber_highlight", "VScrollBar"], ["grabber_pressed", "VScrollBar"], ["scroll", "HScrollBar"], ["grabber", "HScrollBar"],
			["background", "ProgressBar"], ["fill", "ProgressBar"], ["hover", "PopupMenu"]]:
		var style := theme.get_stylebox(item[0], item[1]) as StyleBoxFlat
		check(style != null and style.corner_radius_top_left >= 4, "%s/%s sin estilo redondeado propio" % [item[1], item[0]])
	for item: Array in [["grabber", "HSlider"], ["grabber_highlight", "HSlider"], ["grabber_disabled", "HSlider"], ["checked", "CheckButton"],
			["unchecked", "CheckButton"], ["checked_disabled", "CheckButton"], ["checked", "CheckBox"], ["unchecked", "CheckBox"]]:
		check(theme.has_icon(item[0], item[1]), "Icono propio ausente: %s/%s" % [item[1], item[0]])
	# Azul noche e índigo con bordes celeste y violeta: el azul domina en fondos y bordes.
	for tone: Color in [GachaTheme.NIGHT, GachaTheme.PANEL, GachaTheme.RAISED, GachaTheme.HOVER, GachaTheme.PRESSED, GachaTheme.FIELD, GachaTheme.BORDER, GachaTheme.CYAN, GachaTheme.VIOLET]:
		check(tone.b > tone.r and tone.b >= tone.g, "Color fuera de la gama azul: " + tone.to_html(false))
	check(GachaTheme.OUTLINE.get_luminance() < 0.1 and GachaTheme.OUTLINE_SIZE >= 2 and theme.get_color("font_outline_color", "Label") == GachaTheme.OUTLINE and theme.get_color("font_outline_color", "Button") == GachaTheme.OUTLINE, "Contorno oscuro de los rótulos")
	check(styled >= 80, "Tema incompleto: %d estilos" % styled)
	print("Tema: %d estilos con las medidas nativas" % styled)


func font_of(control: Control) -> Font:
	return control.get_theme_font("font")


# Un bloque de cuatro signos: la fuente del rol fija el ancho y, en OpenGL, pinta el bloque entero.
func probe(variation: StringName, id: int) -> void:
	var label := Label.new()
	label.theme_type_variation = variation
	label.text = "GD!?"
	label.position = Vector2(40, 200)
	label.z_index = 100
	label.add_theme_font_size_override("font_size", 32)
	root.add_child(label)
	await settle()
	var width: float = 4 * 32 * ADVANCE[id] / 1000.0
	# El alto de línea es el mayor entre la fuente del bundle y su respaldo nativo.
	var height := maxf(32, ThemeDB.fallback_font.get_height(32))
	check(label.size.is_equal_approx(Vector2(width, height)) and font_of(label) == typography.bank.fonts[Bank.ROLES.find_key(id)], "%s: medida %s en vez de %s × %s" % [variation, label.size, width, height])
	if DisplayServer.get_name() != "headless":
		var image := root.get_texture().get_image()
		var ink := label.get_theme_color("font_color")
		for point: Vector2 in [Vector2(0.5, 0.5), Vector2(0.1, 0.4), Vector2(0.9, 0.6)]:
			var pixel := image.get_pixelv(Vector2i(label.position + label.size * point))
			check(maxf(absf(pixel.r - ink.r), maxf(absf(pixel.g - ink.g), absf(pixel.b - ink.b))) < 2.0 / 255, "%s: el glifo de bloque no llegó al framebuffer (%s)" % [variation, pixel.to_html(false)])
	label.free()


func bound(home: UI, refs: Array) -> void:
	var bank: Bank = typography.bank
	if not check(bank != null and home.bundle.fonts == bank and home.bundle.fonts_issue.is_empty() and bank.fonts.size() == 4, "Módulo fonts no aplicado: " + home.bundle.fonts_issue): return
	var files := {}
	for role: String in Bank.ROLES:
		var font: FontFile = bank.fonts[role]
		check(sha(font.data) == index.fonts[ADVANCE.keys().find(Bank.ROLES[role])].sha256, "Bytes del FontFile del rol " + role)
		# Font.get_supported_chars() suma los signos del respaldo; aquí se cuenta sólo el archivo.
		var own := TextServerManager.get_primary_interface().font_get_supported_chars(font.get_rids()[0])
		check(own.length() == 95 and font.has_char(0x47) and own.find("é") < 0, "Cobertura del rol %s: %d" % [role, own.length()])
		check(font.fallbacks.size() == 1 and font.fallbacks[0] == ThemeDB.fallback_font, "Respaldo nativo del rol %s: %s" % [role, font.fallbacks])
		check(is_equal_approx(font.get_string_size("GD!?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, 4 * 20 * ADVANCE[Bank.ROLES[role]] / 1000.0), "Avance real del rol " + role)
		files[font] = true
		refs.append(weakref(font))
	refs.append(weakref(bank))
	check(files.size() == 3 and bank.fonts.label == bank.fonts.counter, "Tres archivos para cuatro roles; label y counter comparten fuente")
	var theme: Theme = typography.theme
	check(theme.default_font == bank.fonts.label and typography.font("title") == bank.fonts.title and typography.font("body") == bank.fonts.body, "Roles en el tema global")
	check(home.get_node("%InterfaceStatus").text == "Game font.", "Estado tipográfico: " + home.get_node("%InterfaceStatus").text)
	# Cada tipo de rótulo recibe su rol; lo que escribe el usuario conserva la fuente nativa.
	var caption: Label = home.get_node("%Options").get_node("Caption")
	check(font_of(caption) == bank.fonts.label and font_of(home.get_node("%Save")) == bank.fonts.label and font_of(home.get_node("%Language")) == bank.fonts.label, "Rol label en botones y rótulos")
	check(is_equal_approx(caption.get_minimum_size().x, caption.text.length() * 14 * 0.5), "Rótulo medido con la fuente del bundle: %s" % caption.get_minimum_size())
	check(font_of(home.get_node("%InfoTitle")) == bank.fonts.title and font_of(home.get_node("Plane/Heading")) == bank.fonts.title, "Rol title")
	check(font_of(home.get_node("%EconomyText")) == bank.fonts.counter, "Rol counter")
	check(font_of(home.get_node("%BundleStatus")) == bank.fonts.body and font_of(home.get_node("%AudioStatus")) == bank.fonts.body, "Rol body")
	var slot: Button = home.get_node("%Slots").get_child(0)
	check(font_of(slot.get_node("Caption")) == ThemeDB.fallback_font and font_of(home.get_node("%Title")) == ThemeDB.fallback_font and font_of(home.picker) == ThemeDB.fallback_font, "Los nombres de slot usan la fuente nativa")
	check(caption.get_theme_color("font_outline_color") == GachaTheme.OUTLINE, "Contorno del tema en el rótulo")
	await probe(&"TitleLabel", 24513)
	await probe(&"BodyLabel", 24499)
	await probe(&"CounterLabel", 20)


func palette(ui: Control) -> void:
	if not find_field("shirtRgb1"): return
	await settle()
	var grid: GridContainer = ui.get_node("%Palette")
	var scroller: ScrollContainer = ui.get_node("%PaletteScroll")
	var expected: PackedStringArray = ui.session.get_ui_palette().ui
	if not check(expected.size() == 336 and ui.colors == expected and grid.get_child_count() == 336, "Paleta de 336 colores de la sesión"): return
	var gl := DisplayServer.get_name() != "headless"
	var image: Image
	var styles := 0
	var pixels := 0
	for i in 336:
		var swatch: Button = grid.get_child(i)
		var color := Color(expected[i])
		var same := true
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var style := swatch.get_theme_stylebox(state) as StyleBoxFlat
			same = same and style != null and style.bg_color == color and style.border_width_left == 0 and style.draw_center
		if same: styles += 1
		if not gl: continue
		if image == null or not scroller.get_global_rect().encloses(swatch.get_global_rect()):
			scroller.ensure_control_visible(swatch)
			await settle()
			image = root.get_texture().get_image()
		if image.get_pixelv(Vector2i(swatch.get_global_rect().get_center())).to_html(false) == expected[i].to_lower(): pixels += 1
	check(styles == 336, "El tema altera el color de %d muestra(s)" % (336 - styles))
	if gl:
		check(pixels == 336, "RGB del framebuffer: %d/336" % pixels)
		# Una muestra pulsada y con foco conserva su color: el anillo se dibuja fuera de ella.
		for i in [335, 168, 0]:
			var swatch: Button = grid.get_child(i)
			scroller.ensure_control_visible(swatch)
			await settle()
			click_at(swatch.get_global_rect().get_center())
			await settle()
			check(swatch.has_focus() and root.get_texture().get_image().get_pixelv(Vector2i(swatch.get_global_rect().get_center())).to_html(false) == expected[i].to_lower(), "Muestra %d alterada al pulsarla" % i)
	print("Paleta: %d/336 estilos%s" % [styles, ", %d/336 píxeles" % pixels if gl else ""])


# Cada daño deja el resto del bundle en uso, sin fuentes a medias y con un motivo legible.
func damaged(session: RefCounted) -> void:
	var good := block_font(500)
	var cases := {
		"archivo ausente": func(): return DirAccess.remove_absolute(folder.path_join("fonts/24513.ttf")) == OK,
		"hash distinto": func(): return write_bytes("fonts/20.ttf", good + PackedByteArray([0])),
		"no es una fuente": func(): return rewrite(20, "ruido".repeat(40).to_utf8_buffer(), {}),
		"fuente truncada": func(): return rewrite(20, good.slice(0, 200), {}),
		"códigos declarados de más": func(): return rewrite(20, good, {"codepoints": 96}),
		"unidades por em distintas": func(): return rewrite(20, good, {"units_per_em": 1024}),
		"rol desconocido": func(): return reindex(func(i: Dictionary): i.roles.heading = 20),
		"rol con otra fuente": func(): return reindex(func(i: Dictionary): i.roles.title = 20),
		"rol sin fuente": func(): return reindex(func(i: Dictionary): i.fonts.pop_back()),
		"ID repetido": func(): return reindex(func(i: Dictionary): i.fonts.append(i.fonts[0])),
		"conteo de tags": func(): return reindex(func(i: Dictionary): i.tag_counts.DefineFont3 = 4),
		"versión del índice": func(): return reindex(func(i: Dictionary): i.schema_version = 2),
		"hash del índice": func(): return reindex(func(i: Dictionary): i.source_swf_sha256 = HASH),
		"índice ilegible": func(): return Store.write_text(folder.path_join("fonts/index.json"), "{").is_empty(),
		"módulo con claves de más": func(): manifest.modules.fonts = {"index": "fonts/index.json", "folder": "fonts"}; return json("bundle.json", manifest),
		"ruta fuera del bundle": func(): manifest.modules.fonts = {"index": "../index.json"}; return json("bundle.json", manifest),
	}
	for title: String in cases:
		if not check(cases[title].call() == true, "Preparar caso: " + title): continue
		var bundle := Bundle.new()
		var opened := bundle.open(folder, session)
		check(opened and bundle.fonts == null and not bundle.fonts_issue.is_empty() and bundle.home_issue().is_empty() and bundle.modules.has("ui") and not bundle.modules.has("fonts"), "%s: %s%s" % [title, bundle.error, bundle.fonts_issue])
		manifest.modules.fonts = {"index": "fonts/index.json"}
		for id: int in ADVANCE: write_bytes("fonts/%d.ttf" % id, block_font(ADVANCE[id]))
		json("fonts/index.json", index)
		json("bundle.json", manifest)
	# Otro SWF: el módulo vale como inventario, pero ningún rol se acepta para un hash sin auditar.
	if check(declare(Bank.SOURCE, HASH), "Declarar otro SWF"):
		var other := Bundle.new()
		check(other.open(folder, ClassDB.instantiate(&"CharaEditorSession")) and other.fonts == null and not other.fonts_issue.is_empty() and other.home_issue().is_empty(), "Roles aceptados para un SWF sin auditar: " + other.error)
		var plain := index.duplicate(true)
		plain.merge({"source_swf_sha256": HASH, "roles": {}}, true)
		json("fonts/index.json", plain)
		other = Bundle.new()
		check(other.open(folder, ClassDB.instantiate(&"CharaEditorSession")) and other.fonts != null and other.fonts.fonts.is_empty() and other.fonts_issue.is_empty(), "Inventario sin roles de otro SWF: " + other.fonts_issue)
		json("fonts/index.json", index)
		check(declare(HASH, Bank.SOURCE), "Volver al hash auditado")
	var restored := Bundle.new()
	check(restored.open(folder, session) and restored.fonts != null and restored.fonts_issue.is_empty(), "El bundle íntegro vuelve a cargar sus fuentes: " + restored.fonts_issue)
	print("Módulo fonts dañado o ajeno: %d casos rechazados sin perder el resto del bundle" % (cases.size() + 1))


func rewrite(id: int, bytes: PackedByteArray, fields: Dictionary) -> bool:
	var changed := index.duplicate(true)
	var row: Dictionary = changed.fonts[ADVANCE.keys().find(id)]
	row.sha256 = sha(bytes)
	row.merge(fields, true)
	return write_bytes("fonts/%d.ttf" % id, bytes) and json("fonts/index.json", changed)


func reindex(change: Callable) -> bool:
	var changed := index.duplicate(true)
	change.call(changed)
	return json("fonts/index.json", changed)


func native_typography(home: UI, reason: String) -> void:
	var theme: Theme = typography.theme
	check(typography.bank == null and theme.default_font == null and typography.font("title") == null, reason + ": quedó una fuente del bundle en el tema")
	for type: String in GachaTheme.BODY_TYPES + GachaTheme.USER_TYPES + ["TitleLabel", "CounterLabel", "Window"]:
		check(not GachaTheme.own_font(theme, "font", type) and not GachaTheme.own_font(theme, "title_font", type), "%s: fuente residual en %s" % [reason, type])
	check(font_of(home.get_node("%Save")) == ThemeDB.fallback_font and font_of(home.get_node("%InfoTitle")) == ThemeDB.fallback_font, reason + ": los controles no volvieron a la fuente nativa")
	check(home.get_node("%InterfaceStatus").text == "Default font.", reason + ": estado " + home.get_node("%InterfaceStatus").text)


func exercise() -> void:
	var home := new_home()
	current_scene = home
	var refs := [weakref(home)]
	native_typography(home, "Sin bundle")
	# Fuentes del bundle: roles, medidas y layout en las dos resoluciones.
	home.select_folder(folder, false)
	await settle()
	await bound(home, refs)
	for resolution: Vector2i in SIZES:
		root.size = resolution
		await settle()
		await check_controls(home, false)
	if not await go(home.get_node("%Customizer"), EDITOR): return
	var ui = current_scene
	refs.append(weakref(ui))
	check(typography.bank != null and font_of(ui.get_node("%Save")) == typography.bank.fonts.label and font_of(ui.get_node("%BundleStatus")) == typography.bank.fonts.body, "El Personalizador conserva las fuentes de Home")
	check(font_of(ui.get_node("%Search")) == ThemeDB.fallback_font and font_of(ui.get_node("%ImportText")) == ThemeDB.fallback_font, "Los campos que escribe el usuario usan la fuente nativa")
	for resolution: Vector2i in SIZES:
		root.size = resolution
		ui.get_node("%Categories").current_tab = 0
		if not find_field("shirtRgb1"): return
		await settle()
		await check_controls(ui, true)
		await palette(ui)
	if not await go(ui.get_node("%BackHome"), Navigation.HOME): return
	home = current_scene
	refs.append(weakref(home))
	check(typography.bank != null and typography.theme.default_font == typography.bank.fonts.label, "Volver a Home conserva las fuentes")
	# Liberación: olvidar el bundle devuelve la tipografía nativa y suelta los FontFile.
	home.clear_folder()
	await settle()
	native_typography(home, "Bundle olvidado")
	check(refs.slice(1, 6).all(func(w): return w.get_ref() == null), "FontFile o banco retenidos tras olvidar el bundle")
	# Sólo fuentes: Home las acepta sin escenario.
	var whole: Dictionary = manifest.modules.duplicate(true)
	manifest.modules = {"fonts": whole.fonts}
	json("bundle.json", manifest)
	home.select_folder(folder, false)
	check(typography.bank != null and home.bundle.modules.keys() == ["fonts"] and home.get_node("%BundleStatus").text == "Stage unavailable.", "Bundle sólo de fuentes: " + home.get_node("%BundleStatus").text)
	home.clear_folder()
	# Sin módulo: mismo bundle, tipografía nativa y ningún aviso.
	manifest.modules = whole.duplicate(true)
	manifest.modules.erase("fonts")
	json("bundle.json", manifest)
	home.select_folder(folder, false)
	await settle()
	check(home.bundle.home_issue().is_empty() and home.bundle.fonts == null and home.bundle.fonts_issue.is_empty(), "Bundle sin módulo fonts")
	native_typography(home, "Bundle sin fonts")
	for resolution: Vector2i in SIZES:
		root.size = resolution
		await settle()
		await check_controls(home, false)
	# Un solo rol: los demás tipos piden la fuente nativa, no heredan la del rol presente.
	manifest.modules = whole.duplicate(true)
	json("bundle.json", manifest)
	reindex(func(i: Dictionary): i.roles = {"label": 20})
	home.select_folder(folder, false)
	await settle()
	if check(typography.bank != null and typography.bank.fonts.keys() == ["label"] and home.bundle.fonts_issue.is_empty(), "Bundle con un solo rol: " + home.bundle.fonts_issue):
		check(typography.theme.default_font == typography.bank.fonts.label and font_of(home.get_node("%Save")) == typography.bank.fonts.label, "Rol label como fuente por defecto")
		check(font_of(home.get_node("%InfoTitle")) == ThemeDB.fallback_font and font_of(home.get_node("%BundleStatus")) == ThemeDB.fallback_font and typography.font("title") == null, "Un rol ausente usa la fuente nativa")
	home.clear_folder()
	json("fonts/index.json", index)
	await settle()
	native_typography(home, "Tras un solo rol")
	# Módulo dañado: se informa en Opciones y el resto del bundle sigue en uso.
	manifest.modules = whole.duplicate(true)
	json("bundle.json", manifest)
	damaged(ClassDB.instantiate(&"CharaEditorSession"))
	check(DirAccess.remove_absolute(folder.path_join("fonts/24499.ttf")) == OK, "Quitar una fuente con rol")
	home.select_folder(folder, false)
	await settle()
	check(home.bundle.home_issue().is_empty() and home.stage.views[1].batch != null and not home.bundle.fonts_issue.is_empty(), "Un módulo fonts dañado no bloquea el escenario")
	native_typography(home, "Módulo fonts dañado")
	check(home.get_node("%InterfaceStatus").text == "Default font." and not home.bundle.fonts_issue.is_empty(), "Options describes the fallback without exposing the diagnostic")
	# Cerrar la pantalla con las fuentes puestas también las suelta.
	write_bytes("fonts/24499.ttf", block_font(ADVANCE[24499]))
	home.select_folder(folder, false)
	await settle()
	if check(typography.bank != null and typography.theme.default_font != null, "Fuentes de nuevo en uso: " + home.bundle.fonts_issue):
		for font: FontFile in typography.bank.fonts.values(): refs.append(weakref(font))
		refs.append(weakref(typography.bank))
	home.free()
	current_scene = null
	for i in 3: await process_frame
	check(typography.bank == null and typography.theme.default_font == null and not GachaTheme.own_font(typography.theme, "font", "TitleLabel"), "Cerrar Home dejó fuentes del bundle en el tema")
	check(refs.all(func(w): return w.get_ref() == null), "Escenas, banco o fuentes retenidos")


func fallback() -> void:
	var home := new_home()
	current_scene = home
	var refs := [weakref(home)]
	native_typography(home, "Sin DLL")
	home.select_folder(folder, false)
	native_typography(home, "Sin DLL y con carpeta")
	for editor in [false, true]:
		if editor and not await go(home.get_node("%Customizer"), EDITOR): break
		refs.append(weakref(current_scene))
		check(current_scene.session == null and font_of(current_scene.get_node("%Save")) == ThemeDB.fallback_font, "Respaldo sin DLL con la fuente nativa")
		for resolution: Vector2i in SIZES:
			root.size = resolution
			await settle()
			await check_controls(current_scene, editor)
	if current_scene != null: current_scene.free()
	current_scene = null
	await process_frame
	check(refs.all(func(w): return w.get_ref() == null), "Escenas retenidas sin DLL")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	Navigation.load_native_if_present()
	var native := Navigation.can_use(&"CharaEditorSession") and Navigation.can_use(&"CharaEngine")
	set_meta(Navigation.FROM_MENU, true)
	typography = root.get_node("ViewerFonts")
	var audio := root.get_node("ViewerAudio")
	temp = DirAccess.create_temp("viewer-fonts-")
	if not check(temp != null, "Temporal requerido"):
		quit(1); return
	folder = temp.get_current_dir().path_join("bundle")
	private_dir = temp.get_current_dir().path_join("perfil")
	check(DirAccess.make_dir_absolute(folder) == OK and DirAccess.make_dir_absolute(private_dir) == OK and temp.change_dir("bundle") == OK, "Carpetas aisladas")
	var before := orphans()
	var audio_path: String = audio.prefs_path
	audio.prefs_path = private_dir.path_join("audio_preferences.json")
	Economy.install(self, private_dir)
	node_added.connect(isolate)
	if check(native != ("--without-dll" in args), "Ejecutar normalmente con DLL, o -- --without-dll en una copia sin ella"):
		check_theme()
		if native:
			if fixture(): await exercise()
		else:
			await fallback()
	if current_scene != null: current_scene.free()
	audio.prefs_path = audio_path
	node_added.disconnect(isolate)
	remove_meta(Economy.Profile.ACTIVE)
	for i in 3: await process_frame
	var after := orphans()
	check(before == 0 and after == 0, "Huérfanos al cerrar la prueba de tipografía")
	check(typography.bank == null and root.theme == typography.theme, "El tema global no quedó en su estado inicial")
	var base := temp.get_current_dir().get_base_dir()
	temp = null
	check(not DirAccess.dir_exists_absolute(base), "Temporal sin limpiar")
	print("Tipografía y tema (%s, %s): %d fallo(s), %d -> %d huérfanos" % [DisplayServer.get_name(), "DLL" if native else "sin DLL", failures, before, after])
	quit(1 if failures else 0)
