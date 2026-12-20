extends "res://minigames/arcade_screen.gd"

const FIELD := Vector2(900, 500)
const AIM := Vector2(448.9, 256.5)
const INK := Color("172b41")
const MINT := Color("8bedda")
const AMBER := Color("ffd084")
const POSES := {"run": Color("aad5ff"), "spawn": MINT, "death": AMBER, "respawn": Color("cbadff")}
const FIRST_FRAME := {"run":1, "death":3, "respawn":13, "spawn":23}
const Chat = preload("res://minigames/usagi_chat.gd")

@export_range(1, 240) var tick_hz := 24
@onready var world: Node2D = %World
@onready var instruments: Node2D = %Instruments
var runners: Array[Control] = []
var board: Dictionary = {}
var accumulator := 0.0
var ready_left := 0
var flash_left := 0
var loss_frame := 2
var runner_frames := PackedInt32Array()
var runner_portrait := 3
var marker_sprites: Array[Sprite2D] = []
var camera_marker: Sprite2D
var camera_start_x := 0.0
var zone_hits: Array[Control] = []
var dragging_zones := {}


func _ready() -> void:
	set_process(false)
	%Difficulty.add_item("Easy")
	%Difficulty.add_item("Hard")
	%Quality.add_item("LOW")
	%Quality.add_item("MEDIUM")
	%Quality.select(1)
	world.draw.connect(draw_field)
	instruments.draw.connect(draw_instruments)
	%Stage.resized.connect(fit_field)
	fit_field()
	%Start.pressed.connect(start_run)
	%Retry.pressed.connect(func(): begin(session.call(&"retry")))
	%Home.pressed.connect(enter_home)
	%Finish.pressed.connect(send.bind("open_exit"))
	%Yes.pressed.connect(send.bind("confirm_exit"))
	%No.pressed.connect(send.bind("dismiss_exit"))
	%Left.button_down.connect(send.bind("zone_left"))
	%Right.button_down.connect(send.bind("zone_right"))
	for button: Button in [%Left, %Right]:
		button.button_up.connect(send.bind("release_zone"))
	%Fire.button_down.connect(send.bind("fire"))
	%Reload.button_down.connect(send.bind("reload"))
	%Boost.button_down.connect(send.bind("boost"))
	idle()
	if open_arcade(&"UsagiVsNekoSession", "battle_1") and not open_plane("usagi"):
		plate(%Plate, true)
		for i in 10:
			var host := Control.new()
			host.mouse_filter = Control.MOUSE_FILTER_IGNORE
			%Art.get_node("Runners").add_child(host)
			runners.append(host)
		paint(%Art.get_node("HudArt"), "usagi_hud")
		dress_field()
	if session != null and economy.issue.is_empty():
		var wallet := economy.load_arcade(session)
		if wallet.ok: show_wallet(wallet)
		else: fail(wallet.error)


func fit_field() -> void:
	var factor := minf(%Stage.size.x / FIELD.x, %Stage.size.y / FIELD.y)
	world.scale = Vector2.ONE * factor
	world.position = (%Stage.size - FIELD * factor) * 0.5


func idle() -> void:
	set_process(false)
	board = {}
	%Difficulty.disabled = false
	%Quality.disabled = false
	%Seed.editable = true
	%Start.show()
	%Finish.hide()
	%Confirm.hide()
	%Actions.hide()
	%Navigation.hide()
	%HUD.text = "Move the stage to line the runners up with the fixed sight. One shot can score several points."
	world.queue_redraw()
	instruments.queue_redraw()
	dress_field()


func fail(message: String) -> void:
	idle()
	recover_controls()
	%Start.disabled = true
	%HUD.text = PlayerMessage.problem(message,"This mini game is unavailable.")
	push_error(message)


func start_run() -> void:
	var text: String = %Seed.text.strip_edges()
	if not text.is_valid_int() or str(text.to_int()) != text:
		%HUD.text = "Enter a 64-bit integer seed, without leading zeros."
		%Seed.grab_focus()
		return
	begin(session.call(&"start", %Difficulty.get_item_text(%Difficulty.selected).to_lower(),
		%Quality.get_item_text(%Quality.selected), text.to_int()))


