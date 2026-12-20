extends RefCounted

const Table = preload("res://customizer/control_table.gd")
const PlayerMessage = preload("res://common/player_message.gd")
const Labels = preload("res://customizer/control_labels.gd")
const Geometry = preload("res://customizer/panel_geometry.gd")
const Visuals = preload("res://customizer/item_visuals.gd")
const ModArt = preload("res://customizer/mod_art.gd")
const ObjectPreview = preload("res://customizer/object_preview.gd")
const ObjectAdjust = preload("res://customizer/object_adjust.gd")
const Picker = preload("res://customizer/panel_picker.gd")
const Thumbnails = preload("res://customizer/preset_thumbnails.gd")
const Counters = preload("res://customizer/panel_counters.gd")
const InlineField = preload("res://common/inline_field.gd")
const MAIN_TEXT := ["namex.textx","birthdayx.textx","agex.textx","profilex.textx","creatorx.textx"]
const Bundle = Geometry.Bundle
const PRIMARY := [2, 6, 11, 39, 77, 108]
const PRIMARY_TITLES := ["Presets", "Body", "Head", "Clothes", "Other", "Profile"]
const Entities = preload("res://common/editor_entities.gd")
const ENTITIES := Entities.META

enum { KEY, TITLE, ACTION, OWNER, PRESS, APPLY, GATE }

var editor: Variant
var host: Control
var layer: Control
var picker := Picker.new()
var thumbs: Thumbnails
var tree := {}
var section := 0
var active := -1
var choices := {35:1, 73:1, 82:"frontal", 94:"editar", 100:"editar"}
var last_tab := {11:11, 39:39, 77:77}
var pose_page := 1
var last_pose := -1
var last_expression := -1
var expression_page := 1
var preset_family := 1
var preset_page := 1
var preset_mask := "full"
var color_policy := 1
var selected_pet := 1
var selected_object := 1
var copy_source := 0
var object_cursor := 31
var object_step := 0
var pet_chat := false
var preview_banks := {}
var visuals := Visuals.new()
var actor_layout: Variant
var previous_bundle: Variant
var object_defaults := {}
var record_boxes := {}
var random_scope := [1, 1, 1]
var authored_text := false
var counters := Counters.new()


static func entry(frame: int) -> int:
	for start: int in Table.SECTIONS:
		if frame >= start and frame <= Table.SECTIONS[start][0]: return start
	return 0


func bind(screen: Control, surface: Control, frame: int) -> void:
	var next := entry(frame)
	var changed: bool = screen != editor or surface != host or section != next or active != int(screen.get("active"))
	if changed: picker.close()
	if is_instance_valid(layer):
		layer.get_parent().remove_child(layer)
		layer.queue_free()
		layer = null
	if is_instance_valid(host) and host != surface and host.tree_exiting.is_connected(picker.close): host.tree_exiting.disconnect(picker.close)
	editor = screen
	host = surface
	if not host.tree_exiting.is_connected(picker.close): host.tree_exiting.connect(picker.close)
	if previous_bundle != editor.bundle:
		clear_thumbnails()
		object_defaults.clear()
		record_boxes.clear()
		preview_banks.clear()
		visuals.cache.clear()
		actor_layout = null
		previous_bundle = editor.bundle
	tree = editor.bundle.ui_tree("customizer") if editor.bundle != null else {}
	authored_text = editor.bundle is Bundle and editor.bundle.texts != null and tree.get("leaves",[]).any(func(id): return editor.bundle.texts.entries.has(id))
	section = next
	active = editor.active
	if thumbs and section != 2: thumbs.cancel_page()
	if section == 0 or tree.is_empty() or frame > tree.frames.get(28001, 0): return
	if section == 6 and (changed or last_pose != int(value(16))):
		last_pose = int(value(16))
		pose_page = clampi(ceili(float(last_pose) / 12), 1, 50)
	if section == 26 and (changed or last_expression != int(value(203))):
		last_expression = int(value(203))
		expression_page = clampi(ceili(float(last_expression) / 20), 1, 2)
	if changed:
		if section in [94, 100]:
			choices[section] = "editar"
			copy_source = 0
			if section == 100: object_cursor = 31
		if section == 97: pet_chat = false
	if section in range(11, 39): last_tab[11] = 31 if section == 35 else section
	if section in range(39, 77): last_tab[39] = 69 if section == 73 else section
	if section in range(77, 108): last_tab[77] = {97:94, 103:100}.get(section, section)
	layer = Control.new()
	layer.name = "Controles28001"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(layer)
	if section == 2 and editor.bundle is Bundle and editor.bundle.preset_compositor:
		if not thumbs:
			thumbs = Thumbnails.new(); host.add_child(thumbs)
		host.move_child(thumbs,layer.get_index())
		thumbs.configure(editor.bundle,tree,frame,preset_family,preset_page)
	if section != 1:
		mount(1, 1)
		if InlineField.IOS.enabled and layer.get_child_count() == 0:
			var bounds: Rect2 = host.get_transform().affine_inverse() * Rect2(10,10,180,44)
			preload("res://common/safe_area.gd").action(layer, "Back to Home", editor.panel_go.bind(1), bounds)
		primary_buttons(Bundle.placements(tree, 28001, section))
	var family := 11 if section in range(11, 39) else (39 if section in range(39, 77) else (77 if section in range(77, 108) else 0))
	if family and section != family:
		for n in Table.RECORDS[family].size():
			if Table.RECORDS[family][n][2][0][ACTION] == "navegación": mount(family, n + 1)
	for n in Table.RECORDS[section].size(): mount(section, n + 1)
	if section in [35,73,77] and original_plane() and editor.session and editor.session.has_method("set_adjustments"):
		mount_piece_adjust()
	order_overlays()
	if section == 103 and editor.bundle is Bundle and not Visuals.locate(tree,103,"objectbox").is_empty(): ObjectAdjust.mount(self)
	if section == 6:
		mount_poses()
		body_headings()


func refresh() -> void:
	if "controls_dirty" in editor: editor.controls_dirty = true
	if editor.has_method("panel_redraw"): editor.panel_redraw()
	else: bind(editor, host, section)


func clear_thumbnails() -> void:
	if is_instance_valid(thumbs): thumbs.free()
	thumbs = null


func release() -> void:
	clear_thumbnails()
	picker.close()
	if is_instance_valid(layer):
		layer.hide()
		layer.queue_free()
	layer = null
	if is_instance_valid(host) and host.tree_exiting.is_connected(picker.close): host.tree_exiting.disconnect(picker.close)
	host = null
	editor = null
	previous_bundle = null
	object_defaults.clear()
	actor_layout = null
	tree = {}
	record_boxes.clear()
	preview_banks.clear()
	visuals.cache.clear()


func value(index: int) -> Variant:
	if index < 0 or index >= editor.catalog.size(): return 0
	return editor.values.get(editor.catalog[index].name, 0)


func limits(index: int) -> Vector2i:
	if index < 0: return Vector2i(1,Bundle.field_max(index,tree.frames.get(bank(index),0)))
	var field: Dictionary = editor.catalog[index]
	var low := 1 if field.min == null else int(field.min)
	var high := int(field.max) if field.max != null else 0
	if field.max == null:
		if index == 13: high = mini(14, tree.frames.get(25831, 14))
		elif index == 10: high = mini(270, tree.frames.get(bank(index), 270))
		else: high = tree.frames.get(bank(index), 0)
	return Vector2i(low, Bundle.field_max(index,high))


