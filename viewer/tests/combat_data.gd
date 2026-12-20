extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Store = preload("res://common/local_store.gd")
const SCENE = preload("res://combat/combat.tscn")
var failures := 0


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func encounter(ui, mode: int, id: int, tower_set := 1, floor_no := 1) -> bool:
	ui.new_demo()
	if mode == 1:
		var image: Dictionary = ui.Demo.image()
		var tokens: PackedStringArray = image.mainstring.split("|")
		for i in 6: tokens[25+i] = str((tower_set-1)*10 + (11 if id == 7 else floor_no))
		image.mainstring = "|".join(tokens)
		if not ui.accept(ui.session.initialize("legacy",image,ui.bundle.combat_data.units,472,null)): return false
	var selectors = preload("res://combat/selectors.gd").new()
	selectors.tower_set = tower_set
	var key := "%s %d/%d/%d" % [ui.MODES[mode],id,tower_set,floor_no]
	var gate := mode == 1 and id == 7
	if not check(selectors._select({"screen":ui},"gate" if gate else ui.MODES[mode],tower_set if gate else id) and ui.board.phase == "card", key + ": " + ui.get_node("%Notice").text): return false
	ui.start_attempt(false); ui.advance(); ui.advance()
	if not check(ui.board.phase == "fighting" and ui.prep_error == 0 and ui.next_event == "dispatch" and ui.board.battle.prepared_wave == 1 and ui.board.battle.gates.input, key + ": could not start wave one"): return false
	var stage: Dictionary = ui.board.stage
	var doc: Dictionary = ui.bundle.combat_data
	var reward: Dictionary = doc.rewards[stage.mode][str(stage.pick if stage.mode in ["gate","tower"] else id)]
	if stage.mode == "shadow":
		var difficulty: Dictionary = reward[ui.board.shadow_card.difficulty]
		check(stage.level == difficulty.level and stage.xp == difficulty.xp, key + ": shadow card")
		reward = difficulty.first if stage.preview_first == 3 else difficulty.repeat
	check(stage.loot.gold_base == reward.gold_base and stage.loot.gold == reward.gold_chance and stage.loot.gem == reward.gem_chance, key + ": coin/gem terms")
	for i in 3:
		check(stage.loot.kinds[i] == reward.chest_types[i] and stage.loot.chests[i] == reward.chest_chances[i], key + ": chest %d" % i)
	for enemy: Dictionary in ui.board.battle.enemies:
		if enemy.id == null or mode == 3: continue
		var stats: Dictionary = doc.enemies[str(enemy.id)]
		check(enemy.element == stats.element and enemy.max_hp == stats.hp[0]+stage.level*stats.hp[1] and enemy.atk == stats.atk[0]+stage.level*stats.atk[1],key + ": enemy level/stats")
	if mode == 1:
		var floor_row: Dictionary = doc.tower.gates[str(stage.pick)] if gate else doc.tower.floors[str(stage.pick)]
		check(stage.xp == floor_row.xp and stage.level == floor_row.level,key + ": floor card")
		var wave: Array = floor_row.waves[0]
		for i in 5:
			var slot: Variant = wave[i]; var actual: int = ui.board.ram.ids[i]
			if slot is Dictionary:
				var interval: Array = doc.tower.routes[str(id)][slot.bank][int(slot.suffix)-1]
				check(actual >= interval[0] and actual <= interval[1],key + ": tower bank")
			else: check(actual == slot,key + ": fixed tower slot")
	if mode == 0:
		var row: Dictionary = ui.bundle.combat_data.story[str(id)]
		return check(ui.board.ram.ids == row.waves[0] and ui.board.battle.wave_count == row.waves.size() and ui.board.stage.level == row.level and ui.board.stage.xp == row.xp, key + ": selected encounter differs from bundle")
	return true


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 2 and args[0] == "--external-bundle", "Pass --external-bundle and the private bundle directory"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var folder := DirAccess.create_temp("combat-data-")
	var path := folder.get_current_dir()
	preload("res://tests/economy_fixture.gd").install(self,path)
	var source := Bundle.new(); source.folder = args[1]
	var reader := Bundle.DrawData.new()
	var manifest := reader.read_object(source.folder.path_join("bundle.json"))
	if not check(manifest.get("modules",{}).has("combat_data"), "No combat_data module"): quit(1); return
	var relative: String = manifest.modules.combat_data.index
	if not check(source.check_document(relative),source.error): quit(1); return
	var doc := reader.read_object(source.folder.path_join(relative))
	# Exercise the production reader/scene without painting thousands of clips for each card.
	manifest.modules = {"combat_data":{"index":"encounters.json"}}
	var local_index := path.path_join("encounters.json")
	if not check(Store.write_text(path.path_join("bundle.json"),JSON.stringify(manifest)).is_empty() and Store.write_text(local_index,JSON.stringify(doc)).is_empty(),"Could not isolate combat index"): quit(1); return
	var bundle := Bundle.new()
	if not check(bundle.open_combat(path),bundle.error): quit(1); return
	var ui = SCENE.instantiate(); ui.bundle = bundle; root.add_child(ui)
	var count := 0; var waves := 0
	for id in range(1,59):
		if id in [29,30]: continue
		if encounter(ui,0,id): count += 1; waves += int(ui.board.battle.wave_count)
	check(count == 56 and waves == 137,"Incorrect Story coverage")
	for tower_set in [1,2]:
		for floor_no in range(1,11):
			for route in range(1,7): encounter(ui,1,route,tower_set,floor_no)
		encounter(ui,1,7,tower_set)
	for id in range(1,16): encounter(ui,2,id)
	for id in ui.Demo.BOSSES: encounter(ui,3,id)
	ui.free()
	doc.story.erase("2")
	check(Store.write_text(local_index,JSON.stringify(doc)).is_empty(),"Cannot prepare incomplete index")
	check(not bundle.open_combat(path) and not bundle.error.is_empty() and bundle.combat_data.is_empty(),"Never fall back to demo data for a broken advertised module")
	ui = SCENE.instantiate(); ui.bundle.config_path = path.path_join("config.json")
	check(ui.bundle.remember(path).is_empty(),"Could not bind isolated test configuration")
	root.add_child(ui)
	check(ui.board.is_empty() and ui.get_node("%Notice").text == "Select game data that includes Battle." and ui.get_node("%Start").disabled,"Invalid data reported, not a playable synthetic fight")
	ui.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Leaked nodes after encounter coverage")
	print("Combat data: %d/56 Story starts (%d waves in cards), 120 floors, 2 gates, 15 training, 9 shadows; %d failures, %d -> %d" % [count,waves,failures,before,after]); quit(1 if failures else 0)


func _initialize() -> void:
	run.call_deferred()
