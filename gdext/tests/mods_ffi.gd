extends SceneTree

var checks := 0
var failures := 0

func check(test: bool, reason: String) -> void:
	checks += 1
	if not test:
		failures += 1
		push_error(reason)

func rejected(d: Dictionary) -> bool:
	return d.get("ok") == false and d.get("error") is String and not d.error.is_empty()

func exercise() -> void:
	var editor = ClassDB.instantiate(&"CharaEditorSession")
	var engine = ClassDB.instantiate(&"CharaEngine")
	var add := {"ref":"a:shoes","category":"shoes","mode":"add","target_id":89,"scale":1.5,"offset":[2,-3],"flip_x":true,"channels":["base","sub","outline"],"tintable":true}
	var paint := add.merged({"ref":"a:object","category":"object","mode":"override","target_id":1,"channels":["image"],"tintable":false},true)
	var higher := paint.merged({"ref":"b:object"},true)
	var entries: Array[Dictionary] = [add,paint,higher]
	var cycle := []; cycle.append(cycle)
	for native: Variant in [editor,engine]:
		check(native.set_mod_catalog(entries).ok,"install typed array")
		var domain: Dictionary = native.get_effective_range("shoes")
		check(domain.ok and domain.min == 0 and domain.max == 89 and domain.vanilla_max == 88,"native ranges")
		for invalid: Variant in [null, true, {}, 1.0, cycle, [cycle], [null], PackedStringArray(["a"]), [add,add], [add,paint,{}]]:
			check(rejected(native.set_mod_catalog(invalid)),"invalid catalog")
		for pair: Array in [["ref",cycle],["ref","a:../x"],["ref","a:b:c"],["ref","B:add"],["category","missing"],["mode",1],["target_id",89.0],["target_id",true],["target_id",91],["target_id",88],["target_id",9223372036854775807],["scale",NAN],["scale",INF],["scale",0.0],["scale",10001.0],["offset",[1]],["offset",[INF,0]],["offset",[1000001,0]],["offset",[{},0]],["channels",["base","sub","base"]],["channels",cycle],["tintable",1],["tintable",false],["flip_x",0]]:
			var bad := add.duplicate(); bad[pair[0]] = pair[1]
			check(rejected(native.set_mod_catalog([bad])),"strict: " + pair[0])
		for invalid: Variant in [null,cycle,&"shoes",1,"unknown"]:
			check(rejected(native.get_effective_range(invalid)),"strict category")
		check(native.get_effective_range("shoes").max == 89,"atomic on late error")
	cycle.clear()
	entries.clear(); higher.ref = "mutated:outside"
	var ink := {"base":"0x102030","sub":"0x405060","outline":"0x708090","show_outline":true,"tint_rgb":"0x000000","tint_step":0}
	var res: Dictionary = engine.compose_mod_item("object",1,ink)
	check(res.ok and res.draw_list.items[0].mod_resource == "b:object/image", "last override wins and no retained Variant")
	var part: Dictionary = res.draw_list.items[0]
	check(part.symbol_id == 0 and part.is_image and part.color_transform.multipliers == [1.,1.,1.,1.] and part.matrix.a == -1.5 and part.matrix.d == 1.5 and part.matrix.tx == 2 and part.matrix.ty == -3,"no SWF collision, PNG local transform, neutral paint")
	var inked: Dictionary = engine.compose_mod_item("shoes",89,ink)
	check(inked.ok and inked.draw_list.items.size() == 3 and inked.draw_list.items[0].color_transform.offsets == [16.,32.,48.,0.] and inked.draw_list.items[2].mod_resource == "a:shoes/outline","three tinted layers")
	var no_outline: Dictionary = engine.compose_mod_item("shoes",89,ink.merged({"show_outline":false},true))
	check(no_outline.ok and no_outline.draw_list.items.size() == 2,"outline switch")
	for bad: Variant in [null, false, {"base":"0x000000"}, ink.merged({"tint_step":21},true), ink.merged({"tint_step":2.5},true), ink.merged({"show_outline":1},true), ink.merged({"outline":"FFFFFFFF"},true)]:
		check(rejected(engine.compose_mod_item("shoes",89,bad)),"strict item appearance")
	check(rejected(engine.compose_mod_item("shoes",89.0,ink)) and rejected(engine.compose_mod_item("shoes",88,ink)),"strict item resolution")
	check(editor.set_field(9,52,89).ok and not editor.export_offline_code(9).ok and editor.swap_reserve(9,89).ok,"additive editable but not portable")
	check(editor.copy_reserve(0,89,"full",1).ok and editor.export_offline_code(9).ok,"copy runtime item; vanilla unchanged")
	var saved: String = editor.export_save_payload().payload
	check(editor.reset_slot(0).ok and editor.import_save_payload(saved).ok and editor.export_save_payload().payload == saved,"local roundtrip")
	check(editor.get_effective_range("shoes").max == 89 and editor.get_field(0,52).value == 89 and editor.get_reserve_fields(89).fields.farShoeId == 89,"reserve, live, catalog preserved")
	check(editor.get_field_catalog()[52].max == 89 and editor.get_field_catalog()[51].max == 89,"both shoe fields have extended bound")
	for native: Variant in [engine,editor]:
		check(native.set_mod_catalog([]).ok and native.get_effective_range("shoes").max == 88,"clear catalog")
	check(rejected(engine.compose_mod_item("object",1,ink)) and rejected(editor.set_field(0,51,89)),"unloaded entries inaccessible")

func _initialize() -> void:
	var loaded := GDExtensionManager.load_extension("res://mods.gdextension")
	check(loaded in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED],"load debug DLL")
	if failures == 0: exercise()
	print("MODS_FFI checks=%d failures=%d" % [checks,failures]); quit(1 if failures else 0)
