extends Sprite2D

const Spanish = preload("res://common/i18n_es.gd")
const UnitsSpanish = preload("res://units/spanish.gd")
# Horizontal ink ranges in leaf coordinates: stop before the chevron, or start after the tab icon.
const CUSTOMIZER_ES_INK_X := {27296:Vector2(0,94),27299:Vector2(0,94),27665:Vector2(21,67),27661:Vector2(42,88)}

var row: Dictionary
var command: Dictionary
var fonts: RefCounted
var role: String
var box: Rect2
var layout: Control
var ink: Node2D
var runs := []
var translated_lines := []
var centered_width := 0.0
var audited_text := false
var painted_locale := ""


static func plain(content: String, html: bool) -> String:
	if not html: return content
	var tags := RegEx.create_from_string("(?is)<[^>]*>")
	var lines := RegEx.create_from_string("(?i)<br\\s*/?>|</p>\\s*<p(?:\\s[^>]*)?>")
	return tags.sub(lines.sub(content, "\n", true), "", true).xml_unescape().replace("&nbsp;", " ")


func font_for(id: Variant) -> Font:
	return fonts.call(&"font_for_id", int(id) if id != null else 0, role) if fonts != null else ThemeDB.fallback_font


func color_for(c: Variant) -> Color:
	return Color8(int(c[0]),int(c[1]),int(c[2]),int(c[3])) if c != null else Color.BLACK


func field_font() -> Font:
	if role in ["customizer","home_profile"] and command.has("text_value") and int(row.id) in [27885,27888,27898,27901,28174,28176] and fonts != null and fonts.fonts.has("body"):
		return fonts.fonts.body
	return font_for(command.get("font_id",row.font_id))


