extends "res://minigames/arcade_screen.gd"

const CardAssets = preload("res://minigames/memory_match_assets.gd")
const CELL := Vector2(142, 117)
# Las filas cortas están centradas; en 10/16 las dos columnas externas bajan media fila.
const ROWS := [[4, 4], [6, 4], [4, 4, 4], [4, 6, 4], [6, 6, 4], [6, 6, 6]]

@export_range(1, 240) var tick_hz := 24
@export var seed := 472
@onready var difficulty: OptionButton = %Difficulty
var assets := CardAssets.new()
var board: Dictionary = {}
var buttons: Array[Button] = []
var accumulator := 0.0
var ready_left := 0
var swf_play := false
var card_depths := PackedInt32Array()
var cover_frames := PackedInt32Array()
var card_hits: Array[Control] = []
var swf_layout := 0
var loss_frame := 2
var bonus_frame := 2


func _ready() -> void:
	set_process(false)
	difficulty.add_item("Easy")
	difficulty.add_item("Hard")
	difficulty.item_selected.connect(func(_i: int): show_wallet(session.call(&"wallet")))
	%Start.pressed.connect(func(): begin(session.call(&"start", selected_mode(), seed)))
	%Retry.pressed.connect(func(): begin(session.call(&"retry")))
	%Finish.pressed.connect(func(): update(session.call(&"open_exit")))
	%No.pressed.connect(func(): update(session.call(&"dismiss_exit")))
	%Yes.pressed.connect(func(): update(session.call(&"confirm_exit")))
	%Home.pressed.connect(enter_home)
	idle()
	Navigation.load_native_if_present()
	if not Navigation.can_use(&"MemoryMatchSession"):
		difficulty.disabled = true
		%Start.disabled = true
		%HUD.text = "This mini game is unavailable."
		return
	session = ClassDB.instantiate(&"MemoryMatchSession")
	if not economy.issue.is_empty():
		%Start.disabled = true
		%HUD.text = PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.")
		return
	var wallet := economy.load_arcade(session)
	if not wallet.ok:
		fail(wallet.error)
		return
	show_wallet(wallet)
	if bundle.modules.is_empty():
		var path := bundle.recalled_folder()
		if not path.is_empty(): bundle.read_modules(path, null, "memory_match")
	var args := Navigation.launch_args(get_tree())
	configure_assets(args)
	var background := bundle.audited_tree("arcade_menu", "memory_stage", Bundle.ARCADE_MENU)
	$Backdrop/Sky/Art.texture = bundle.scene_leaf("arcade_menu", background, 30523)
	audio.bind(bundle.audio)
	fonts.bind(bundle.fonts)
	audio.play_music("cutscene_1")
	if not bundle.error.is_empty(): %Assets.text = PlayerMessage.problem(bundle.error,"Card artwork unavailable. Match the numbers instead.")
	if args.is_empty() and bundle.cards != null:
		swf_play = open_plane("memory")


func configure_assets(args: PackedStringArray) -> bool:
	var next := CardAssets.new()
	if not args.is_empty():
		if args.size() != 2 or args[0] not in ["--assets", "--leaves"] or args[1].is_empty():
			fail(tr("Use -- --assets <index or folder>."))
			return false
		if not next.load_assets(args[1]):
			fail(next.status)
			return false
	elif bundle.cards != null:
		next = bundle.cards
	assets = next
	%Assets.text = tr("Card artwork loaded.") if not assets.clips.is_empty() or not assets.faces.is_empty() else PlayerMessage.problem(assets.status,"Card artwork unavailable. Match the numbers instead.")
	if not board.is_empty():
		draw_board()
	return true


func selected_mode() -> String:
	return difficulty.get_item_text(difficulty.selected).to_lower()


func idle() -> void:
	set_process(false)
	board = {}
	difficulty.disabled = false
	%Start.show()
	%Finish.hide()
	%Confirm.hide()
	%Navigation.hide()
	%Board.hide()
	%Summary.text = ""
	%HUD.text = "Pick a difficulty and start the game."


func fail(message: String) -> void:
	idle()
	recover_controls()
	difficulty.disabled = true
	%Start.disabled = true
	%HUD.text = PlayerMessage.problem(message,"This mini game is unavailable.")


