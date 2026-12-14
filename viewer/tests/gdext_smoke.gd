extends SceneTree

const EXTENSION := "res://native/chara.gdextension"
const EXPECTED := "chara-gdext/0.1.0 | chara-core pose603_bank=25 | chara-compositor crop_origin=(-2,-3)"


func _initialize() -> void:
	var status := GDExtensionManager.load_extension(EXTENSION)
	if status not in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED]:
		push_error("No se pudo cargar %s (LoadStatus %d)." % [EXTENSION, status])
		quit(1)
		return
	if not ClassDB.can_instantiate(&"CharaEngine"):
		push_error("CharaEngine no se puede instanciar.")
		quit(1)
		return
	var engine: Object = ClassDB.instantiate(&"CharaEngine")
	if not engine is RefCounted or not engine.has_method(&"ping"):
		push_error("Se esperaba un CharaEngine RefCounted con ping().")
		quit(1)
		return
	var reply: Variant = engine.call(&"ping")
	print(reply)
	if not reply is String or reply != EXPECTED:
		push_error("Respuesta inesperada de CharaEngine.ping().")
		quit(1)
		return
	quit(0)