func configure(entry: Dictionary, cmd: Dictionary, bank: RefCounted, text_role: String, audited: bool) -> void:
	row = entry; command = cmd; fonts = bank; role = text_role
	audited_text = audited
	painted_locale = TranslationServer.get_locale()
	var b: Array = row.bounds
	box = Rect2(b[0], b[1], b[2]-b[0], b[3]-b[1])
	var m: Dictionary = cmd.matrix
	transform = Transform2D(Vector2(m.a,m.b),Vector2(m.c,m.d),Vector2(m.tx,m.ty)) * Transform2D(0.0,box.position)
	layout = Control.new(); layout.mouse_filter = Control.MOUSE_FILTER_IGNORE; layout.clip_contents = true
	layout.size = box.size; add_child(layout)
	if row.tag == "DefineEditText":
		var content: String = cmd.get("text_value", plain(row.initial_text if row.initial_text != null else "", row.html))
		if not cmd.has("text_value"):
			content = Spanish.SWF_FIELD_CAPTIONS.get(int(row.id),tr(content)) if audited and TranslationServer.get_locale() == "es" else tr(content)
		if content.is_empty(): return
		var f := field_font(); var size_px := float(cmd.get("font_height",row.font_height)) if row.font_height != null else 12.0
		var alignment: HorizontalAlignment = {"left":HORIZONTAL_ALIGNMENT_LEFT,"right":HORIZONTAL_ALIGNMENT_RIGHT,"center":HORIZONTAL_ALIGNMENT_CENTER,"justify":HORIZONTAL_ALIGNMENT_FILL}[row.align]
		var label := Label.new(); label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.horizontal_alignment = alignment; label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.position = Vector2(2 + row.left_margin + row.indent, 2)
		var extent := (box.size - label.position - Vector2(2 + row.right_margin,2)).max(Vector2.ONE)
		if not row.multiline: content = content.get_slice("\n",0)
		var fs := maxi(1,roundi(size_px))
		var wrap: bool = row.word_wrap and row.multiline
		if audited and not cmd.has("text_value") and int(row.id) in [27914,27915]: wrap = false
		var max_width: float = f.get_multiline_string_size(content,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		if not content.contains("\n") and (not wrap or f.get_height(fs) * 2 > extent.y) and max_width > extent.x:
			fs = maxi(1,floori(fs * extent.x / max_width))
		while fs > 1:
			var measured := f.get_multiline_string_size(content,HORIZONTAL_ALIGNMENT_LEFT,extent.x if wrap else -1,fs)
			if measured.x <= extent.x + 0.5 and measured.y <= extent.y + 0.5: break
			fs -= 1
		label.clip_text = true; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
		label.add_theme_font_override("font",f); label.add_theme_font_size_override("font_size",fs)
		label.add_theme_constant_override("line_spacing",roundi(row.leading)); label.add_theme_constant_override("outline_size",0)
		label.add_theme_color_override("font_color",color_for(row.color)); label.text = content
		# El clip exterior conserva la caja SWF. Label descarta una línea completa
		# si su métrica interna supera el alto por una fracción de píxel.
		label.size = Vector2(extent.x,maxf(extent.y, f.get_height(fs) + absf(row.leading) + 2)); layout.add_child(label); label.material = material
		# This fractional registration changes oversampling atlas on viewport refit.
		# Keep its draw commands on one font size instead of sampling stale glyph quads.
		if role=="pets" and int(row.id)==29293: label.oversampling_with_scale=CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
	else:
		var t: Array = row.text_matrix
		for run: Dictionary in row.runs:
			if not run.text.is_empty() and run.font_height != null and run.font_height > 0: runs.append(run)
		var origin := box.position
		if audited and role == "customizer" and TranslationServer.get_locale() == "es" and runs.size() == 1:
			var span: Vector2 = CUSTOMIZER_ES_INK_X.get(int(row.id),Vector2.ZERO)
			if span.y > span.x:
				centered_width = span.y - span.x
				layout.position.x = span.x - box.position.x
				layout.size.x = centered_width
				layout.size.y += runs[0].font_height * 0.25 # Allow descenders absent from the English ink box.
				origin += layout.position
		ink = Node2D.new(); layout.add_child(ink); ink.material = material
		ink.transform = Transform2D(0.0,-origin) * Transform2D(Vector2(t[0],t[1]),Vector2(t[2],t[3]),Vector2(t[4],t[5]))
		if audited and TranslationServer.get_locale() == "es":
			translated_lines = UnitsSpanish.LINES.get(int(row.id), Spanish.SWF_LINES.get(int(row.id), []))
		ink.draw.connect(draw_runs)


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or painted_locale == TranslationServer.get_locale(): return
	if command.has("text_value"): return # Dynamic values already belong to their presenter.
	refresh_locale.call_deferred()


func refresh_locale() -> void:
	if not is_inside_tree() or painted_locale == TranslationServer.get_locale(): return
	layout.free()
	runs = []; translated_lines = []; centered_width = 0.0
	configure(row,command,fonts,role,audited_text)


func draw_runs() -> void:
	if audited_text and painted_locale == "es" and UnitsSpanish.SPLIT_LINES.has(int(row.id)) and runs.size()==1:
		var run: Dictionary = runs[0]; var source := str(run.text); var start := source.find("  ")
		if start>=0 and source.length()==run.glyphs.size():
			var end := start
			while end<source.length() and source[end]==" ": end+=1
			var prefix := 0.0; var space := 0.0; var suffix := 0.0
			for i in run.glyphs.size():
				if i<start: prefix+=float(run.glyphs[i][1])
				elif i<end: space+=float(run.glyphs[i][1])
				else: suffix+=float(run.glyphs[i][1])
			var words: Array = UnitsSpanish.SPLIT_LINES[int(row.id)]; var right := run.duplicate(false)
			right.x_offset=float(run.x_offset)+prefix+space
			draw_fitted(run,words[0],prefix,HORIZONTAL_ALIGNMENT_RIGHT); draw_fitted(right,words[1],suffix); return
	if not translated_lines.is_empty():
		var lines := {}
		for run: Dictionary in runs: lines.get_or_add(run.y_offset, []).append(run)
		if lines.size() == translated_lines.size():
			var i := 0
			for y: float in lines:
				var group: Array = lines[y]; var first: Dictionary = group.front(); var last: Dictionary = group.back()
				var right: float = last.x_offset
				for g: Array in last.glyphs: right += g[1]
				draw_fitted(first, translated_lines[i], right - first.x_offset); i += 1
			return
	for r: Dictionary in runs:
		var f := font_for(r.font_id); var size_px := maxi(1,roundi(r.font_height)); var c := color_for(r.color)
		var pos := Vector2(r.x_offset,r.y_offset); var translated := tr(str(r.text))
		if translated != r.text:
			var budget := 0.0
			for glyph: Array in r.glyphs: budget += glyph[1]
			draw_fitted(r,translated,budget)
		else:
			for i in mini(r.text.length(),r.glyphs.size()):
				ink.draw_char(f,pos,r.text[i],size_px,c)
				pos.x += r.glyphs[i][1]


func draw_fitted(run: Dictionary, content: String, width: float, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := font_for(run.font_id); var fs := maxi(1,roundi(run.font_height))
	var origin := Vector2(run.x_offset,run.y_offset)
	if centered_width > 0:
		width = centered_width
		origin.x = box.position.x + layout.position.x - float(row.text_matrix[4])
		align = HORIZONTAL_ALIGNMENT_CENTER
	elif role == "outcome":
		align = HORIZONTAL_ALIGNMENT_CENTER
	while fs > 1 and width > 0 and f.get_string_size(content,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x > width: fs -= 1
	ink.draw_string(f,origin,content,align,width if align != HORIZONTAL_ALIGNMENT_LEFT else -1.0,fs,color_for(run.color))
