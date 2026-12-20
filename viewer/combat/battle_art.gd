extends RefCounted

const Numbers = preload("res://common/number_format.gd")
const READY := 360
const SHADOW_ARENAS := {1:1, 2:2, 3:3, 8:1, 9:2, 15:8, 16:8, 22:8, 23:8}
const SWITCHES := {"autobt":"auto", "speedbt":"fast", "repeatbt":"repeat"}
const HIT_INK := {"normal":1, "advantage":2, "critical":3, "resistance":4}
const SINGLE_FX := [200,232,256,285,318,353,389,421]
const AREA_FX := [79,95,109,123,137,152,169,184]
const RESULT_BUTTONS := {
	"battlehomebt":[1,13,16], "retrybattlebt":[5,14,18], "nextbattlebt":[9,15,20],
}

var last_ally := 1
var attempts_in_battle := -1
var effects := true


func refresh(p, frame: int) -> void:
	var board: Dictionary = p.screen.board
	if frame == 90:
		_results(p, board)
	elif frame == 84:
		_battle(p, board)


func _arena(p, board: Dictionary) -> int:
	var prepared: Variant = board.prepared
	if prepared != null and prepared.background != null: return prepared.background
	var stage: Dictionary = board.stage
	var data: Dictionary = p.screen.bundle.combat_data
	if not data.is_empty(): return data.arenas[stage.mode][str(stage.pick if stage.mode == "gate" else stage.id)]
	match stage.mode:
		"story":
			var local := int(stage.id) % 30
			if local <= 4: return 9
			if local <= 24: return ceili(local / 4.0) - 1
			if local == 28: return 6
			# The intervening three cards leave the initial background unchanged.
		"tower", "gate": return stage.id
		"training": return 10 + floori((stage.id - 1) / 4.0) if stage.id <= 12 else 8
		"shadow": return SHADOW_ARENAS.get(stage.id, 1)
		"secret": return 22
	return 1


func _ratio(value: float, maximum: float) -> float:
	return clampf(value / maximum, 0, 1) if maximum > 0 else 0.0


func _stats(s: Dictionary) -> Dictionary:
	return {"atkx.atkx":"%s%%" % s.atk_pct, "defx.defx":"%s%%" % s.def,
		"critx.critx":"%s%%" % s.crit_rate, "critdmgx.critdmgx":"×%s" % s.crit_factor}


func _battle(p, board: Dictionary) -> void:
	p.layer("battlebg", _arena(p, board))
	var b: Dictionary = board.battle
	var settings: Dictionary = board.profile.settings
	var broken: bool = p.screen.prep_error != 0 or board.phase == "fault"
	var waves := "%d/%d" % [b.wave, b.wave_count]
	var label := "! %s" % p.screen.prep_error if broken else waves
	p.layer("batui", 1, {"autox":1 + int(settings.auto), "speedx":1 + int(settings.fast),
		"repeatx":1 + int(settings.repeat)}, {"wavesx":label, "gemsx":Numbers.grouped(board.found.gems),
		"goldx":Numbers.grouped(board.found.gold), "treasurex":Numbers.grouped(p.screen.total(board.found.chests))})
	p.hit("batui", "menubt", _menu.bind(p))
	for button: String in SWITCHES:
		p.hit("batui", button, _switch.bind(p, SWITCHES[button]))
	if b.wave == 1 and b.prepared_wave == 0: last_ally = 1
	if board.stage.mode == "shadow": attempts_in_battle = board.shadow_card.tries
	if broken:
		# No materialization of partially written RAM and no invented outcome.
		p.frozen = false
		p.modal("")
		for key in ["fightstart", "skillusex", "firego", "gameoptions", "autorepeatgo"]: p.hide_layer(key)
		p.layer("enehpbar", 1, {}, {"enenamex":"%s · %s" % [board.compat, label], "hpx":p.screen.tr("Menu")},
			{"hpbar":{"visible":false}})
		return
	_party(p, b, p.screen.action_events)
	_enemies(p, board)
	_mp_bar(p,b.mp)
	p.layer("buffside", 1, {}, _stats(b.group))
	if board.outcome != null:
		p.layer("fightstart", 151, {"victoryx":1 if board.outcome == "victory" else 2})
	elif board.next_wave:
		p.layer("fightstart", 73)
	elif p.screen.next_event in ["prepare", "enable_input"]:
		p.layer("fightstart", 15, {}, {"wavesx.wavex":waves})
	else:
		p.hide_layer("fightstart")
	_skill(p, board)
	var paused: bool = p.frozen or p.screen.confirming
	_repeat_overlay(p, settings.repeat and not paused and board.outcome == null, false)
	if paused:
		_options(p)
	else:
		p.hide_layer("gameoptions")
		p.modal("autorepeatgo" if settings.repeat and board.outcome == null else "")


