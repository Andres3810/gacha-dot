extends Control

const Demo = preload("res://combat/demo.gd")
const PlayerMessage = preload("res://common/player_message.gd")
const Bundle = preload("res://common/bundle.gd")
const UIClips = preload("res://common/ui_clips.gd")
const Navigation = preload("res://hub/navigation.gd")
const AudioManager = preload("res://common/audio_manager.gd")
const Typography = preload("res://common/typography.gd")
const ProfileEconomy = preload("res://common/profile_economy.gd")
const Numbers = preload("res://common/number_format.gd")
@onready var audio: AudioManager = get_node("/root/ViewerAudio")
@onready var fonts: Typography = get_node("/root/ViewerFonts")
@onready var economy: ProfileEconomy = ProfileEconomy.for_tree(get_tree())
var drop_played := false
const MODES := ["story", "tower", "training", "shadow", "secret"]
const LABELS := ["Story", "Elemental Towers", "Training", "Shadows", "Secret 000"]
const STEPS := {"prepare":"Prepare wave", "enable_input":"Enable input", "dispatch":"Play turn",
	"basic_impact":"Resolve basic attack", "boss_effect":"Apply boss effect", "enemy_skill_impact":"Boss skill hit",
	"enemy_skill_end":"End enemy skill", "play_skill_animation":"Start skill", "effect":"Apply effect",
	"skill_impact":"Skill hit", "end_skill":"End skill", "side_delay_tick":"Advance wait",
	"close_wave":"Close wave", "advance_wave":"Next wave", "complete":"Finish battle"}

var session: RefCounted
var bundle := Bundle.new()
var skin := UIClips.new()
var board: Dictionary = {}
var next_event := ""
var action_ticks := 0
var action_events: Array = []
var prep_error := 0
var confirming := false
var receipt: Dictionary = {}
var copies := ""
var lines: Array[String] = []
var allies: Array[Button] = []
var enemies: Array[Button] = []
var plane: Node2D
var real_party := false
var passing_audio := false
var secret_fight := false
var resumed_campaign := false
var pending_save_error := ""
var menu_tabs: HBoxContainer


const SafeArea = preload("res://common/safe_area.gd")


