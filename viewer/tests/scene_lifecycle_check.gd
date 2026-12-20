extends SceneTree

const EditorScreen = preload("res://common/editor_screen.gd")
const SCENES := [
	preload("res://scenes/main.tscn"), preload("res://minigames/mascot_whack.tscn"),
	preload("res://minigames/lemo_yuni_dance.tscn"), preload("res://minigames/memory_match.tscn"),
	preload("res://minigames/usagi_vs_neko.tscn"), preload("res://combat/combat.tscn"),
	preload("res://home/home.tscn"), preload("res://customizer/customizer.tscn"),
]

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func cycle(scene: PackedScene) -> bool:
	var before := orphans()
	var node: Node = scene.instantiate()
	var instance := weakref(node) as WeakRef
	var session: WeakRef
	var temp: DirAccess
	var editor := node is EditorScreen
	if "bundle" in node:
		temp = DirAccess.create_temp("viewer-lifecycle-")
		node.bundle.config_path = temp.get_current_dir().path_join("config.json")
		if editor: node.store.save_path = temp.get_current_dir().path_join("save.dat")
	root.add_child(node)
	await process_frame
	if scene == SCENES[0]:
		node.stage.set_nearest(true)
		node.stage.fit()
		check(node.stage.view != null, "Inspector sin viewport")
	else:
		if node.session != null:
			session = weakref(node.session)
		if "--without-dll" in OS.get_cmdline_user_args():
			check(session == null, scene.resource_path + ": sesión inesperada sin DLL")
			var action: Button = node.get_node("%Save" if editor else ("%SelectStage" if scene == SCENES[5] else "%Start"))
			check(action.disabled, scene.resource_path + ": acción nativa habilitada sin DLL")
		else:
			check(session != null, scene.resource_path + ": sin sesión")
		if session != null and editor:
			node.get_node("%Slots").get_child(9).pressed.emit()
			check(node.session.get_active_slot() == 9, "No se seleccionó el slot")
		elif session != null:
			if scene.resource_path == "res://combat/combat.tscn":
				node.get_node("%SelectStage").pressed.emit()
			node.get_node("%Start").pressed.emit()
			if scene.resource_path == "res://combat/combat.tscn":
				node.get_node("%Step").pressed.emit()
				check(node.board.phase == "fighting" and node.board.prepared != null, "Combate sin preparar")
			else:
				check(node.is_processing() and node.session.snapshot().has("seed"), "Partida sin iniciar")
	for i in 3:
		await process_frame
	node.queue_free()
	for i in 3:
		await process_frame
	var after := orphans()
	print("%s: %d -> %d" % [scene.resource_path, before, after])
	check(instance.get_ref() == null, "La escena sigue viva: " + scene.resource_path)
	check(session == null or session.get_ref() == null, "La sesión sigue viva: " + scene.resource_path)
	check(before == 0 and after == before, "Nodos huérfanos: " + scene.resource_path)
	return true


func run() -> void:
	# Las escenas del recorrido no son arranques CLI; el flag pertenece a la prueba.
	set_meta(EditorScreen.Navigation.FROM_MENU, true)
	await process_frame
	var baseline := orphans()
	var probe := Node.new()
	check(orphans() == baseline + 1, "El monitor no detectó el nodo de control")
	probe.free()
	check(orphans() == baseline, "El monitor no detectó la liberación del control")
	for scene: PackedScene in SCENES:
		check(await cycle(scene) == true, "Ciclo incompleto: " + scene.resource_path)
	print("Ciclo de %d escenas (%s): %d fallo(s)" % [SCENES.size(), DisplayServer.get_name(), failures])
	quit(1 if failures else 0)
