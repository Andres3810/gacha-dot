extends "res://minigames/arcade_screen.gd"

const POSES := ["up", "right", "down", "left"]
const ARROWS := ["↑", "→", "↓", "←"]
const DIRECTIONS := ["Up", "Right", "Down", "Left"]
const KEYS := {"left": [KEY_W, KEY_D, KEY_S, KEY_A], "right": [KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT]}
const PHASE := {"preparing": "Get ready", "demo": "Memorize", "response": "Your turn", "interval": "Round over", "results": "Results"}

@export_range(1, 240) var tick_hz: int = 24
@export var seed: int = 0
@onready var difficulty: OptionButton = %Difficulty
var sequences: Dictionary[String, Label] = {}
var controls: Dictionary[String, HBoxContainer] = {}
var panels: Dictionary[String, Control] = {}
var feedback := {}
var board: Dictionary = {}
var records := {"easy": 0, "hard": 0}
var bits := 0
var gems := 0
var accumulator := 0.0
var stage_active := false
var cue_tick := -1
var cue_directions := {}
var move_ticks := {}
var move_directions := {}
var press_ticks := {}
var response_tick := -1
var loss_tick := -100
var clear_tick := -100


func _ready() -> void:
	difficulty.add_item("Easy")
	difficulty.add_item("Hard")
	make_pad("left", "Lemo  ·  WASD", Color.AQUAMARINE)
	make_pad("right", "Yuni  ·  Arrow keys", Color.LIGHT_PINK)
	difficulty.item_selected.connect(func(_i: int): show_wallet())
	%Start.pressed.connect(func(): begin(session.call(&"start", selected_difficulty(), seed)))
	%Finish.pressed.connect(func(): update_board(session.call(&"confirm_exit")))
	%Retry.pressed.connect(func(): begin(session.call(&"retry")))
	%Home.pressed.connect(enter_home)
	records = economy.data.records.dance.duplicate()
	bits = economy.data.bits
	gems = economy.data.gems
	show_idle()
	if open_arcade(&"LemoYuniDanceSession", "battle_2"):
		stage_active = open_plane("dance")
		if stage_active: return
		%Floor.show()
		var right: Control = %StageArt.get_node("RightCue")
		if bundle.game_tree("cue").get("frames", {}).has(30248):
			right.pivot_offset_ratio = Vector2(0.5, 0.5)
			right.scale.x = -1
		paint(%StageArt, "dance_stage")
		$Backdrop/Sky/Art.texture = bundle.scene_leaf("minigames", bundle.game_tree("dance_stage"), 30189)
		paint(%StageArt.get_node("HudArt"), "dance_hud")
		dress_dance()


func make_pad(side: String, title: String, accent: Color) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Pads.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := Label.new()
	heading.text = title
	heading.modulate = accent
	heading.add_theme_font_size_override("font_size", 24)
	header.add_child(heading)
	var art := Control.new()
	art.custom_minimum_size.y = 54
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.hide()
	header.add_child(art)
	panels[side] = art
	var sequence := Label.new()
	sequence.add_theme_font_size_override("font_size", 20)
	column.add_child(sequence)
	sequences[side] = sequence
	var row := HBoxContainer.new()
	column.add_child(row)
	controls[side] = row
	for i in 4:
		var key := Button.new()
		key.text = "%s  %s" % [ARROWS[i], ["W", "D", "S", "A"][i]] if side == "left" else ARROWS[i]
		key.accessibility_name = DIRECTIONS[i]
		key.custom_minimum_size = Vector2(52, 44)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.focus_mode = Control.FOCUS_NONE
		key.button_down.connect(press_note.bind(side, i + 1))
		row.add_child(key)


func selected_difficulty() -> String:
	return difficulty.get_item_text(difficulty.selected).to_lower()


func show_wallet() -> void:
	var d := selected_difficulty()
	%Wallet.text = tr("%s best: %d   |   Balance: %s bits · %s gems") % [tr(d.capitalize()), records[d], Numbers.grouped(bits), Numbers.grouped(gems)]


func show_idle() -> void:
	set_process(false)
	board.clear()
	feedback.clear()
	difficulty.disabled = false
	%Start.show()
	%Finish.hide()
	%Result.hide()
	%HUD.text = "Pick a difficulty and start the game."
	%Clock.text = "Response clock"
	%Bar.value = 0.0
	for side in controls:
		sequences[side].text = "—"
		for key: Button in controls[side].get_children():
			key.disabled = true
	show_wallet()
	dress_dance()