func _ready() -> void:
	SafeArea.mount(self, Vector2.ZERO, false, $Page)
	if SafeArea.IOS.enabled:
		%DebugToggle.hide()
		%Debug.hide()
	for s in ["Legacy", "Strict"]: %Compat.add_item(s)
	for s in LABELS: %Mode.add_item(s)
	for i in [1, 2]: %TowerSet.add_item(tr("Set %d") % i, i)
	choose_mode(0)
	Navigation.load_native_if_present()
	if not Navigation.can_use(&"CombatSession"):
		%DebugToggle.disabled = true
		%HUD.text = "Battles unavailable"
		%Notice.text = "Battle is unavailable."
		refresh_wallet()
		return
	%DebugToggle.toggled.connect(%Debug.set_visible)
	session = ClassDB.instantiate(&"CombatSession")
	%Mode.item_selected.connect(choose_mode)
	%Pick.item_selected.connect(choice_changed)
	%TowerSet.item_selected.connect(choice_changed)
	%Row.text_changed.connect(func(_s: String): refresh_controls())
	%Example.pressed.connect(func(): %Row.text = JSON.stringify(Demo.STORY_EXAMPLE); refresh_controls())
	%NewDemo.pressed.connect(new_demo)
	%SelectStage.pressed.connect(select_stage)
	%Difficulty.pressed.connect(card_action.bind(&"toggle_difficulty", "Difficulty changed."))
	%ResetSeries.pressed.connect(card_action.bind(&"reset_series", "Series reset."))
	%Rebuild.pressed.connect(card_action.bind(&"rebuild_formation", "Formation rebuilt (one pass)."))
	%Start.pressed.connect(start_attempt.bind(false))
	%Retry.pressed.connect(start_attempt.bind(true))
	%Step.pressed.connect(advance)
	%Wait.pressed.connect(finish_delay)
	%MP.pressed.connect(aux_step.bind("mp_tick", null))
	%Repeat.toggled.connect(set_repeat)
	%Exit.pressed.connect(func(): confirming = true; refresh_controls())
	%Yes.pressed.connect(confirm_exit.bind(true))
	%No.pressed.connect(confirm_exit.bind(false))
	%Preview.pressed.connect(preview)
	%Settle.pressed.connect(settle)
	%Home.pressed.connect(enter_home)
	%Pulse75.pressed.connect(repeat_tick)
	%CancelRepeat.pressed.connect(card_action.bind(&"cancel_repeat", "Repeat cancelled."))
	for i in 7: allies.append(slot_button(%Friends, i + 1, "select"))
	for i in 5: enemies.append(slot_button(%Foes, i + 1, "mark"))
	open_art()
	if plane == null:
		menu_tabs = HBoxContainer.new(); $Page.add_child(menu_tabs)
		for key: String in Navigation.TABS:
			var b := Button.new(); b.text = Navigation.TABS[key]; b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.disabled = key == "battle" or not Navigation.tab_available(bundle,key)
			b.pressed.connect(Navigation.open_tab.bind(self,key)); menu_tabs.add_child(b)
		menu_tabs.hide()
	if not bundle.error.is_empty() or not bundle.combat_data_error.is_empty():
		%Notice.text = PlayerMessage.problem(bundle.error if not bundle.error.is_empty() else bundle.combat_data_error,"Select game data that includes Battle.")
		refresh_controls()
		return
	real_party = bundle.modules.has_all(["units","units_data","combat_data"])
	if real_party: %Compat.select(1)
	if has_meta(Navigation.COMBAT_CONTEXT) and real_party:
		session = get_meta(Navigation.COMBAT_CONTEXT)
		remove_meta(Navigation.COMBAT_CONTEXT)
		if not install_party(): return
		resumed_campaign = true
		audio.play_context("combat","title")
		if plane != null: plane.page(32)
		refresh()
	else: new_demo()
	if not economy.issue.is_empty(): %Notice.text = PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.")
	if plane != null and secret_fight:
		plane.selectors.illustration_choice(plane,147,true)
	elif plane != null and Navigation.launch_args(get_tree()) == PackedStringArray(["--illustration","147"]):
		plane.open_illustration(147)


func open_art() -> void:
	if not Navigation.can_use(&"CharaEngine"):
		%ArtNotice.text = "Some artwork is unavailable."
		%ArtNotice.show()
		return
	if bundle.modules.is_empty():
		var path := bundle.recalled_folder()
		if not path.is_empty(): bundle.open_combat(path)
	audio.bind(bundle.audio)
	fonts.bind(bundle.fonts)
	if not bundle.error.is_empty():
		%ArtNotice.text = PlayerMessage.problem(bundle.error,"Some artwork is unavailable.")
		%ArtNotice.show()
		return
	if bundle.modules.has("combat_ui"):
		var candidate = load("res://combat/combat_plane.gd").new()
		candidate.name = "CombatPlane"; add_child(candidate)
		if candidate.setup(self,bundle):
			plane = candidate
			return
		candidate.free()
		if not bundle.error.is_empty(): skin.issues["combat_ui"] = bundle.error
	if bundle.modules.has("combat"):
		skin.bind(bundle)
		for role: String in ["party", "enemy", "hud"]:
			skin.combat_paint(%StageArt.get_node(role), role, 1)
	if not bundle.audio_issue.is_empty():
		%ArtNotice.text = PlayerMessage.problem(bundle.audio_issue,"Sound unavailable.")
		%ArtNotice.show()


