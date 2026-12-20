extends SceneTree

const Controls = preload("res://customizer/panel_controls.gd")
const Bundle = preload("res://common/bundle.gd")
const Table = Controls.Table

class Fixture extends RefCounted:
	var tree := {"root":28001, "frames":{28001:112}, "layout":{}, "frame_layout":{28001:[]}}
	var modules := {}

	func ui_tree(_role: String) -> Dictionary: return tree

	func hit_rect(_tree: Dictionary, p: Dictionary, _frame := 1) -> Rect2:
		return Bundle.placement_matrix(p) * Rect2(-4,-4,8,8)

	func placed(id: int, depth: int, name, x := 0, y := 0, scale := 1) -> Dictionary:
		return {"symbolId":id,"depth":depth,"instanceName":name,"visible":true,
			"matrix":{"a":scale,"b":0,"c":0,"d":scale,"tx":x,"ty":y}}

	func build() -> void:
		for n in range(1,113):
			var frame := Controls.entry(n)
			var root_list := []
			for data: Array in [Table.RECORDS[1][0]] + Table.RECORDS[frame]:
				var names := str(data[0]).split(".")
				var parent_list := root_list
				for i in data[1].size():
					var id: int = data[1][i][0]
					var depth: int = data[1][i][1]
					if not parent_list.any(func(p): return p.depth == depth):
						parent_list.append(placed(id,depth,names[i] if i < names.size() else null, depth, 10, 2 if i == 0 else 1))
					parent_list = tree.layout.get_or_add(id, [])
			if frame == 6:
				root_list.append(placed(26707,95,"posesx",10,0,3))
				tree.layout[26707] = [placed(24589,11,"posebt1",2),placed(24589,41,"rightpagebt",20)]
			if frame in range(16,39):
				for record: Array in Table.RECORDS[11]:
					if record[2][0][Controls.ACTION] == "navegación":
						root_list.append(placed(record[1][0][0],record[1][0][1],record[0],50,20))
			if frame == 2:
				var tabs := []
				var names := ["presetsbt","bodybt","headbt","clothesbt","mountsbt","profilebt"]
				for i in names.size(): tabs.append(placed(24589,i+1,names[i],i*45,100))
				tree.layout[60000] = tabs
				root_list.append_array([placed(60000,500,null,10),placed(60000,501,null,12),placed(60000,502,null,9000)])
			if n == 1: tree.layout[28001] = root_list
			tree.frame_layout[28001].append(root_list)

class Editor extends Control:
	const Navigation = preload("res://hub/navigation.gd")
	var bundle := Fixture.new()
	var session := RefCounted.new()
	var catalog := []
	var values := {}
	var active := 0
	var destination := 0
	var palette := []
	var advanced := false
	var home := false
	var note := ""
	func panel_go(frame: int) -> void: destination = frame
	func panel_write(ids: Array, v: Variant) -> bool:
		for id in ids: values[catalog[id].name] = v
		return true
	func panel_assign(edits: Dictionary) -> bool:
		for id in edits: values[catalog[id].name] = edits[id]
		return true
	func panel_palette(ids: Array) -> void: palette = ids
	func panel_feedback(s: String) -> void: note = s
	func panel_advanced(_id: int, code: bool) -> void: advanced = code
	func open_editor(path: String) -> void: home = path == Navigation.HOME
	func build() -> void:
		bundle.build()
		for i in 445:
			catalog.append({"name":str(i),"min":0,"max":23})
			values[str(i)] = 1