func accept(reply: Dictionary) -> bool:
	if not reply.ok:
		fail(reply.error)
		return false
	var next: Dictionary = reply.snapshot
	if next.popup_frame == 37 and board.get("popup_frame") != 37: audio.effect("usagi_shot")
	if next.result_frame == 3 and board.get("result_frame") != 3: audio.effect("game_complete")
	if next.reload_visible and not board.get("reload_visible", false): audio.effect("usagi_reload")
	if plane != null and not runner_frames.is_empty() and not board.is_empty():
		if next.lives < board.lives and next.end_reason != "confirmed_exit": loss_frame = 3
		for i in next.runners.size():
			var r: Dictionary = next.runners[i]
			if r.pose != board.runners[i].pose or (r.spawn_left == 2 and board.runners[i].spawn_left != 2):
				runner_frames[i] = FIRST_FRAME[r.pose]
				if r.pose == "spawn": runner_portrait = 3
		if next.score > board.score: runner_portrait = 4
	board = next
	return true


func begin(reply: Dictionary) -> void:
	if not accept(reply):
		return
	accumulator = 0.0
	audio.play_music("battle_1")
	ready_left = 54 - 2
	flash_left = 0
	%Difficulty.disabled = true
	%Quality.disabled = true
	%Seed.editable = false
	%Start.hide()
	if plane != null: begin_plane()
	refresh()
	set_process(true)


func send(action: String) -> void:
	if board.is_empty() or board.finished:
		return
	var shot: Variant = board.last_shot
	if accept(session.call(&"input", action)):
		if board.last_shot != shot:
			audio.effect("usagi_shot")
			flash_left = 8 # El efecto visual recorre 3..11; el impacto ya está resuelto.
		refresh()


func _input(event: InputEvent) -> void:
	if board.is_empty() or board.finished: return
	if plane != null and (event is InputEventScreenDrag or event is InputEventScreenTouch):
		track_zone_touch(event)
	if not event is InputEventKey or event.echo:
		return
	var action: String
	match event.keycode:
		KEY_A, KEY_LEFT: action = "key_left" if event.pressed else "release_left"
		KEY_D, KEY_RIGHT: action = "key_right" if event.pressed else "release_right"
		KEY_SPACE, KEY_R, KEY_SHIFT, KEY_ESCAPE:
			if not event.pressed:
				return
			match event.keycode:
				KEY_SPACE: action = "fire"
				KEY_R: action = "reload"
				KEY_SHIFT: action = "boost"
				KEY_ESCAPE: action = "dismiss_exit" if board.exit_dialog else "open_exit"
		_: return
	get_viewport().set_input_as_handled()
	send(action)


func track_zone_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed:
		if dragging_zones.erase(event.index) and not board.exit_dialog: send("release_zone")
		return
	if board.exit_dialog or not board.play_enabled: return
	var zone := -1
	for i in zone_hits.size():
		if zone_hits[i] != null and zone_hits[i].get_global_rect().has_point(event.position): zone = i
	if event is InputEventScreenDrag and zone != dragging_zones.get(event.index,-1):
		send(["zone_left","zone_right"][zone] if zone >= 0 else "release_zone")
	if zone < 0: dragging_zones.erase(event.index)
	else: dragging_zones[event.index] = zone


func _process(delta: float) -> void:
	var interval := 1.0 / tick_hz
	accumulator += delta
	if accumulator < interval:
		return
	while accumulator >= interval:
		accumulator -= interval
		flash_left = maxi(0, flash_left - 1)
		if plane != null:
			if loss_frame > 2: loss_frame = 2 if loss_frame == 26 else loss_frame + 1
			for i in runner_frames.size():
				var f := runner_frames[i]
				if f not in [1,12,22]: runner_frames[i] = 1 if f == 33 else f + 1
		# El fin puede coexistir con un aviso pendiente, pero no reinstala el pulso de juego.
		var results: bool = board.finished
		if board.ready_pending:
			ready_left -= 1
			if ready_left == 0 and not accept(session.call(&"pulse", "ready")):
				return
		elif board.popup_frame != 2:
			if not accept(session.call(&"pulse", "popup")):
				return
		elif board.tick_registered and not accept(session.call(&"pulse", "tick")):
			return
		if results and board.result_frame < 44:
			if not accept(session.call(&"advance_results")):
				return
			if board.result_frame == 37 and not board.settled:
				if not accept(session.call(&"settle_into")): return
				var issue := economy.arcade_receipt("usagi", board.difficulty, board.score, board.reward)
				if not issue.is_empty():
					fail(issue)
					return
		if board.result_frame == 44 and not board.ready_pending and board.popup_frame == 2:
			set_process(false)
			break
	refresh()


