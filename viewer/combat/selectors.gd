extends RefCounted

const Numbers = preload("res://common/number_format.gd")
const HEADING := {32:"battletext", 37:"battletext2", 40:"battletext3", 43:"battletext4", 46:"battletext5", 47:"battletext5"}
const BACK := "id29395"
const PARTY := "id29376"
const GROUPS := "id29582"
const TRAIN := ["trainstarbt", "trainmoonbt", "trainawakenbt"]
const BOSSES := [[1, 2, 3], [8, 9], [15, 16], [22, 23]]
const MARKERS := [Vector2(59,205), Vector2(128,328), Vector2(196,205), Vector2(265,328), Vector2(332,205), Vector2(402,328), Vector2(500,228)]
const CHESTS := [[50,10,2], [55,20,5], [60,30,10], [65,40,20]]

var current := 0
var repainting := false
var popup := ""
var pick := 0
var chapter := 1
var tower_set := 1
var boss_group := 0
var boss_id := 0
var grade_shown := [1, 1, 1]
var scene_notice := false
var card_ready := false


func show_page(p, frame: int) -> void:
	if not HEADING.has(frame): return
	var enter := not repainting or frame != current
	repainting = false
	current = frame
	var profile: Dictionary = p.screen.board.get("profile", {})
	if enter:
		popup = ""
		scene_notice = false
		card_ready = false
		if not profile.is_empty():
			match frame:
				37:
					chapter = 2 if profile.story >= 31 else 1
					_select_chapter(p, chapter)
				40:
					tower_set = 2 if profile.gate >= 2 else 1
					_select_set(p, tower_set)
				43:
					for family in 3: grade_shown[family] = clampi(profile.training[family], 1, 4)
					_select_training(p, grade_shown[0])
				46: boss_group = 0
				47:
					var prior: Variant = p.screen.board.get("stage")
					if prior != null and prior.mode == "shadow" and (boss_id == 0 or p.screen.board.phase == "results"):
						boss_id = prior.id
					if _boss_open(profile, boss_id): card_ready = _select(p, "shadow", boss_id)
	p.modal(popup)
	p.layer(HEADING[frame], 1, {}, {"textx":tr("Battle")})
	_chrome(p)
	if profile.is_empty(): return
	match frame:
		32: _menu(p, profile)
		37: _story(p, profile)
		40: _towers(p, profile)
		43: _training(p, profile)
		46: _bosses(p, profile)
		47: _boss_card(p)
	if frame in [37, 40, 43, 47]: _party(p)
	if frame in [37, 40, 43]: p.hit(BACK, "backbt", p.page.bind(32))


func _repaint(p) -> void:
	repainting = true
	p.page(current)


func _popup(p, key: String) -> void:
	popup = key
	_repaint(p)


func _chrome(p) -> void:
	p.layer("botnav", 1, {"selectx":5}, p.Nav.tab_fields())
	for key: String in p.Nav.TABS:
		if (key != "battle" or current != 32) and p.Nav.tab_available(p.skin.bundle,key): p.hit("botnav",key+"bt",p.select_tab.bind(key))
	var account: Dictionary = p.screen.economy.progress()
	var poses := {}
	var display_name := ""
	var context: Variant = p.screen.get_meta(&"viewer_return_home") if p.screen.has_meta(&"viewer_return_home") else null
	if context is Dictionary and context.get("session") != null:
		var editor = context.session
		var summary: Dictionary = editor.get_slot_summary(editor.get_active_slot())
		if summary.get("ok", false):
			display_name = str(summary.displayName).get_slice("\n", 0)
			if summary.has("avatarId"): poses.avatars = summary.avatarId
			if summary.has("titleId"): poses.titlex = summary.titleId
	var fields := {"xpx":tr("XP: %s") % Numbers.grouped(maxi(account.xp_remaining, 0))}
	for suffix in ["x", "xx"]:
		fields["name" + suffix] = display_name
		fields["gems" + suffix] = Numbers.grouped(account.gems)
		fields["gold" + suffix] = Numbers.grouped(account.gold)
		fields["level" + suffix] = tr("Lv.%d") % account.level
	p.layer("topbar", 1, poses, fields, {"xpbar":{"scale_x":account.xp_ratio}})