var ui: Editor
var host: Control
var panel := Controls.new()
var failed := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		push_error(message)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	ui = Editor.new(); host = Control.new()
	root.size = Vector2i(900,500)
	root.add_child(ui)
	ui.add_child(host)
	ui.build()
	var clip := Control.new()
	host.add_child(clip)
	panel.bind(ui,host,2)
	var main_count := 0
	for child in panel.layer.get_children():
		if child is Button and not child.has_meta("registro"): main_count += 1
	check(main_count == 6, "Las dos cabeceras superpuestas de Plantillas y su copia fuera de pantalla producen sólo seis botones")
	for i in Controls.PRIMARY.size():
		var tab: Button = panel.layer.get_node("Categoria%d" % i)
		check(tab.get_rect().get_center().x == 12 + 45*i, "Receptor frontal y visible")
		tab.pressed.emit()
		check(ui.destination == Controls.PRIMARY[i], "Cada receptor abre su propia categoría")
	panel.bind(ui,host,10)
	check(panel.section == 6, "La continuación conserva los controles de cuerpo")
	var pose: Button = panel.layer.get_node("posebt1")
	check(pose.get_rect().get_center().is_equal_approx(Vector2(16,0)), "Transformación anidada de pose")
	panel.layer.get_node("rightpagebt").pressed.emit()
	check(ui.values["16"] == 1 and host.get_child_count() == 2 and clip.get_parent() == host, "Cambiar página no elige pose ni borra el clip")
	panel.layer.get_node("posebt1").pressed.emit()
	check(ui.values["16"] == 13, "Doce poses por página")
	panel.bind(ui,host,16)
	var inherited: Button = panel.layer.get_node(str(Table.RECORDS[11][7][0]))
	inherited.pressed.emit()
	check(ui.destination == 21, "La pestaña heredada de rostro sigue navegando desde ojos")
	ui.values["203"] = 38
	ui.values["27"] = 2
	ui.values["28"] = 9
	panel.press(16,1)
	check(ui.values["203"] == 1 and ui.values["27"] == 2, "Abrir ojos sólo restablece la expresión")
	panel.picker.turn(1)
	check(not panel.picker.grid.get_child(2).disabled and panel.picker.grid.get_child(3).disabled, "Última página parcial")
	panel.picker.apply(23)
	check(ui.values["27"] == 23 and ui.values["28"] == 23, "Galería bilateral confirmada")
	ui.values["31"] = 0
	panel.press(16,27)
	check(ui.palette.is_empty(), "El segundo canal comprueba la primera pupila")
	ui.values["31"] = 2
	panel.press(16,27)
	check(ui.palette == [306], "La puerta y el destino no son el mismo índice")
	panel.bind(ui,host,31)
	panel.press(31,8)
	check(ui.destination == 35, "Elegir objetivo sólo navega")
	panel.bind(ui,host,38)
	ui.catalog[107].min = -100
	ui.catalog[107].max = 100
	ui.values["107"] = 0
	panel.press(35,3)
	check(ui.values["107"] == 1 and ui.values["112"] == -1, "Ajuste reflejado de ojo")
	panel.press(35,1)
	check(ui.values["107"] == 0 and ui.values["112"] == -1 and ui.values["109"] == 1, "Reset individual sin tocar el compañero")
	panel.bind(ui,host,31)
	ui.values["213"] = 12
	ui.values["214"] = 9
	ui.values["112"] = 9
	panel.press(31,1)
	check(ui.values["213"] == 1 and ui.values["214"] == 0 and ui.values["112"] == 0, "El banco íntegro utiliza el reset angular propio de cada pieza")
	for target in [10,11]:
		panel.choices[73]=target; panel.bind(ui,host,73)
		var expected := [257,258,192,193,194] if target==10 else [259,260,195,196,197]
		check(panel.adjust_fields()==expected,"Cape/tail order: offsets, scales, angle")
		for idx: int in expected: ui.values[str(idx)]=6
		panel.press(73,1)
		for i in 5: check(ui.values[str(expected[i])]==(1 if i in [2,3] else 0),"Cape/tail reset uses the correct axes")
	panel.bind(ui,host,85)
	panel.press(82,2)
	panel.press(82,5)
	panel.press(82,8)
	check(ui.values["263"] == 2 and ui.values["97"] == 1 and ui.palette == [444], "La capa posterior tiene destinos propios")
	panel.bind(ui,host,94)
	panel.press(94,5)
	check(ui.values["102"] == 3 and ui.destination == 97, "Equipar mascota abre el detalle")
	panel.bind(ui,host,97)
	panel.set_entity_text("Luna")
	check(ui.values["0"] == 1, "El nombre de mascota no modifica el personaje")
	panel.bind(ui,host,94)
	panel.press(94,1)
	panel.press(94,5)
	panel.press(94,9)
	check(panel.entities(94)[7].nombre == "Luna" and ui.values["102"] == 3, "Copiar entidad sin reequipar")
	panel.press(94,25)
	check(ui.values["102"] == 0, "Desmarcar favorita")
	panel.bind(ui,host,108)
	panel.press(108,6)
	check(panel.picker.window.visible and not ui.advanced, "Los cinco detalles tienen su propio selector")
	panel.picker.close()
	panel.press(108,2)
	check(ui.advanced, "Código sin modificar la ficha")
	panel.press(1,1)
	check(ui.home, "El cierre heredado vuelve a Home")
	await process_frame
	panel.bind(ui,host,0)
	check(host.get_child_count() == 1, "Desmontar solamente la capa propia")
	ui.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"El fixture debe liberar todos sus controles")
	print("Controles 28001: %d fallo(s), %d -> %d" % [failed,before,after])
	quit(1 if failed else 0)