func refresh_art() -> void:
	if plane != null:
		plane.redraw()
		return
	if skin.bundle == null:
		%Field.visible = %ArtNotice.visible
		return
	var prepared: Variant = board.get("prepared")
	var frame: int = prepared.background if prepared != null and prepared.background != null else 1
	var arena: Control = %StageArt.get_node("arena")
	if skin.combat_paint(arena, "arena", frame):
		$Backdrop/Sky/Art.texture = skin.views[arena].view.get_texture()
	var fighting: bool = board.get("phase") == "fighting"
	%StageArt.get_node("enemy").visible = fighting and (prepared == null or prepared.body_children != 0)
	%StageArt.get_node("party").visible = fighting
	%StageArt.get_node("hud").visible = fighting
	%StageArt.visible = not skin.views.is_empty()
	%ArenaFrame.visible = %StageArt.visible
	%ArtNotice.text = "" if skin.issues.is_empty() else PlayerMessage.problem(", ".join(skin.issues.values()),"Some artwork is unavailable.")
	if not bundle.audio_issue.is_empty(): %ArtNotice.text += " " + PlayerMessage.problem(bundle.audio_issue,"Sound unavailable.")
	%ArtNotice.visible = not skin.issues.is_empty() or not bundle.audio_issue.is_empty()
	%Field.visible = %ArenaFrame.visible or %ArtNotice.visible
	%Side.size_flags_horizontal = Control.SIZE_FILL if %ArenaFrame.visible else Control.SIZE_EXPAND_FILL
	%Side.visible = fighting or not %ArenaFrame.visible


func _exit_tree() -> void:
	if not passing_audio:
		audio.clear()
		fonts.clear()
	skin.clear()
	bundle = null
	session = null
	for button: Button in allies + enemies: button.free()
	allies.clear()
	enemies.clear()


func slot_button(parent: Control, slot: int, event: String) -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 14)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(aux_step.bind(event, slot))
	parent.add_child(button)
	return button


func log_line(message: String) -> void:
	lines.append(message)
	if lines.size() > 24: lines.pop_front()
	%Events.text = "\n".join(lines)


func new_demo() -> void:
	if not bundle.error.is_empty() or not bundle.combat_data_error.is_empty():
		%Notice.text = PlayerMessage.problem(bundle.error if not bundle.error.is_empty() else bundle.combat_data_error,"Select game data that includes Battle.")
		return
	var text: String = %Seed.text.strip_edges()
	if not text.is_valid_int() or str(text.to_int()) != text:
		%Notice.text = "Invalid seed: enter a 64-bit integer without leading zeros. The session is unchanged."
		return
	var units: Array = Demo.units() if bundle.combat_data.is_empty() else bundle.combat_data.units
	var image: Dictionary
	if real_party:
		var ready := economy.units_open(bundle)
		if not ready.ok:
			%Notice.text = PlayerMessage.problem(ready.error,"Battle is unavailable.")
			return
		image = ProfileEconomy.Units.campaign_image(economy.data.get("campaign",ProfileEconomy.Units.campaign_defaults()))
	else: image = Demo.image()
	if not accept(session.call(&"initialize", %Compat.get_item_text(%Compat.selected).to_lower(), image, units, text.to_int(), null)): return
	if real_party and not install_party(): return
	clear_attempt()
	audio.play_context("combat","title")
	lines.clear()
	log_line(tr("New demo %s · seed %d") % [board.compat, board.seed])
	update_copies()
	%Notice.text = "Pick an encounter and open its card."
	refresh()


func install_party() -> bool:
	var ready := economy.units_open(bundle)
	if not ready.ok:
		%Notice.text = PlayerMessage.problem(ready.error,"Battle is unavailable.")
		return false
	return accept(session.call(&"load_units",economy.units_state(bundle),economy.campaign_wallet()))


func campaign_command(method: StringName) -> Dictionary:
	if not real_party: return session.call(method)
	var preview: Dictionary = session.call(&"preview_command",String(method))
	if not preview.ok: return preview
	if preview.get("save") == null: return session.call(method)
	# Publish observers only after disk and native campaign committed the same transition.
	var error := economy.save_campaign(preview,method == &"settle_into")
	if not error.is_empty(): return {"ok":false,"error":error,"write_failed":true}
	var result: Dictionary = session.call(method)
	economy.changed.emit()
	return result


func clear_attempt() -> void:
	resumed_campaign = false
	pending_save_error = ""
	action_ticks = 0
	action_events = []
	drop_played = false
	prep_error = 0
	confirming = false
	next_event = ""
	receipt = {}
	%Receipt.text = ""
	%Receipt.hide()


