extends SceneTree

const SCENE = preload("res://combat/combat.tscn")
const UI = preload("res://combat/combat.gd")
var ui: UI
var failures := 0


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func btn(n: String) -> Button:
	return ui.get_node("%" + n)


func click(n: String) -> bool:
	var button := btn(n)
	if not check(button.is_visible_in_tree() and not button.disabled, "Botón no disponible: " + n): return false
	button.pressed.emit()
	return true


func choose(n: String, id: int) -> void:
	var option: OptionButton = ui.get_node("%" + n)
	var index := option.get_item_index(id)
	if check(index >= 0 and not option.disabled, "Opción %s %d" % [n,id]):
		option.select(index)
		option.item_selected.emit(index)


func save_image() -> Dictionary:
	return ui.session.call(&"emit_save").save


func advance_until(destination: String) -> bool:
	for i in 160:
		if ui.next_event == destination: return true
		if ui.prep_error or not click("Wait" if ui.next_event == "side_delay_tick" else "Step"): return false
	return check(false, "No se alcanzó el callback: " + destination)


func presentation() -> bool:
	for fast in [false, true]:
		ui.new_demo()
		choose("Pick",1)
		if not click("SelectStage") or not click("Start"): return false
		ui.presentation_tick()
		check(ui.board.outcome == null and ui.board.battle.wave == 1 and ui.next_event == "enable_input", "First tick prepares, never finishes")
		for i in 30:
			if ui.next_event != "enable_input": break
			ui.presentation_tick()
		if not check(ui.next_event == "dispatch", "Opening transition enabled input"): return false
		check(not ui.board.profile.settings.auto and not ui.board.profile.settings.fast, "Manual 1x at entry")
		ui.aux_step("settings", {"repeat":false, "auto":false, "fast":fast})
		var ticks := 0
		while ui.next_event == "dispatch" and ticks < 40:
			ui.presentation_tick(); ticks += 1
		if not check(ticks == (16 if fast else 32) and ui.next_event == "basic_impact", "Opening manual window and speed"): return false
		var impact_target := ui.board.battle.marked_enemy as int
		var hp: int = ui.board.battle.enemies[impact_target-1].hp
		ui.presentation_tick()
		check(ui.board.battle.enemies[impact_target-1].hp == hp and ui.board.battle.pending == null and ui.action_events[0].kind == "basic", "Attack remains visible before impact, MP pulse does not erase it")
		if fast:
			ui.aux_step("settings", {"repeat":false, "auto":true, "fast":true})
			check(ui.allies[1].disabled, "Auto disables the manual receiver")
		else:
			if not check(not ui.allies[1].disabled, "Can queue a manual skill while a basic attack is playing"): return false
			ui.allies[1].pressed.emit()
			check(ui.board.battle.pending == 2 and ui.board.battle.mp.ready[1] == 360, "Skill queued, not charged on click")
		for i in 40:
			ui.presentation_tick()
			if ui.next_event == "play_skill_animation": break
		var caster := 1 if fast else 2
		check(ui.next_event == "play_skill_animation" and ui.board.battle.mp.ready[caster-1] == 0, "Manual selection vs first eligible in auto")
	ui.new_demo()
	return true