func refresh_mp(p, board: Dictionary, balance_changed: bool) -> void:
	_party(p,board.battle,p.screen.action_events)
	if balance_changed: _mp_bar(p,board.battle.mp)


func _mp_bar(p, mp: Dictionary) -> void:
	p.layer("mpshow", 1, {"mplvlx":mp.speed if mp.speed > 0 else 11},
		{"mpx":"%d/%d" % [mp.balance, mp.limit]}, {"mpbar":{"scale_y":_ratio(mp.balance, mp.limit)}, "buffx":{"visible":false}})


func _damage(path: String, event: Dictionary, poses: Dictionary, styles: Dictionary) -> void:
	var ink: int = HIT_INK.get(event.hit_kind, 1)
	var digits := str(absi(int(event.amount)))
	if digits.length() > 9: return
	styles[path] = {"visible":true}
	poses[path] = 25 if ink == 3 else (47 if ink == 4 else 7)
	poses[path + ".dmg"] = digits.length()
	for i in digits.length():
		var digit := "%s.dmg.numx%d" % [path, i+1]
		poses[digit] = ink
		poses[digit + ".numx"] = digits.unicode_at(i) - 48 + 1


func _party(p, b: Dictionary, events: Array) -> void:
	var poses := {}; var fields := {}; var styles := {}
	var fast: bool = p.screen.board.profile.settings.fast
	for i: int in b.allies.size():
		var slot := i+1; var u: Dictionary = b.allies[i]; var root := "uni%d" % slot
		var effect := "sk%d" % slot
		# The shared effect bank has a construction label on 1; 2 is its empty stop.
		poses[effect] = 2
		poses[root] = 1 if u.id != null else 2 # The authored 'none' frame.
		styles[root+".skillx"] = {"visible":u.id != null and u.alive}
		styles[root+".skillxx"] = {"visible":u.id != null and u.alive and b.pending == slot}
		styles[root+".dmg"] = {"visible":false}
		if u.id == null:
			styles[root] = {"visible":false} # The empty frame parks placeholder HP text below the stage.
			continue
		poses[root+".char.unitx"] = u.id
		poses[root+".char"] = 1 if u.alive else 88 # deathstop keeps the unit identity.
		poses[root+".elex"] = u.element
		fields[root+".hpx"] = "HP %d" % maxi(0, u.hp)
		fields[root+".skillx.mpx"] = str(u.cost)
		styles[root+".hpbar.hpx"] = {"scale_x":_ratio(u.hp, u.max_hp)}
		styles[root+".skillx.cdx"] = {"scale_x":_ratio(b.mp.ready[i], READY)}
		styles[root+".skillx.activatex"] = {"visible":u.alive and b.mp.ready[i] >= READY and b.mp.balance >= u.cost}
		for ev: Dictionary in events:
			if ev.get("slot") != slot: continue
			if ev.kind == "heal":
				fields[root+".hpx"] = "+%d HP" % ev.amount
			elif ev.kind == "cast" or (ev.kind == "basic" and ev.side == "ally"):
				last_ally = slot
				if u.alive: poses[root+".char"] = 48 if fast else 6
			elif ev.kind == "hit" and ev.side == "ally":
				_damage(root+".dmg", ev, poses, styles)
				poses[effect] = 3
				if u.alive: poses[root+".char"] = 53 if fast else 16
		if u.alive and b.pending != null and p.screen.next_event == "effect":
			poses[effect] = {21:11,22:24,24:60}.get(b.allies[b.pending-1].active,poses[effect])
	p.layer("battleui", 1, poses, fields, styles)
	for i in b.allies.size():
		if b.allies[i].id != null: p.hit("battleui", "skillbt%d" % (i+1), _slot.bind(p, true, i))