func _menu(p, profile: Dictionary) -> void:
	for pair in [["storybt",37], ["towermodetbt",40], ["trainingmodebt",43]]:
		p.hit(pair[0], "", p.page.bind(pair[1]))
	if profile.story >= 61:
		p.hide_layer("hidephantom")
		p.hit("shadowmodebt", "", p.page.bind(46))
	else: p.hide_layer("shadowmodebt")


func _save_image(screen) -> Dictionary:
	return screen.session.emit_save().get("save", {}) if screen.session != null else {}


func _party(p) -> void:
	# El adaptador expone el equipo activo, no una operación para cambiarlo.
	var tokens := str(_save_image(p.screen).get("mainstring", "")).split("|")
	if tokens.size() < 241: return
	var team := tokens[166].to_int()
	if team < 1 or team > 10: return
	var leader := tokens[171 + 7 * (team - 1)].to_int()
	p.layer(PARTY, 1, {"char":leader} if leader > 0 else {}, {"partyx":str(team)}, {"char":{"visible":leader > 0}})


func _matches(screen, kind: String, id: int) -> bool:
	var stage: Variant = screen.board.get("stage")
	return screen.board.get("phase") == "card" and stage != null and stage.mode == kind and stage.id == id and (kind not in ["tower", "gate"] or stage.set == tower_set)


func _select(p, kind: String, id: int) -> bool:
	var screen = p.screen
	if screen.session == null or screen.board.phase == "fighting": return false
	var mode: OptionButton = screen.get_node("%Mode")
	var mode_index: int = screen.MODES.find("tower" if kind == "gate" else kind)
	if mode.selected != mode_index:
		mode.select(mode_index)
		screen.choose_mode(mode_index)
	if kind in ["tower", "gate"]:
		var sets: OptionButton = screen.get_node("%TowerSet")
		sets.select(sets.get_item_index(tower_set))
	var choices: OptionButton = screen.get_node("%Pick")
	var index := choices.get_item_index(7 if kind == "gate" else id)
	if index < 0: return false
	choices.select(index)
	screen.choice_changed(index)
	if kind == "story" and screen.bundle.combat_data.is_empty() and screen.get_node("%Row").text.is_empty(): return false
	screen.select_stage()
	return _matches(screen, kind, id)


func _start(p, kind: String, id: int) -> void:
	if not popup.is_empty() or not card_ready or not _matches(p.screen, kind, id): return
	if kind == "shadow" and p.screen.board.shadow_card.tries <= 0: return
	if not p.screen.get_node("%Start").disabled: p.screen.start_attempt(false)


func _info(p, key: String, start: String, kind: String, id: int, title: String) -> void:
	var ready := card_ready and _matches(p.screen, kind, id)
	var values := {"titlex":title, "lvlx":"—", "wavesx":"—"}
	var pose := 1
	if ready:
		var stage: Dictionary = p.screen.board.stage
		pose = stage.preview_first
		values.lvlx = tr("Lv.%d") % stage.level
		values.wavesx = "×%d" % stage.waves
	else: values.titlex = tr("No encounter data")
	p.layer(key, pose, {}, values)
	if ready and (kind != "shadow" or p.screen.board.shadow_card.tries > 0):
		p.hit(start, "startx", _start.bind(p, kind, id))
	else: p.hide_layer(start)


func _select_chapter(p, value: int) -> void:
	chapter = value
	var offset := 30 * (chapter - 1)
	_select_story(p, mini(offset + 28, p.screen.board.profile.story))


func _select_story(p, id: int) -> void:
	pick = id
	scene_notice = false
	card_ready = id >= 1 and _select(p, "story", id)


func _chapter_click(p, value: int) -> void:
	_select_chapter(p, value)
	_popup(p, "")


func _story_click(p, id: int) -> void:
	_select_story(p, id)
	_repaint(p)


func _scene_click(p) -> void:
	# El plano no contiene escenas narrativas. Revisarlas nunca inicia ni cobra una lucha.
	scene_notice = true
	_repaint(p)