func story() -> bool:
	var initial: Dictionary = save_image()
	ui.get_node("%Seed").text = "3.7"
	click("NewDemo")
	check(ui.get_node("%Notice").text.contains("Invalid seed") and save_image() == initial, "semilla inválida preserva la sesión")
	ui.get_node("%Seed").text = "472"
	choose("Pick",2)
	click("SelectStage")
	check(ui.get_node("%Notice").text.contains("has no card yet") and ui.board.stage == null and btn("Start").disabled, "Historia no interpola")
	ui.get_node("%Row").text = '{"level":1.5,"xp":10,"waves":[[1,0,0,0,0],[2,0,0,0,0]]}'
	click("SelectStage")
	check(ui.board.stage == null and save_image() == initial, "JSON fraccionario no se trunca")
	choose("Pick",1)
	click("Example")
	click("SelectStage")
	click("Rebuild")
	click("Start")
	if not advance_until("dispatch"): return false
	check(ui.get_node("%HUD").text.contains("DEF bonus 10") and ui.allies[1].text.contains("Heal 21"), "formación previa y cura visibles")
	ui.enemies[1].pressed.emit()
	check(ui.board.battle.marked_enemy == 2, "marcar enemigo desde su fila")
	if not check(not ui.allies[1].disabled, "cura elegible"): return false
	ui.allies[1].pressed.emit()
	click("Step")
	check(ui.next_event == "play_skill_animation" and ui.board.battle.mp.ready[1] == 0 and btn("MP").disabled, "activa elegida consumió MP y recarga")
	if not advance_until("basic_impact"): return false
	click("MP")
	check(ui.board.battle.mp.ready[1] == 1 and ui.next_event == "basic_impact", "pulso MP no sustituye al impacto pendiente")
	if not advance_until(""): return false
	check(ui.board.outcome == "victory" and ui.board.battle.wave == 2 and not ui.board.settled, "dos ondas y victoria real antes de pagar")
	var old := save_image()
	var initial_stock: Array = ui.board.profile.materials.duplicate()
	click("Preview")
	click("Preview")
	check(save_image() == old and not FileAccess.file_exists(ui.economy.path) and ui.get_node("%Receipt").text.contains("not collected"), "preview no cobra")
	var before_gems: int = ui.economy.data.gems; var before_gold: int = ui.economy.data.gold
	click("Settle")
	var paid: Dictionary = ui.receipt
	check(ui.economy.restore().is_empty() and ui.economy.data.gems == before_gems+paid.gems and ui.economy.data.gold == before_gold+paid.gold and ui.economy.data.account_xp == 10, "Economía persistente: sólo el recibo, sin saldos de la demo ni duplicar el bono")
	var settled_profile := FileAccess.get_file_as_string(ui.economy.path)
	for i in initial_stock.size():
		check(ui.economy.data.materials[i] == paid.snapshot.profile.materials[i] - initial_stock[i], "Stock persistente del tipo %d" % (i+1))
	var paid_gems: int = ui.board.profile.gems
	check(paid.earned_xp == 10 and paid.gems > 0 and paid_gems == 99999999 + paid.gems and save_image() == paid.save and
		ui.get_node("%Receipt").text.contains("Reward collected"), "recibo emitido y saldo sobre tope")
	check(btn("Settle").disabled, "no hay segundo cobro en UI")
	btn("Settle").pressed.emit()
	check(save_image() == paid.save and ui.receipt == paid and FileAccess.get_file_as_string(ui.economy.path) == settled_profile, "doble señal tampoco cobra")
	click("Retry")
	check(ui.board.profile.gems == paid_gems and save_image() == paid.save, "retry no pasa por inicio")
	click("Step")
	click("Exit")
	click("No")
	check(ui.board.outcome == null, "cancelar abandono no termina la batalla")
	click("Exit")
	click("Yes")
	click("Step")
	click("Settle")
	click("Home")
	var report: String = ui.get_node("%Receipt").text
	check(ui.board.phase == "menu" and ui.board.profile.gems == 99999999 and report.contains("Before: Gems " + UI.Numbers.grouped(paid_gems)) and
		report.contains("Start: Gems 99,999,999") and report.contains("materials") and report.contains("copies"), "antes/después de enter_home")
	return true


func modes_and_faults() -> bool:
	choose("Mode",1)
	choose("TowerSet",2)
	choose("Pick",4)
	click("SelectStage")
	check(ui.get_node("%Card").text.contains("set 2 · route 4 · floor 1"), "selección de conjunto y ruta")
	choose("Mode",4)
	click("SelectStage")
	click("Start")
	click("Step")
	check(ui.prep_error == 2109 and ui.get_node("%Notice").text == "No previous encounter. No reward was collected." and ui.board.phase == "fault" and btn("Settle").disabled and btn("Step").disabled, "000 frío sin liquidación")
	click("Home")
	choose("Mode",3)
	choose("Pick",9)
	click("SelectStage")
	click("Difficulty")
	click("ResetSeries")
	check(ui.board.shadow_card.difficulty == "hard" and ui.board.shadow_card.tries == 3, "dificultad y reset de la ficha 9")
	choose("Mode",4)
	click("SelectStage")
	click("Start")
	click("Step")
	check(ui.get_node("%Notice").text == "No opponent appeared." and ui.board.ram.body_frames[0] == 101 and ui.board.battle.enemies[0].hp == 0, "000 en caliente no sustituye el cuerpo")
	if not advance_until(""): return false
	click("Settle")
	check(ui.receipt.secret00, "victoria del cuerpo vacío después de impacto")
	click("Home")
	for compat in [0,1]:
		choose("Compat",compat)
		click("NewDemo")
		choose("Mode",2)
		choose("Pick",3 + compat)
		click("SelectStage")
		click("Start")
		for i in 160:
			if ui.prep_error: break
			if not click("Wait" if ui.next_event == "side_delay_tick" else "Step"): return false
		var message: String = ui.get_node("%Notice").text
		check(ui.prep_error == 1065 and message == "This wave cannot be played. Choose another encounter." and
			ui.board.phase == ("fault" if compat == 0 else "fighting") and ui.board.outcome == null and btn("Settle").disabled, "1065 conserva ambos modos sin mostrar el diagnóstico técnico")
	return true