func choose_mode(index: int) -> void:
	%Pick.clear()
	match MODES[index]:
		"story":
			for id in range(1, 59):
				if id not in [29,30]: %Pick.add_item(tr("Stage %d") % id, id)
		"tower":
			for id in range(1, 7): %Pick.add_item(tr("Route %d") % id, id)
			%Pick.add_item(tr("Gate"), 7)
		"training":
			for id in range(1, 16): %Pick.add_item((tr("Material %d") if id < 13 else tr("Shadow %d")) % id, id)
		"shadow":
			for id: int in Demo.BOSSES: %Pick.add_item(tr("Boss %d") % id, id)
		"secret": %Pick.add_item("Illustration 147", 147)
	%TowerSet.visible = MODES[index] == "tower"
	%StoryInput.visible = MODES[index] == "story"
	choice_changed(0)


func choice_changed(_index: int) -> void:
	%Row.clear()
	if bundle.combat_data.is_empty() and %Mode.selected == 0 and %Pick.get_selected_id() == 1:
		%Row.text = JSON.stringify(Demo.STORY_EXAMPLE)
	%Example.disabled = %Pick.get_selected_id() != 1
	refresh_controls()


func selected_kind() -> String:
	return "gate" if %Mode.selected == 1 and %Pick.get_selected_id() == 7 else MODES[%Mode.selected]


func select_stage() -> void:
	var id: int = %Pick.get_selected_id()
	var kind := selected_kind()
	var row: Variant = null
	match kind:
		"story":
			if not bundle.combat_data.is_empty():
				var card: Dictionary = bundle.combat_data.story[str(id)]
				row = {"level":card.level, "xp":card.xp, "waves":card.waves}
			else:
				row = fallback_story_row(id)
				if row == null: return
		"tower": row = {"set": %TowerSet.get_selected_id()}
		"gate": id = %TowerSet.get_selected_id()
		"training": row = Demo.training(id) if bundle.combat_data.is_empty() else bundle.combat_data.training[str(id)]
		"shadow": row = Demo.shadow(id) if bundle.combat_data.is_empty() else bundle.combat_data.shadow[str(id)]
	var result: Dictionary
	if kind == "secret":
		result = session.call(&"illustration", id, true)
		if result.ok and not result.entered:
			%Notice.text = "This profile has not unlocked that illustration."
			return
	else: result = session.call(&"select_stage", kind, id, row)
	if not accept(result): return
	clear_attempt()
	%Notice.text = "Card opened · nothing collected."
	refresh()


func fallback_story_row(id: int) -> Variant:
	var raw: String = %Row.text.strip_edges()
	if raw.is_empty():
		%Notice.text = tr("Story stage %d has no card yet. Load one under Tools.") % id
		return null
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		%Notice.text = PlayerMessage.problem(json.get_error_message(),"This stage card could not be read.")
		return null
	var row: Dictionary = json.data
	for key in ["level", "xp"]:
		if row.has(key): row[key] = json_integer(row[key])
	if row.get("waves") is Array:
		for wave: Variant in row.waves:
			if wave is Array:
				for i in wave.size(): wave[i] = json_integer(wave[i])
	return row


func json_integer(value: Variant) -> Variant:
	if value is float and value >= 0 and value <= 65535 and floor(value) == value: return int(value)
	return value


func accept(result: Dictionary) -> bool:
	if result.ok:
		if result.has("snapshot"): board = result.snapshot
		return true
	board = session.call(&"snapshot") if not board.is_empty() else board
	var caption := "Reward not saved" if result.get("write_failed",false) else "Battle is unavailable."
	if result.has("code"):
		prep_error = result.code
		if prep_error == 2109:
			caption = "No previous encounter. No reward was collected."
		elif prep_error == 1065:
			caption = "This wave cannot be played. Choose another encounter."
	var detail := PlayerMessage.problem("%s: %s" % [prep_error,result.error],caption)
	%Notice.text = detail
	log_line(detail)
	refresh()
	return false


func card_action(method: StringName, message: String) -> void:
	var result: Dictionary = campaign_command(method) if method == &"reset_series" else session.call(method)
	if accept(result):
		%Notice.text = message
		refresh()