func show_error(message: String) -> void:
	show_idle()
	recover_controls()
	%Start.disabled = true
	%HUD.text = PlayerMessage.problem(message,"This mini game is unavailable.")
	push_error(message)


func begin(reply: Dictionary) -> void:
	if stage_active and reply.ok:
		plane.play()
		for side: String in KEYS:
			for dir in range(1, 5):
				plane.hit("%sdancebt%d" % [side, dir], press_note.bind(side, dir))
	cue_tick = -1
	cue_directions.clear()
	move_ticks.clear()
	move_directions.clear()
	press_ticks.clear()
	feedback.clear()
	response_tick = -1
	loss_tick = -100
	clear_tick = -100
	if not update_board(reply):
		return
	accumulator = 0.0
	audio.play_music("battle_2")
	difficulty.disabled = true
	%Start.hide()
	%Summary.text = ""
	set_process(true)


func _input(event: InputEvent) -> void:
	if board.get("state") != "response" or not event is InputEventKey or not event.pressed or event.echo:
		return
	for side: String in KEYS:
		var i: int = KEYS[side].find(event.keycode)
		if i >= 0:
			get_viewport().set_input_as_handled()
			press_note(side, i + 1)
			return


func press_note(side: String, direction: int) -> void:
	if board.is_empty() or board.finished: return
	update_board(session.call(&"press", side, direction))


func _process(delta: float) -> void:
	var interval := 1.0 / tick_hz
	accumulator += delta
	if accumulator < interval: return
	while accumulator >= interval:
		accumulator -= interval
		if not update_board(session.call(&"step"), false):
			return
		if board.result_frame == 37 and not board.settled:
			var paid: Dictionary = session.call(&"settle_into", records[board.difficulty], bits, gems)
			if not paid.ok:
				show_error(paid.error)
				return
			var issue := economy.arcade_receipt("dance", board.difficulty, board.score, board.reward)
			if not issue.is_empty():
				show_error(issue)
				return
			if paid.new_record:
				records[board.difficulty] = paid.best_score
			bits = economy.data.bits
			gems = economy.data.gems
			show_wallet()
			board = session.call(&"snapshot")
			%Summary.text = tr("Reward collected: %s bits · %s gems. %s: %d") % [Numbers.grouped(board.reward.bits), Numbers.grouped(board.reward.gems),
				tr("New best") if paid.new_record else tr("Best"), paid.best_score]
			%Home.disabled = false
			%Retry.disabled = false
		if board.result_frame == 44:
			set_process(false)
			break
	if stage_active: draw_stage()


func update_board(reply: Dictionary, draw := true) -> bool:
	if not reply.ok:
		show_error(reply.error)
		return false
	var next: Dictionary = reply.snapshot
	if next.result_frame == 3 and board.get("result_frame") != 3: audio.effect("game_complete")
	if next.state in ["preparing", "demo"]:
		feedback.clear()
		if next.cue_position == 0:
			cue_tick = -1
			cue_directions.clear()
			move_directions.clear()
			press_ticks.clear()
			response_tick = -1
		elif next.cue_position != board.get("cue_position", 0):
			cue_tick = next.tick
			for side: String in KEYS:
				cue_directions[side] = next[side].targets[next.cue_position - 1]
				move_directions[side] = cue_directions[side]
				move_ticks[side] = cue_tick
	elif next.state == "response" and board.get("state") == "demo":
		response_tick = next.tick
		move_directions.clear()
	elif board.get("state") == "response":
		for side: String in controls:
			if next[side].cursor > board[side].cursor:
				feedback[side] = next[side].last
				press_ticks[side] = next.tick
				if next[side].marks[board[side].cursor - 1] == 2:
					move_directions[side] = next[side].last
					move_ticks[side] = next.tick
					audio.effect("drop")
				else:
					loss_tick = next.tick
					audio.effect("dance_miss")
		if next.response_left < board.response_left and next.state != "response":
			if board.left.cursor > board.notes_per_side and board.right.cursor > board.notes_per_side:
				clear_tick = next.tick
				audio.effect("dance_round_clear")
			if next.response_left <= 0:
				loss_tick = next.tick
				audio.effect("dance_miss")
	elif next.state == "interval" and next.phase_left == 10:
		move_directions.clear()
	board = next
	%HUD.text = tr("%s   |   Round %d   |   Lives: %d   |   Score: %d") % [tr(PHASE[board.state]), board.round, board.lives, board.score]
	%Clock.text = tr("Response: %d / %d ticks") % [board.response_left, board.response_limit]
	%Bar.value = clampf(float(board.response_left) / board.response_limit, 0.0, 1.0) if board.response_limit > 0 else 0.0
	if not stage_active:
		for side in sequences: show_sequence(side)
		dress_dance()
	%Finish.visible = not board.finished
	%Result.visible = board.finished
	if board.finished and not board.settled:
		%Summary.text = tr("Reward pending: %s bits · %s gems (frame %d / 37)") % [Numbers.grouped(board.reward.bits), Numbers.grouped(board.reward.gems), board.result_frame]
		%Home.disabled = true
		%Retry.disabled = true
	if stage_active and draw: draw_stage()
	return true


