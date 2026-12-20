extends SceneTree

const Fixture = preload("res://tests/gdext_parity.gd")
const EXT := "res://native/chara.gdextension"
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func rejected(r: Dictionary, message: String) -> void:
	check(r.get("ok") == false and r.get("error") is String and not r.error.is_empty(), message)


func load_tree(g: Variant, folder: String, role: String, root_id: int, timelines: Array) -> bool:
	var path := folder.path_join(role + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not check(file != null and file.store_string(JSON.stringify({"schemaVersion": 2,
		"swfSha256": "a".repeat(64), "rootSymbolId": root_id, "timelines": timelines})), role):
		return false
	file.close()
	var r: Dictionary = g.load_timelines(role, path)
	return check(r.ok, str(r.get("error", role)))


func ids(draw: Dictionary) -> Array:
	var result := []
	for item: Dictionary in draw.items:
		result.append(int(item.symbol_id))
	return result


func exercise(g: Variant, folder: String) -> bool:
	var catalog: Array = g.get_field_catalog()
	var palette: Dictionary = g.get_ui_palette()
	if not check(catalog.size() == 445 and palette.ui.size() == 336 and palette.offline.size() == 334, "catálogos incompletos"):
		return false
	check(catalog[43] == {"index": 43, "name": "shirtId", "original": "shirt", "type": "int", "min": 1, "max": 97}, "descriptor camisa")
	check(catalog[10].min == null and catalog[55].min == 0 and catalog[55].max == null, "límites no acreditados")
	check(palette.ui[264] == "B19A63" and palette.ui[331] == "352E2B" and not palette.offline.has("B19A63") and not palette.offline.has("352E2B"), "paleta offline distinta de UI")
	check(g.get_active_slot() == 0 and g.get_scene_state().mode == "strict", "defaults")
	for method: String in ["compose_character", "compose_background", "compose_foreground"]:
		rejected(g.callv(method, [0] if method == "compose_character" else []), method + " sin timelines")
	for bad: Variant in [null, "1", 0.0, -1, 10, 9223372036854775807, [], {}, g, RID()]:
		rejected(g.set_active_slot(bad), "slot inválido")
	for bad: Variant in [null, true, 1.0, "shirt", 445, [], {}]:
		rejected(g.get_field(0, bad), "clave inválida")
	for invalid: Variant in [null, false, "2", 2.0, 9223372036854775807, [2], g, RID()]:
		rejected(g.set_field(0, 43, invalid), "valor inválido")
	var cyclic := {}
	cyclic.shirtId = cyclic
	var r: Dictionary = g.set_fields(0, cyclic)
	cyclic.clear()
	rejected(r, "valor circular")
	var nested: Array = []
	for i in 128: nested = [nested]
	rejected(g.set_fields(0, {"shirtId": nested}), "valor anidado")
	rejected(g.set_fields(0, {43: 2, "shirtId": 3}), "dos claves para el mismo campo")
	rejected(g.set_fields(0, {"shirtId": 2, "no_such_key": 1}), "clave desconocida")
	rejected(g.set_fields(0, {"shirtId": 2, "poseId": 601}), "lote no atómico")
	check(g.get_field(0, 43).value == 1, "cambio parcial tras rechazo")
	rejected(g.set_compat_mode(1), "tipo de política")
	rejected(g.load_timelines("bad", false), "rol inválido")
	rejected(g.load_timelines("actor", []), "tipo de ruta")
	rejected(g.import_save_payload({}), "tipo de payload")
	rejected(g.set_background(496), "fuera de fondos")
	rejected(g.set_foreground(1.0), "tipo de primer plano")
	rejected(g.set_foreground(41), "fuera del selector")
	var actor := Fixture.synthetic_tree()
	actor.timelines[0].symbolId = 24343
	if not load_tree(g, folder, "actor", 24343, actor.timelines): return false
	if not check(g.set_active_slot(9).ok and g.get_active_slot() == 9, "selección base cero"): return false
	var initial: Dictionary = g.compose_character(9)
	if not check(initial.ok and ids(initial.draw_list).has(60), "hoja inicial de camisa"): return false
	check(g.set_fields(9, {43: 2, "displayName": "  Actor", "shirtRgb1": "0xF0B088"}).ok, "edición en vivo")
	var edited: Dictionary = g.compose_character(9)
	if not check(edited.ok and edited.draw_list.schemaVersion == 1 and ids(edited.draw_list).has(61) and not ids(edited.draw_list).has(60), "el DrawList no cambió de hoja"): return false
	check(edited.draw_list.masks.size() == 1 and ids(g.compose_character(0).draw_list).has(60), "máscara y aislamiento de slots")
	var code: String = g.export_offline_code(9).code
	check(g.import_offline_code(8, code, "full", 1).ok and g.export_offline_code(8).code == code, "round-trip offline")
	check(g.get_slot_summary(8).displayName == "  Actor" and g.get_slot_summary(9).active, "resumen")
	var before: Dictionary = g.get_all_fields(8).fields
	var tokens := code.split("|")
	tokens[444] = "352E2B"
	r = g.import_offline_code(8, "|".join(tokens), "hair", 2)
	rejected(r, "RGB inválido fuera de la máscara")
	check(r.get("slot") == 8 and r.get("index") == 444 and before.size() == 445 and g.get_all_fields(8).fields == before, "diagnóstico y atomicidad del pegado")
	check(g.copy_slot(9, 1).ok and g.get_all_fields(1).fields == before and g.reset_slot(1).ok and g.get_field(1, 43).value == 1, "copia/reset")
	check(g.set_compat_mode("legacy").ok, "legacy")
	tokens = code.split("|"); tokens[20] = "3"; tokens[43] = "2.5"
	check(g.import_offline_code(7, "|".join(tokens), "full", 1).ok and g.get_field(7, 20).value == 1 and g.get_field(7, 43).value == 2, "desvío y coerción legacy")
	check(g.set_compat_mode("strict").ok, "strict")
	rejected(g.import_offline_code(7, "|".join(tokens), "full", 1), "entero no representable strict")
	if not load_tree(g, folder, "backdrop", 25165, [Fixture.timeline(25165, [[Fixture.placed(1, 100)]])]): return false
	if not load_tree(g, folder, "base", 24708, [Fixture.timeline(24708, [[], [Fixture.placed(2, 101, "bg1"), Fixture.placed(8, 102, "bg2")]])]): return false
	var fg := Fixture.placed(11, 25648, "fgx")
	fg.matrix.tx = 14
	if not load_tree(g, folder, "foreground", 25649, [Fixture.timeline(25649, [[], [fg, Fixture.placed(12, 105)]]), Fixture.timeline(25648, [[Fixture.placed(1, 103)], [Fixture.placed(1, 104)]])]): return false
	check(ids(g.compose_background().draw_list) == [100] and g.compose_foreground().draw_list.draw_calls == 0, "fondo/fx inicial")
	check(g.set_fields(9, {"backgroundPrimaryRgb": "0xFF0000", "backgroundSecondaryRgb": "0xFFFFFF"}).ok, "RGB base")
	check(g.set_background(2).ok and g.get_scene_state().base_frame == 2, "selector de base")
	var bg: Dictionary = g.compose_background().draw_list
	check(ids(bg) == [101, 102] and bg.items[0].color_transform.offsets == [255.0, 0.0, 0.0, 0.0] and bg.items[1].color_transform.offsets == [255.0, 255.0, 255.0, 0.0], "base de dos canales: " + str(bg.items))
	check(g.set_foreground(2).ok, "selector interior")
	var front: Dictionary = g.compose_foreground().draw_list
	check(ids(front) == [104, 105] and front.items[0].matrix.tx == 14, "se perdió el envoltorio o su frame")
	rejected(g.load_timelines("actor", folder.path_join("base.json")), "raíz equivocada")
	var slots := []
	for i in 10:
		check(g.set_field(i, "biography", "Slot %d\nLínea dos" % i).ok, "biografía")
		slots.append(g.get_all_fields(i).fields)
	var saved: String = g.export_save_payload().payload
	check(g.set_background(1).ok and g.set_foreground(0).ok and g.set_active_slot(0).ok and g.reset_slot(9).ok, "alterar sesión")
	check(g.import_save_payload(saved).ok and g.get_active_slot() == 9 and g.get_scene_state().foreground == 2 and g.compose_background().draw_list == bg, "recarga preserva sesión y timelines")
	for i in 10: check(g.get_all_fields(i).fields == slots[i], "slot restaurado %d" % i)
	rejected(g.import_save_payload(saved + "x"), "último registro corrupto")
	check(g.export_save_payload().payload == saved and ids(g.compose_character(9).draw_list).has(61), "estado tras rechazo tardío")
	return true


func run() -> void:
	var status := GDExtensionManager.load_extension(EXT)
	if not check(status in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED], "DLL no disponible"):
		quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var tmp := DirAccess.create_temp("chara-editor-")
	var g: Variant = ClassDB.instantiate(&"CharaEditorSession")
	if not check(tmp != null and g is RefCounted, "instanciar sesión y temporal"):
		quit(1); return
	var weak := weakref(g) as WeakRef
	check(exercise(g, tmp.get_current_dir()), "prueba incompleta")
	g = null
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(weak.get_ref() == null and before == 0 and after == 0, "sesión retenida o nodos huérfanos")
	print("EditorSession: %d fallo(s), %d -> %d huérfanos" % [failures, before, after])
	quit(1 if failures else 0)