func _enemies(p, board: Dictionary) -> void:
	var b: Dictionary = board.battle
	var fast: bool = board.profile.settings.fast
	var marked: Variant = b.marked_enemy
	var target := {}
	for i: int in b.enemies.size():
		var slot := i+1; var key := "ene%d" % slot; var e: Dictionary = b.enemies[i]
		if e.id == null or board.prepared == null:
			p.hide_layer(key)
			continue
		if marked == slot: target = e
		var body: int = board.ram.body_frames[i]
		# 101 is a real, empty body frame. Its marker/HP are a separate timeline.
		var poses := {"ene":body, "hpx":mini(body,101), "hpx.sk":2, "hpx.dmg":2 if body >= 41 else 1,
			"hpx.dmg.elex":board.ram.icon_frames[i]}
		var stunned: bool = b.monster_stun[i] or (i == 0 and b.boss_stun)
		var styles := {"hpx.dmg.stunx":{"visible":stunned}, "hpx.dmg.selx":{"visible":marked == slot},
			"hpx.dmg.hpbar":{"scale_x":_ratio(e.hp,e.max_hp)}, "hpx.dmg.dmg":{"visible":false},
			"gemx":{"visible":false}, "goldx":{"visible":false}}
		for j in 3: styles["itemx%d" % (j+1)] = {"visible":false}
		var pose := 129 if stunned else 1
		var falling := false
		for ev: Dictionary in p.screen.action_events:
			if ev.get("slot") != slot: continue
			match ev.kind:
				"basic":
					if ev.side == "enemy": pose = 48 if fast else 16
				"hit":
					if ev.side == "enemy":
						pose = 40 if fast else 2
						poses["hpx.sk"] = 3
						_damage("hpx.dmg.dmg", ev, poses, styles)
				"death":
					if ev.side == "enemy":
						falling = true; pose = 87 if fast else 62
				"drop":
					for item: String in ["gemx","goldx","itemx1","itemx2","itemx3"]:
						var show_drop: bool
						if item == "gemx": show_drop = ev.gem
						elif item == "goldx": show_drop = ev.gold_extra != null
						else:
							var j := item.right(1).to_int()-1
							show_drop = ev.chests[j]
							if show_drop: poses[item+".itemx"] = _chest_frames(board.stage)[j]
						styles[item] = {"visible":show_drop}
						if show_drop: poses[item] = 8
		if not e.alive and not falling:
			p.hide_layer(key)
			continue
		if b.pending != null and p.screen.next_event == "effect" and e.alive:
			var caster: Dictionary = b.allies[b.pending-1]
			if caster.active <= 10 and marked == slot: poses["hpx.sk"] = SINGLE_FX[caster.element-1]
			elif caster.active >= 11 and caster.active <= 20: poses["hpx.sk"] = AREA_FX[caster.element-1]
			elif caster.active == 23: poses["hpx.sk"] = 42
		p.layer(key, pose, poses, {}, styles)
		p.hit(key, "selectbt", _slot.bind(p, false, i))
	if target.is_empty():
		p.hide_layer("enehpbar")
	else:
		var fields := _stats(target.stats)
		var title := "#%d" % target.id
		var data: Dictionary = p.screen.bundle.combat_data
		if not data.is_empty() and data.enemies.has(str(target.id)): title = data.enemies[str(target.id)].name
		if marked == 1 and board.prepared.name != null: title = str(board.prepared.name)
		fields.enenamex = "%s · Lv.%d" % [title, board.stage.level]
		fields.hpx = "%d/%d HP" % [maxi(0,target.hp),target.max_hp]
		p.layer("enehpbar",1,{"elex":target.element},fields,{"hpbar":{"scale_x":_ratio(target.hp,target.max_hp)}})