func draw_stage() -> void:
	var phase: String = board.state
	var tick: int = board.tick
	if phase == "preparing":
		plane.layer("getready", 2 + tick).show()
	else:
		plane.host("getready").hide()
	var ratio := 1.0
	if phase in ["response", "results"] or (phase == "interval" and board.phase_left > 10):
		ratio = clampf(float(board.response_left) / board.response_limit, 0.0, 1.0) if board.response_limit > 0 else 0.0
	plane.layer("danceui", 1, [], {"scorex": tr("Score: %d") % board.score, "stagex": tr("Stage %d") % board.round}, {"timerbarx": {"scale_x": ratio, "visible": ratio > 0.0}})
	plane.layer("dancelives", clampi(board.lives, 1, 6) if board.lives > 0 else 6)
	plane.layer("showbits", 1, [], {"bitsx": "+"+Numbers.grouped(board.reward.bits), "gemsx": "+"+Numbers.grouped(board.reward.gems)})
	draw_effect("minusone", tick - loss_tick, 27)
	draw_effect("lemoclearx", tick - clear_tick, 30)
	for side: String in KEYS: draw_side(side)
	if board.finished:
		plane.results(board.result_frame, board.score, records[board.difficulty], board.reward.bits, board.reward.gems)


func draw_effect(instance: String, age: int, end: int) -> void:
	if age >= 0 and 2 + age <= end:
		plane.layer(instance, 2 + age).show()
	else:
		plane.host(instance).hide()


func draw_side(side: String) -> void:
	var right := side == "right"
	var tick: int = board.tick
	var phase: String = board.state
	var left: int = board.phase_left
	var role := side + "_dancer"
	var direction: int = move_directions.get(side, 0)
	var dancer_frame := 1
	if board.finished:
		dancer_frame = 2 + (int(board.result_frame) - 2) % 16
	elif direction > 0:
		var first := pose(role, POSES[direction - 1])
		var last: int = {18: 30, 31: 44, 45: 56, 57: 70}.get(first, first)
		dancer_frame = clampi(first + tick - int(move_ticks[side]), maxi(first, 1), maxi(last, 1))
	plane.layer("yunix" if right else "lemox", dancer_frame)
	var cue := side + "noteshow"
	var cue_frame := 0
	var arrow: int = cue_directions.get(side, 0)
	if cue_tick >= 0 and phase == "demo":
		cue_frame = mini(3 + tick - cue_tick, 10)
	elif phase in ["response", "interval"] and press_ticks.has(side):
		var age := tick - int(press_ticks[side])
		if age < 15: cue_frame = 3 + age
		arrow = feedback[side]
	elif response_tick >= 0 and phase == "response" and tick - response_tick < 7:
		cue_frame = 11 + tick - response_tick
	if cue_frame > 0 and arrow:
		# The right host's authored negative X already mirrors both bubble and arrow.
		plane.layer(cue, cue_frame, [{"path": [1], "frame": arrow + (4 if right else 0)}]).show()
	else:
		plane.host(cue).hide()
	var pad_frame := 2
	var panel_frame := 0
	var showing_marks := phase == "response" or (phase == "interval" and left > 10)
	if phase == "demo" and left <= 5:
		pad_frame = 3 + 5 - left
		panel_frame = 2 + 5 - left
	elif phase == "response" or (phase == "interval" and left > 10):
		pad_frame = mini(10, 8 + tick - response_tick)
		panel_frame = mini(13, 8 + tick - int(press_ticks[side])) if press_ticks.has(side) else 7
	elif phase == "interval":
		pad_frame = mini(18, 11 + 10 - left)
		panel_frame = mini(21, 14 + 10 - left)
	plane.layer("pinkarrow" if right else "greenarrow", pad_frame)
	var panel := side + "danceplay"
	if panel_frame > 0 and panel_frame < 21:
		plane.layer(panel, panel_frame, [{"path": [1], "frame": feedback.get(side, 5)}]).show()
	else:
		plane.host(panel).hide()
	var checks := side + "dancecheck"
	if showing_marks:
		var marks := []
		for i in board.notes_per_side:
			marks.append({"path": [2 * (i + 1)], "frame": maxi(board[side].marks[i], 1)})
		plane.layer(checks, board.notes_per_side, marks).show()
	else:
		plane.host(checks).hide()