func bank(index: int) -> int:
	if not preview_banks.has(index):
		for g in range(1,Visuals.PIECES.size()):
			if Visuals.PIECES[g][1] != index: continue
			var member := Geometry.named(tree,Visuals.BANK,Visuals.family(g,false),"itemx")
			if not member.is_empty():
				preview_banks[index] = int(member.symbolId)
				return preview_banks[index]
		if Table.SELECTORS.has(index) and actor_layout == null: actor_layout = Geometry.selector_layout(editor.bundle)
		preview_banks[index] = Geometry.preview_bank(editor.bundle, tree, index, actor_layout if actor_layout != null else {})
	return preview_banks[index]


func branch(frame: int, record: Array) -> Array:
	if record[2].size() == 1: return record[2][0]
	for variant: Array in record[2]:
		if variant[KEY] == str(choices.get(frame, "")): return variant
	return []


func allowed(gate: Variant) -> bool:
	if gate is String: return choices[section] == gate
	return gate.is_empty() or gate.any(func(i): return int(value(i)) > 0)


func target(rect: Rect2, key: String, caption: String, detail: String, callback: Callable) -> Button:
	var b := Button.new()
	b.name = key.replace(".", "_")
	Visuals.Clips.hitbox(b)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.accessibility_name = detail
	b.position = rect.position
	b.size = rect.size
	b.text = "" if authored_text else caption
	b.add_theme_font_size_override("font_size", clampi(int(rect.size.y * 0.38), 9, 13))
	# El color del contorno es el del tema global (oscuro); aquí sólo se fija su grosor.
	b.add_theme_constant_override("outline_size", 4)
	# El tamaño mínimo del texto/tema no debe ensanchar el blanco del bundle.
	b.pressed.connect(callback)
	layer.add_child(b)
	return b


func legend(rect: Rect2, text: String, font_size := 12) -> void:
	if authored_text or not rect.has_area(): return
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_color", Color("f5f3ff"))
	l.text = text
	l.position = rect.position
	l.size = rect.size
	layer.add_child(l)


func footer(r: Rect2, text: String, size := 11) -> void:
	legend(Rect2(r.position.x,r.end.y-18,r.size.x,14),text,size)


func row_box(n: int) -> Rect2:
	return record_box(section,n)


func record_box(frame: int, n: int) -> Rect2:
	var key := Vector3i(section,frame,n)
	if not record_boxes.has(key): record_boxes[key] = Geometry.rect(editor.bundle, tree, section, Table.RECORDS[frame][n-1])
	return record_boxes[key]


func body_headings() -> void:
	# Cada título usa la franja libre que precede al par de receptores reales.
	for group in [[3,4,"Icon",13], [1,1,"Skin",-1], [5,6,"Body",15], [9,10,"Head",78],
			[13,14,"Facing",79], [19,20,"Rotation",17], [21,21,"Mirror",18],
			[15,16,"Near hand",82], [17,18,"Far hand",83], [22,23,"Shadow",19]]:
		var a := row_box(group[0])
		var b := row_box(group[1])
		if not a.has_area() or not b.has_area(): continue
		var r := a.merge(b)
		var text: String = tr(group[2])
		if group[3] != -1 and group[0] not in [5,9]: text += " · " + str(value(group[3]))
		var y := r.position.y - 21 if group[0] < 13 else r.position.y
		legend(Rect2(r.position.x,y,r.size.x,20),text,10 if group[0] >= 13 else 11)
	for group in [[5,6,"Height",15], [7,8,"Width",14], [9,10,"Height",78], [11,12,"Width",77]]:
		var a := row_box(group[0])
		var b := row_box(group[1])
		if a.has_area() and b.has_area():
			legend(a.merge(b), "%s · %s" % [tr(group[2]),value(group[3])],10)


func primary_buttons(placements: Array, xf := Transform2D.IDENTITY, nested := false) -> bool:
	var destinations := []
	for p: Dictionary in placements:
		if p.instanceName in ["presetsbt", "bodybt", "headbt", "clothesbt", "mountsbt", "profilebt"]: destinations.append(p)
	if destinations.size() == PRIMARY.size():
		destinations.sort_custom(func(a, b): return a.matrix.tx < b.matrix.tx)
		var boxes := []
		for i in destinations.size():
			var rect: Rect2 = xf * editor.bundle.hit_rect(tree, destinations[i])
			if not rect.has_area() or destinations[i].get("visible") == false: return false
			if nested and host.is_inside_tree() and not host.get_viewport_rect().has_point(host.get_global_transform_with_canvas() * rect.get_center()): return false
			boxes.append(rect)
		for i in boxes.size():
			target(boxes[i], "Categoria%d" % i, "", PRIMARY_TITLES[i], primary.bind(PRIMARY[i]))
			footer(boxes[i], PRIMARY_TITLES[i])
		return true
	elif not nested and section == 2:
		# Cabecera y capa superpuesta repiten los seis botones. Escoger sólo el
		# primer juego visible, recorriendo la lista de delante a atrás.
		for i in range(placements.size()-1,-1,-1):
			var p: Dictionary = placements[i]
			if p.get("visible") == false: continue
			var children := Bundle.placements(tree, int(p.symbolId))
			if children.any(func(q): return q.instanceName == "headbt") and primary_buttons(children, Bundle.placement_matrix(p), true): return true
	return false


func primary(frame: int) -> void:
	editor.panel_go(last_tab.get(frame, frame))


func order_overlays() -> void:
	var upper := []
	var behind := []
	for b in layer.get_children():
		if not b is Button or not b.has_meta("registro"): continue
		var key: Vector2i = b.get_meta("registro")
		if key.x != section: continue
		if section == 97 and pet_chat:
			if key.y in range(3,15): upper.append(b)
			elif key.y > 14: behind.append(b)
		elif section in [94,100] and cursor_slot(section):
			if key.y == 2: upper.append(b)
			elif key.y == cursor_slot(section) + 2: behind.append(b)
	for front: Button in upper:
		layer.move_child(front,-1)
		for base: Button in behind:
			if front.get_rect().has_point(base.get_rect().get_center()):
				base.hide()
				base.set_meta("cubierto_por",front.get_meta("registro"))



func cursor_slot(frame: int) -> int:
	if frame == 100: return 0 if object_cursor == 31 else object_cursor
	return copy_source