func start_attempt(retry: bool) -> void:
	var result := campaign_command(&"retry" if retry else &"start")
	if not accept(result): return
	clear_attempt()
	next_event = "prepare"
	%Notice.text = "Retry started." if retry else "Attempt started."
	if retry: log_line(tr("Retry without going back to start: ") + balances())
	refresh()


func advance() -> void:
	if %Step.disabled: return
	var event := next_event
	var previous: Dictionary = board.battle
	if not accept(session.call(&"step", event, null, null)): return
	var b: Dictionary = board.battle
	action_events = board.events.duplicate()
	if event == "effect":
		for i in b.allies.size():
			var healed := int(b.allies[i].hp) - int(previous.allies[i].hp)
			if healed > 0: action_events.append({"kind":"heal", "slot":i+1, "amount":healed})
	step_audio(event)
	log_line(tr(STEPS[event]))
	if event == "enable_input": %Notice.text = "Mark a target or pick an ally skill before moving on."
	if board.prepared != null and board.prepared.body_children == 0:
		%Notice.text = PlayerMessage.problem("000: body %d has no children" % board.ram.body_frames[0],"No opponent appeared.")
	if board.outcome != null:
		next_event = "" if event == "complete" else "complete"
	elif board.next_wave:
		next_event = "advance_wave" if event == "close_wave" else "close_wave"
	else:
		match event:
			"advance_wave": next_event = "prepare"
			"prepare": next_event = "enable_input"
			"play_skill_animation": next_event = "effect"
			"effect": next_event = "skill_impact" if b.allies[b.pending - 1].active <= 20 else "end_skill"
			"skill_impact": next_event = "end_skill"
			"boss_effect": next_event = "enemy_skill_impact"
			"enemy_skill_impact": next_event = "enemy_skill_end"
			_: next_event = "dispatch"
		for e: Dictionary in board.events:
			match e.kind:
				"basic": next_event = "basic_impact"
				"boss_cast": next_event = "boss_effect"
				"cast": next_event = "play_skill_animation"
		if b.side_delay != null: next_event = "side_delay_tick"
	action_ticks = presentation_hold(event)
	refresh()


func presentation_hold(event: String) -> int:
	# Normal-speed presentation ticks, not callbacks or coefficients of the battle engine.
	match event:
		"prepare": return 24
		"enable_input": return 32
		"complete", "close_wave": return 24
	if next_event in ["complete", "close_wave"]: return 24
	if next_event == "basic_impact": return 12
	if next_event in ["play_skill_animation", "effect", "boss_effect", "enemy_skill_impact", "skill_impact"]: return 14
	if event in ["basic_impact", "effect", "skill_impact", "enemy_skill_impact"]: return 14
	return 0


func presentation_tick() -> void:
	if not %MP.disabled:
		var previous: Dictionary = board.battle.mp
		if not accept(session.call(&"step", "mp_tick", null, null)): return
		var mp: Dictionary = board.battle.mp
		if mp.balance != previous.balance or mp.ready != previous.ready:
			if plane == null: refresh()
			else:
				refresh_controls()
				plane.battle_art.refresh_mp(plane,board,mp.balance != previous.balance)
	if action_ticks > 0:
		action_ticks -= 2 if board.profile.settings.fast else 1
		if action_ticks > 0: return
	if not %Step.disabled: advance()
	elif not %Settle.disabled: settle()


