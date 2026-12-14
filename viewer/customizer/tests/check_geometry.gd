extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Geometry = preload("res://customizer/panel_geometry.gd")
const Table = Geometry.Table
const Controls = preload("res://customizer/panel_controls.gd")
const Navigation = preload("res://hub/navigation.gd")

class Surface extends Control:
	var bundle: Bundle
	var session: RefCounted
	var catalog: Array
	var values: Dictionary
	var active := 0


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Se requiere la carpeta de un bundle de prueba.")
		quit(2)
		return
	Navigation.load_native_if_present()
	if not ClassDB.class_exists(&"CharaEditorSession"):
		push_error("Esta sonda de bundle necesita la extensión nativa; el test sintético no.")
		quit(2)
		return
	var session: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var bundle := Bundle.new()
	if not bundle.open(args[0],session):
		push_error(bundle.error)
		quit(1)
		return
	var tree := bundle.ui_tree("customizer")
	if tree.is_empty():
		push_error("No se encontró el panel de personalización en el bundle.")
		quit(1)
		return
	var failures := 0
	var registrations := 0
	var variants := 0
	for start: int in Table.SECTIONS:
		for record: Array in Table.RECORDS[start]:
			registrations += 1
			variants += record[2].size()
			var first := Geometry.rect(bundle,tree,start,record)
			if not first.has_area():
				push_error("Sin blanco: %d, %s" % [start,record[0]])
				failures += 1
			for f in range(start+1,Table.SECTIONS[start][0]+1):
				if not first.is_equal_approx(Geometry.rect(bundle,tree,f,record)):
					push_error("Cambió el blanco en la continuación %d: %s" % [f,record[0]])
					failures += 1
	# El host ya está en registro de escenario, como en el editor. No se emite
	# ningún pressed: se prueba el picking real y la identidad del callback conectado.
	root.size = Vector2i(900,500)
	var ui := Surface.new()
	ui.bundle = bundle
	ui.session = session
	ui.catalog = session.get_field_catalog()
	ui.values = session.get_all_fields(0).fields
	root.add_child(ui)
	var host := Control.new()
	host.position = Vector2(776.4,198.7)
	host.scale = Vector2.ONE * (71862.0/65536.0)
	ui.add_child(host)
	var controls := Controls.new()
	var wired := {}
	var centers := 0
	var gated := 0
	var occluded := 0
	var offscreen := 0
	for start: int in Table.SECTIONS:
		var modes: Array = [null]
		if start in [35,73]: modes = range(1,13)
		elif start == 82: modes = ["frontal","posterior"]
		elif start in [94,100]: modes = ["editar","copiar"]
		elif start == 97: modes = [false,true]
		controls.bind(ui,host,start)
		for mode in modes:
			if start == 97: controls.pet_chat = mode
			elif mode != null: controls.choices[start] = mode
			controls.copy_source = 1 if mode is String and mode == "copiar" else 0
			if start == 100: controls.object_cursor = 1 if mode == "copiar" else 31
			controls.bind(ui,host,start)
			await process_frame
			for b in controls.layer.get_children():
				if not b is Button: continue
				if b.has_meta("registro"):
					var key: Vector2i = b.get_meta("registro")
					var row := controls.branch(key.x,Table.RECORDS[key.x][key.y-1])
					var cb := controls.press.bind(key.x,key.y)
					if b.pressed.is_connected(cb): wired[[key.x,key.y,row[Controls.KEY]]] = true
					else:
						failures += 1
						push_error("Falta callback: %s" % str(key))
				if not b.visible:
					var base: Vector2i = b.get_meta("registro",Vector2i())
					var above: Vector2i = b.get_meta("cubierto_por",Vector2i())
					var valid: bool = mode is bool and mode and start == 97 and base.x == 97 and base.y > 14 and above.x == 97 and above.y in range(3,15)
					valid = valid or (mode is String and mode == "copiar" and start in [94,100] and base == Vector2i(start,controls.copy_source+2) and above == Vector2i(start,2))
					var front_button: Button
					for front in controls.layer.get_children():
						if front is Button and front.visible and front.get_meta("registro",Vector2i()) == above: front_button = front; break
					if not valid or front_button == null or not front_button.get_rect().has_point(b.get_rect().get_center()):
						push_error("Exclusión modal no demostrada: %s" % str(base)); failures += 1
					occluded += 1
					continue
				if b.disabled:
					gated += 1
					continue
				var point: Vector2 = b.get_global_transform_with_canvas() * (b.size / 2)
				if not root.get_visible_rect().has_point(point):
					offscreen += 1
					continue
				var motion := InputEventMouseMotion.new()
				motion.position = point
				root.push_input(motion,true)
				var hover := root.gui_get_hovered_control()
				if hover != b and (hover == null or not b.is_ancestor_of(hover)):
					failures += 1
					push_error("Centro tapado en %d (%s): %s por %s" % [start,str(mode),b.name,hover.name if hover else "ninguno"])
				centers += 1
	for start: int in Table.SECTIONS:
		for i in Table.RECORDS[start].size():
			for row: Array in Table.RECORDS[start][i][2]:
				if not wired.has([start,i+1,row[Controls.KEY]]):
					failures += 1
					push_error("Variante no vinculada: %s" % str([start,i+1,row[Controls.KEY]]))
	ui.free()
	await process_frame
	print("%d registros, %d variantes vinculadas, %d centros sondeados, %d deshabilitados, %d cubiertos por modal, %d fuera del plano, %d fallo(s)" % [registrations,wired.size(),centers,gated,occluded,offscreen,failures])
	quit(1 if failures or registrations != 693 or variants != 1001 else 0)