func accept(reply: Dictionary) -> bool:
	if not reply.ok:
		fail(reply.error)
		return false
	var next: Dictionary = reply.snapshot
	if swf_play and not board.is_empty():
		if next.lives < board.lives and next.end_reason != "confirmed_exit": loss_frame = 3
		if next.stage > board.stage: bonus_frame = 3
		if next.card_count != cover_frames.size() or (next.callbacks.preview and not board.callbacks.preview):
			cover_frames.resize(next.card_count)
			cover_frames.fill(1)
		else:
			for i in mini(cover_frames.size(), next.card_count):
				if next.cards[i].revealed != board.cards[i].revealed:
					cover_frames[i] = 2 if next.cards[i].revealed else 6
	if next.credited_pairs > board.get("credited_pairs", 0): audio.effect("memory_pair")
	if next.result_frame == 3 and board.get("result_frame") != 3: audio.effect("game_complete")
	board = next
	return true


func update(reply: Dictionary) -> void:
	if accept(reply):
		draw_board()


func begin(reply: Dictionary) -> void:
	if not accept(reply):
		return
	accumulator = 0.0
	audio.play_music("cutscene_1")
	ready_left = 54 - 2
	difficulty.disabled = true
	%Start.hide()
	%Board.show()
	%Summary.text = ""
	if swf_play:
		plane.play()
		swf_layout = 0
		cover_frames.resize(board.card_count)
		cover_frames.fill(1)
		loss_frame = 2
		bonus_frame = 2
	draw_board()
	set_process(true)


func _process(delta: float) -> void:
	var interval := 1.0 / tick_hz
	accumulator += delta
	if accumulator < interval:
		return
	while accumulator >= interval:
		accumulator -= interval
		if swf_play:
			for i in cover_frames.size():
				var f := cover_frames[i]
				if f != 1 and f != 5: cover_frames[i] = 1 if f == 9 else f + 1
			if loss_frame > 2: loss_frame = 2 if loss_frame == 26 else loss_frame + 1
			if bonus_frame > 2: bonus_frame = mini(28, bonus_frame + 1)
		# Sólo las suscripciones al entrar al tick pueden recibirlo. Reloj antes de Check.
		var callbacks: Dictionary = board.callbacks
		var results: bool = board.finished
		if callbacks.ready:
			ready_left -= 1
			if ready_left == 0 and not accept(session.call(&"pulse", "ready")):
				return
		elif callbacks.preview and board.preview_enabled:
			if not accept(session.call(&"pulse", "preview")):
				return
		for name: String in ["clock", "check", "stage_interval", "loss"]:
			if callbacks[name] and board.callbacks[name] and not accept(session.call(&"pulse", name)):
				return
		if results:
			if not accept(session.call(&"advance_results")):
				return
			if board.result_frame == 37 and not board.settled:
				var paid: Dictionary = session.call(&"settle_into")
				if not accept(paid):
					return
				var issue := economy.arcade_receipt("memory", board.difficulty, board.score, board.reward)
				if not issue.is_empty():
					fail(issue)
					return
				%Summary.text = tr("Collected: %s bits · %s gems%s") % [Numbers.grouped(board.reward.bits), Numbers.grouped(board.reward.gems), tr(" · New best") if paid.new_record else ""]
			if board.result_frame == 44 and not board.callbacks.stage_interval and not board.callbacks.ready:
				set_process(false)
				break
	draw_board()


func rebuild() -> void:
	for button in buttons:
		button.free()
	buttons.clear()
	var rows: Array = ROWS[board.layout - 1]
	%Board.custom_minimum_size = Vector2(6, rows.size()) * CELL
	for y in rows.size():
		var width: int = rows[y]
		for x in width:
			var stagger := 0.5 if board.layout in [2, 5] and width == 6 and x in [0, 5] else 0.0
			var button := Button.new()
			button.size = CELL - Vector2(6, 6)
			button.position = Vector2(x + (6 - width) * 0.5, y + stagger) * CELL
			button.clip_contents = true
			button.focus_mode = Control.FOCUS_NONE
			button.button_down.connect(press.bind(buttons.size()))
			var sprite := Sprite2D.new()
			sprite.centered = false
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			button.add_child(sprite)
			%Board.add_child(button)
			buttons.append(button)


func press(index: int) -> void:
	var hidden: bool = not board.cards[index].revealed
	var reply: Dictionary = session.call(&"press", index)
	if accept(reply):
		if hidden and board.cards[index].revealed: audio.effect("memory_flip")
		draw_board()