func _story(p, profile: Dictionary) -> void:
	var offset := 30 * (chapter - 1)
	var local_id := clampi(pick - offset, 1, 28)
	@warning_ignore("integer_division")
	var part := (local_id - 1) / 4 + 1
	var slot := (local_id - 1) % 4 + 1
	var discs := {}
	for n in range(1, 8):
		var first := offset + 4 * n - 3
		var available: bool = profile.story >= first
		var path := "discx%d" % n
		discs[path] = 10 if n == 1 else n - 1
		discs[path + ".lockx"] = 2 if available else 3
	p.layer("stagediscs", 1, discs)
	for n in range(1, 8):
		var end := offset + 4 * n
		if profile.story >= end - 3: p.hit("stagediscs", "discbt%d" % n, _story_click.bind(p, mini(end, profile.story)))
	var marker: Control = p.host("miniusa")
	if marker != null: marker.position = MARKERS[part - 1]
	var replay: bool = profile.story > pick and (slot == 1 or local_id == 28)
	var styles := {"storybt":{"visible":replay}, "selectx":{"visible":pick > 0}}
	var poses := {"selectx":slot}
	var values := {"titlex":tr("Chapter %d · Part %d") % [chapter, part]}
	for n in range(1, 5):
		var cell := "stage%d" % n
		var id := offset + 4 * (part - 1) + n
		styles[cell] = {"visible":id <= profile.story}
		poses[cell + ".elex"] = 8 if part == 7 and n == 4 else discs["discx%d" % part]
		values[cell + ".chx"] = "%d–%d–%d" % [chapter, part, n]
		values[cell + ".namex"] = tr("Stage %d") % id
		values[cell + ".nextx"] = "›" if id == profile.story else ""
	p.layer("stages", 1, poses, values, styles)
	for n in range(1, 5):
		var id := offset + 4 * (part - 1) + n
		if id <= profile.story: p.hit("stages", "stage%d.bt" % n, _story_click.bind(p, id))
	if replay: p.hit("stages", "storybt", _scene_click.bind(p))
	_info(p, "battleinfo1", "battlestartbt", "story", pick, tr("Stage %d") % pick)
	if scene_notice:
		p.layer("battleinfo1", 1, {}, {"titlex":tr("Scene unavailable"), "lvlx":"", "wavesx":""})
	p.layer("chbt", 1, {}, {"chx":tr("Ch. %d") % chapter})
	p.hit("chbt", "", _popup.bind(p, "changechgo"))
	_set_popup(p, "changechgo", "chapterbt", profile.story >= 31, _chapter_click)


func _set_popup(p, key: String, prefix: String, second: bool, choose: Callable) -> void:
	if popup != key:
		p.hide_layer(key)
		return
	p.layer(key, 2, {}, {}, {"lockx2":{"visible":not second}, prefix + "2":{"visible":second}})
	p.hit(key, "closebt", _popup.bind(p, ""))
	p.hit(key, prefix + "1", choose.bind(p, 1))
	if second: p.hit(key, prefix + "2", choose.bind(p, 2))


func _routes(profile: Dictionary) -> Array[int]:
	var open: Array[int] = []
	var end := tower_set * 10
	if profile.gate < tower_set: return open
	for n in 6:
		if profile.towers[n] > end - 10 and profile.towers[n] <= end: open.append(n + 1)
	if profile.towers.all(func(floor_no): return floor_no > end): open.append(7)
	return open


func _select_set(p, value: int) -> void:
	tower_set = value
	var routes := _routes(p.screen.board.profile)
	_select_route(p, 0 if routes.is_empty() else routes[0])


func _select_route(p, route: int) -> void:
	pick = route
	card_ready = route > 0 and (_select(p, "gate", tower_set) if route == 7 else _select(p, "tower", route))


func _set_click(p, value: int) -> void:
	_select_set(p, value)
	_popup(p, "")


func _route_click(p, route: int) -> void:
	_select_route(p, route)
	_repaint(p)