func _slot(p, ally: bool, i: int) -> void:
	if p.stage_frame != 84 or p.frozen or p.screen.confirming or p.screen.prep_error: return
	var buttons: Array = p.screen.allies if ally else p.screen.enemies
	if not buttons[i].disabled: p.screen.aux_step("select" if ally else "mark", i+1)


func _switch(p, key: String) -> void:
	if p.stage_frame != 84 or p.frozen or p.screen.get_node("%Repeat").disabled: return
	var settings: Dictionary = p.screen.board.profile.settings.duplicate()
	settings[key] = not settings[key]
	p.screen.aux_step("settings", settings) # The session enforces repeat => auto + fast.


func _menu(p) -> void:
	if p.stage_frame != 84: return
	if p.screen.prep_error or p.screen.board.phase == "fault":
		p.leave()
	elif not p.screen.get_node("%Exit").disabled:
		p.frozen = true
		p.redraw()


func _options(p) -> void:
	p.modal("gameoptions")
	if p.screen.confirming:
		p.layer("gameoptions", 3)
	else:
		var prefs: Dictionary = p.screen.audio.prefs
		p.layer("gameoptions", 2, {}, {"bgmx":"♫ %s" % _on(not prefs.mute_bgm),
			"sfxx":"SFX %s" % _on(not prefs.mute_sfx), "lagx":"FX %s" % _on(effects)})
	# Re-resolve every receiver: some exist only on one popup frame.
	for key: String in ["closebt","quitbt","yesbt","nobt","bgmbt","sfxbt","lagbt"]:
		p.hit("gameoptions", key, _option.bind(p,key))


func _on(enabled: bool) -> String:
	return "✓" if enabled else "–"


func _option(p, key: String) -> void:
	if p.stage_frame != 84 or not (p.frozen or p.screen.confirming): return
	match key:
		"yesbt", "nobt", "closebt":
			if p.screen.confirming:
				p.frozen = key == "nobt"
				p.screen.confirm_exit(key == "yesbt")
			elif key == "closebt": p.frozen = false
		"quitbt":
			if not p.screen.confirming: p.screen.get_node("%Exit").pressed.emit()
		"bgmbt", "sfxbt":
			if p.screen.confirming: return
			var channel := key.left(3)
			var audio = p.screen.audio
			audio.set_level(channel,audio.prefs[channel],not audio.prefs["mute_"+channel])
		"lagbt":
			if not p.screen.confirming: effects = not effects
	p.redraw()


func _skill(p, board: Dictionary) -> void:
	var b: Dictionary = board.battle
	var event: String = p.screen.next_event
	var caster: Dictionary = {}; var portrait: Variant; var x := 430
	var fast: bool = board.profile.settings.fast
	var pose := 95 if fast else 67
	var allied: bool = event in ["play_skill_animation","effect","skill_impact","end_skill"] and b.pending != null
	if allied:
		caster = b.allies[b.pending-1]; portrait = caster.id
		x = 200 + 90 * (int(b.pending)-1); pose = 40 if fast else 15
	elif event in ["boss_effect","enemy_skill_impact","enemy_skill_end"] and board.prepared != null:
		caster = b.enemies[0]; portrait = board.prepared.portrait
	if portrait != null and int(portrait) in range(1,277) and board.outcome == null:
		var host: Control = p.host("skillusex")
		if host != null: host.position.x = x
		p.layer("skillusex", pose, {"char":portrait,"bgx":caster.element})
	else: p.hide_layer("skillusex")
	if effects and allied and board.outcome == null: p.layer("firego", 4, {"flamesx":caster.element})
	else: p.hide_layer("firego")


