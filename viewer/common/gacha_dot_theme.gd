extends RefCounted
# Tema global de Gacha Dot: azul noche e índigo, bordes celeste y violeta, esquinas
# redondeadas. Se construye por código; no usa imágenes ni fuentes del repositorio.

const NIGHT := Color("0d1026")
const PANEL := Color("14183a")
const RAISED := Color("1e2456")
const HOVER := Color("2a3178")
const PRESSED := Color("3d3192")
const FIELD := Color("0f1330")
const BORDER := Color("4654b4")
const CYAN := Color("6fd7ff")
const VIOLET := Color("b48cff")
const TEXT := Color("eef0ff")
const DIM := Color("a3abdc")
const OFF := Color("626a9c")
# Contorno de los textos que se dibujan sobre el arte del bundle.
const OUTLINE := Color("0b0d1f")
const OUTLINE_SIZE := 4
# Tipos cuyo texto es de lectura: usan la fuente del rol `body`.
const BODY_TYPES := ["BodyLabel", "ItemList", "Tree", "RichTextLabel", "TooltipLabel"]
# Texto que escribe el usuario (nombres, códigos): no tiene rol en spec/fonts.md y
# conserva la tipografía nativa aunque el bundle traiga fuentes.
const USER_TYPES := ["UserLabel", "UserOption", "UserMenu", "LineEdit", "TextEdit"]