func refresh() -> void:
	var phase := tr("Playing")
	if board.finished:
		phase = tr("%s %s bits + %s gems · R%d") % [tr("Collected:") if board.settled else tr("Pending:"), Numbers.grouped(board.reward.bits), Numbers.grouped(board.reward.gems), board.result_frame]
	elif board.ready_pending:
		phase = tr("Get ready")
	elif board.popup_frame != 2:
		phase = tr("Paused · Rival warning %d") % board.popup_frame
	%HUD.text = tr("%s   |   Lives %d   ·   Score %d   ·   Ammo %d/20   ·   Threat %d/130") % [phase, board.lives, board.score, board.ammo, board.threat]
	%Actions.visible = not board.finished
	for key: Button in %Actions.get_children():
		key.disabled = not board.play_enabled
	%Finish.visible = not board.finished and not board.exit_dialog
	%Confirm.visible = board.exit_dialog and not board.finished
	%Navigation.visible = board.finished
	%Retry.disabled = not board.settled
	%Home.disabled = not board.settled
	show_wallet(board.wallet)
	if plane != null:
		present_plane()
		return
	dress_field()
	world.queue_redraw()
	instruments.queue_redraw()


func begin_plane() -> void:
	plane.play()
	runner_frames.resize(board.runners.size())
	runner_frames.fill(1)
	runner_portrait = 3
	loss_frame = 2
	dragging_zones.clear()
	zone_hits.clear()
	for side: String in ["left", "right"]:
		var enter := hover_zone.bind("zone_" + side)
		var leave := hover_zone.bind("release_zone")
		var hit := plane.hit("lado%sbt" % side, enter, leave)
		zone_hits.append(hit)
		if hit != null and not hit.mouse_entered.is_connected(enter):
			hit.mouse_entered.connect(enter)
			hit.mouse_exited.connect(leave)
	for key: String in ["shoot", "reload", "speedboost"]:
		var action: String = {"shoot":"fire", "reload":"reload", "speedboost":"boost"}[key]
		plane.hit("lado%sbt" % key, send.bind(action))
	# La zona de liberación adquiere su caja de entrada sólo en el frame 2.
	var release := plane.hit("ladoinvis", Callable(), send.bind("release_zone"))
	var tree := bundle.audited_tree("arcade_play", "release", Bundle.ARCADE_PLAY)
	var children := Bundle.placements(tree, 30513, 2)
	if release != null and children.size() == 1:
		var area := bundle.hit_rect(tree, children[0], 1, [], "arcade_play")
		release.position = area.position; release.size = area.size
	if marker_sprites.is_empty():
		for i in board.runners.size(): marker_sprites.append(map_sprite("lado%d" % (i+1)))
		camera_marker = map_sprite("camx")
		if camera_marker != null: camera_start_x = camera_marker.position.x


func hover_zone(action: String) -> void:
	if not board.is_empty() and not board.exit_dialog and board.play_enabled: send(action)


# Los diez marcadores comparten hoja y matriz inicial; cada instancia recibe su propia X.
func map_sprite(key: String) -> Sprite2D:
	var tree := bundle.game_tree("usagi_hud")
	var p := plane.child_placement("ladoui", key, 1)
	if p.is_empty(): return null
	var children := Bundle.placements(tree, int(p.symbolId))
	if children.size() != 1: return null
	var leaf: Dictionary = children[0]
	var index: Bundle.DrawData = bundle.indices[bundle.modules.minigames.leaf_assets]
	var sprite := Sprite2D.new()
	sprite.name = "Map_" + key
	sprite.centered = false
	sprite.texture = bundle.scene_leaf("minigames", tree, int(leaf.symbolId))
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.transform = Bundle.placement_matrix(p) * Bundle.placement_matrix(leaf) * index.leaf_transform(str(int(leaf.symbolId)))
	sprite.set_meta(&"offset_x", sprite.position.x - Bundle.placement_matrix(p).origin.x)
	plane.host("ladoui").add_child(sprite)
	return sprite