func mount(frame: int, n: int) -> void:
	var record: Array = Table.RECORDS[frame][n - 1]
	var row := branch(frame, record)
	if row.is_empty(): return
	if frame == 97 and n >= 3 and n <= 14 and not pet_chat: return
	if frame in [94, 100] and n == 2 and not cursor_slot(frame): return
	var r := record_box(frame,n)
	if not r.has_area(): return
	if frame == 108 and n >= 8:
		var field := field_box(n-8)
		if field.has_area(): r = r.merge(field)
	if frame in [94, 100] and n == 2:
		# El indicador es un cursor animado: en el bundle está registrado en la primera casilla.
		var a := record_box(frame,3)
		var b := record_box(frame,cursor_slot(frame)+2)
		r.position += b.get_center() - a.get_center()
	var indices: Array = row[APPLY] if not row[APPLY].is_empty() else row[PRESS]
	var label := Labels.title(row[TITLE], indices)
	var caption := label
	var detail := label
	var current: Variant = value(indices[0]) if not indices.is_empty() else null
	if str(row[ACTION]).begins_with("paso "):
		if current == null: current = entity().get(property(row))
		var direction := sign_for(row, record[0])
		caption = ""
		detail = "%s: %s. %s" % [label, current, tr("Previous") if direction < 0 else tr("Next")]
		if section != 6 and direction < 0 and not Table.SELECTORS.has(indices.front() if not indices.is_empty() else -1):
			footer(r, str(current), 10)
		if frame == 97 and n in range(3,11):
			caption = ("− " if direction < 0 else "+ ") + str(current)
			if n % 2 == 1:
				var pair := r.merge(row_box(n+1))
				legend(Rect2(pair.position.x,pair.position.y-17,pair.size.x,16),label,10)
	elif str(row[ACTION]).begins_with("muestra "):
		caption = ""
		if current == null: current = entity().get(property(row), "")
	elif frame == 1 and n == 1:
		caption = ""
		detail = tr("Close and go back to Home")
	elif row[ACTION] == "navegación" and (frame == 1 or frame in [11,39,77]):
		caption = ""
		footer(r, label)
	elif frame == 26 and n <= 20:
		caption = ""
		footer(r,str((expression_page - 1) * 20 + n),10)
	elif frame == 26: caption = "%s %d/2" % ["‹" if n == 21 else "›", expression_page]
	elif frame == 2 and n <= 13:
		if n == 1:
			caption = tr("Family %d") % preset_family
			if editor.bundle is Bundle and not editor.bundle.preset_clubs.is_empty():
				caption = editor.bundle.preset_clubs[preset_family-1].get("name",caption)
				detail = caption
		elif n <= 3: caption = "%s %d" % ["›" if n == 2 else "‹", preset_page]
		elif preset_family == 1 and preset_page == 1 and n == 4: caption = tr("Random")
		else:
			var number := (preset_page - 1) * 10 + n - 3
			var data := preset_entry(number)
			caption = data.code.get_slice("|",0) if data.has("code") else str(number)
			detail = caption
	elif frame == 2 and n == 17: caption = [tr("With colors"), tr("Without colors"), tr("Colors only")][color_policy - 1]
	elif frame == 2 and n in [14,15,16]:
		if preset_mask == ["full", "clothes", "hair"][n-14]: caption = "✓ " + label
	elif frame == 108 and n >= 8: caption = "%s\n%s" % [label, str(current).get_slice("\n", 0)]
	elif row[ACTION] == "alternar":
		if current == null: current = entity().get(property(row), 1)
		caption = "%s · %s" % [label, tr("Yes") if current == 1 else tr("No")]
	elif row[ACTION] == "equipar o retirar": caption = "★" if int(current) == n - 22 else "☆"
	elif frame in [94,100] and n >= 3: caption = str(n - 2)
	elif frame in [94,100] and n == 1: caption = tr("Cancel copy") if choices[frame] == "copiar" else tr("Copy")
	elif frame == 97 and n == 1: caption = str(entity().get("nombre", tr("Name")))
	elif frame == 82 and n in [1,2] and choices[82] == ("frontal" if n == 1 else "posterior"): caption = "✓ " + label
	elif row[ACTION] == "reset colectivo": caption = tr("Reset all")
	elif row[ACTION] == "reset individual": caption = tr("Reset")
	elif str(row[ACTION]).begins_with("galería") and frame not in [97,103,82]:
		caption = ""
		legend(Rect2(r.get_center().x-r.size.x*0.98,r.position.y-21,r.size.x*1.96,20),"%s · %s" % [label,current],12)
	elif row[ACTION] == "ciclar orden" or row[ACTION] == "elegir" or str(row[ACTION]).begins_with("galería"):
		if current == null: current = entity().get("modelo", 1)
		caption = "%s\n%s" % [label, current]
	var b := target(r, record[0], caption, detail, press.bind(frame, n))
	if frame == 2 and (n == 1 or n in range(4,14)) and not preset_entry(1).is_empty(): b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if not caption.is_empty() and caption != detail and (" " in caption or current != null): b.accessibility_description = caption
	b.set_meta("registro", Vector2i(frame, n))
	b.disabled = not allowed(row[GATE]) or editor.session == null
	b.accessibility_description = "" if allowed(row[GATE]) else tr("Needs an equipped piece or edit mode.")
	if not original_plane() and str(row[ACTION]).begins_with("muestra ") and Visuals.rgb(current) != null:
		var at := Visuals.locate(tree,section,Visuals.chip_path(row[ACTION],int(indices[0]) if not indices.is_empty() else -1))
		var box := r.grow(-4)
		if not at.is_empty():
			var ink := Rect2()
			for leaf: Dictionary in Bundle.placements(tree,at.id):
				var local: Rect2 = editor.bundle.hit_rect(tree,leaf)
				if local.has_area(): ink = ink.merge(local) if ink.has_area() else local
			if ink.has_area(): box = at.xf * ink
		# The authored gloss is translucent black over the ink. Keep its surround,
		# but show the stored RGB (not the shaded composite) inside the visual box.
		if box.has_area():
			var chip := Panel.new()
			var style := StyleBoxFlat.new()
			style.bg_color = Visuals.rgb(current)
			style.set_border_width_all(1)
			style.border_color = Color("353c53") if style.bg_color.get_luminance() > 0.4 else Color("a1acbe")
			chip.add_theme_stylebox_override("panel",style)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.position = box.position-r.position
			chip.size = box.size
			b.add_child(chip)
	if b.disabled and not authored_text:
		var veil := ColorRect.new()
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.color = Color(0.03,0.04,0.08,0.64)
		b.add_child(veil)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var unavailable := Label.new()
		unavailable.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unavailable.text = "—"
		unavailable.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		unavailable.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		veil.add_child(unavailable)
		unavailable.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func press(frame: int, n: int) -> void:
	var rec: Array = Table.RECORDS[frame][n - 1]
	var row := branch(frame, rec)
	if row.is_empty() or not allowed(row[GATE]) or editor.session == null: return
	var action: String = row[ACTION]
	if frame == 16 and not row[PRESS].is_empty():
		if not write(row[PRESS], 1): return
	if action.begins_with("paso "): step(row, rec[0]); return
	if action.begins_with("galería "): gallery(row); return
	if action.begins_with("muestra "):
		if row[OWNER] == "personaje": editor.panel_palette(row[APPLY])
		else: entity_palette(row)
		return
	if action.begins_with("elegir objetivo"):
		var go := 35 if frame == 31 else 73
		choices[go] = n - 1
		editor.panel_go(go)
		return
	match action:
		"sanear y serializar": editor.open_editor(editor.Navigation.HOME)
		"navegación":
			if frame == 2: preset_nav(n)
			elif frame == 26:
				expression_page = 3 - expression_page
				refresh()
			else:
				var dest := str(row[TITLE]).split(" → ")[-1].to_int()
				if frame == 1 and dest in [11, 39]: primary(dest)
				else: editor.panel_go(dest)
		"elegir rama":
			choices[82] = "frontal" if n == 1 else "posterior"
			refresh()
		"reset colectivo", "reset individual":
			var edits := {}
			for start in range(0,row[PRESS].size(),5):
				var fields := ordered_adjust_fields(row[PRESS].slice(start,start+5))
				for i in fields.size(): edits[fields[i]] = 1 if i in [2,3] or fields[i] == 213 else 0
			assign(edits)
		"página × casilla": write(row[APPLY], n + 20 * (expression_page - 1))
		"alternar":
			if row[OWNER] != "personaje": set_entity(property(row), 2 if entity().get(property(row), 1) == 1 else 1)
			else: write(row[PRESS], 2 if value(row[PRESS][0]) == 1 else 1)
		"ciclar orden": write(row[PRESS], next_value(int(value(20)), 1, Vector2i(1,3)))
		"override de mapa":
			if editor.has_method("panel_map"): editor.panel_map(n - 13)
			else: editor.panel_feedback(tr("This layout has no temporary piece view."))
		"configurar copia":
			if frame == 2:
				if n == 17:
					color_policy = color_policy % 3 + 1
					if color_policy == 3: preset_mask = "colors"
					elif color_policy == 1: preset_mask = "full"
				else: preset_mask = ["full", "clothes", "hair"][n - 14]
			else:
				choices[frame] = "copiar" if n == 1 and choices[frame] == "editar" else "editar"
				if frame != 100: copy_source = 0
				elif choices[frame] == "editar": object_cursor = 21
			refresh()
		"equipar y abrir 97":
			if write([102], n - 2):
				selected_pet = n - 2
				editor.panel_go(97)
		"abrir 103":
			selected_object = n - 2
			editor.panel_go(103)
		"equipar o retirar":
			write([102], 0 if value(102) == n - 22 else n - 22)
		"elegir origen/destino": copy_entity(frame, n - 2)
		"mostrar/ocultar":
			pet_chat = not pet_chat
			refresh()
		"confirmar texto":
			if frame == 97:
				if (not editor.has_method("panel_page") or not editor.panel_page("pet")) and not missing_surface():
					picker.text_input(host, tr("Pet name"), entity().get("nombre", ""), set_entity_text)
			else: edit_text(row[APPLY][0])
		"elegir": gallery(row)
		"abrir cinco entradas":
			if not editor.has_method("panel_page") or not editor.panel_page("details"): profile(false)
		"abrir vista":
			if editor.has_method("panel_profile"): editor.panel_profile()
			else: profile(true)
		"lote P al aceptar", "lectura de ficha":
			if not editor.has_method("panel_page") or not editor.panel_page("import" if n == 1 else "export"): editor.panel_advanced(-1, true)
		"lote P; ver máscaras": preset(n - 3)


