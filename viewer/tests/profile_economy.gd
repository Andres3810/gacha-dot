extends SceneTree

const Fixture = preload("res://tests/economy_fixture.gd")
const Profile = Fixture.Profile
const HOME := "res://home/home.tscn"
const REOPEN := "--economy-reopen"
var failures := 0


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func _initialize() -> void:
	run.call_deferred()


func combat_inventory(folder: String) -> void:
	var p := Profile.new()
	p.path = folder.path_join("combat.json")
	var empty := JSON.stringify(Profile.initial(false),"\t")+"\n"
	check(Profile.Store.write_text(p.path,empty).is_empty() and p.restore().is_empty() and [p.data.gems,p.data.gold,p.data.bits]==[0,0,0] and FileAccess.get_file_as_string(p.path)==empty,"Una cuenta existente a cero no recibe bienvenida ni se reescribe")
	var old := {"schemaVersion":1, "account_xp":7, "gems":19, "gold":23, "tickets":5, "bits":31,
		"records":{"dance":{"easy":2,"hard":9}, "whack":{"easy":0,"hard":0}, "usagi":{"easy":0,"hard":0}, "memory":{"easy":0,"hard":0}}}
	for with_exchange: bool in [false, true]:
		if with_exchange: old.exchange_units = {"31":4}
		var text := JSON.stringify(old)
		check(Profile.Store.write_text(p.path, text).is_empty() and p.restore().is_empty() and FileAccess.get_file_as_string(p.path) == text, "Leer esquema 1 sin migración en disco")
		check(p.data.materials == [0,0,0,0,0,0,0,0,0] and p.data.combat_units.is_empty() and p.data.exchange_units == old.get("exchange_units", {}), "Inventario ausente no siembra el de la demo")
	var before := [13,12,11,10,9,8,7,6,5]
	var paid := {"ok":true, "earned_xp":10, "gems":11, "clear_bonus":10, "gold":237, "copy":null,
		"snapshot":{"settled":true, "profile":{"materials":[14,12,11,12,9,8,10,6,5], "gems":99999999, "gold":999, "bits":888, "account_xp":649950}}}
	check(p.combat_receipt(paid, before).is_empty() and p.restore().is_empty(), "Liquidar y reabrir recibo nativo")
	check(p.data.materials == [1,0,0,2,0,0,3,0,0] and p.data.combat_units.is_empty(), "Sólo diferencias por tipo, no stock de la demo")
	check([p.data.gems,p.data.gold,p.data.account_xp,p.data.bits,p.data.tickets] == [30,260,17,31,5] and p.data.records == old.records and p.data.exchange_units == old.exchange_units, "El bono está incluido; conserva récords, canje, bits y tickets")
	var loss := {"ok":true, "earned_xp":0, "gems":0, "gold":0, "copy":260, "items_visible":false,
		"snapshot":{"settled":true, "outcome":"defeat", "shadow_card":{"featured":258}, "profile":{"materials":before}}}
	check(p.combat_receipt(loss, before).is_empty() and p.restore().is_empty() and p.data.combat_units == {"260":0}, "La primera copia efectiva es LB0, incluso en derrota Legacy; no usar el retrato")
	var seed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p.path))
	seed.combat_units["260"] = 19
	seed.materials[0] = Profile.CAP
	seed.materials[6] = str(Profile.SAFE_JSON_INT + 2)
	seed.materials[8] = str(Profile.MAX_INT)
	seed.gold = Profile.CAP
	check(Profile.Store.write_text(p.path, JSON.stringify(seed)).is_empty() and p.restore().is_empty(), "Semilla en los límites")
	paid.copy = 260
	check(p.combat_receipt(paid, before).is_empty() and p.combat_receipt(loss, before).is_empty() and p.restore().is_empty(), "La copia llega a LB20 sin excederlo")
	check(p.data.combat_units == {"260":20} and p.data.gold == Profile.CAP+237 and p.data.materials[0] == Profile.CAP+1 and p.data.materials[6] == Profile.SAFE_JSON_INT+5, "Sin tope al cobrar ni pérdida de precisión JSON")
	var saved := FileAccess.get_file_as_string(p.path)
	var unchanged := p.data.duplicate(true)
	var invalid := paid.duplicate(true)
	invalid.snapshot.profile.materials[8] += 1
	check(not p.combat_receipt(invalid, before).is_empty(), "Desborde del último material")
	for field: Array in [["copy",0],["copy",278],["copy",1.5],["gold",-1],["earned_xp",Profile.MAX_INT],["ok",false],["ok",1]]:
		invalid = paid.duplicate(true); invalid[field[0]] = field[1]
		check(not p.combat_receipt(invalid, before).is_empty(), "Campo inválido: %s" % field[0])
	for bad_stock: Variant in [null, [14], [14,12,11,12,9,8,10,6,4], [14,12,11,12,9,8,"10",6,5]]:
		invalid = paid.duplicate(true); invalid.snapshot.profile.materials = bad_stock
		check(not p.combat_receipt(invalid, before).is_empty(), "Stock incompleto, decreciente o no entero")
	invalid = paid.duplicate(true)
	invalid.erase("ok"); invalid.erase("snapshot")
	check(not p.combat_receipt(paid).is_empty() and not p.combat_receipt({"reward":invalid}).is_empty() and not p.combat_receipt(invalid).is_empty(), "Ni instantánea sin base ni premio de preview son cobros")
	check(p.data == unchanged and FileAccess.get_file_as_string(p.path) == saved, "Un recibo rechazado no publica ninguna parte")
	p.enter_home()
	check(p.data.gold == Profile.CAP and p.data.materials == [Profile.CAP,0,0,4,0,0,Profile.CAP,0,Profile.CAP] and FileAccess.get_file_as_string(p.path) == saved, "Inicio limita en RAM sin reescribir el recibo")
	for field: Array in [["materials",null],["materials",[0]],["materials",[0,0,0,0,0,0,0,0,-1]],["combat_units",{"278":1}],["combat_units",{"260":21}]]:
		var broken := seed.duplicate(true); broken[field[0]] = field[1]
		var text := JSON.stringify(broken)
		check(Profile.Store.write_text(p.path, text).is_empty() and not p.restore().is_empty() and not p.combat_receipt(paid, before).is_empty() and FileAccess.get_file_as_string(p.path) == text, "Conservar inventario histórico inválido sin sobrescribir")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == REOPEN:
		var restored := Fixture.install(self, args[1])
		var home = load(HOME).instantiate()
		home.bundle.config_path = args[1].path_join("no-bundle.json")
		home.store.save_path = args[1].path_join("no-slots.dat")
		root.add_child(home)
		check(home.account == restored.progress() and home.get_node("%EconomyText").text.contains("22,348") and is_equal_approx(home.get_node("%EconomyBar").value,25.0/150), "Home tras reinicio muestra cifras reales sin depender de DLL ni arte")
		home.free()
		if not failures: print("Home reopened OK")
		quit(1 if failures else 0); return
	var temp := DirAccess.create_temp("profile-economy-")
	var folder := temp.get_current_dir()
	combat_inventory(folder)
	var initial := Fixture.install(self, folder)
	check([initial.data.gems,initial.data.gold,initial.data.bits,initial.data.tickets] == [10000,80000,1500,0], "Saldo de bienvenida de una cuenta sin archivo")
	if not check(initial.issue.is_empty() and not FileAccess.file_exists(initial.path), "Un perfil nuevo no escribe en disco por consultarlo"):
		quit(1); return
	for name: String in ["save_slots.dat", "audio_preferences.json", "home_bundle.json"]:
		check(Profile.Store.write_text(folder.path_join(name), "sentinel").is_empty(), "Preparar almacenamiento independiente")
	initial.data.tickets = 7
	check(initial.arcade_receipt("whack", "hard", 20, {"bits":40,"gems":1}).is_empty(), "Premio arcade")
	check(initial.arcade_receipt("whack", "hard", 20, {"bits":40,"gems":1}).is_empty(), "Nueva partida empatada también paga")
	check(initial.arcade_receipt("memory", "easy", 10, {"bits":30,"gems":1}).is_empty(), "Otro juego preserva el récord anterior")
	check(initial.combat_receipt({"earned_xp":125,"gems":12345,"gold":5000,"clear_bonus":10}).is_empty(), "Recibo del combate sin sumar el bono dos veces")
	var resumed := Fixture.install(self, folder)
	check(resumed != initial and resumed.data == initial.data and resumed.issue.is_empty(), "Nueva instancia recarga el mismo perfil")
	var p := resumed.progress()
	check([p.gems,p.gold,p.bits,p.tickets,p.account_xp,p.level,p.xp_remaining] == [22348,85000,1610,7,125,2,125] and is_equal_approx(p.xp_ratio,25.0/150), "Divisas compartidas, XP restante y fracción ganada")
	check(resumed.data.records.whack == {"easy":0,"hard":20} and resumed.data.records.memory == {"easy":10,"hard":0}, "Récords independientes de modo/juego")
	var output := []
	var cmd := ["--headless", "--quit-after", "120", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", REOPEN, folder]
	var status := OS.execute(OS.get_executable_path(), cmd, output, true)
	check(status == 0 and "".join(output).contains("Home reopened OK"), "Nuevo proceso: " + "".join(output))
	for name: String in ["save_slots.dat", "audio_preferences.json", "home_bundle.json"]:
		check(FileAccess.get_file_as_string(folder.path_join(name)) == "sentinel", "No se modifica " + name)
	var saved := FileAccess.get_file_as_string(resumed.path)
	check(not resumed.exchange(31).is_empty() and not resumed.exchange(1).is_empty() and FileAccess.get_file_as_string(resumed.path) == saved,"Insufficient Bits or unknown unit: no write")
	resumed.data.bits = 23000
	for n in 21:
		check(resumed.exchange(250).is_empty() and resumed.data.exchange_units["250"] == n and resumed.data.bits == 20000-1000*n,"First acquisition and repeated copies")
	saved = FileAccess.get_file_as_string(resumed.path)
	resumed.data.bits = 3000
	check(not resumed.exchange(250).is_empty() and resumed.data.bits == 3000 and FileAccess.get_file_as_string(resumed.path) == saved,"LB20 rejects without debit")
	resumed.data.gems = Profile.CAP + 10
	resumed.enter_home()
	check(resumed.data.gems == Profile.CAP and FileAccess.get_file_as_string(resumed.path) == saved, "El tope de Inicio no reescribe el recibo")
	resumed.data.account_xp = 9079950
	p = resumed.progress()
	check(p.level == 200 and p.xp_remaining == Profile.CAP and p.xp_ratio == 0.0, "Tramo DJ terminal")
	resumed.data.account_xp += Profile.CAP + 5
	p = resumed.progress()
	check(p.level == 200 and p.xp_remaining == -5 and p.xp_ratio > 1.0, "Sin tope ficticio de XP en el nivel terminal")
	resumed.data.bits = 9007199254740993
	check(resumed.combat_receipt({"earned_xp":0,"gems":0,"gold":0}).is_empty() and resumed.restore().is_empty() and resumed.data.bits == 9007199254740993, "JSON no pierde precisión entera")
	for bad: String in ["{", '{"schemaVersion":42}', JSON.stringify(Profile.initial().merged({"gold":-1},true))]:
		check(Profile.Store.write_text(resumed.path, bad).is_empty(), "Preparar perfil inválido")
		var protected_profile := Fixture.install(self, folder)
		check(not protected_profile.issue.is_empty() and not protected_profile.arcade_receipt("usagi","easy",5,{"bits":15,"gems":1}).is_empty() and FileAccess.get_file_as_string(resumed.path) == bad, "Un perfil inválido no se restaura parcialmente ni se pisa")
	var no_folder := Fixture.install(self, folder, "missing/sub/profile.json")
	no_folder.data.bits = 3000
	check(not no_folder.exchange(31).is_empty() and no_folder.data.bits == 3000 and no_folder.data.exchange_units.is_empty(),"Write failure publishes neither debit nor unit")
	check(not no_folder.combat_receipt({"earned_xp":10,"gems":3,"gold":7}).is_empty() and no_folder.data.account_xp == 0 and not FileAccess.file_exists(no_folder.path), "Fallo de escritura sin publicar saldo parcial")
	print("Economía persistente, reinicio y Home: %d fallo(s)" % failures)
	quit(1 if failures else 0)