func present_plane() -> void:
	plane.host("ladobg").position.x = board.back_x
	plane.host("ladogr").position.x = board.ground_x
	plane.host("ladofg").position.x = board.front_x
	for i in board.runners.size():
		var r: Dictionary = board.runners[i]
		var key := "lado%d" % (i+1)
		var host := plane.host(key)
		host.position = Vector2(r.x, r.y)
		host.scale.x = -1 if r.mirrored else 1
		host.visible = r.visible
		if r.visible:
			var cycle := [{"path":[1],"frame":1 + int(board.tick)%9}] if runner_frames[i] == 1 else []
			plane.layer(key, runner_frames[i], cycle)
		var marker := marker_sprites[i]
		if marker != null:
			marker.visible = r.marker_visible and r.marker_x != null
			if marker.visible: marker.position.x = r.marker_x + float(marker.get_meta(&"offset_x"))
	if camera_marker != null:
		camera_marker.position.x = camera_start_x if board.camera_marker_x == null else board.camera_marker_x + float(camera_marker.get_meta(&"offset_x"))
	present_hud()
	plane.host("ladoinvis").visible = board.pan != "none" and not board.exit_dialog and not board.finished
	# Release frame 2 is an alpha-zero hit surface, not a screen-sized picture.
	plane.host("ladopopup").visible = board.popup_frame > 2
	if board.popup_frame > 2: plane.layer("ladopopup", board.popup_frame)
	plane.host("minusone").visible = loss_frame > 2
	if loss_frame > 2: plane.layer("minusone", loss_frame)
	plane.host("getready").visible = board.ready_pending and not board.finished
	if plane.host("getready").visible: plane.layer("getready", 54-ready_left)
	elif plane.skin.views.has(plane.host("getready")): plane.skin.release_view(plane.host("getready"))
	plane.confirmation(board.exit_dialog and not board.finished)
	if board.finished:
		plane.results(board.result_frame, board.score, board.wallet.records[board.difficulty], board.reward.bits, board.reward.gems)


func present_hud() -> void:
	var styles := {"ladobar.barx":{"scale_x":board.threat_scale}, "camx":{"visible":false}}
	for i in board.runners.size(): styles["lado%d" % (i+1)] = {"visible":false}
	var poses := [{"path":[7],"frame":2 if board.popup_frame >= 3 else 1}, {"path":[10],"frame":runner_portrait}]
	var values := {"scorex":str(board.score)}
	var locale := TranslationServer.get_locale()
	for i in board.chat.size():
		var msg: Dictionary = board.chat[i]
		var row := "chatx%d" % (i+1)
		var text := Chat.message(bundle.arcade_messages, msg.kind, msg.id, locale)
		values[row+".textx"] = text; values[row+".textxx"] = text
		poses.append({"path":[19+i*4,3],"frame":msg.icon})
	plane.layer("ladoui", 1, poses, values, styles)
	var bars := {"scaleammo":{"visible":board.reload_visible, "scale_x":1.0 if board.reload_scale == null else board.reload_scale},
		"scaleboost":{"visible":board.boost_bar != null, "scale_x":1.0 if board.boost_bar == null else board.boost_bar}}
	plane.layer("ladoui2", 1, [{"path":[1],"frame":11}], {"ammox":"x%d" % board.ammo, "livesx":"x%d" % board.lives}, bars)
	plane.shot(11-flash_left)
	plane.layer("showbits", 1, [], {"bitsx":"+"+Numbers.grouped(board.reward.bits), "gemsx":"+"+Numbers.grouped(board.reward.gems)})


func dress_field() -> void:
	if skin.bundle == null: return
	var complete := true
	for layer: String in ["back", "ground", "front"]:
		var host: Control = %Art.get_node(layer.capitalize())
		host.position = Vector2(board.get(layer + "_x", {"back": -420.95, "ground": -966.95, "front": -1704.45}[layer]), 80)
		if not paint(host, "usagi_" + layer, 1, [], true): complete = false
	for i in runners.size():
		var host := runners[i]
		host.visible = not board.is_empty() and board.runners[i].visible
		if not host.visible: continue
		var r: Dictionary = board.runners[i]
		host.position = Vector2(r.x, r.y)
		host.scale.x = -1.0 if r.mirrored else 1.0
		# Son pedidos de pose sobre 30372, no un segundo reloj para los impactos.
		var frame: int = {"run": 1, "death": 3, "respawn": 13, "spawn": 23}[r.pose]
		if not paint(host, "usagi_target", frame, [], true): complete = false
	%Art.visible = complete


