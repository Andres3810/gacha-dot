extends "res://minigames/arcade_screen.gd"

const NAMES := {"empty": "Empty", "mascot_a": "Mascot A", "mascot_b": "Mascot B", "duck": "Duck"}
const COLORS := {"empty": Color.LIGHT_GRAY, "mascot_a": Color.AQUAMARINE,
	"mascot_b": Color.AQUAMARINE, "duck": Color.GOLD}
const OCCUPANTS := {"mascot_a": 1, "mascot_b": 3, "duck": 5}
const HOLE_WINDOW := Rect2(-87.95, -160.64, 172.9, 196.24)

@export_range(1, 240) var tick_hz: int = 24
@export var seed: int = 0
@onready var difficulty: OptionButton = %Difficulty
@onready var board: GridContainer = %Board

var holes: Array[Button] = []
var pending_hits := PackedInt32Array()
var last_holes := []
var accumulator := 0.0
var playing := false
var records := {"easy": 0, "hard": 0}
var bits := 0
var gems := 0
var stage_active := false
var ready_frame := 0
var result_frame := 0
var confirmed_exit := false
var final_board := {}
var hole_motion := {}
var loss_tick := -100


func _ready() -> void:
	set_process(false)
	difficulty.add_item("Easy")
	difficulty.add_item("Hard")
	for id in range(1, 15):
		var hole := Button.new()
		hole.custom_minimum_size = Vector2(104, 76)
		hole.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hole.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hole.button_down.connect(queue_hit.bind(id))
		board.add_child(hole)
		holes.append(hole)
	%Start.pressed.connect(start_run)
	%Home.pressed.connect(enter_home)
	difficulty.item_selected.connect(func(_index: int): show_wallet())
	records = economy.data.records.whack.duplicate()
	bits = economy.data.bits
	gems = economy.data.gems
	show_idle()
	if open_arcade(&"MascotWhackSession", "battle_2"):
		stage_active = open_plane("whack")
		if stage_active: return
		plate(%Plate)
		%HudArt.visible = paint(%HudArt, "whack_hud")
		for hole in holes:
			hole.custom_minimum_size.y = 122
			var host := Control.new()
			host.name = "Art"
			host.mouse_filter = Control.MOUSE_FILTER_IGNORE
			host.anchor_right = 1
			host.anchor_bottom = 1
			host.offset_bottom = -40
			hole.add_child(host)
			var label := Label.new()
			label.name = "Counter"
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override("font_size", 14)
			UIClips.caption(label, true)
			hole.add_child(label)
			label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			label.offset_top = -40
			dress_hole(hole, "empty")


func dress_hole(button: Button, kind: String) -> void:
	if skin.bundle == null: return
	var role := "whack_hole"
	var tree := bundle.game_tree(role)
	var physical: bool = tree.get("frames", {}).get(30355) == 84 and tree.frames.get(30350) == 6
	var frame := (2 if kind == "empty" else 9) if physical else pose(role, kind)
	if not frame and kind != "empty": frame = pose(role, "exposed")
	frame = maxi(frame, 1)
	var depth: int = tree.get("selectors", {}).get(Vector2i(frame, 30350), 0)
	var variant_frame := pose(role, kind, 30350)
	if physical: variant_frame = OCCUPANTS.get(kind, 0)
	var overrides := [{"path": [depth], "frame": variant_frame}] if depth and variant_frame else []
	var host := button.get_node("Art") as Control
	var on := paint(host, role, frame, overrides)
	if on and physical and tree.leaves.has(30286):
		var view: UIClips.DrawView = skin.views[host]
		if view.shared_bounds != HOLE_WINDOW:
			view.shared_bounds = HOLE_WINDOW
			view.fit()
	var label: Label = button.get_node("Counter")
	label.visible = on
	button.flat = on
	if on:
		label.text = button.text
		label.modulate = COLORS[kind]
		button.accessibility_name = button.text
		button.text = ""