func step_audio(event: String) -> void:
	var b: Dictionary = board.battle
	if event == "prepare":
		if b.wave == 1:
			var selector: Variant = board.prepared.music
			if selector == null:
				match board.stage.mode:
					"story", "tower", "gate": selector = 3
					"training": selector = 4
					"shadow": selector = 6 if board.stage.id in [1,22,23] else 5
			var role: String = {3:"battle_1", 4:"battle_2", 5:"boss_1", 6:"boss_2"}.get(selector, "")
			audio.play_music(role, true)
		if b.wave in [1,2,3]: audio.effect("wave_%d" % (3 if b.wave == 1 and b.boss != null else b.wave))
	elif event == "complete":
		if board.outcome == "defeat": audio.play_music("defeat", true)
		elif board.outcome == "victory": audio.effect("game_complete")
	elif event == "effect" and b.pending != null and b.allies[b.pending - 1].active in [6,16,21]:
		audio.effect("heal")
	if event in ["complete", "prepare", "close_wave", "advance_wave"]: return
	for request: Dictionary in board.events:
		if request.kind == "sound":
			var usage: String = request.usage
			if usage in ["summon_ally", "summon_enemy"]: usage = "summon"
			audio.effect("%s_%d" % [usage, request.value])
		elif request.kind == "drop" and not drop_played and (request.gem or request.gold_extra != null or true in request.chests):
			drop_played = true
			audio.effect("drop")


func finish_delay() -> void:
	if %Wait.disabled: return
	for _i in int(board.battle.side_delay):
		if next_event != "side_delay_tick" or %Step.disabled: break
		advance()


func aux_step(event: String, arg: Variant) -> void:
	if not accept(session.call(&"step", event, arg, null)): return
	match event:
		"select": log_line(tr("Ally %d skill") % arg)
		"mark": log_line(tr("Target: enemy %d") % arg)
		"mp_tick": log_line(tr("MP and cooldown pulse"))
		"settings": log_line(tr("Repeat on") if arg.repeat else tr("Repeat off"))
	refresh()


func set_repeat(enabled: bool) -> void:
	aux_step("settings", {"auto": enabled, "fast": enabled, "repeat": enabled})


func confirm_exit(yes: bool) -> void:
	if accept(session.call(&"confirm_exit", yes)):
		confirming = false
		if yes: next_event = "complete"
		refresh()


func preview() -> void:
	var result: Dictionary = session.call(&"preview")
	if not accept(result): return
	%Receipt.text = tr("Preview · not collected: ") + (reward(result.reward) if result.reward != null else "%s XP · %s" % [Numbers.grouped(result.live_xp), loot(result.found)])
	%Receipt.show()


func settle() -> void:
	if %Settle.disabled: return
	var previous_stock: Array = board.profile.materials.duplicate()
	var result := campaign_command(&"settle_into")
	var retrying_save := not pending_save_error.is_empty()
	pending_save_error = str(result.error) if result.get("write_failed",false) else ""
	if not accept(result): return
	if retrying_save and plane != null: plane.frozen = false
	var issue := "" if real_party else economy.combat_receipt(result, previous_stock)
	if not issue.is_empty():
		%Notice.text = PlayerMessage.problem(issue,"Reward not saved")
		%Receipt.text = %Notice.text
		%Receipt.show()
		log_line(%Notice.text)
		refresh()
		return
	receipt = result
	var level_up: bool = receipt.account_levels[1] > receipt.account_levels[0]
	for i in receipt.before.size():
		if receipt.before[i] != null and receipt.after[i] > receipt.before[i]: level_up = true
	if level_up: audio.effect("level_up")
	update_copies()
	%Receipt.text = tr("Reward collected · %s · materials +%s") % [reward(receipt), Numbers.grouped(total(board.profile.materials) - total(previous_stock))]
	%Receipt.show()
	log_line(%Receipt.text)
	refresh()


func reward(r: Dictionary) -> String:
	return tr("%s XP · %s gems (bonus %s) · %s gold · %s") % [Numbers.grouped(r.earned_xp), Numbers.grouped(r.gems), Numbers.grouped(r.clear_bonus), Numbers.grouped(r.gold), tr("copy #%d") % r.copy if r.copy != null else tr("no copy")]


func total(counts: Array) -> int:
	var sum := 0
	for n: int in counts: sum += n
	return sum


func loot(found: Dictionary) -> String:
	return tr("%s gems · %s gold · %s chests") % [Numbers.grouped(found.gems), Numbers.grouped(found.gold), Numbers.grouped(total(found.chests))]