func draw_board() -> void:
	if not swf_play:
		if buttons.size() != board.card_count: rebuild()
		for card: Dictionary in board.cards:
			var button := buttons[int(card.index)]
			button.disabled = board.finished or not board.pick_enabled or card.matched or board.first == card.index
			assets.show_card(button, card)
	var cb: Dictionary = board.callbacks
	var phase := tr("Pick a pair")
	if board.finished:
		phase = tr("Results")
	elif cb.ready or cb.preview:
		phase = tr("Get ready") if cb.ready else tr("Memorize")
	elif cb.stage_interval or cb.loss:
		phase = tr("Stage clear (+%d)") % board.last_time_bonus if cb.stage_interval else tr("Time is up")
	elif cb.check:
		phase = tr("Checking pair")
	%HUD.text = tr("%s · %s · Stage %d · Deck %s · Lives %d · Score %d · Clock %d/%d") % [phase, tr(board.difficulty.capitalize()),
		board.stage, str(board.hard_bank) if board.hard_bank != null else tr("Easy"), board.lives, board.score, board.time_left, board.time_limit]
	show_wallet(board.wallet)
	%Finish.visible = not board.finished and not board.exit_dialog
	%Confirm.visible = not board.finished and board.exit_dialog
	%Navigation.visible = board.finished
	%Home.disabled = not board.settled
	%Retry.disabled = not board.settled
	if board.finished and not board.settled:
		%Summary.text = tr("Reward pending: %s bits · %s gems (frame %d/37)") % [Numbers.grouped(board.reward.bits), Numbers.grouped(board.reward.gems), board.result_frame]
	if swf_play: present_plane()


func build_plane_board() -> void:
	swf_layout = board.layout
	for hit in card_hits:
		if hit != null: hit.hide()
	card_hits.clear()
	card_depths.resize(board.card_count)
	for i in board.card_count:
		card_depths[i] = plane.child_depth("gamecardsx", "cardx%d" % (i+1), swf_layout)
		var hit: Control = plane.hit_child("gamecardsx", "cardflip%d" % (i+1), swf_layout, press.bind(i))
		card_hits.append(hit)
		if hit != null: hit.accessibility_name = tr("Card %d") % (i+1)


func present_plane() -> void:
	if swf_layout != board.layout: build_plane_board()
	var poses := []
	for card: Dictionary in board.cards:
		var i := int(card.index)
		var depth := card_depths[i]
		if depth > 0 and cover_frames[i] != 1:
			poses.append({"path":[depth], "frame":cover_frames[i]})
			poses.append({"path":[depth,1], "frame":card.display_id})
		if card_hits[i] != null:
			card_hits[i].visible = not board.finished and not board.exit_dialog and board.pick_enabled and not card.matched and board.first != i
	plane.layer("gamecardsx", swf_layout, poses)
	plane.layer("cardui", 1, [], {"setx":tr("Stage %d") % board.stage, "livesx":"x%d" % board.lives, "scorex":str(board.score)},
		{"barx":{"scale_x":1.0 if board.bar_scale == null else board.bar_scale}})
	plane.layer("showbits", 1, [], {"bitsx":"+"+Numbers.grouped(board.reward.bits), "gemsx":"+"+Numbers.grouped(board.reward.gems)})
	plane.host("minusone").visible = loss_frame > 2
	if loss_frame > 2: plane.layer("minusone", loss_frame)
	plane.host("cardtimerbonus").visible = bonus_frame > 2 and bonus_frame < 28
	if plane.host("cardtimerbonus").visible:
		var bonus := tr("Time bonus +%d") % board.last_time_bonus
		plane.layer("cardtimerbonus", bonus_frame, [], {"bonusx.bonusx":bonus, "bonusx.bonusxx":bonus})
	plane.host("getready").visible = board.callbacks.ready and not board.finished
	if plane.host("getready").visible: plane.layer("getready", 54-ready_left)
	plane.confirmation(board.exit_dialog and not board.finished)
	if board.finished:
		plane.results(board.result_frame, board.score, board.wallet.records[board.difficulty], board.reward.bits, board.reward.gems)


func show_wallet(w: Dictionary) -> void:
	var wallet := economy.data
	%Wallet.text = tr("%s best: %d  |  %s bits · %s gems · %s gold · %s tickets") % [tr(selected_mode().capitalize()),
		w.records[selected_mode()], Numbers.grouped(wallet.bits), Numbers.grouped(wallet.gems), Numbers.grouped(wallet.gold), Numbers.grouped(wallet.tickets)]


func enter_home() -> void:
	var home: Dictionary = session.call(&"enter_home")
	if not home.ok:
		fail(home.error)
		return
	economy.enter_home()
	idle()
	show_wallet(home)
	audio.play_music("title")
	if swf_play: plane.intro()
