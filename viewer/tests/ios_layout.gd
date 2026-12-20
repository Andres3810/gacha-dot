extends SceneTree

const IOS = preload("res://common/ios_policy.gd")
const Safe = preload("res://common/safe_area.gd")
const Inline = preload("res://common/inline_field.gd")
const Witness = preload("res://tests/inline_witness.gd")
const Picker = preload("res://customizer/panel_picker.gd")
const Nav = preload("res://hub/navigation.gd")
const STAGE := Vector2(900, 500)
const FORMATS := [Vector2i(1024, 576), Vector2i(1170, 540), Vector2i(960, 720)]
var failures := 0
var checked := 0
var captures := 0
var graphical := false
var insets := Vector4i(75, 9, 14, 33)
var keyboard := 0
var invalid := false
var refs: Array[WeakRef] = []
var edits := []
var behind := 0


class StudioHost extends Control:
	var dragging := false
	var positions: Array[Vector2] = []
	var actions: Array[String] = []
	var clean := true
	var bundle := preload("res://common/bundle.gd").new()
	var preferences := {"animator_enabled":false}

	func ground(point: Vector2) -> void:
		dragging = true
		positions.append(point)

	func drag(point: Vector2) -> void: positions.append(point)
	func release_drag() -> void: dragging = false
	func activate(key: String) -> void: actions.append(key)


func _initialize() -> void:
	if not preload("res://tests/preset_card_cache_checks.gd").isolated():
		push_error("Requires isolated MATRIX_CASE with .gacha-qa")
		quit(1)
		return
	IOS.enabled = true
	IOS.simulate_focus = true
	Safe.display_area = pixels
	Safe.keyboard_height = func(): return keyboard
	run.call_deferred()


func pixels() -> Rect2i:
	if invalid: return Rect2i()
	var origin := Vector2i(insets.x, insets.y)
	return Rect2i(root.position + origin, root.size - origin - Vector2i(insets.z, insets.w))


func check(ok: bool, message: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for i in 3: await process_frame
	if graphical: await RenderingServer.frame_post_draw


func track(obj: Object) -> void:
	refs.append(weakref(obj))


func clean(node: Node) -> void:
	track(node)
	node.queue_free()
	await settle()
	for ref in refs: check(ref.get_ref() == null, "Retained object: " + str(ref.get_ref()))
	refs.clear()
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "Orphan nodes after teardown")


func room() -> Rect2:
	return Rect2(pixels().position - root.position, pixels().size)


func nominal() -> Rect2:
	var r := room()
	var extent := STAGE * minf(r.size.x / 900, r.size.y / 500)
	return Rect2(r.get_center() - extent / 2, extent)


func rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


func aligned(actual: Rect2, expected: Rect2, key: String) -> void:
	check(actual.position.distance_to(expected.position) <= 1 and actual.end.distance_to(expected.end) <= 1, "%s registration: %s vs %s" % [key, actual, expected])


func tappable(control: Control, area: Rect2) -> void:
	check(control.is_visible_in_tree() and rect(control).has_area() and area.grow(0.01).encloses(rect(control)), "%s not fully visible: %s / %s" % [control.name, rect(control), area])


func click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = InputEvent.DEVICE_ID_EMULATION
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func tap(control: Control) -> void:
	tappable(control, room())
	click(rect(control).get_center())


func run() -> void:
	graphical = DisplayServer.get_name() != "headless"
	set_meta(Nav.FROM_MENU, true)
	root.size = FORMATS[0]
	await settle()
	# A graphical Windows worker can start unfocused. Exercise the foreground
	# path through the real lifecycle coordinator before injecting input.
	print("Initial pause=", paused, " input disabled=", root.gui_disable_input)
	root.get_node("I18n").restore()
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await settle()
	check(not paused and not root.gui_disable_input, "Foreground accepts GUI input")
	if graphical: check(RenderingServer.get_current_rendering_driver_name() == "opengl3_angle", "Expected ANGLE")
	var probe := Node.new()
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 1, "Orphan monitor witness")
	probe.free()
	root.get_node("ViewerPointer").fit()
	await planes()
	await interaction()
	await inline_fields()
	await flows()
	check(not graphical or captures >= FORMATS.size() * 2, "Missing framebuffer checks")
	Safe.display_area = DisplayServer.get_display_safe_area
	Safe.keyboard_height = Safe.keyboard_pixels
	IOS.enabled = OS.has_feature("ios")
	print("IOS_LAYOUT ", DisplayServer.get_name(), " failures=", failures, " checks=", checked, " frames=", captures)
	quit(1 if failures else 0)