func write(indices: Array, v: Variant) -> bool:
	if not editor.panel_write(indices, v): return false
	refresh()
	return true


func assign(edits: Dictionary) -> bool:
	if editor.has_method("panel_assign"):
		if not editor.panel_assign(edits): return false
		refresh()
		return true
	var groups := {}
	for idx in edits: groups.get_or_add(edits[idx], []).append(idx)
	for v in groups:
		if not write(groups[v], v): return false
	return true


static func next_value(before: int, delta: int, domain: Vector2i) -> int:
	var result := before + delta
	if result > domain.y: return domain.x
	if result < domain.x: return domain.y
	return result


static func sign_for(row: Array, receiver: String) -> int:
	if receiver.begins_with("adjdown"): return 1
	if receiver.begins_with("adjup"): return -1
	if row[ACTION] in ["paso H163", "paso H67"]: return 1
	return -1 if str(row[TITLE]).ends_with("sentido 1") else 1


func step(row: Array, receiver: String) -> void:
	var delta := sign_for(row, receiver)
	if row[OWNER] != "personaje": entity_step(row, delta); return
	var indices: Array = row[APPLY]
	var idx: int = indices[0]
	var domain := limits(idx)
	if original_plane() and editor.session.has_method("set_adjustments") and section in [35,73,77]:
		var axes := adjust_fields().slice(0,4) if section != 77 else [84,85,88,271,272,273,274,275,276]
		if idx in axes:
			var scale_axis: bool = idx in (axes.slice(2) if section != 77 else [84,85,88]); var changes := {}
			var cur: Dictionary = editor.session.get_adjustment(active,idx)
			if not cur.ok: editor.panel_feedback(PlayerMessage.problem(str(cur.error),"Could not update this character.")); return
			var n := clampi(cur.value.x+delta,-17 if scale_axis else -900,40 if scale_axis else 900)
			for f: int in indices:
				var other: Dictionary = editor.session.get_adjustment(active,f)
				if not other.ok: editor.panel_feedback(PlayerMessage.problem(str(other.error),"Could not update this character.")); return
				changes[f] = Vector2i(-n if f!=idx and not scale_axis and idx==axes[0] else n,other.value.y)
			apply_piece_adjust(changes); return
	if domain.y < domain.x:
		editor.panel_feedback(tr("This piece is unavailable."))
		return
	if domain.y in [180,357]: delta *= 3
	var v := next_value(int(value(idx)), delta, domain)
	if section == 35 and indices.size() == 2 and (" · X · " in str(row[TITLE]) or " · giro · " in str(row[TITLE])):
		var mirror := -v
		if domain == Vector2i(-177,180) and mirror == -180: mirror = 180
		assign({idx:v, indices[1]:mirror})
	else: write(indices, v)


func original_plane() -> bool:
	return editor.bundle is Bundle and editor.bundle.source_hash == Bundle.FontBank.SOURCE


func missing_surface() -> bool:
	if not original_plane(): return false
	editor.panel_feedback(tr("No catalog is available for this piece."))
	return true


func gallery(row: Array) -> void:
	var ids: Array = row[APPLY]
	var idx: int = ids[0] if not ids.is_empty() else (-1 if section == 97 else -2)
	var symbol := bank(idx)
	var count := limits(idx).y
	var entity_slot := selected_pet if idx == -1 else selected_object
	if count < 1:
		editor.panel_feedback(tr("No catalog is available for this piece.")); return
	var removable: bool = str(row[ACTION]).begins_with("galería") and row[ACTION] not in ["galería G26","galería G32","galería G33","galería G53","galería G54"]
	var title := Labels.title(row[TITLE], ids)
	var current := int(value(idx)) if idx >= 0 else int(entity(entity_slot).modelo)
	var group := str(row[ACTION]).get_slice(" ",1).trim_prefix("G").to_int()
	var select := func(n):
		if idx >= 0: return write(ids, n)
		set_entity("modelo",n,entity_slot)
		return true
	var art := Callable()
	if group > 0 and group < Visuals.PIECES.size() and editor.bundle is Bundle:
		var colors := Visuals.colors_for(group,value,false)
		var ink := ModArt.entity_ink(entity(entity_slot)) if idx < 0 else ModArt.ink(colors,value(96)==1)
		if picker.registered(host,editor.bundle,section,"opencustom",2,title,count,current,removable,select,group,colors,ink):
			if group == 54: object_modal()
			return
		art = func(cell, n):
			if Bundle.mod_entry(idx,n).is_empty(): visuals.thumbnail(editor.bundle,tree,cell,group,n,colors)
			else: ModArt.thumbnail(cell,ModArt.compose(editor.bundle,"ui",tree,idx,n,ink,true))
	elif idx in [10,11,12]:
		if editor.bundle is Bundle and picker.registered(host,editor.bundle,section,"avataropen",{10:2,12:3,11:4}[idx],title,count,current,false,select): return
		art = func(cell, n): Geometry.thumbnail(editor.bundle,tree,cell,symbol,n)
	if not missing_surface(): picker.gallery(host,title,count,current,removable,select,art,18 if idx == 10 else (24 if idx == 12 else 20))


func field_box(idx: int) -> Rect2:
	if not authored_text: return Rect2()
	var leaf := Visuals.locate(tree,section,MAIN_TEXT[idx])
	return editor.bundle.edit_box(leaf.id,leaf.xf) if not leaf.is_empty() else Rect2()


func edit_text(idx: int) -> void:
	if idx < MAIN_TEXT.size():
		var box := field_box(idx)
		if box.has_area():
			var at := Visuals.locate(tree,section,MAIN_TEXT[idx])
			var painted := InlineField.presented(editor.skin.views[host],at)
			InlineField.begin_leaf(layer,box,str(value(idx)),idx == 3,painted,func(ok: bool, text: String):
				return not ok or commit_text(idx,text),editor.capture_slot_draft.bind(active,idx))
			return
	if not missing_surface(): picker.text_input(host, tr(Labels.PROFILE[idx]), str(value(idx)), func(text): return commit_text(idx,text))


