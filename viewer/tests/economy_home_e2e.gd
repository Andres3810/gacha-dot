extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Fixture = preload("res://tests/economy_fixture.gd")
const WHACK := "Mascot Whack!"
const COMBAT := "Battle"
const REOPEN := "--check-saved-home"
const CHILD_OK := "Home E2E reopened OK"
var folder := ""
var failures := 0
var gems := 17
var gold := 31
var xp := 12
var bits := 7
var best := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func isolate(node: Node) -> void:
	if "bundle" in node: node.bundle.config_path = folder.path_join("bundle.json")
	if node.scene_file_path == Nav.HOME: node.store.save_path = folder.path_join("slots.dat")


func arrived(path: String) -> bool:
	for i in 15:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
	return check(false, "No se abrió " + path)


func click(button: Button) -> bool:
	if not check(button != null and button.is_visible_in_tree() and not button.disabled, "Botón no disponible: %s" % button): return false
	var point := button.get_global_rect().get_center()
	if not check(root.get_visible_rect().has_point(point), "Botón fuera de pantalla: " + button.name): return false
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	return true


func home_balance() -> bool:
	var label: Label = current_scene.get_node("%EconomyText")
	var expected := "Gems %d · Gold %d\nLevel 1 · %d XP to go" % [gems, gold, 100-xp]
	var bar: ProgressBar = current_scene.get_node("%EconomyBar")
	return check(label.is_visible_in_tree() and label.text == expected and bar.is_visible_in_tree() and is_equal_approx(bar.value, xp/100.0), "Home: esperaba %s; muestra %s, barra %s" % [expected, label.text, bar.value])


func return_home() -> bool:
	var back: Button = current_scene.get_node("%BackToHub")
	var arcade := current_scene.has_meta(Nav.RETURN_ARCADE)
	if not check(back.text == ("Back to Mini Games" if arcade else "Back to Home"), "El juego perdió el origen") or not click(back): return false
	if not await arrived(Nav.HOME): return false
	if arcade:
		var menu = current_scene.get_node("%GamePanel")
		if not check(menu.visible and menu.balance.text.contains(str(bits)), "Retorno al menú con el saldo acreditado"): return false
		menu.close()
		await process_frame
	return home_balance()


func reopen() -> bool:
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--quit-after", "180"])
	if DisplayServer.get_name() == "headless": args.append("--headless")
	else: args.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy"])
	args.append_array(["--script", get_script().resource_path, "--", REOPEN, folder, str(gems), str(gold), str(xp), str(bits), str(best)])
	var output := []
	var status := OS.execute(OS.get_executable_path(), args, output, true)
	return check(status == 0 and "".join(output).contains(CHILD_OK), "Reinicio en un proceso nuevo: " + "".join(output))


func arcade_trip() -> bool:
	if not click(current_scene.get_node("%Minigames")): return false
	await process_frame
	var choice: Button
	for b: Button in current_scene.get_node("%Games").get_children():
		if b.text == WHACK: choice = b
	if not click(choice): return false
	if not Nav.can_use(&"MascotWhackSession"):
		var panel = current_scene.get_node("%GamePanel")
		if not check(panel.notice.text.ends_with(" is unavailable."), "Aviso de arcade sin DLL"): return false
		panel.close()
		return true
	if not await arrived(Nav.GAMES[WHACK][0]): return false
	var game = current_scene
	game.seed = 472
	game.tick_hz = 32
	if not click(game.get_node("%Start")): return false
	if not check(game.is_processing(), "Iniciar no abrió el tablero: " + game.get_node("%HUD").text): return false
	# Entregar un tick exacto entre acciones de puntero, sin invocar la liquidación.
	game.set_process(false)
	var hitting := true
	for i in 1000:
		if game.get_node("%Result").visible: break
		if hitting and game.get_node("%HUD").text.get_slice("|", 1).strip_edges().trim_prefix("Score: ").to_int() >= 20: hitting = false
		if hitting:
			for hole: Button in game.get_node("%Board").get_children():
				if hole.text.contains("Mascot"):
					if not click(hole): return false
					break
		game._process(1.0/32)
	var message: Label = game.get_node("%Message")
	var receipt := RegEx.create_from_string(r"(\d+) points\nReward collected: (\d+) bits · (\d+) gems").search(message.text)
	if not check(message.is_visible_in_tree() and receipt != null, "Resultado de Whack: %s · %s" % [message.text,game.get_node("%HUD").text]): return false
	best = receipt.get_string(1).to_int()
	if not check(best >= 20 and receipt.get_string(2).to_int() == best and receipt.get_string(3).to_int() == floori(best/20.0), "Importes del recibo arcade: " + message.text): return false
	gems += receipt.get_string(3).to_int()
	bits += best
	var wallet: Label = game.get_node("%Wallet")
	if not check(wallet.text.contains("Easy best: %d" % best) and wallet.text.contains("%d bits · %d gems" % [bits,gems]), "Saldo y récord tras el cobro arcade"): return false
	await process_frame
	return await return_home() and reopen()


