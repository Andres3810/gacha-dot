extends SceneTree

var checks := 0
var failures := 0

func check(passed: bool, reason: String) -> bool:
	checks += 1
	if not passed:
		failures += 1
		push_error(reason)
	return passed

func rejected(d: Dictionary) -> bool:
	return d.get("ok") == false and d.get("error") is String and not d.error.is_empty()

func exercise() -> void:
	var s = ClassDB.instantiate(&"CharaEditorSession")
	var bulk: Dictionary = s.get_reserve_summaries()
	if not check(bulk.ok and bulk.summaries.size() == 90, "ordered bank"): return
	for i in 90:
		var r: Dictionary = bulk.summaries[i]
		check(r.reserve == i and r.label == "Default%d" % (i+1) and r.displayName == r.label and r.iconId is int, "default %d" % i)
	bulk.summaries[0].label = "caller mutation"
	check(s.get_reserve_summary(0).label == "Default1", "detached summaries")
	var incoming: Dictionary = s.get_reserve_fields(89).fields
	var snapshot: Dictionary = incoming.duplicate()
	incoming.erase("displayName")
	check(snapshot.size() == 445 and snapshot.displayName == "Default90" and s.get_reserve_fields(89).fields == snapshot, "detached 445 fields")
	var read_only: String = s.export_save_payload().payload
	var cycle := []; cycle.append(cycle)
	for bad: Variant in [null, false, 0.0, "0", -1, 90, 9223372036854775807, [], {}, cycle, s, RID()]:
		check(rejected(s.get_reserve_summary(bad)) and rejected(s.get_reserve_fields(bad)) and rejected(s.get_reserve_code(bad)), "strict read index")
		check(rejected(s.swap_reserve(0, bad)) and rejected(s.copy_reserve(0, bad, "full", 1)), "strict reserve index")
	for bad: Variant in [true, 9.0, "1", null, -1, 10, cycle, s]:
		check(rejected(s.swap_reserve(bad, 89)) and rejected(s.copy_reserve(bad, 89, "hair", 1)), "strict main index")
	for bad: Variant in [0, 4, true, 1.0, "2", cycle]: check(rejected(s.copy_reserve(0, 89, "colors", bad)), "strict color policy")
	for bad: Variant in [1, null, true, "all", cycle]: check(rejected(s.copy_reserve(0, 89, bad, 1)), "strict mask")
	cycle.clear()
	check(s.export_save_payload().payload == read_only, "no mutation on rejection")
	check(s.set_compat_mode("legacy").ok and s.set_active_slot(9).ok and s.set_background(31).ok and s.set_foreground(40).ok, "global state")
	var paste := PackedStringArray(s.export_offline_code(9).code.split("|"))
	paste[20] = "4"
	check(s.import_offline_code(9,"|".join(paste),"full",1).ok, "legacy auxiliary state")
	check(s.set_fields(9, {0:"  Main\nOC", 20:3, 22:4, 43:2, 279:"0xabcdef", 346:"0xB19A63", 444:"0x352E2B"}).ok, "late and non-palette fields")
	var outgoing: Dictionary = s.get_all_fields(9).fields
	var historic := PackedStringArray(["editor-v1|legacy|9|31|40"])
	for i in 10:
		var cs: PackedStringArray = s.export_offline_code(i).code.split("|")
		for k in range(279,445): cs[k] = "0x" + cs[k]
		historic.append(("1|4|" if i == 9 else "0||") + "|".join(cs))
	check(s.swap_reserve(9,89).ok and s.get_active_slot() == 9, "swap without changing selection")
	check(s.get_reserve_fields(89).fields == outgoing and s.get_all_fields(9).fields == snapshot, "complete two-way swap")
	check(s.get_reserve_summaries().summaries[89].label == outgoing.displayName, "outgoing label")
	check(s.copy_reserve(0,89,"clothes",1).ok and s.get_field(0,346).value == "0xB19A63" and s.get_field(0,0).value != outgoing.displayName, "clothes without clipboard gates")
	check(s.copy_reserve(0,89,"full",1).ok and s.get_all_fields(0).fields == outgoing and s.get_reserve_fields(89).fields == outgoing, "full copy without changing source")
	var saved: String = s.export_save_payload().payload
	var records := saved.split("¦")
	if not check(records.size() == 101 and records[0] == "editor-v2|legacy|9|31|40" and records[10].begins_with("1|4|"), "v2 header and metadata"): return
	check(records[100] == outgoing.displayName + "|" + s.get_reserve_code(89).code, "label and offline form")
	var fresh = ClassDB.instantiate(&"CharaEditorSession")
	check(fresh.import_save_payload(saved).ok and fresh.export_save_payload().payload == saved, "fresh instance roundtrip")
	var fail: Dictionary = fresh.import_save_payload(saved + "z")
	check(rejected(fail) and fail.slot == 89 and fail.index == 444 and fresh.export_save_payload().payload == saved, "zero-based diagnostic and atomic late rejection")
	check(fresh.import_save_payload("¦".join(historic)).ok, "historical ten-slot migration")
	check(fresh.get_all_fields(9).fields == outgoing and fresh.get_slot_summary(9).code_applied and fresh.get_reserve_fields(89).fields == snapshot, "migration without discarded metadata or stale reserves")
	historic[0] = "editor-v2|legacy|9|31|40"
	check(fresh.export_save_payload().payload.split("¦").slice(0,11) == historic, "first ten records unchanged")

func _initialize() -> void:
	if check(GDExtensionManager.load_extension("res://reserves.gdextension") in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED], "load debug extension"):
		exercise()
	print("RESERVES_FFI checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