func commit_text(idx: int, text: String) -> bool:
	if not editor.commit_profile_text(idx,text): return false
	refresh()
	return true


func profile(read_only: bool) -> void:
	if missing_surface(): return
	picker.open(host, tr("Character profile") if read_only else tr("More details"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker.box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in (range(13) if read_only else range(5, 10)):
		var title := "%s: %s" % [tr(Labels.PROFILE[i]), value(i)]
		if read_only: picker.label(title, list)
		else: picker.button(list, title, edit_text.bind(i))
	picker.button(picker.box, "Close", picker.close)


func mount_poses() -> void:
	var holder := Geometry.named(tree, 28001, 6, "posesx")
	if holder.is_empty() or int(holder.symbolId) != 26707: return
	var pose_family := Counters.pose_family(pose_page) + 1
	var xf := Bundle.placement_matrix(holder)
	for p: Dictionary in Bundle.placements(tree, 26707):
		if p.get("visible") == false or p.instanceName == null: continue
		var key := str(p.instanceName)
		var pose := 0
		var title := ""
		var caption := ""
		if key.begins_with("posebt"):
			var slot := key.trim_prefix("posebt").to_int()
			if slot not in range(1,13): continue
			pose = slot + 12 * (pose_page - 1)
			title = "Pose %d" % pose
			caption = str(pose)
		elif key in ["leftposebt", "rightposebt"]:
			title = tr("Family %d of 14: %s") % [pose_family, tr("previous") if key == "leftposebt" else tr("next")]
			caption = "%s %d" % ["‹" if key == "leftposebt" else "›", pose_family]
		elif key in ["leftpagebt", "rightpagebt"]:
			title = tr("Page %d of 50: %s") % [pose_page, tr("previous") if key == "leftpagebt" else tr("next")]
			caption = "%s %d" % ["‹" if key == "leftpagebt" else "›", pose_page]
		else: continue
		var r: Rect2 = xf * editor.bundle.hit_rect(tree, p)
		if not r.has_area(): continue
		target(r, key, "", title, pose_action.bind(key, pose))
		if pose: footer(r, caption, 10)
		elif key.begins_with("left"):
			var right := Geometry.named(tree,26707,1,key.replace("left","right"))
			if not right.is_empty():
				var other: Rect2 = xf * editor.bundle.hit_rect(tree,right)
				legend(Rect2(r.end.x,r.position.y,other.position.x-r.end.x,r.size.y),
					tr("Family %d") % pose_family if key == "leftposebt" else "%d / 50" % pose_page)


func pose_action(key: String, pose: int) -> void:
	if pose:
		write([16], pose)
		return
	var delta := -1 if key.begins_with("left") else 1
	if key.ends_with("pagebt"): pose_page = wrapi(pose_page + delta, 1, 51)
	else:
		pose_page = Counters.POSE_STARTS[posmod(Counters.pose_family(pose_page) + delta,Counters.POSE_STARTS.size())]
	refresh()


func adjust_fields() -> Array:
	return ordered_adjust_fields(branch(section,Table.RECORDS[section][0])[PRESS])


static func ordered_adjust_fields(fields: Array) -> Array:
	# Cape and tail reset rows list scale, angle, position rather than display order.
	return [fields[3],fields[4],fields[0],fields[1],fields[2]] if fields[0] in [192,195] else fields


func adjust_button(key: String, box: Rect2, text: String, on: bool, action: Callable) -> void:
	var button := target(box,key,"",text,action)
	button.text = ""
	var font: Font = editor.bundle.fonts.fonts.get("label") if editor.bundle.fonts else null
	if not font: font = ThemeDB.fallback_font
	var bounds := Rect2(Vector2.ZERO,box.size)
	button.draw.connect(func():
		button.draw_rect(bounds,Color("38566b") if on else Color("23283e"))
		button.draw_rect(bounds.grow(-1),Color("9ef2eb") if on else Color("8894b7"),false,1.5)
		button.draw_string(font,Vector2(0,box.size.y/2+5),text,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,14,Color.WHITE))
	button.toggle_mode = true; button.set_pressed_no_signal(on)


func mount_piece_adjust() -> void:
	var groups := [[84,84],[85,85],[88,88]] if section == 77 else [[adjust_fields()[2],adjust_fields()[3]]]
	for i in groups.size():
		for axis in 2:
			var idx: int = groups[i][axis]; var bit := 1 << axis
			var a: Dictionary = editor.session.get_adjustment(active,idx)
			if not a.ok: editor.panel_feedback(PlayerMessage.problem(str(a.error),"Could not update this character.")); return
			var v: Vector2i = a.value
			var box := Rect2(-235+axis*76,222,72,27) if section != 77 else Rect2(-395+axis*69,22+i*106,67,21)
			adjust_button("Flip"+("X" if axis==0 else "Y")+(str(i+1) if section==77 else ""),box,tr("Flip X" if axis==0 else "Flip Y"),bool(v.y & bit),apply_piece_adjust.bind({idx:Vector2i(v.x,v.y^bit)}))
		if section == 77:
			var idx: int = groups[i][0]; var pos := 271+2*i
			adjust_button("ResetProp%d"%(i+1),Rect2(-257,22+i*106,48,21),tr("Reset"),false,assign.bind({idx:1,pos:0,(pos+1):0,([86,87,89][i]):0}))


func apply_piece_adjust(edits: Dictionary) -> void:
	var prior := {}
	for index: int in edits:
		var prev: Dictionary = editor.session.get_adjustment(active,index)
		if not prev.ok: editor.panel_feedback(PlayerMessage.problem(str(prev.error),"Could not update this character.")); return
		prior[index] = prev.value
	var reply: Dictionary = editor.session.set_adjustments(active,edits)
	if not reply.ok: editor.panel_feedback(PlayerMessage.problem(str(reply.error),"Could not update this character.")); return
	var fields: Dictionary = editor.session.get_all_fields(active)
	if not fields.ok: editor.panel_feedback(PlayerMessage.problem(str(fields.error),"Could not update this character.")); return
	editor.values = fields.fields
	editor.undo_fields.clear(); editor.undo_preset_code = ""; editor.undo_adjust = prior
	editor.render_layers(); editor.export_code(); editor.mark_slots_dirty(); refresh()


func clip_overrides(screen: Control, frame: int) -> Array:
	var t: Dictionary = screen.get("bundle").ui_tree("customizer")
	var start := entry(frame)
	if t.is_empty() or start == 0: return []
	var data: Dictionary = screen.get("values")
	var edits := {}
	match start:
		2:
			edits["selectpresetx"] = ["full", "clothes", "hair", "colors"].find(preset_mask) + 1
			edits["copycol"] = color_policy
			edits["presetbts.clubx"] = preset_family
			edits["allpresets"] = (preset_family-1)*10 + preset_page
		6:
			var pose := int(data.get("poseId", 1))
			var page := pose_page if start == section and active == screen.get("active") else clampi(ceili(float(pose)/12), 1, 50)
			edits = {"posesx.poseall":page, "posesx.selectx":posmod(pose-1,12)+1 if ceili(float(pose)/12) == page else 13,
				"charicon":data.get("iconId", 1)}
		26:
			var exp_id := int(data.get("expressionPresetId", 1))
			var page := expression_page if start == section and active == screen.get("active") else clampi(ceili(float(exp_id)/20),1,2)
			edits = {"facepre":page, "faceselectx":posmod(exp_id-1,20)+1}
		31,69:
			for i in range(1,13):
				var row: Array = Table.RECORDS[start][i][2][0]
				edits[("adjitemx" if start == 31 else "adjitemxx")+str(i)] = 1 if allowed(row[GATE]) else 2
		35,73:
			var suffix := "" if start == 35 else "2"
			var ids := adjust_fields()
			edits["xscaleshow"+suffix] = value(ids[2])
			edits["yscaleshow"+suffix] = value(ids[3])
		82: edits = {"effectchoice":1 if choices[82] == "frontal" else 2}
		86:
			edits = {"headlayerx":value(20), "outlinex":value(96)}
			var limbs := ["head","face","hair","body","shoulder","hand","backshoulder","backhand","thigh","foot","backthigh","backfoot"]
			for i in limbs.size(): edits["display"+limbs[i]+"x"] = value(223+i)
		90:
			edits = {"showemote.emote":value(238),"chatx":value(239),"chatx.chatx":value(237),"chatx.chatx.chatx":3}
		94,97,100,103:
			var session = screen.get("session")
			var store: Dictionary = session.get_meta(ENTITIES,{}) if session != null else {}
			var animals: Dictionary = store.get("mascotas",{})
			if start == 94:
				edits["petcopyselectx"] = copy_source if copy_source and choices[94] == "copiar" else 21
				for i in range(1,21):
					edits["studiopet%d.favpet" % i] = 2 if data.get("equippedPetSlot",0) == i else 1
					edits["studiopet%d.petx" % i] = animals.get(i,{}).get("modelo",i)
			elif start == 97:
				edits["petpicx"] = animals.get(selected_pet,{}).get("modelo",selected_pet)
				edits["petoutlinex"] = animals.get(selected_pet,{}).get("contorno",1)
			elif start == 100:
				edits["objectcopyselectx"] = object_cursor
				edits["copytext2"] = 2 if choices[100] == "copiar" else 1
				for i in range(1,31): edits["studioobject%d.objectx.objectx" % i] = object_record(i).modelo
			else:
				var obj := object_record(selected_object)
				var model: int = obj.modelo if Bundle.mod_entry(-2,obj.modelo).is_empty() else 1
				edits["objecta.objectx"] = model
				edits["objectbox.objectx"] = model
				edits["objectbox.objectx.shadow"] = obj.sombra
				edits["objectoutlinex"] = obj.contorno
		108: edits = {"avatarx.avatarx":data.get("avatarId",1), "titlex.titlex":data.get("titleId",1), "clubx.clubx":data.get("clubId",1)}
	var result := []
	var states := {}
	for path: String in edits:
		var id := 28001
		var state := start
		var depths := []
		for name in path.split("."):
			var p := Geometry.named(t, id, state, name)
			if p.is_empty():
				depths.clear()
				break
			id = int(p.symbolId)
			depths.append(int(p.depth))
			state = states.get(depths,1)
		if not depths.is_empty() and edits[path] > 0 and edits[path] <= t.frames.get(id,0):
			result.append({"path":depths, "frame":edits[path]})
			states[depths] = edits[path]
	return result


func item_inks(screen: Control, clip: Dictionary, frame: int, overrides: Array) -> Dictionary:
	var inks := {}
	var start := entry(frame)
	if start in [90,103]:
		var states := {}
		for o: Dictionary in overrides: states[o.path] = o.frame
		if start == 90: chat_sample(clip,frame,states,inks)
		else: object_sample(clip,frame,states,inks)
	if start == 97 and not pet_chat:
		var chat := Visuals.locate(clip,frame,"petpopupchat")
		if not chat.is_empty(): Visuals.leaves(clip,chat.id,1,chat.xf,{},"",Color.TRANSPARENT,inks)
	if start == 26 and ceili(float(value(203))/20) != expression_page:
		var marker := Visuals.locate(clip,frame,"faceselectx")
		if not marker.is_empty():
			Visuals.leaves(clip,marker.id,posmod(int(value(203))-1,20)+1,marker.xf,{},"",Color.TRANSPARENT,inks)
	var get_slot := func(i: int): return screen.values[screen.catalog[i].name]
	for record: Array in Table.RECORDS.get(start,[]):
		var row := branch(start,record)
		if row.is_empty(): continue
		var action := str(row[ACTION])
		if action.begins_with("galería G"):
			var g := action.get_slice("G",1).to_int()
			if g in [55,56]:
				var fx := Visuals.locate(clip,frame,"specialx.fx")
				if fx.get("id") == 4283:
					var n := int(get_slot.call(Visuals.PIECES[g][1]))
					if n > 0 and n <= int(clip.frames[fx.id]): overrides.append({"path":fx.path,"frame":n})
					else: Visuals.leaves(clip,fx.id,1,fx.xf,{},"",Color.TRANSPARENT,inks)
			if g not in range(1,53): continue
			var part: Array = Visuals.PIECES[g]
			var at := Visuals.locate(clip,frame,part[2]+".itemx")
			if at.get("id") == Visuals.BANK:
				var model := int(get_slot.call(part[1]))
				if Bundle.mod_entry(part[1],model).is_empty(): Visuals.parts(clip,g,model,Visuals.colors_for(g,get_slot,true),true,at,overrides,inks)
		elif action.begins_with("muestra "):
			var idx := int(row[APPLY][0]) if not row[APPLY].is_empty() else -1
			var chip_path := Visuals.chip_path(action,idx)
			var at := Visuals.locate(clip,frame,chip_path)
			if at.is_empty(): continue
			var raw: Variant
			if idx >= 0: raw = get_slot.call(idx)
			else:
				if start == 97 and str(record[0]).begins_with("petpopupchat.") and not pet_chat: continue
				raw = entity().get(property(row))
			var color: Variant = Visuals.rgb(raw)
			if color != null:
				Visuals.leaves(clip,at.id,1,at.xf,{},"",color,inks)
				if original_plane():
					# The gloss lies above colorx. Tint it too, rather than painting a Panel over the chip.
					var holder := Visuals.locate(clip,frame,chip_path.trim_suffix(".colorx"))
					for p: Dictionary in Bundle.placements(clip,holder.get("id",0)):
						if p.symbolId == 26516: Visuals.leaves(clip,p.symbolId,1,holder.xf*Bundle.placement_matrix(p),{},"",color,inks)
	return inks


func object_sample(clip: Dictionary, frame: int, states: Dictionary, inks: Dictionary) -> void:
	var at := Visuals.locate(clip,frame,"objectbox.objectx",states)
	if at.is_empty(): return
	var holder := Visuals.locate(clip,frame,"objectbox")
	var row := entity()
	if Bundle.mod_entry(-2,row.modelo).is_empty():
		ObjectPreview.style(editor.bundle,clip,holder.xf,at,states,row,inks)
		var tile := Visuals.locate(clip,frame,"objecta.objectx",states)
		if not tile.is_empty():
			var axes := Entities.object_scale(row); var offset := Entities.object_offset(row)
			if axes != Vector2.ONE or offset != Vector2.ZERO:
				var new_xf := Entities.adjusted(tile.xf,Vector2.ZERO,axes,tile.xf.basis_xform(offset))
				Visuals.style_branch(clip,tile,states,inks,{"":{"move":new_xf*tile.xf.affine_inverse()}})
	object_modal()


func mod_previews(frame: int) -> Array:
	var requests := []
	for record: Array in Table.RECORDS.get(section,[]):
		var row := branch(section,record)
		if row.is_empty() or not str(row[ACTION]).begins_with("galería G"): continue
		var g := str(row[ACTION]).get_slice("G",1).to_int()
		if g not in range(1,53): continue
		var part: Array = Visuals.PIECES[g]; var model := int(value(part[1]))
		if not Bundle.mod_entry(part[1],model).is_empty():
			requests.append({"path":part[2]+".itemx","field":part[1],"model":model,"ink":ModArt.ink(Visuals.colors_for(g,value,true),value(96)==1)})
	if section in [94,97,100,103]:
		var pet := section in [94,97]; var field := -1 if pet else -2
		var grid := section in [94,100]
		if section == 100 and original_plane(): return requests # ObjectGrid renders these tiles.
		for i in (20 if pet else 30) if grid else 1:
			var row := entity(i+1 if grid else 0)
			if Bundle.mod_entry(field,row.modelo).is_empty(): continue
			var path := ("studiopet%d.petx" if pet else "studioobject%d.objectx.objectx") % (i+1) if grid else ("petpicx" if pet else "objecta.objectx")
			var r := {"path":path,"field":field,"model":row.modelo,"ink":ModArt.entity_ink(row)}
			if not pet: r.merge({"axes":Entities.object_scale(row),"offset":Entities.object_offset(row)})
			requests.append(r)
			if section == 103: requests.append(r.merged({"path":"objectbox.objectx","thumb":false},true))
	return requests


func object_modal() -> void:
	var overlay := picker.surface if picker.surface else picker.palette
	if is_instance_valid(overlay): ObjectPreview.paint_modal(editor,tree,host,overlay,entity())


func chat_sample(clip: Dictionary, frame: int, states: Dictionary, inks: Dictionary) -> void:
	# A short, original single-line sample in both locales (8..10 characters -> frame 3).
	const FONT_IDS := [18,19,20,14,13,15,12,10,11,9,16,2,17,1,8,6,7,5,4,3]
	const CHAT_SIZE := [22,22,25,25,28,28,22,21,23,23,24,24,21,22,20,25,19,27,23,24]
	const NAME_SIZE := [26,26,28,28,30,30,26,26,27,27,28,28,25,27,26,29,23,32,28,29]
	const NAME_Y := [0,2,0,0,2,2,1,1,3,3,2,2,-1,2,1,0,1,0,0,3]
	var at := Visuals.locate(clip,frame,"chatx",states)
	if at.is_empty(): return
	var nf := int(value(235))-1; var cf := int(value(236))-1
	if nf not in range(20) or cf not in range(20): return
	var label := {"text_value":str(value(0)),"font_id":FONT_IDS[nf],"font_height":NAME_SIZE[nf]}
	var style := {".namex.namex":label.merged({"rgb":Visuals.rgb(value(436))}),".namex.namex2":label,
		".chatx.chatx.c1":{"rgb":Visuals.rgb(value(438))},".chatx.chatx.c2":{"rgb":Visuals.rgb(value(439))},
		".chatx.chatx.chatx":{"text_value":"Mi globo" if TranslationServer.get_locale() == "es" else "My bubble","rgb":Visuals.rgb(value(437)),"font_id":FONT_IDS[cf],"font_height":CHAT_SIZE[cf]}}
	var name_at := Visuals.locate(clip,frame,"chatx.namex",states)
	if not name_at.is_empty():
		var local: Transform2D = at.xf.affine_inverse()*name_at.xf
		local.origin.y = 4 + NAME_Y[nf]+{1:29,6:-6,8:30,13:29}.get(value(239),0)
		style[".namex"] = {"move":at.xf*local*name_at.xf.affine_inverse()}
	# Fit the single line to the actual selected fill; Flash and Label use different line metrics.
	var text_at := Visuals.locate(clip,frame,"chatx.chatx.chatx.chatx",states)
	var layout := Visuals.locate(clip,frame,"chatx.chatx.chatx",states)
	if not text_at.is_empty() and not layout.is_empty() and editor.bundle.texts != null:
		var fill := Geometry.named(clip,layout.id,states.get(layout.path,1),"c1")
		var text_box: Rect2 = editor.bundle.edit_box(text_at.id,text_at.xf)
		if not fill.is_empty() and text_box.has_area():
			var fill_box: Rect2 = layout.xf*editor.bundle.hit_rect(clip,fill)
			var font: Font = editor.bundle.fonts.font_for_id(FONT_IDS[cf],"customizer") if editor.bundle.fonts != null else ThemeDB.fallback_font
			var middle: float = text_box.position.y+(2+font.get_height(CHAT_SIZE[cf])/2)*text_at.xf.y.length()
			if fill_box.has_area(): style[".chatx.chatx.chatx"]["move"] = Transform2D(0,Vector2(0,fill_box.get_center().y-middle))
	Visuals.style_branch(clip,at,states,inks,style)


func entities(frame := section, writable := false) -> Dictionary:
	var store: Dictionary = editor.session.get_meta(ENTITIES, {})
	var group := Entities.PET if frame in [94, 97] else Entities.OBJECT
	if not writable: return store.get(group,{})
	if not editor.session.has_meta(ENTITIES): editor.session.set_meta(ENTITIES, store)
	return store.get_or_add(group, {})


func object_record(slot: int) -> Dictionary:
	var inventory: Dictionary = editor.session.get_meta(ENTITIES,{})
	var saved: Dictionary = inventory.get(Entities.OBJECT,{})
	if saved.has(slot): return saved[slot]
	if not object_defaults.has(slot):
		var presets: Dictionary = editor.bundle.initial_objects if editor.bundle is Bundle else {}
		object_defaults[slot] = Entities.object_record(slot,saved,presets).duplicate(true)
	return object_defaults[slot]


func entity(number := 0, writable := false) -> Dictionary:
	var pet := section in [94,97]
	var slot := number if number > 0 else (selected_pet if pet else selected_object)
	if not pet:
		var record := object_record(slot)
		if writable:
			entities(section,true)[slot] = record
			object_defaults.erase(slot)
		return record
	var records := entities(section,writable)
	if records.has(slot): return records[slot]
	var initial := Entities.initial(true,slot)
	if writable: records[slot] = initial
	return initial


static func property(row: Array) -> String:
	return str(row[TITLE]).split(" · sentido")[0]


func copy_entity(frame: int, number: int) -> void:
	if not copy_source:
		copy_source = number
		if frame == 100: object_cursor = number
		editor.panel_feedback(tr("Pick the destination slot."))
	elif copy_source != number:
		var source := entity(copy_source)
		if source != entity(number):
			entities(frame,true)[number] = source.duplicate(true)
			inventory_changed()
		if frame == 94 and editor.has_method("render_layers"): editor.render_layers()
		copy_source = 0
		if frame == 94: choices[frame] = "editar"
		else: object_cursor = 31
	else:
		copy_source = 0
		if frame == 94: choices[frame] = "editar"
		else: object_cursor = 31
	refresh()


func inventory_changed() -> void:
	if editor.has_method("mark_slots_dirty"): editor.mark_slots_dirty()


func set_entity(key: String, v: Variant, slot := 0) -> void:
	var optional := section == 103 and Entities.OBJECT_EXTRAS.has(key)
	if entity(slot).get(key,Entities.OBJECT_EXTRAS.get(key)) == v: return
	var row := entity(slot,true)
	if optional and v == Entities.OBJECT_EXTRAS[key]: row.erase(key)
	else: row[key] = v
	inventory_changed()
	if section == 97 and editor.has_method("render_layers"): editor.render_layers()
	refresh()


func reset_object_adjust() -> void:
	var row := entity()
	if Entities.object_scale(row) == Vector2.ONE and Entities.object_offset(row) == Vector2.ZERO: return
	row = entity(0,true)
	for key in Entities.OBJECT_EXTRAS: row.erase(key)
	row[Entities.OBJECT_Y] = 0
	inventory_changed(); refresh()


func set_entity_text(text: String) -> bool:
	set_entity("nombre", text)
	return true


func entity_step(row: Array, delta: int) -> void:
	var key := property(row)
	var domain := Vector2i(1, 20)
	match key:
		"modelo": domain = limits(-1 if section == 97 else -2)
		Entities.OBJECT_Y:
			set_entity(key,clampi(int(entity()[key])+delta*ObjectAdjust.STEPS[object_step].x,Entities.OFFSET_RANGE.x,Entities.OFFSET_RANGE.y)); return
		"intensidad del tinte": domain = Vector2i(0,20)
		"sombra": domain = limits(216)
		"fuente del nombre": domain = limits(235)
		"fuente del mensaje": domain = limits(236)
		"bocadillo": domain = limits(237)
		"estilo de diálogo": domain = limits(239)
	if domain.y < domain.x:
		editor.panel_feedback(tr("No models available.")); return
	set_entity(key, next_value(entity().get(key, maxi(0,domain.x)), delta, domain))


func entity_palette(row: Array) -> void:
	var key := property(row)
	var colors: PackedStringArray = editor.session.get_ui_palette().ui
	if editor.bundle is Bundle and picker.entity_colors(host,editor.bundle,int(str(row[ACTION]).get_slice("C",1)),colors,entity(),set_entity):
		if section == 103: object_modal()
		return
	if missing_surface(): return
	picker.open(host, Labels.title(key, []))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker.box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 12
	scroll.add_child(grid)
	for rgb in colors:
		var b := picker.button(grid, "", func():
			set_entity(key, "0x" + rgb)
			picker.close())
		b.custom_minimum_size = Vector2(30,24)
		b.accessibility_name = "#" + rgb
		var style := StyleBoxFlat.new()
		style.bg_color = Color(rgb)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", style)
	picker.button(picker.box, "Close", picker.close)


func preset_nav(n: int) -> void:
	if n == 1:
		var select := func(k):
			preset_family = k
			preset_page = 1
			refresh()
			return true
		if editor.bundle is Bundle and picker.registered(host,editor.bundle,section,"chooseclub",2,tr("Preset families"),40,preset_family,false,select): return
		if not missing_surface(): picker.gallery(host,tr("Preset families"),40,preset_family,false,select)
		return
	var p := preset_page + (1 if n == 2 else -1)
	if p < 1:
		preset_family = wrapi(preset_family - 1, 1, 41)
		preset_page = 8 if preset_family == 1 else 1
	elif p > (8 if preset_family == 1 else 1):
		preset_family = wrapi(preset_family + 1, 1, 41)
		preset_page = 1
	else: preset_page = p
	refresh()


func preset(slot: int) -> void:
	var number := slot + 10 * (preset_page - 1)
	if preset_family == 1 and number == 1:
		randomizer()
		return
	var data := preset_entry(number)
	if not data.is_empty():
		if not data.has("code"):
			editor.panel_feedback(tr("No complete preset is available for this position."))
		elif preset_family != 40: apply_preset(data.code)
		elif not picker.preset_info(host,editor.bundle,section,number,apply_preset.bind(data.code)):
			if missing_surface(): return
			picker.open(host, data.code.get_slice("|",0), Vector2i(400,200))
			picker.button(picker.box,"Apply",func(): picker.close(); apply_preset(data.code))
			picker.button(picker.box,"Close",picker.close)
		return
	if missing_surface(): return
	picker.open(host, tr("Family %d · Preset %d") % [preset_family, number], Vector2i(470,300))
	picker.label("This preset is unavailable. Paste a character code to use your own.")
	var input := TextEdit.new()
	input.placeholder_text = "Character code"
	input.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker.box.add_child(input)
	picker.keyboard(input, picker.box)
	var status := picker.label("")
	picker.button(picker.box, "Apply local code", func():
		if InlineField.IOS.enabled and input.has_ime_text(): return
		var reply: Dictionary = editor.session.import_offline_code(active, input.text, preset_mask, color_policy)
		if not reply.ok:
			status.text = PlayerMessage.problem(str(reply.error),"Import rejected: check the character code.")
			return
		var loaded: Dictionary = editor.session.get_all_fields(active)
		if loaded.ok: editor.values = loaded.fields
		if editor.has_method("refresh_session"): editor.refresh_session()
		if editor.has_method("render_layers"): editor.render_layers()
		editor.save(false)
		picker.close()
		refresh())
	picker.button(picker.box, "Close", picker.close)


func preset_entry(number: int) -> Dictionary:
	if not editor.bundle is Bundle or editor.bundle.preset_clubs.is_empty(): return {}
	return editor.bundle.preset_clubs[preset_family-1].entries[number-1]


func apply_preset(code: String) -> void:
	editor.panel_preset(code,preset_mask,color_policy)


static func shape_mask(group: int) -> Array:
	match group:
		0: return range(22,69) + [71,75,76,90,91,97,263]
		1: return range(22,35) + [36,38,40,41,76]
		2: return range(22,27)
		3: return range(27,34) + [76]
		4: return range(43,54) + [55,56,59,60,62,63,64]
		5: return range(43,47) + [55,56,59,60]
		_: return range(47,54) + [64]


static func colors_mask(channel: int, scope: int) -> Array:
	var base := [298,301,304,306,308,310,312,315,318,321,326] + range(328,431,3)
	var result := []
	for idx: int in base:
		if channel != 2 or idx not in [304,306,308,310,326]: result.append(idx + channel)
	if channel == 2: result.append(325)
	if scope == 2 or (scope == 4 and channel != 2):
		for idx in range(281,294,3): result.append(idx + channel)
		if channel == 0: result.append_array([296,297])
		if channel == 2: result.append(296)
	if channel < 2 and scope in [3,4]: result.append(279 + channel)
	return result


func randomizer() -> void:
	if original_plane():
		editor.panel_page("random")
		return
	picker.open(host, tr("Mix shapes and colors"), Vector2i(450,420))
	picker.label("Random shapes")
	var grid := GridContainer.new()
	grid.columns = 3
	picker.box.add_child(grid)
	var titles := ["All", "Head", "Hair", "Features", "Clothes", "Tops", "Bottoms"]
	for i in titles.size(): picker.button(grid, titles[i], random_shapes.bind(i))
	picker.label("Apply a color by group")
	for channel in 3:
		var line := HBoxContainer.new()
		picker.box.add_child(line)
		var scope := OptionButton.new()
		for item in ["Pieces", "Also hair", "Also skin", "Hair and skin"]: scope.add_item(item)
		scope.select(random_scope[channel] - 1)
		scope.item_selected.connect(func(i): random_scope[channel] = i + 1)
		line.add_child(scope)
		picker.button(line, ["Main", "Secondary", "Outline"][channel], func():
			picker.close()
			editor.panel_palette(colors_mask(channel, random_scope[channel])))
	picker.button(picker.box, "Close", picker.close)


func random_shapes(group: int) -> void:
	var edits := {}
	for idx: int in shape_mask(group):
		var domain := limits(idx)
		if domain.x > domain.y:
			editor.panel_feedback(tr("The catalog needed to mix these pieces is missing.")); return
		edits[idx] = randi_range(domain.x, domain.y)
	assign(edits)