func repeat_tick() -> void:
	if %Pulse75.disabled: return
	var result := campaign_command(&"repeat_tick")
	if not accept(result): return
	if result.retry:
		clear_attempt()
		next_event = "prepare"
		var emission := tr("Save requested.") if result.save != null else tr("Nothing saved.")
		if result.save == null and board.stage.mode == "shadow": emission = tr("No further charge or save.")
		%Notice.text = tr("Pulse 75/75 · automatic retry. ") + emission
		log_line(%Notice.text)
	refresh()


func update_copies() -> void:
	var emitted: Dictionary = session.call(&"emit_save")
	if not accept(emitted): return
	var owned := PackedStringArray()
	var values: PackedStringArray = emitted.save.cstring.split("|")
	for i in values.size():
		if values[i].to_int() > 0: owned.append("#%d ×%s" % [i + 1, values[i]])
	copies = ", ".join(owned)


func balances() -> String:
	var p: Dictionary = economy.data if real_party and economy.sandbox_mode else board.profile
	return tr("Gems %s · gold %s · XP %s · materials %s · copies: %s") % [Numbers.grouped(p.gems), Numbers.grouped(p.gold), Numbers.grouped(p.account_xp), Numbers.grouped(total(p.materials)), copies if not copies.is_empty() else tr("none extra")]


func refresh_wallet() -> void:
	var rows := PackedStringArray()
	if not board.is_empty(): rows.append(balances() if real_party else "Demo: " + balances())
	if economy.issue.is_empty():
		var wallet := economy.data
		rows.append(tr("Profile: %s gems · %s gold · %s XP") % [Numbers.grouped(wallet.gems), Numbers.grouped(wallet.gold), Numbers.grouped(wallet.account_xp)])
	%Economy.text = "\n".join(rows)


func enter_home() -> void:
	var before := balances()
	if not accept(session.call(&"enter_home")): return
	economy.enter_home()
	audio.play_music("title")
	clear_attempt()
	%Receipt.text = tr("Before: %s\nStart: %s") % [before, balances()]
	%Receipt.show()
	%Notice.text = "Start · balance caps applied."
	refresh()