func _repeat_overlay(p, enabled: bool, results: bool) -> void:
	if not enabled:
		p.hide_layer("autorepeatgo")
		return
	p.layer("autorepeatgo", 2)
	p.hit("autorepeatgo", "turnoffbt", _cancel_repeat.bind(p,results))


func _cancel_repeat(p, results: bool) -> void:
	if results and p.stage_frame == 90 and p.screen.board.repeat_left != null:
		p.screen.card_action(&"cancel_repeat",p.screen.tr("Repeat cancelled."))
	elif not results and p.screen.board.profile.settings.repeat: _switch(p,"repeat")


func _result_pose(board: Dictionary, receipt: Dictionary) -> int:
	var stage: Dictionary = board.stage
	if board.outcome != "victory":
		# Frame 5 adds the shadow-series HP summary. Keep its retry rule, not its HUD.
		return 4 if stage.mode == "shadow" and _tries(board) <= 0 else 3
	match stage.mode:
		"story":
			if receipt.after_scene != null: return 4
			return 3 if stage.id in [28,58] else 1
		"tower": return 4 if stage.local_floor == 10 else 2
		"gate": return 3
		"training": return 3 if stage.pick in [4,8,12] else 1
	return 4


func _tries(board: Dictionary) -> int:
	# On exhaustion the receipt already contains the reset to three tries.
	if attempts_in_battle >= 0: return attempts_in_battle
	return 0 if board.shadow_card.tries == 3 else board.shadow_card.tries


func _chest_frames(stage: Dictionary) -> Array:
	match stage.mode:
		"gate", "shadow": return [4,5,5]
		"story": return [1,1,1] if stage.id < 31 else [2,2,2]
		"secret": return [1,3,3]
		"training":
			match stage.id:
				13: return [1,1,1]
				14: return [2,2,2]
				15: return [1,3,3]
	return [1,2,3]


func _unit_progress(xp: int, level: int) -> Vector2i:
	# Per-unit XP belongs to the combat formation, not the persistent DJ account.
	var base := 0; var width := 100
	for n in range(2, level+1):
		base += width
		if n == 100: width = 99999999
		elif n <= 25: width += 50
		elif n <= 50: width += 100
		elif n <= 75: width += 250
		else: width += 500
	return Vector2i(clampi(xp-base,0,width),width)


func _results(p, board: Dictionary) -> void:
	var r: Dictionary = p.screen.receipt
	var victory: bool = board.outcome == "victory"
	p.hide_layer("blackx")
	p.layer("resultsd", 1 if victory else 2, {}, {}, {1:{"visible":false}})
	var account: Dictionary = p.screen.economy.progress()
	var gained: int = account.account_xp - account.xphigh
	p.layer("djlvlx",1,{},{"":p.screen.tr("Lv.%d") % account.level})
	p.layer("resultsxp",1,{},{"":"%s/%s XP" % [Numbers.grouped(gained), Numbers.grouped(account.xpneed)]})
	p.layer("resultxpbar",1,{},{},{"xpbar":{"scale_x":clampf(account.xp_ratio,0,1)}})
	if r.is_empty() or not p.screen.economy.issue.is_empty():
		p.frozen = true
		p.layer("xpobtained",1,{},{"":p.screen.tr("Reward not saved")})
		for key in ["levelupshow","resultsparty","autorepeatgo","lastatkani","secret00"]: p.hide_layer(key)
		_result_buttons(p,3 if not p.screen.pending_save_error.is_empty() else 4)
		p.modal("resultbts")
		return
	var last: Variant = board.battle.allies[last_ally-1].id
	if victory and last != null and int(last) in range(1,277): p.layer("lastatkani",37,{"lastchar":last})
	else: p.hide_layer("lastatkani")
	# The secret outro returns to its idle frame at 184, not a held frame 95.
	p.hide_layer("secret00")
	_rewards(p, board, r, account)
	p.layer("xpobtained",1,{},{"":"+%s XP" % Numbers.grouped(r.earned_xp)})
	if account.account_xp - r.earned_xp < account.xphigh: p.layer("levelupshow")
	else: p.hide_layer("levelupshow")
	_result_buttons(p,_result_pose(board,r))
	_repeat_overlay(p, board.repeat_left != null, true)
	p.modal("autorepeatgo" if board.repeat_left != null else "")