func show_wallet(w: Dictionary) -> void:
	%Wallet.text = tr("Balance: %s bits · %s gems   |   Easy best: %d   ·   Hard best: %d") % [Numbers.grouped(economy.data.bits), Numbers.grouped(economy.data.gems), w.records.easy, w.records.hard]


func enter_home() -> void:
	var w: Dictionary = session.call(&"enter_home")
	if not w.ok:
		fail(w.error)
		return
	economy.enter_home()
	idle()
	show_wallet(w)
	audio.play_music("title")
	if plane != null: plane.intro()


func draw_field() -> void:
	var back: float = board.get("back_x", 0.0)
	var ground: float = board.get("ground_x", 0.0)
	var front: float = board.get("front_x", 0.0)
	world.draw_rect(Rect2(Vector2.ZERO, FIELD), INK)
	if %Art.visible: return
	world.draw_circle(Vector2(600 + back * 0.25, 105), 39, Color("ffdbb0"))
	for i in range(-1, 10):
		var x := i * 128 + fposmod(back, 128)
		world.draw_colored_polygon(PackedVector2Array([Vector2(x - 86, 275), Vector2(x, 130), Vector2(x + 96, 275)]), Color("33546a"))
	world.draw_rect(Rect2(0, 271, 900, 229), Color("315e69"))
	for i in range(0, 24):
		var x := ground + i * 140
		world.draw_line(Vector2(x, 318), Vector2(x, 342), MINT, 2)
		world.draw_string(get_theme_default_font(), Vector2(x + 4, 338), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MINT)
	for runner: Dictionary in board.get("runners", []):
		if runner.visible:
			draw_runner(runner)
	world.draw_rect(Rect2(0, 403, 900, 97), Color("213c50"))
	for i in range(-1, 12):
		var x := i * 88 + fposmod(front, 88)
		world.draw_line(Vector2(x, 404), Vector2(x - 32, 435), Color("497083"), 4)


func draw_instruments() -> void:
	instruments.draw_arc(AIM, 23, 0, TAU, 48, Color.WHITE, 2, true)
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		instruments.draw_line(AIM + axis * 10, AIM + axis * 31, Color.WHITE, 2)
	if board.is_empty():
		return
	if flash_left > 0:
		instruments.draw_line(Vector2(450, 455), AIM, AMBER, 1 + flash_left * 0.6, true)
		instruments.draw_arc(AIM, 36 - flash_left, 0, TAU, 48, AMBER, 3, true)
	var font: Font = get_theme_default_font()
	var alert: bool = board.threat >= 131
	instruments.draw_string(font, Vector2(20, 30), tr("THREAT   %d / 130") % board.threat, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER)
	instruments.draw_rect(Rect2(20, 40, 234, 8), Color("536778"))
	instruments.draw_rect(Rect2(20, 40, 234 * minf(board.threat_scale, 1.0), 8), AMBER)
	if alert:
		instruments.draw_string(font, Vector2(20, 78), tr("PAUSED · Rival warning %d") % board.popup_frame, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, AMBER)
	if board.reload_visible:
		var left := ceili(board.reload_left * 0.5)
		instruments.draw_string(font, Vector2(20, 455), tr("RELOAD   %d / 37 pulses") % (37 - left), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MINT)
		instruments.draw_rect(Rect2(20, 466, 222, 8), INK)
		instruments.draw_rect(Rect2(20, 466, 222 * (37 - left) / 37.0, 8), MINT)


func draw_runner(r: Dictionary) -> void:
	var p := Vector2(r.x, r.y - 11)
	var facing := Vector2.RIGHT if r.mirrored else Vector2.LEFT
	var tint: Color = POSES[r.pose]
	world.draw_circle(p, 19, tint)
	world.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, -10), p + Vector2(-12, -32), p + Vector2(-1, -15)]), tint)
	world.draw_colored_polygon(PackedVector2Array([p + Vector2(2, -15), p + Vector2(15, -32), p + Vector2(14, -10)]), tint)
	world.draw_circle(p + facing * 9 + Vector2.UP * 4, 3, INK)
	world.draw_line(p + facing * 14, p + facing * 26, tint, 3)
	world.draw_string(get_theme_default_font(), p + Vector2(-18, 36), "%02d" % r.slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	if r.pose != "run":
		world.draw_arc(p, 25, 0, TAU, 24, tint, 2, true)


func _exit_tree() -> void:
	runners.clear()
	board.clear()
	super()