func selected_difficulty() -> String:
	return difficulty.get_item_text(difficulty.selected).to_lower()


func show_wallet() -> void:
	var d := selected_difficulty()
	%Wallet.text = tr("%s best: %d   |   Balance: %s bits · %s gems") % [tr(d.capitalize()), records[d], Numbers.grouped(bits), Numbers.grouped(gems)]


func show_idle() -> void:
	%Result.hide()
	%Start.text = "Start"
	%HUD.text = "Pick a difficulty and start the game."
	for i in holes.size():
		holes[i].text = tr("%02d\nEmpty") % (i + 1)
		holes[i].self_modulate = COLORS.empty
		holes[i].disabled = true
		if holes[i].has_node("Art"): dress_hole(holes[i], "empty")
	show_wallet()


func show_error(message: String) -> void:
	recover_controls()
	playing = false
	set_process(false)
	difficulty.disabled = false
	for hole in holes:
		hole.disabled = true
	%Message.text = PlayerMessage.problem(message,"This mini game is unavailable.")
	%Home.hide()
	%Result.show()
	push_error(message)


func start_run() -> void:
	if result_frame > 0 and result_frame < 37: return
	var reply: Dictionary = session.call(&"start", selected_difficulty(), seed)
	if not reply.ok:
		show_error(reply.error)
		return
	pending_hits.clear()
	confirmed_exit = false
	final_board.clear()
	hole_motion.clear()
	loss_tick = -100
	result_frame = 0
	ready_frame = 2 if stage_active else 0
	last_holes = reply.snapshot.holes
	audio.play_music("battle_2")
	accumulator = 0.0
	playing = true
	difficulty.disabled = true
	%Start.text = "Restart"
	%Start.disabled = false
	%Result.hide()
	if stage_active:
		plane.play()
		for id in range(1, 15):
			plane.hit("bunnybt%d" % id, queue_hit.bind(id))
		plane.layer("getready", ready_frame).show()
	show_board(reply.snapshot)
	set_process(true)


func queue_hit(id: int) -> void:
	if playing:
		pending_hits.append(id)


func confirm_plane_exit() -> void:
	if not playing: return
	if not session.has_method(&"step_confirm_exit"):
		push_warning("Whack: the installed extension cannot confirm an early exit.")
		return
	confirmed_exit = true
	if stage_active:
		hole_motion.clear()
		for id in range(1, 15): plane.layer("bunny%d" % id, 2)


func _process(delta: float) -> void:
	var interval := 1.0 / tick_hz
	accumulator += delta
	if accumulator < interval: return
	var latest: Dictionary
	while accumulator >= interval:
		accumulator -= interval
		if result_frame > 0:
			if result_frame >= 44: break
			result_frame += 1
			if result_frame == 3: audio.effect("game_complete")
			if result_frame == 37:
				if not settle(final_board): return
			if result_frame == 44:
				set_process(false)
				break
			continue
		if not playing: return
		if ready_frame > 0:
			ready_frame += 1
			if ready_frame == 54:
				ready_frame = 0
				plane.host("getready").hide()
			continue
		var reply: Dictionary = session.call(&"step_confirm_exit" if confirmed_exit else &"step", pending_hits)
		if not reply.ok:
			show_error(reply.error)
			return
		latest = reply.snapshot
		observe_holes(latest)
		last_holes = latest.holes
		pending_hits.clear()
		if latest.finished:
			playing = false
			final_board = latest
			result_frame = 2
			%Start.disabled = true
			%Home.disabled = true
	if not latest.is_empty(): show_board(latest)
	if result_frame: draw_results()
	elif ready_frame: plane.layer("getready", ready_frame)