func planes() -> void:
	var scene := Control.new()
	root.add_child(scene)
	Safe.mount(scene, STAGE, true)
	var marker := ColorRect.new()
	marker.color = Color.MAGENTA
	marker.position = Vector2(21, 442)
	marker.size = Vector2(96, 44)
	scene.add_child(marker)
	var points := []
	marker.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed: points.append(event.position))
	for extent: Vector2i in FORMATS:
		root.size = extent
		for cutout in [Vector4i(75,9,14,33), Vector4i(14,9,75,33)]:
			insets = cutout
			await settle()
			aligned(rect(scene), nominal(), "nominal")
			aligned(rect(root.get_node("ViewerPointer").plane), nominal(), "flash")
			tappable(marker, room())
			var box := rect(marker)
			points.clear()
			click(box.get_center())
			check(points.size() == 1 and points[0].distance_to(marker.size / 2) < 0.01, "Single dispatch and local hit: %s at %s" % [points, box.get_center()])
			if graphical:
				var image := root.get_texture().get_image()
				check(image.get_size() == extent, "Physical framebuffer")
				var detected := Rect2i()
				for y in range(floori(box.position.y)-3, ceili(box.end.y)+3):
					for x in range(floori(box.position.x)-3, ceili(box.end.x)+3):
						var c := image.get_pixel(x,y)
						if c.r > 0.95 and c.b > 0.95 and c.g < 0.05:
							var px := Rect2i(x,y,1,1)
							detected = detected.merge(px) if detected.has_area() else px
				aligned(detected, box, "framebuffer vs hit")
				captures += 1
	var previous := rect(scene)
	invalid = true
	await settle()
	aligned(rect(scene), previous, "zero inset frame")
	check(scene.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED, "Invalid display disables edges")
	invalid = false
	insets = Vector4i(62, 8, 15, 38)
	await settle()
	aligned(rect(scene), nominal(), "inset-only retry")
	await clean(scene)


func interaction() -> void:
	var parent := Control.new()
	root.add_child(parent)
	parent.position = Vector2(19, 4)
	parent.scale = Vector2(1.2,1.2)
	var scene := StudioHost.new()
	parent.add_child(scene)
	Safe.mount(scene, STAGE, true)
	var studio := preload("res://studio/studio_plane.gd").new()
	studio.size = STAGE
	scene.add_child(studio)
	track(scene); track(studio)
	await settle()
	aligned(rect(studio), nominal(), "Parent conversion once")
	var xf := studio.get_global_transform_with_canvas()
	var down := InputEventMouseButton.new()
	down.device = InputEvent.DEVICE_ID_EMULATION
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = xf * Vector2(248,193)
	down.pressed = true
	root.push_input(down,true)
	var drag := InputEventMouseMotion.new()
	drag.device = InputEvent.DEVICE_ID_EMULATION
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = xf * Vector2(312,221)
	root.push_input(drag,true)
	down.pressed = false
	root.push_input(down,true)
	check(not scene.dragging and scene.positions.size() == 2 and scene.positions[0].distance_to(Vector2(248,193)) < 0.01 and scene.positions[1].distance_to(Vector2(312,221)) < 0.01, "Studio drag returns nominal points")
	check(studio.refresh() == "", "No restore art required")
	await settle()
	tap(studio.get_node("Restore"))
	check(scene.actions == ["restore_ui"], "Restore callback")
	studio.hide()
	for plane in [preload("res://combat/combat_plane.gd").new(),preload("res://minigames/arcade_plane.gd").new()]:
		scene.add_child(plane)
		plane.fit()
		track(plane)
		aligned(plane.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,STAGE), nominal(), "Game transform")
		var hit := Control.new()
		hit.position = Vector2(40,41)
		hit.size = Vector2(92,49)
		plane.add_child(hit)
		var calls := []
		var action := func(): calls.append(true)
		if plane.has_method("pointer"):
			hit.set_meta(&"action",action)
			hit.gui_input.connect(plane.pointer.bind("modal",hit))
		else: hit.gui_input.connect(plane.on_pointer.bind("modal",action,Callable()))
		await settle()
		for pressed in [true, false]:
			var finger := InputEventScreenTouch.new()
			finger.position = rect(hit).get_center()
			finger.pressed = pressed
			root.push_input(finger,true)
		tap(hit)
		check(calls.size() == 1, "Touch plus emulated mouse dispatches once")
		plane.hide()
	await clean(parent)