func _towers(p, profile: Dictionary) -> void:
	var open := _routes(profile)
	var poses := {"selectx":maxi(1, pick), "gatex":tower_set, "gatex.accessx":2 if 7 in open else 1}
	var styles := {"selectx":{"visible":pick != 0}}
	var values := {}
	for n in range(1, 7):
		var path := "towerx%d" % n
		var floor_no := int(profile.towers[n - 1]) - 10 * (tower_set - 1)
		poses[path] = n
		poses[path + ".waterx"] = clampi(floor_no, 1, 11)
		var number := "10/10" if floor_no > 10 else ("%d/10" % floor_no if floor_no > 0 else "—")
		values[path + ".numx"] = number
		values[path + ".numxx"] = number
		styles["towerbt%d" % n] = {"visible":n in open}
	p.layer("towers", 1, poses, values, styles)
	for n in open: p.hit("towers", "gatebt" if n == 7 else "towerbt%d" % n, _route_click.bind(p, n))
	var title := tr("Gate") if pick == 7 else tr("Route %d") % pick
	if pick in range(1, 7): title += " · " + str(values["towerx%d.numx" % pick])
	_info(p, "battleinfo2", "towerstartbt", "gate" if pick == 7 else "tower", tower_set if pick == 7 else pick, title)
	p.layer("towerpickbt", 1, {}, {"towerx":tr("Set %d") % tower_set})
	p.hit("towerpickbt", "", _popup.bind(p, "changetowergo"))
	_set_popup(p, "changetowergo", "towerbt", profile.gate >= 2, _set_click)


func _select_training(p, id: int) -> void:
	pick = id
	if id <= 12:
		@warning_ignore("integer_division")
		grade_shown[(id - 1) / 4] = (id - 1) % 4 + 1
	card_ready = _select(p, "training", id)


func _training_click(p, id: int, overlay: bool) -> void:
	_select_training(p, id)
	_popup(p, "shadowtraininggo" if overlay else "")


func _training(p, profile: Dictionary) -> void:
	for family in 3:
		p.layer("traininglock%d" % (family + 1), clampi(profile.training[family], 1, 4))
		var rates: Array = CHESTS[grade_shown[family] - 1]
		if not p.screen.bundle.combat_data.is_empty():
			rates = p.screen.bundle.combat_data.rewards.training[str(4*family + grade_shown[family])].chest_chances
		for i in 3: p.layer("dropr%dx%d" % [family + 1, i + 1], 1, {}, {"":"%d%%" % rates[i]})
		for grade in range(1, 5):
			if grade <= profile.training[family]: p.hit(TRAIN[family] + str(grade), "", _training_click.bind(p, 4 * family + grade, false))
	p.layer("trainingselectx", mini(pick, 13))
	p.layer("shadowtrainingbt", 1 if profile.story >= 61 else 2)
	if profile.story >= 61: p.hit("shadowtrainingbt", "", _training_click.bind(p, 13, true))
	var title := tr("Material %d") % pick if pick <= 12 else tr("Shadow %d") % (pick - 12)
	if p.screen.bundle.combat_data.is_empty(): title += " · Demo"
	_info(p, "battleinfo3", "trainingstartbt", "training", pick, title)
	if popup == "shadowtraininggo":
		p.layer(popup, pick - 11)
		for n in range(1, 4): p.hit(popup, "shadowbt%d" % n, _training_click.bind(p, 12 + n, true))
		p.hit(popup, "closebt", _popup.bind(p, ""))
	else: p.hide_layer("shadowtraininggo")


func _boss_open(profile: Dictionary, id: int) -> bool:
	if profile.story < 61 or (id == 8 and profile.gate < 2) or (id == 9 and profile.gate < 3): return false
	return BOSSES.any(func(group): return id in group)


func _group_click(p, group: int) -> void:
	boss_group = group
	_repaint(p)


func _boss_click(p, id: int) -> void:
	boss_id = id
	p.page(47)


func _bosses(p, profile: Dictionary) -> void:
	if profile.story < 61:
		p.hide_layer(GROUPS)
		return
	if boss_group == 0:
		p.layer(GROUPS)
		for n in range(1, 5): p.hit(GROUPS, "bossbt%d" % n, _group_click.bind(p, n))
		return
	var styles := {}; var values := {}
	if boss_group == 2:
		for n in [1, 2]:
			var path := "objneed%d" % n
			styles[path] = {"visible":profile.gate <= n}
			values[path + ".txt"] = tr("Requires gate %d") % n
	p.layer(GROUPS, boss_group + 1, {}, values, styles)
	p.hit(GROUPS, "backbt", _group_click.bind(p, 0))
	var group: Array = BOSSES[boss_group - 1]
	for n in group.size():
		if _boss_open(profile, group[n]): p.hit(GROUPS, "bossbt%d%s" % [n + 1, "abcd"[boss_group - 1]], _boss_click.bind(p, group[n]))