func _result_buttons(p, pose: int) -> void:
	var actions := {"battlehomebt":p.leave}
	if pose in [1,3]: actions.retrybattlebt = p.screen.settle if not p.screen.pending_save_error.is_empty() else p.screen.start_attempt.bind(true)
	if pose in [1,2]: actions.nextbattlebt = _next.bind(p)
	var styles := {}
	for key: String in RESULT_BUTTONS:
		if not actions.has(key):
			for depth: int in RESULT_BUTTONS[key]: styles[depth] = {"visible":false}
	p.layer("resultbts",pose,{},{},styles)
	for key: String in actions: p.hit("resultbts",key,actions[key])


func _next(p) -> void:
	if p.stage_frame != 90 or p.screen.board.outcome != "victory": return
	# Let the mode select its next card before starting; never re-use the old receipt.
	p.page({"story":37,"tower":40,"training":43}[p.screen.board.stage.mode])
	if p.selectors.card_ready and p.screen.board.phase == "card": p.screen.start_attempt(false)


func _rewards(p, board: Dictionary, r: Dictionary, account: Dictionary) -> void:
	var poses := {}; var styles := {}
	var fields := {"totalgemsx":Numbers.grouped(account.gems), "totalgoldx":Numbers.grouped(account.gold),
		"gemsx":Numbers.grouped(r.gems), "goldx":Numbers.grouped(r.gold), "treasurex":Numbers.grouped(p.screen.total(board.found.chests) if r.items_visible else 0)}
	var unit_xp := str(r.save.xpstring).split("|")
	for i: int in board.battle.allies.size():
		var u: Dictionary = board.battle.allies[i]; var slot := i+1
		var root := "unitx%d" % slot; var bar := "xp%d" % slot
		poses[root] = 4 if u.id == null else 1
		styles[bar] = {"visible":u.id != null}
		styles["levelupshow%d" % slot] = {"visible":r.before[i] != null and r.after[i] > r.before[i]}
		if u.id == null: continue
		poses[root+".char"] = u.id
		for path: String in [".elementx",".elementxx",".elementxxx"]: poses[root+path] = u.element
		var level: int = r.after[i]
		fields[root+".lvlx"] = p.screen.tr("Lv.%d") % level; fields[root+".lvlxx"] = fields[root+".lvlx"]
		var progress := _unit_progress(unit_xp[u.id-1].to_int(), level)
		fields[bar+".xpx"] = p.screen.tr("Maximum level") if level == 100 else "%s XP" % Numbers.grouped(progress.y-progress.x)
		styles[bar+".xpbar"] = {"scale_x":1.0 if level == 100 else _ratio(progress.x,progress.y)}
	var boxes := _chest_frames(board.stage)
	for i in 3:
		var item := "itemx%d" % (i+1); var icon := "getx%d" % (i+1); var count := "numget%d" % (i+1)
		var kind: int = board.stage.loot.kinds[i]; var amount: int = board.found.chests[i]
		var show_item: bool = r.items_visible and kind > 0 and amount > 0
		# On victory itemx is the dim slot backing; getx and numget overlay actual drops.
		poses[item] = boxes[i]; styles[item] = {"visible":r.items_visible}
		styles[icon] = {"visible":show_item}; styles[count] = {"visible":show_item}
		if show_item:
			poses[icon] = kind; fields[count+".numx"] = "+%s" % Numbers.grouped(amount)
	p.layer("resultsparty",1,poses,fields,styles)