func commit(accepted: bool, value: String) -> bool:
	edits.append([accepted,value])
	return value != "bad"


func inline_fields() -> void:
	var host := Control.new()
	root.add_child(host)
	Safe.mount(host, STAGE, true)
	var target := Button.new()
	target.pressed.connect(func(): behind += 1)
	target.size = Vector2(110, 44)
	host.add_child(target)
	target.grab_focus()
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = Vector2(555,448)
	clip.size = Vector2(150,38)
	host.add_child(clip)
	var leaf := Label.new()
	leaf.text = "Original"
	clip.add_child(leaf)
	var initial := host.get_transform()
	var field := Inline.begin(clip, Rect2(Vector2.ZERO,clip.size), leaf.text, true, 18, commit, leaf)
	track(field); track(field.input); track(field.touch)
	await settle()
	check(field.input.has_focus() and field.input.virtual_keyboard_show_on_focus and not leaf.visible, "Focus and painted backing")
	check(host.get_transform() == initial, "Zero keyboard must not shift the scene")
	var first := rect(field.touch.panel)
	tap(field.touch.find_child("Move", true, false))
	await settle()
	check(rect(field.touch.panel).position != first.position, "Movable editor for floating IME")
	keyboard = 268
	root.size = FORMATS[1]
	await settle()
	var free := room().intersection(Rect2(0, 0, root.size.x, root.size.y - keyboard))
	aligned(Safe.visible(root,true), free, "Keyboard intersects bottom inset only once")
	tappable(field.input, free)
	for key in ["Move","Done","Cancel"]: tappable(field.touch.find_child(key,true,false), free)
	Witness.key(root,KEY_BACKSPACE)
	await settle()
	var crop := Rect2i(rect(field.input).grow(-4))
	var before := Witness.pixels(root,crop) if graphical else PackedByteArray()
	Witness.type_text(root,"uno")
	Witness.key(root,KEY_ENTER)
	Witness.type_text(root,"dos")
	await settle()
	check(field.input.text == "uno\ndos" and edits.is_empty(), "Multiline Enter keeps editing")
	if graphical: check(Witness.pixels(root,crop) != before, "Real editable glyphs in framebuffer")
	root.gui_release_focus()
	await settle()
	check(edits.is_empty(), "Focus change is not submit")
	field.touch.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await settle()
	check(field.input.has_focus(), "Resume restores editing focus")
	tap(field.touch.find_child("Done",true,false))
	await settle()
	check(edits == [[true,"uno\ndos"]] and leaf.visible and target.has_focus(), "Done exactly once and focus restored")
	keyboard = 0
	field = Inline.begin(clip, Rect2(Vector2.ZERO,clip.size), "old", false, 18, commit, leaf)
	track(field)
	await settle()
	Witness.type_text(root, "bad")
	tap(target)
	await settle()
	check(behind == 0 and edits.size()==2 and edits.back()==[true,"bad"] and field.input.has_focus() and not leaf.visible, "Veto retains draft and consumes outside tap")
	tap(field.touch.find_child("Cancel",true,false))
	await settle()
	check(edits.size()==3 and edits.back()==[false,"old"] and leaf.visible, "Cancel exactly once")
	field = Inline.begin(clip, Rect2(Vector2.ZERO,clip.size), "old", false, 18, commit, leaf)
	track(field.touch)
	field.free()
	check(leaf.visible and edits.size()==3, "Detach restores backing without submit")
	var picker := Picker.new()
	picker.text_input(host,"Title","initial",func(text): return text != "bad")
	track(picker.window)
	keyboard = 210
	await settle()
	tappable(picker.window.panel, Safe.visible(root,true))
	var buttons := picker.box.get_child(2)
	picker.window.input.text = "bad"
	tap(buttons.get_child(1))
	check(picker.window != null and picker.window.input.has_focus(), "Native validation veto")
	tap(buttons.get_child(2))
	check(picker.window == null, "Native cancel")
	keyboard = 0
	await clean(host)