func refresh_controls() -> void:
	var ready_to_play := not board.is_empty()
	var phase: String = board.get("phase", "")
	if menu_tabs != null: menu_tabs.visible = phase in ["menu","card"]
	var fighting := phase == "fighting"
	var can_choose := ready_to_play and not fighting
	var b: Variant = board.get("battle")
	var live: bool = fighting and board.outcome == null and prep_error == 0 and b.prepared_wave == b.wave
	var card: Variant = board.get("stage")
	var shadow: bool = phase == "card" and card.mode == "shadow"
	%Compat.disabled = session == null or (fighting and prep_error == 0)
	%Seed.editable = not %Compat.disabled
	%NewDemo.disabled = session == null or %Compat.disabled
	for control: Button in [%SelectStage, %Mode, %Pick, %TowerSet, %Rebuild]: control.disabled = not can_choose
	%StoryInput.visible = %Mode.selected == 0 and bundle.combat_data.is_empty()
	%Row.editable = can_choose and bundle.combat_data.is_empty()
	%Example.disabled = not %Row.editable or %Pick.get_selected_id() != 1
	%Difficulty.visible = shadow
	%ResetSeries.visible = shadow
	%Difficulty.disabled = not shadow or card.preview_first != 1
	%Start.disabled = phase != "card" or prep_error != 0
	%Step.disabled = not fighting or next_event.is_empty() or prep_error != 0 or confirming
	%Step.text = STEPS.get(next_event, "Next step")
	%Wait.visible = next_event == "side_delay_tick"
	%Wait.disabled = %Step.disabled or not %Wait.visible
	%MP.disabled = not live or confirming or not b.mp.registered or not b.gates.input or board.next_wave
	%Repeat.disabled = not live or confirming or not b.gates.input or board.next_wave
	if ready_to_play: %Repeat.set_pressed_no_signal(board.profile.settings.repeat)
	%Exit.disabled = not fighting or prep_error != 0 or board.outcome != null or b.prepared_wave == 0
	%Exit.visible = not confirming
	%Yes.visible = confirming
	%No.visible = confirming
	%Preview.disabled = card == null or phase in ["results", "fault"] or prep_error != 0
	%Settle.disabled = not economy.issue.is_empty() or not fighting or board.outcome == null or next_event != ""
	%Retry.disabled = phase != "results"
	%Pulse75.disabled = phase != "results" or board.repeat_left == null
	%CancelRepeat.disabled = %Pulse75.disabled
	%Pulse75.text = tr("+1 pulse (%d/75)") % (75 - int(board.repeat_left)) if not %Pulse75.disabled else tr("+1 repeat pulse")
	%Home.disabled = not can_choose
	%Start.visible = not fighting and phase != "results"
	%Step.visible = fighting
	%Exit.visible = fighting and not confirming and board.outcome == null
	%Retry.visible = phase == "results"
	%Settle.visible = phase == "results" or (fighting and board.outcome != null)
	%Home.visible = not fighting
	%Teams.visible = fighting and b != null
	if b == null: return
	for i in allies.size():
		var u: Dictionary = b.allies[i]
		var skill := tr("Heal") if u.get("active") == 21 else tr("Skill")
		allies[i].text = tr("%d · Empty") % (i+1) if u.id == null else "%d · #%d   HP %d/%d   %s %d" % [i+1,u.id,u.hp,u.max_hp,skill,u.active]
		allies[i].accessibility_description = allies[i].text if u.id == null else tr("%s · MP %d · cooldown %d/360") % [allies[i].text,u.cost,b.mp.ready[i]]
		allies[i].disabled = not live or confirming or next_event not in ["dispatch", "basic_impact", "side_delay_tick"] or board.profile.settings.auto or b.boss_opening or not b.gates.input or u.id == null or not u.alive or b.mp.balance < u.cost or b.mp.ready[i] < 360
	for i in enemies.size():
		var e: Dictionary = b.enemies[i]
		enemies[i].text = "%d · —" % (i+1) if e.id == null else "%s%d · #%d  HP %d/%d  ATK %d  DEF %s" % ["▸ " if b.marked_enemy == i+1 else "",i+1,e.id,e.hp,e.max_hp,e.atk,e.stats.def]
		enemies[i].accessibility_description = enemies[i].text if e.id == null else tr("%s · element %d · ATK%% %s · crit %s%% ×%s") % [enemies[i].text,e.element,e.stats.atk_pct,e.stats.crit_rate,e.stats.crit_factor]
		enemies[i].disabled = not live or confirming or not b.gates.input or not e.alive or e.hp <= 0 or board.next_wave


func refresh() -> void:
	refresh_controls()
	if board.is_empty(): return
	refresh_art()
	var stage: Variant = board.stage
	%Card.text = tr("Pick a card") if stage == null else tr("%s %d · level %d · %d waves · %s XP") % [tr("Gate") if stage.mode == "gate" else tr(LABELS[MODES.find(stage.mode)]),stage.pick,stage.level,stage.waves,Numbers.grouped(stage.xp)]
	if stage != null and stage.mode == "shadow":
		var c: Dictionary = board.shadow_card
		%Card.text += tr(" · %s · %d tries · HP %d") % [tr("Hard") if c.difficulty == "hard" else tr("Normal"),c.tries,c.hp]
	elif stage != null and stage.mode == "tower": %Card.text += tr(" · set %d · route %d · floor %d") % [stage.set,stage.id,stage.local_floor]
	refresh_wallet()
	var b: Variant = board.battle
	%HUD.text = tr("Getting ready") if b == null else tr("Wave %d/%d · %s turn\nMP %d/%d · DEF bonus %s\nTarget: %s · skill: %s\nLoot: %s") % [b.wave,b.wave_count,tr("ally") if b.side == "ally" else tr("enemy"),b.mp.balance,b.mp.limit,b.group.def,tr("enemy %d") % b.marked_enemy if b.marked_enemy != null else tr("unmarked"),tr("ally %d") % b.pending if b.pending != null else tr("none"),loot(board.found)]
	if board.outcome != null: %HUD.text += "\n" + (tr("Retreat") if board.end_reason == "abandoned" else (tr("Victory") if board.outcome == "victory" else tr("Defeat")))