func combat_trip() -> bool:
	if not click(current_scene.get_node("%Combat")): return false
	if not Nav.can_use(&"CombatSession"):
		return check(current_scene.get_node("%Toast").text == "Battle is unavailable.", "Aviso de combate sin DLL")
	if not await arrived(Nav.GAMES[COMBAT][0]): return false
	var game = current_scene
	if not click(game.get_node("%SelectStage")): return false
	await process_frame
	if not click(game.get_node("%Start")): return false
	var settle: Button = game.get_node("%Settle")
	for i in 180:
		await process_frame
		if not settle.disabled: break
		var wait: Button = game.get_node("%Wait")
		if not click(wait if wait.is_visible_in_tree() and not wait.disabled else game.get_node("%Step")): return false
	if not click(settle): return false
	var receipt: Label = game.get_node("%Receipt")
	var match_text := RegEx.create_from_string(r"Reward collected · (\d+) XP · (\d+) gems \(bonus \d+\) · (\d+) gold").search(receipt.text)
	if not check(receipt.is_visible_in_tree() and match_text != null and settle.disabled, "Recibo de batalla: " + receipt.text): return false
	var earned := match_text.get_string(1).to_int()
	var paid_gems := match_text.get_string(2).to_int()
	var paid_gold := match_text.get_string(3).to_int()
	if not check(earned == 10 and paid_gems > 0 and paid_gold > 0, "Se esperaba una victoria con premio positivo"): return false
	xp += earned
	gems += paid_gems
	gold += paid_gold
	await process_frame
	return await return_home() and reopen()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var child := args.size() == 7 and args[0] == REOPEN
	var temp: DirAccess
	if child:
		folder = args[1]
		gems = args[2].to_int(); gold = args[3].to_int(); xp = args[4].to_int()
		bits = args[5].to_int(); best = args[6].to_int()
	else:
		temp = DirAccess.create_temp("home-economy-e2e-")
		if not check(temp != null, "Crear directorio aislado"): quit(1); return
		folder = temp.get_current_dir()
		var seed_profile := Fixture.Profile.initial()
		seed_profile.merge({"gems":gems, "gold":gold, "account_xp":xp, "bits":bits}, true)
		if not check(Fixture.Profile.Store.write_text(folder.path_join("profile_economy.json"), JSON.stringify(seed_profile)).is_empty(), "Crear perfil inicial sintético"): quit(1); return
	var profile := Fixture.install(self, folder)
	node_added.connect(isolate)
	root.size = Vector2i(1280, 960)
	if change_scene_to_file(Nav.HOME) == OK and await arrived(Nav.HOME) and home_balance():
		if child:
			if check(profile.issue.is_empty() and profile.data.bits == bits and profile.data.records.whack.easy == best, "Bits y récord tras reiniciar"): print(CHILD_OK)
		elif await arcade_trip() and await combat_trip():
			if best == 0 and xp == 12:
				print("Sin DLL: se omiten sólo las simulaciones; se comprueban los avisos, Home y el reinicio.")
				reopen()
			if not failures: print("Home E2E: gemas=%d oro=%d XP=%d bits=%d récord=%d" % [gems,gold,xp,bits,best])
	else: check(false, "Home inicial no disponible")
	if current_scene != null: current_scene.free()
	quit(1 if failures else 0)