func shadows() -> bool:
	choose("Compat",0)
	click("NewDemo")
	choose("Mode",3)
	click("SelectStage")
	click("Start")
	click("Step")
	click("Step")
	check(not btn("Repeat").disabled, "repetición disponible con entrada habilitada")
	btn("Repeat").button_pressed = true
	click("Exit")
	click("Yes")
	click("Step")
	click("Preview")
	click("Settle")
	var saved := save_image()
	check(ui.receipt.copy == 36 and ui.board.repeat_left == 75 and ui.board.shadow_card.tries == 2, "copia concedida antes del contador")
	var lb: int = ui.economy.data.combat_units.get("36", -1)
	check(lb >= 0 and ui.economy.restore().is_empty() and ui.economy.data.combat_units.get("36") == lb, "La copia de derrota está en el perfil, no sólo en la demo")
	for i in 74:
		if not click("Pulse75"): return false
	check(btn("Pulse75").text.contains("74/75") and ui.board.phase == "results" and save_image() == saved, "74 no reintenta ni guarda")
	click("Pulse75")
	check(ui.get_node("%Notice").text.contains("75/75") and ui.get_node("%Notice").text.contains("No further charge or save") and
		ui.board.phase == "fighting" and ui.board.live_xp == 0 and ui.board.shadow_card.tries == 2 and save_image() == saved, "75 sin débito, guardado ni XP")
	click("Step")
	check(ui.board.battle.enemies[0].hp == int(saved.mainstring.split("|")[36]), "reentrada usa HP de la serie")
	check(ui.economy.data.combat_units.get("36") == lb, "Repetir no duplica la copia")
	click("Exit")
	click("Yes")
	click("Step")
	click("Settle")
	click("CancelRepeat")
	check(btn("Pulse75").disabled and ui.board.repeat_left == null, "cancelar elimina el pulso")
	check(ui.economy.restore().is_empty() and ui.economy.data.combat_units.get("36") == lb+1, "Un intento distinto sí acredita otra copia efectiva")
	return true


func write_failure() -> bool:
	click("Retry")
	click("Step")
	click("Exit")
	click("Yes")
	click("Step")
	click("Preview")
	var profile := ui.economy
	var original := profile.path
	var saved := FileAccess.get_file_as_string(original)
	var before := profile.data.duplicate(true)
	profile.path = original.get_base_dir().path_join("missing/profile.json")
	if not click("Settle"): return false
	check(ui.board.settled and ui.receipt.is_empty() and not profile.issue.is_empty() and ui.get_node("%Notice").text == "Reward not saved" and ui.get_node("%Receipt").text == "Reward not saved", "Resultados nativos no indican cobro si falla el guardado")
	ui.settle()
	check(btn("Settle").disabled and ui.receipt.is_empty() and profile.data == before and FileAccess.get_file_as_string(original) == saved and not FileAccess.file_exists(profile.path), "Repetir la señal tras error no publica ni duplica")
	return true


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var temp := DirAccess.create_temp("combat-scene-")
	preload("res://tests/economy_fixture.gd").install(self, temp.get_current_dir())
	ui = SCENE.instantiate()
	ui.bundle.config_path = temp.get_current_dir().path_join("config.json")
	root.add_child(ui)
	await process_frame
	if check(ui.session != null and ui.board.get("phase") == "menu", "arranque de la escena real"):
		check(not ui.get_node("%Debug").visible, "Herramientas cerradas al entrar")
		btn("DebugToggle").button_pressed = true
		check(ui.get_node("%Debug").visible, "Abrir herramientas avanzadas")
		for test: Callable in [presentation, story, modes_and_faults, shadows, write_failure]:
			if not check(test.call() == true, "fixture incompleta: " + test.get_method()): break
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var title := ui.get_node("%Title") as Label
		var area := Rect2i(title.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
		var has_ink := false
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				if frame.get_pixel(x,y).get_luminance() > 0.6:
					has_ink = true
					break
			if has_ink: break
		check(RenderingServer.get_current_rendering_method() == "gl_compatibility" and has_ink, "Compatibility real: título visible en framebuffer")
		print("Framebuffer de escena: %s · %dx%d" % [RenderingServer.get_current_rendering_method(), frame.get_width(), frame.get_height()])
	print("Combate + escena: Historia, cobro/reintento/inicio, Torres, 1065, 2109/101 y Sombras 75; %d fallo(s)" % failures)
	quit(1 if failures else 0)