func observe_holes(s: Dictionary) -> void:
	for old: Dictionary in last_holes:
		var h: Dictionary = s.holes[old.id - 1]
		var pressed := int(h.id) in pending_hits
		if h.kind != "empty" and old.kind == "empty":
			hole_motion[h.id] = [s.tick, 3, 9, OCCUPANTS[h.kind]] # popup, then hold
		elif old.kind != "empty" and h.kind == "empty":
			var duck: bool = old.kind == "duck"
			var first := (41 if duck else 20) if pressed else (75 if duck else 10)
			var last := (62 if duck else 40) if pressed else (84 if duck else 19)
			var species: int = OCCUPANTS[old.kind]
			hole_motion[h.id] = [s.tick, first, last, species + int(pressed)]
			if duck == pressed: loss_tick = s.tick
			if pressed:
				audio.effect({"mascot_a":"whack_bella", "mascot_b":"whack_usa", "duck":"whack_duck"}[old.kind])


func draw_stage(s: Dictionary, elapsed := 0) -> void:
	var tick: int = s.tick + elapsed
	plane.layer("whackui", 1, [], {"scorex": str(s.score), "livesx": str(s.lives)})
	plane.layer("showbits", 1, [], {"bitsx": "+"+Numbers.grouped(s.reward.bits), "gemsx": "+"+Numbers.grouped(s.reward.gems)})
	var age := tick - loss_tick
	if age < 26:
		plane.layer("minusone", 2 + age).show()
	else:
		plane.host("minusone").hide()
	for h: Dictionary in s.holes:
		var move: Array = hole_motion.get(h.id, [])
		var frame := 2
		var overrides := []
		if not move.is_empty():
			var progress: int = move[1] + tick - int(move[0])
			if h.kind != "empty" or progress <= int(move[2]):
				frame = mini(progress, move[2])
				overrides.append({"path": [3], "frame": move[3]})
		plane.layer("bunny%d" % h.id, frame, overrides)


func draw_results() -> void:
	if not stage_active: return
	if result_frame > 2: draw_stage(final_board, result_frame - 2)
	plane.results(result_frame, final_board.score, records[final_board.difficulty], final_board.reward.bits, final_board.reward.gems)


func show_board(s: Dictionary) -> void:
	if stage_active:
		draw_stage(s)
		return
	%HUD.text = tr("%s   |   Score: %d   |   Lives: %d   |   Tick: %d") % [tr(s.difficulty.capitalize()), s.score, s.lives, s.tick]
	for h: Dictionary in s.holes:
		var button := holes[int(h.id) - 1]
		button.text = "%02d · %s\n%d ticks" % [h.id, tr(NAMES[h.kind]), h.ticks_left]
		button.self_modulate = COLORS[h.kind]
		button.disabled = not playing
		dress_hole(button, h.kind)


func settle(s: Dictionary) -> bool:
	var paid: Dictionary = session.call(&"settle_into", records[s.difficulty], bits, gems)
	if not paid.ok:
		show_error(paid.error)
		return false
	var issue := economy.arcade_receipt("whack", s.difficulty, s.score, s.reward)
	if not issue.is_empty():
		%Start.disabled = true
		show_error(issue)
		return false
	records[s.difficulty] = paid.best_score
	bits = economy.data.bits
	gems = economy.data.gems
	show_wallet()
	%Message.text = tr("Game over · %d points\nReward collected: %s bits · %s gems\n%s (%s): %d") % [
		s.score, Numbers.grouped(s.reward.bits), Numbers.grouped(s.reward.gems), tr("New best") if paid.new_record else tr("Best"), tr(s.difficulty.capitalize()), paid.best_score]
	difficulty.disabled = false
	%Start.disabled = false
	%Home.disabled = false
	%Home.show()
	%Result.show()
	return true


func enter_home() -> void:
	var home: Dictionary = session.call(&"enter_home")
	if not home.ok:
		show_error(home.error)
		return
	economy.enter_home()
	bits = economy.data.bits
	audio.play_music("title")
	gems = economy.data.gems
	result_frame = 0
	set_process(false)
	show_idle()


func _exit_tree() -> void:
	holes.clear()
	super()