func dress_dance() -> void:
	if skin.bundle == null: return
	var phase: String = board.get("state", "idle")
	for side: String in panels:
		var dancer := side + "_dancer"
		var cue: Control = %StageArt.get_node(side.capitalize() + "Cue")
		var pad: Dictionary = board.get(side, {})
		var direction := 0
		var correct := true
		if phase == "demo" and board.cue_position > 0:
			direction = pad.targets[board.cue_position - 1]
		elif phase in ["response", "interval"] and pad.cursor > 1:
			var position: int = pad.cursor - 2
			correct = pad.marks[position] == 2
			direction = pad.targets[position] if correct else feedback.get(side, 0)
		var pose_frame := pose(dancer, POSES[direction - 1] if direction and correct else "idle")
		paint(%StageArt.get_node(side.capitalize() + "Dancer"), dancer, 2 if phase == "results" else maxi(1, pose_frame))
		cue.visible = direction > 0 and phase in ["demo", "response"]
		if cue.visible:
			var tree := bundle.game_tree("cue")
			var frame := maxi(1, pose("cue", "show"))
			var child: Vector2i = tree.get("cue_children", {}).get(frame, Vector2i.ZERO)
			var arrow := direction + (4 if side == "right" else 0)
			var overrides := [{"path": [child.x], "frame": arrow}] if tree.get("frames", {}).get(child.y, 0) >= arrow else []
			paint(cue, "cue", frame, overrides)
		var panel := panels[side]
		panel.visible = phase == "response" or (phase == "demo" and board.phase_left <= 5) or (phase == "interval" and board.phase_left > 10)
		if panel.visible:
			var role := side + "_panel"
			var state: String = "neutral" if not direction or phase == "demo" else POSES[direction - 1]
			paint(panel, role, maxi(1, pose(role, state)))


func show_sequence(side: String) -> void:
	var pad: Dictionary = board[side]
	var slots := PackedStringArray()
	for i in board.notes_per_side:
		var note: String = ARROWS[pad.targets[i] - 1]
		if board.state == "demo" and board.cue_position == i + 1:
			slots.append("[%s]" % note)
		elif pad.marks[i] in [2, 3]:
			slots.append(("✓" if pad.marks[i] == 2 else "×") + note)
		elif board.state == "response" and pad.cursor == i + 1:
			slots.append("[?]")
		else:
			slots.append("·")
	var cursor := ""
	if board.state == "response":
		cursor = "   %d/%d" % [pad.cursor, board.notes_per_side] if pad.cursor <= board.notes_per_side else tr("   Done")
	sequences[side].text = "   ".join(slots) + cursor
	for key: Button in controls[side].get_children():
		key.disabled = board.state != "response" or pad.cursor > board.notes_per_side


func enter_home() -> void:
	var home: Dictionary = session.call(&"enter_home")
	if not home.ok:
		show_error(home.error)
		return
	economy.enter_home()
	bits = economy.data.bits
	audio.play_music("title")
	gems = economy.data.gems
	show_idle()


func _exit_tree() -> void:
	controls.clear()
	panels.clear()
	sequences.clear()
	board.clear()
	super()