static func box(fill: Color, edge := BORDER, radius := 8, width := 1, pad := Vector2(10, 5)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


static func ring(edge: Color, radius := 8) -> StyleBoxFlat:
	var style := box(Color.TRANSPARENT, edge, radius, 2)
	style.draw_center = false
	return style


# Icono redondeado de dos colores: pista y, opcionalmente, perilla o marca.
static func icon(extent: Vector2i, track: Color, knob := Color.TRANSPARENT, knob_x := 0.0, knob_radius := 0.0, edge := Color.TRANSPARENT) -> ImageTexture:
	var image := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var radius := extent.y / 2.0
	for y in extent.y:
		for x in extent.x:
			var p := Vector2(x + 0.5, y + 0.5)
			var nearest := Vector2(clampf(p.x, radius, extent.x - radius), radius)
			var inside := radius - p.distance_to(nearest)
			var color := track
			# Un filo claro separa la pista del arte del bundle cuando queda sobre él.
			if edge.a > 0.0: color = track.lerp(edge, clampf(1.5 - inside, 0.0, 1.0))
			color.a *= clampf(inside + 0.5, 0.0, 1.0)
			if knob_radius > 0.0:
				var cover := clampf(knob_radius - p.distance_to(Vector2(knob_x, radius)) + 0.5, 0.0, 1.0)
				color = color.lerp(knob, cover) if color.a > 0.0 else Color(knob, cover)
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


static func build() -> Theme:
	var theme := Theme.new()
	var none := StyleBoxEmpty.new()
	for side in ["left", "right", "top", "bottom"]: none.set("content_margin_" + side, 4.0)
	var focus := ring(CYAN)

	for type: String in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", type, box(RAISED))
		theme.set_stylebox("hover", type, box(HOVER, CYAN))
		theme.set_stylebox("pressed", type, box(PRESSED, VIOLET))
		theme.set_stylebox("disabled", type, box(Color(PANEL, 0.85), Color(BORDER, 0.35)))
		theme.set_stylebox("focus", type, focus)
	for type: String in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox", "LinkButton"]:
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_hover_color", type, Color.WHITE)
		theme.set_color("font_pressed_color", type, Color.WHITE)
		theme.set_color("font_hover_pressed_color", type, Color.WHITE)
		theme.set_color("font_focus_color", type, Color.WHITE)
		theme.set_color("font_disabled_color", type, OFF)
		theme.set_color("font_outline_color", type, OUTLINE)
		theme.set_color("icon_normal_color", type, TEXT)
		theme.set_color("icon_disabled_color", type, OFF)
	for type: String in ["CheckButton", "CheckBox"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: theme.set_stylebox(state, type, none)
		theme.set_stylebox("focus", type, focus)
	var off_switch := icon(Vector2i(32, 16), Color("2b3170"), DIM, 8, 5.5, BORDER)
	var on_switch := icon(Vector2i(32, 16), Color("4a3fb0"), CYAN, 24, 5.5, VIOLET)
	for name: String in ["unchecked", "unchecked_mirrored"]: theme.set_icon(name, "CheckButton", off_switch)
	for name: String in ["checked", "checked_mirrored"]: theme.set_icon(name, "CheckButton", on_switch)
	theme.set_icon("unchecked_disabled", "CheckButton", icon(Vector2i(32, 16), Color("20244c"), OFF, 8, 5.5))
	theme.set_icon("checked_disabled", "CheckButton", icon(Vector2i(32, 16), Color("2c2a66"), OFF, 24, 5.5))
	theme.set_icon("unchecked", "CheckBox", icon(Vector2i(16, 16), Color("2b3170"), Color.TRANSPARENT, 0, 0, BORDER))
	theme.set_icon("checked", "CheckBox", icon(Vector2i(16, 16), Color("4a3fb0"), CYAN, 8, 4.5, VIOLET))
	theme.set_icon("unchecked_disabled", "CheckBox", icon(Vector2i(16, 16), Color("20244c")))
	theme.set_icon("checked_disabled", "CheckBox", icon(Vector2i(16, 16), Color("2c2a66"), OFF, 8, 4.5))

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_outline_color", "Label", OUTLINE)
	theme.set_color("font_shadow_color", "Label", Color.TRANSPARENT)
	for variation: String in ["TitleLabel", "CounterLabel", "BodyLabel", "UserLabel"]:
		theme.set_type_variation(variation, "Label")
	theme.set_type_variation("UserOption", "OptionButton")
	theme.set_type_variation("UserMenu", "PopupMenu")
	theme.set_color("font_color", "TitleLabel", Color.WHITE)
	theme.set_color("default_color", "RichTextLabel", TEXT)

	var surface := box(PANEL, BORDER, 8)
	for type: String in ["PanelContainer", "Panel", "PopupPanel", "AcceptDialog"]:
		theme.set_stylebox("panel", type, surface)
	theme.set_stylebox("panel", "TooltipPanel", box(NIGHT, CYAN, 6, 1, Vector2(8, 4)))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_stylebox("panel", "PopupMenu", box(PANEL, BORDER, 8, 1, Vector2(6, 6)))
	theme.set_stylebox("hover", "PopupMenu", box(HOVER, CYAN, 6, 1, Vector2(6, 2)))
	# Marcas de los menús: las nativas casi no se ven sobre un panel oscuro.
	for suffix: String in ["", "_disabled"]:
		var mark := OFF if suffix == "_disabled" else CYAN
		theme.set_icon("checked" + suffix, "PopupMenu", icon(Vector2i(16, 16), Color("4a3fb0"), mark, 8, 4.5))
		theme.set_icon("unchecked" + suffix, "PopupMenu", icon(Vector2i(16, 16), Color("2b3170")))
		theme.set_icon("radio_checked" + suffix, "PopupMenu", icon(Vector2i(16, 16), DIM, mark, 8, 4.5))
		theme.set_icon("radio_unchecked" + suffix, "PopupMenu", icon(Vector2i(16, 16), DIM, FIELD, 8, 6))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	theme.set_color("font_disabled_color", "PopupMenu", OFF)
	theme.set_color("font_separator_color", "PopupMenu", DIM)
	var rule := StyleBoxLine.new()
	rule.color = Color(BORDER, 0.7)
	rule.thickness = 1
	theme.set_stylebox("separator", "PopupMenu", rule)
	theme.set_stylebox("separator", "HSeparator", rule)
	var upright := rule.duplicate()
	upright.vertical = true
	theme.set_stylebox("separator", "VSeparator", upright)

	# Diálogos incrustados: el marco incluye la barra de título.
	for name: String in ["embedded_border", "embedded_unfocused_border"]:
		theme.set_stylebox(name, "Window", box(PANEL, CYAN if name == "embedded_border" else BORDER, 12, 2))
	theme.set_color("title_color", "Window", TEXT)
	theme.set_color("title_outline_modulate", "Window", OUTLINE)
	theme.set_constant("title_outline_size", "Window", 2)

	var field := box(FIELD, BORDER, 6, 1, Vector2(8, 5))
	var field_focus := box(FIELD, CYAN, 6, 2, Vector2(8, 5))
	for type: String in ["LineEdit", "TextEdit"]:
		theme.set_stylebox("normal", type, field)
		theme.set_stylebox("focus", type, field_focus)
		theme.set_stylebox("read_only", type, box(Color(FIELD, 0.8), Color(BORDER, 0.5), 6, 1, Vector2(8, 5)))
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_placeholder_color", type, OFF)
		theme.set_color("font_readonly_color", type, DIM)
		theme.set_color("font_uneditable_color", type, DIM)
		theme.set_color("caret_color", type, CYAN)
		theme.set_color("selection_color", type, Color(VIOLET, 0.45))
	theme.set_color("background_color", "TextEdit", Color.TRANSPARENT)
	theme.set_color("current_line_color", "TextEdit", Color(HOVER, 0.25))

	for type: String in ["ItemList", "Tree"]:
		theme.set_stylebox("panel", type, field)
		theme.set_stylebox("focus", type, ring(CYAN, 6))
		theme.set_stylebox("selected", type, box(PRESSED, VIOLET, 5, 1, Vector2(4, 2)))
		theme.set_stylebox("selected_focus", type, box(PRESSED, CYAN, 5, 1, Vector2(4, 2)))
		theme.set_stylebox("hovered", type, box(Color(HOVER, 0.7), Color.TRANSPARENT, 5, 0, Vector2(4, 2)))
		theme.set_stylebox("cursor", type, ring(CYAN, 5))
		theme.set_stylebox("cursor_unfocused", type, ring(BORDER, 5))
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_hovered_color", type, Color.WHITE)
		theme.set_color("font_selected_color", type, Color.WHITE)
		theme.set_color("guide_color", type, Color(BORDER, 0.3))
	theme.set_color("relationship_line_color", "Tree", Color(BORDER, 0.5))
	theme.set_color("folder_icon_color", "FileDialog", CYAN)
	theme.set_color("file_icon_color", "FileDialog", TEXT)
	theme.set_color("file_disabled_color", "FileDialog", OFF)

	var tab := box(RAISED, BORDER, 8, 1, Vector2(12, 5))
	var chosen := box(PRESSED, CYAN, 8, 1, Vector2(12, 5))
	for style: StyleBoxFlat in [tab, chosen]:
		style.corner_radius_bottom_left = 0
		style.corner_radius_bottom_right = 0
	for type: String in ["TabContainer", "TabBar"]:
		theme.set_stylebox("tab_unselected", type, tab)
		theme.set_stylebox("tab_selected", type, chosen)
		var over: StyleBoxFlat = tab.duplicate()
		over.bg_color = HOVER
		theme.set_stylebox("tab_hovered", type, over)
		var dead: StyleBoxFlat = tab.duplicate()
		dead.bg_color = Color(PANEL, 0.8)
		theme.set_stylebox("tab_disabled", type, dead)
		theme.set_stylebox("tab_focus", type, focus)
		theme.set_color("font_selected_color", type, Color.WHITE)
		theme.set_color("font_unselected_color", type, DIM)
		theme.set_color("font_hovered_color", type, Color.WHITE)
		theme.set_color("font_disabled_color", type, OFF)
	theme.set_stylebox("panel", "TabContainer", surface)
	theme.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())

	var groove := box(FIELD, BORDER, 4, 1, Vector2.ZERO)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	var filled := box(VIOLET, VIOLET, 4, 0, Vector2.ZERO)
	var lit := box(CYAN, CYAN, 4, 0, Vector2.ZERO)
	var knob := icon(Vector2i(16, 16), CYAN, Color.WHITE, 8, 3.5)
	var knob_lit := icon(Vector2i(16, 16), Color.WHITE, CYAN, 8, 3.5)
	for type: String in ["HSlider", "VSlider"]:
		theme.set_stylebox("slider", type, groove)
		theme.set_stylebox("grabber_area", type, filled)
		theme.set_stylebox("grabber_area_highlight", type, lit)
		theme.set_icon("grabber", type, knob)
		theme.set_icon("grabber_highlight", type, knob_lit)
		theme.set_icon("grabber_disabled", type, icon(Vector2i(16, 16), OFF))
	for type: String in ["HScrollBar", "VScrollBar"]:
		theme.set_stylebox("scroll", type, box(Color(FIELD, 0.6), Color.TRANSPARENT, 5, 0, Vector2(4, 4)))
		theme.set_stylebox("scroll_focus", type, box(Color(FIELD, 0.6), Color.TRANSPARENT, 5, 0, Vector2(4, 4)))
		theme.set_stylebox("grabber", type, box(BORDER, BORDER, 5, 0, Vector2.ZERO))
		theme.set_stylebox("grabber_highlight", type, box(CYAN, CYAN, 5, 0, Vector2.ZERO))
		theme.set_stylebox("grabber_pressed", type, box(VIOLET, VIOLET, 5, 0, Vector2.ZERO))
	theme.set_stylebox("background", "ProgressBar", box(FIELD, BORDER, 5, 1, Vector2.ZERO))
	theme.set_stylebox("fill", "ProgressBar", box(CYAN, CYAN, 5, 0, Vector2.ZERO))
	theme.set_color("font_color", "ProgressBar", TEXT)
	theme.set_stylebox("focus", "ScrollContainer", ring(Color(CYAN, 0.6), 6))
	keep_metrics(theme)
	# Superficies con aire propio: popovers, paneles y pestañas que antes llevaban un estilo local.
	theme.set_type_variation("SurfacePanel", "PanelContainer")
	theme.set_stylebox("panel", "SurfacePanel", box(PANEL, BORDER, 12, 1, Vector2(8, 6)))
	theme.set_type_variation("SurfaceTabs", "TabContainer")
	theme.set_stylebox("panel", "SurfaceTabs", box(PANEL, BORDER, 12, 1, Vector2(8, 6)))
	# Relleno sin borde para un panel que ya vive dentro de otra superficie.
	theme.set_type_variation("FillPanel", "Panel")
	theme.set_stylebox("panel", "FillPanel", box(PANEL, PANEL, 8, 0, Vector2.ZERO))
	return theme


# El tema cambia colores y formas, no medidas: cada estilo conserva los márgenes del tema
# nativo, para que ningún layout ya verificado se mueva.
static func keep_metrics(theme: Theme) -> void:
	var native := ThemeDB.get_default_theme()
	for type: String in theme.get_stylebox_type_list():
		for name: String in theme.get_stylebox_list(type):
			if not native.has_stylebox(name, type): continue
			var model := native.get_stylebox(name, type)
			# Un mismo estilo se comparte entre tipos con márgenes nativos distintos.
			var style: StyleBox = theme.get_stylebox(name, type).duplicate()
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				style.set_content_margin(side, model.get_margin(side))
				if style is StyleBoxFlat and model is StyleBoxFlat: style.set_expand_margin(side, model.get_expand_margin(side))
			theme.set_stylebox(name, type, style)


# fonts: rol -> Font del bundle. Sin un rol, ese tipo vuelve a la tipografía nativa.
static func set_fonts(theme: Theme, fonts: Dictionary) -> void:
	theme.default_font = fonts.get("label")
	var roles := {"TitleLabel": "title", "CounterLabel": "counter"}
	for type: String in BODY_TYPES: roles[type] = "body"
	for type: String in USER_TYPES: roles[type] = ""
	roles["Window"] = "title"
	for type: String in roles:
		var item := "title_font" if type == "Window" else "font"
		var font: Font = fonts.get(roles[type])
		# Con la fuente por defecto del bundle puesta, un tipo sin rol propio pide la nativa.
		if font == null and theme.default_font != null: font = ThemeDB.fallback_font
		if font != null: theme.set_font(item, type, font)
		elif own_font(theme, item, type): theme.clear_font(item, type)


# Theme.has_font() también responde verdadero por la fuente por defecto; aquí importa la del tipo.
static func own_font(theme: Theme, item: String, type: String) -> bool:
	return item in theme.get_font_list(type)
