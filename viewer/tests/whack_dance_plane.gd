extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Nav = preload("res://hub/navigation.gd")
const Profile = preload("res://common/profile_economy.gd")
const WHACK = preload("res://minigames/mascot_whack.tscn")
const DANCE = preload("res://minigames/lemo_yuni_dance.tscn")
const DT := 1.0 / 32.0

class VolatileProfile extends Profile:
	var receipts := 0

	func persist(next: Dictionary, notify := true) -> String:
		receipts += 1
		data = next
		if notify: changed.emit()
		return ""

var wallet := VolatileProfile.new()
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> bool:
	if not value:
		failures += 1
		push_error(message)
	return value


func click(node: Control) -> void:
	var at := node.get_global_transform_with_canvas() * (node.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = at; motion.global_position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at; e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		root.push_input(e, true)


func press_host(game, instance: String) -> void:
	var button: Control = game.plane.hits.get(instance + ":" + instance)
	if check(button != null and button.is_visible_in_tree(), "Missing hit: " + instance): click(button)


func leaf(game, instance: String, id: int) -> Dictionary:
	var view = game.plane.skin.views.get(game.plane.host(instance))
	if view != null:
		for item: Dictionary in view.batch.items:
			if item.symbol_id == id: return item
	return {}


func start(game, bundle: Bundle) -> bool:
	game.bundle = bundle; game.seed = 472; game.tick_hz = 32
	root.add_child(game)
	if not check(game.stage_active, "Audited arcade plane did not open"): return false
	var start_hit: Control = game.plane.hits.get("startgamebt:startx")
	if not check(start_hit != null, "Start receiver is missing"): return false
	click(start_hit)
	game.set_process(false)
	for node: BaseButton in game.find_children("*", "BaseButton", true, false):
		if not check(not node.is_visible_in_tree(), "Visible native control: " + str(node.get_path())): return false
	return check(game.plane.phase == "play" and game.plane.host("getready").is_visible_in_tree(), "Visible ready notice")


func whack(game) -> void:
	var initial_bits: int = wallet.data.bits
	for id in range(1, 15):
		press_host(game, "bunnybt%d" % id)
		if not check(game.pending_hits[-1] == id, "Screen-space hit does not match hole %d" % id): return
	game._process(52 * DT)
	check(game.session.snapshot().tick == 0 and not game.plane.host("getready").visible, "Ready does not spend an active Whack tick")
	var seen := {}
	var retired := {}
	var expecting := {"mascot_a":30292, "mascot_b":30290, "duck":30349}
	var other: Dictionary = {}
	for i in 900:
		var s: Dictionary = game.session.snapshot()
		var inspect := {}
		for h: Dictionary in s.holes:
			if h.kind == "empty": continue
			if seen.size() == 3 and retired.size() == 2 and h.kind != "duck":
				other = h; break
			if seen.has(h.kind) and (h.kind == "duck" or (int(h.id) == 1 and not retired.has("mascot"))): continue
			press_host(game, "bunnybt%d" % h.id)
			inspect[h.id] = h.kind
		if not other.is_empty(): break
		game._process(DT)
		for h: Dictionary in s.holes:
			if h.kind == "empty" or h.ticks_left != 1 or inspect.has(h.id): continue
			var duck: bool = h.kind == "duck"
			var reaction := leaf(game, "bunny%d" % h.id, 30288 if duck else 30351)
			if not check(not reaction.is_empty(), "Missing natural retirement: " + h.kind): return
			retired["duck" if duck else "mascot"] = true
		for id: int in inspect:
			var kind: String = inspect[id]
			if not check(not leaf(game, "bunny%d" % id, expecting[kind]).is_empty(), "Missing reaction: " + kind): return
			seen[kind] = true
	if not check(seen.size() == 3 and retired.size() == 2 and not other.is_empty(), "Three species, two natural retirements"): return
	var old: Dictionary = game.session.snapshot()
	var points: int = old.score + 1
	for h: Dictionary in old.holes:
		if h.kind == "duck" and h.ticks_left == 1: points += 1
	press_host(game, "bunnybt%d" % other.id)
	press_host(game, "pausebt2")
	if not check(game.plane.dialog, "Whack pause opens confirmation"): return
	click(game.plane.hits["gameconfirmx:yesbt"])
	check(game.confirmed_exit and not game.session.snapshot().finished and wallet.receipts == 0, "Confirm is not a result or receipt")
	game._process(DT)
	var end: Dictionary = game.session.snapshot()
	check(end.end_reason == "confirmed_exit" and end.score == points and game.result_frame == 2, "Confirmed pulse still resolves queued hits")
	game._process(34 * DT)
	check(game.result_frame == 36 and wallet.receipts == 0 and not game.session.snapshot().settled, "No early payout at 36")
	game._process(DT)
	check(wallet.receipts == 1 and initial_bits + end.reward.bits == wallet.data.bits and game.session.snapshot().settled, "Only the native preview paid at 37")
	game._process(14 * DT)
	check(game.result_frame == 44 and wallet.receipts == 1, "No second payout")


func dance(game) -> void:
	var seen := {}
	var directions := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	game._process(52 * DT)
	for round_index in 16:
		if not check(game.board.state == "demo", "Expected dance demo"): return
		while game.board.state == "demo":
			game._process(DT)
			if game.board.cue_position == 0 or game.cue_tick != game.board.tick: continue
			for side: String in ["left", "right"]:
				var name := side + "noteshow"
				var cmd := leaf(game, name, 30243 if side == "left" else 30246)
				if not check(not cmd.is_empty() and game.plane.host(name).visible, "Audited arrow visible: " + side): return
				var xf: Transform2D = game.plane.host(name).get_global_transform() * Bundle.placement_matrix(cmd)
				var direction: int = game.board[side].targets[game.board.cue_position - 1]
				check(xf.basis_xform(Vector2.UP).normalized().is_equal_approx(directions[direction - 1]), "Wrong screen direction: %s %s" % [side, direction])
				seen[side + str(direction)] = true
		for side: String in ["left", "right"]:
			for dir: int in game.board[side].targets:
				var score: int = game.board.score
				press_host(game, "%sdancebt%d" % [side, dir])
				if not check(game.board.score == score + 1, "One immediate hit per mouse down"): return
		if seen.size() == 8: break
		game._process(31 * DT)
	check(seen.size() == 8 and game.board.lives == 5, "All eight cue directions and receptors")
	game._process(31 * DT)
	game._process(game.board.phase_left * DT)
	var wrong: int = game.board.left.targets[0] % 4 + 1
	press_host(game, "leftdancebt%d" % wrong)
	var miss := leaf(game, "leftnoteshow", 30243)
	if check(not miss.is_empty(), "Feedback arrow on rejected direction"):
		var move: Transform2D = game.plane.host("leftnoteshow").get_global_transform() * Bundle.placement_matrix(miss)
		check(move.basis_xform(Vector2.UP).normalized().is_equal_approx(directions[wrong - 1]) and game.board.lives == 4, "Miss displays pressed direction, not target")
	# Advance Hard with the native session; only paint the boundary around its zero-length round.
	game.difficulty.select(1)
	game.begin(game.session.start("hard", 472))
	game.set_process(false)
	var s: Dictionary = game.board
	for tick in 5500:
		if s.state == "response":
			if s.response_limit == 0: break
			for side: String in ["left", "right"]:
				for i in s.notes_per_side:
					if s.response_limit == 1 and i == s.notes_per_side - 1: break
					game.session.press(side, s[side].targets[i])
		s = game.session.step().snapshot
	if not check(s.round == 50 and s.state == "response" and s.response_limit == 0, "Reach Hard 50"): return
	game.update_board({"ok":true, "snapshot":s})
	var bar := leaf(game, "danceui", 30255)
	check(not bar.is_empty() and is_finite(bar.matrix.a) and is_zero_approx(bar.matrix.a), "Zero deadline renders a finite, empty bar")
	game._process(DT)
	check(game.board.response_left == -1 and game.board.result_frame == 2 and wallet.receipts == 1, "Expired without artificial extra response ticks or payment")
	game._process(35 * DT)
	check(game.board.result_frame == 37 and wallet.receipts == 2 and game.board.settled, "Dance payment at 37")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 1, "Pass the private arcade_play bundle folder after --"):
		quit(1); return
	Nav.load_native_if_present()
	set_meta(Profile.ACTIVE, wallet)
	var bundle := Bundle.new()
	if not check(bundle.open_games(args[0]), bundle.error): quit(1); return
	root.size = Vector2i(1180, 760)
	var w = WHACK.instantiate()
	if start(w, bundle): whack(w)
	w.free()
	var d = DANCE.instantiate()
	if start(d, bundle): dance(d)
	d.free()
	print("Whack / Dance: %d stage error(s)" % failures)
	quit(1 if failures else 0)