# Do not keep the native session in a suspended coroutine's Variant temporaries.
func track_session(scene: Node) -> bool:
	var session: Object = scene.get("session")
	if session: track(session)
	return session != null


func flows() -> void:
	for path: String in [Nav.TITLE,Nav.HUB,Nav.HOME,"res://customizer/customizer.tscn",Nav.STUDIO,"res://animator/animator.tscn",Nav.UNITS,Nav.GACHA,Nav.BATTLE,"res://minigames/memory_match.tscn"]:
		var scene = load(path).instantiate()
		root.add_child(scene)
		current_scene = scene
		await settle()
		check(not paused and not root.gui_disable_input, "Foreground input: " + path)
		var has_session := track_session(scene)
		match path:
			Nav.TITLE: tappable(scene.get_node("%Continue"),room())
			Nav.HUB:
				check(not scene.get_node("%Quit").visible,"Hub hides Quit")
				for b in scene.get_node("%Modes").get_children(): check(b.destination != Nav.INSPECTOR,"Hub hides Inspector")
			Nav.HOME:
				tap(scene.get_node("%ProfileFallback"))
				await settle()
				check(scene.has_node("PlayerProfile"), "Physical tap opens the profile")
				if not scene.has_node("PlayerProfile"):
					await clean(scene)
					return
				var profile = scene.get_node("PlayerProfile")
				track(profile)
				tap(profile.get_node("%BioField"))
				await settle()
				track(profile.editor)
				tap(profile.editor.touch.find_child("Cancel", true, false))
				await settle()
				check(profile.editor == null and profile.visible, "Cancel returns to profile only")
				tap(profile.get_node("%Dismiss"))
				await settle()
				tap(scene.get_node("%Options"))
				await settle()
				var panel := scene.get_node("%OptionsPanel") as Control
				tappable(panel,room())
				tap(scene.get_node("%Advanced"))
				await settle()
				tap(scene.advanced.buttons.Back)
				await settle()
				check(scene.advanced == null and panel.visible, "Close only top layer")
				tap(scene.get_node("%OptionsClose"))
				check(not panel.visible, "Close Options")
				scene.set_clean(true)
				tap(scene.get_node("Restore"))
				check(not scene.clean_view, "Restore Home")
				scene.open_arcade_menu()
				await settle()
				var games = scene.get_node("%GamePanel")
				aligned(rect(games.get_node("Plane")),nominal(),"Arcade menu")
				tap(games.shop_button)
				await settle()
				tap(games.shop_actions.closebt)
				check(games.visible and games.get_node("Plane/Menu").visible,"Close only shop")
			Nav.UNITS, Nav.GACHA:
				aligned(rect(scene.plane), nominal(), path)
				tappable(scene.plane.hits.home, room())
			Nav.STUDIO, "res://animator/animator.tscn": aligned(rect(scene.get_node("Plane")), nominal(), path)
			Nav.BATTLE, "res://minigames/memory_match.tscn": tappable(scene.get_node("%BackToHub"), room())
			_:
				tappable(scene.get_node("%BackHome"),room())
				if has_session:
					var search := scene.get_node("%Search") as LineEdit
					tap(search)
					await settle()
					var edit := search.get_node("InlineField") as Inline
					track(edit)
					Witness.type_text(root,"pose")
					tap(edit.touch.find_child("Done",true,false))
					await settle()
					check(search.text == "pose", "Fallback search accepts inline input")
		await clean(scene)