func _boss_action(p, reset: bool) -> void:
	if not card_ready or not _matches(p.screen, "shadow", boss_id): return
	if reset: p.screen.card_action(&"reset_series", tr("Series reset."))
	elif p.screen.board.stage.preview_first == 1: p.screen.card_action(&"toggle_difficulty", tr("Difficulty changed."))
	_popup(p, "")


func _boss_card(p) -> void:
	p.hit("shadowbackbt", "", p.page.bind(46))
	if not card_ready or not _matches(p.screen, "shadow", boss_id):
		for key in ["bossmainx", "bossdiffbt", "resetbossgo", "shadowstartbt", "battleinfo4"]: p.hide_layer(key)
		return
	var card: Dictionary = p.screen.board.shadow_card
	var first: bool = p.screen.board.stage.preview_first == 3
	var hard: bool = card.difficulty == "hard"
	var copies := str(_save_image(p.screen).get("cstring", "")).split("|")
	var count: int = copies[int(card.featured) - 1].to_int() if card.featured <= copies.size() else -1
	var lb := "LB.%d" % count if count >= 0 else ""
	var poses := {"bosspic":boss_id, "bossd.char":card.featured, "bossd.elementx":card.element, "bossd.elementxx":card.element,
		"bossd.elementxxx":card.element, "attemptsbt.attemptsx":clampi(4 - int(card.tries), 1, 4)}
	var values := {"bosshp.hpx":"HP %d/%d" % [card.hp,card.max_hp], "bossget":"%d/21" % (count + 1), "bossd.lvlx":lb, "bossd.lvlxx":lb}
	var data: Dictionary = p.screen.bundle.combat_data
	var difficulty: Dictionary
	if data.is_empty():
		difficulty = {"atk":1250,"modifiers":[70,70,30,3]} if hard else {"atk":1000,"modifiers":[50,50,20,2]}
	else: difficulty = data.rewards.shadow[str(boss_id)][card.difficulty]
	values.atkxx = str(int(difficulty.atk))
	for pair in [["atkx.atkx",0],["defx.defx",1],["critx.critx",2]]:
		values[pair[0]] = "%d%%" % difficulty.modifiers[pair[1]]
	values["critdmgx.critdmgx"] = "×%s" % String.num(difficulty.modifiers[3])
	p.layer("bossmainx", 1, poses, values, {"firstx":{"visible":first}, "bosshp.barx":{"scale_x":clampf(float(card.hp) / card.max_hp, 0.0, 1.0)}})
	p.layer("bossdiffbt", 2 if hard else 1)
	if not first: p.hit("bossdiffbt", "", _boss_action.bind(p, false))
	p.hit("bossmainx", "attemptsbt", _popup.bind(p, "resetbossgo"))
	var title := "%s · %s" % [tr("Boss %d") % boss_id, tr("Hard") if hard else tr("Easy")]
	if p.screen.bundle.combat_data.is_empty(): title += " · Demo"
	_info(p, "battleinfo4", "shadowstartbt", "shadow", boss_id, title)
	if popup == "resetbossgo":
		p.layer(popup, 2)
		p.hit(popup, "yesbt", _boss_action.bind(p, true))
		for child in ["nobt", "closebt"]: p.hit(popup, child, _popup.bind(p, ""))
	else: p.hide_layer("resetbossgo")


# Punto de integración de la ilustración de mejora; ningún hit del menú llama a estas funciones.
func offers_illustration(screen, illustration_id: int) -> bool:
	return illustration_id == 147 and screen.board.get("phase") in ["menu", "card", "results"] and screen.board.get("profile", {}).get("level", 0) >= 100


func illustration_choice(p, illustration_id: int, fight: bool) -> bool:
	if not fight or not offers_illustration(p.screen, illustration_id): return false
	var screen = p.screen
	var result: Dictionary = screen.session.illustration(illustration_id, true)
	if not screen.accept(result) or not result.get("entered", false): return false
	screen.clear_attempt()
	screen.start_attempt(false)
	return screen.board.phase == "fighting"
