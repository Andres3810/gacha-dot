extends RefCounted

const Inline = preload("res://common/inline_field.gd")


static func key(window: Window, code: Key, unicode := 0, shift := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code; event.unicode = unicode; event.pressed = down; event.shift_pressed = shift
		window.push_input(event,true)


static func type_text(window: Window, value: String) -> void:
	for ch in value: key(window,KEY_ENTER if ch == "\n" else ch.to_upper().unicode_at(0) as Key,0 if ch == "\n" else ch.unicode_at(0),ch == "\n")


static func pixels(window: Window, rect: Rect2) -> PackedByteArray:
	return window.get_texture().get_image().get_region(Rect2i(rect).grow(-2)).get_data()


# Same live frame, with only the original glyph leaf removed. A transparent editor
# containing no characters must exactly reproduce these bytes (including the plate).
static func blank(test: SceneTree, leaf: CanvasItem, rect: Rect2) -> PackedByteArray:
	if DisplayServer.get_name() == "headless": return PackedByteArray()
	while test.root.get_node("ViewerPointer").plane.get_child_count() > 0: await test.process_frame
	await RenderingServer.frame_post_draw
	var ink := pixels(test.root,rect)
	leaf.hide(); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	var background := pixels(test.root,rect)
	test.check(ink != background,"The original text has measurable ink")
	leaf.show(); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	return background


static func check_empty(test: SceneTree, field: Inline, rect: Rect2, background: PackedByteArray) -> void:
	test.check(field.input.has_focus() and field.input.get_viewport() == test.root and field.get_global_rect().is_equal_approx(rect) and field.input.get_global_rect().is_equal_approx(rect),"Editor and clip match the physical placement")
	test.check(field.backing != null and not field.backing.visible and field.clip_contents,"The exact backing leaf is hidden")
	key(test.root,KEY_BACKSPACE)
	test.check(field.input.text.is_empty(),"Real keyboard input cleared the selection")
	if background.is_empty(): return
	var caret: Color = field.input.get_theme_color("caret_color")
	field.input.add_theme_color_override("caret_color",Color.TRANSPARENT)
	# Home's transient click effect is not part of the text field.
	while test.root.get_node("ViewerPointer").plane.get_child_count() > 0: await test.process_frame
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	test.check(pixels(test.root,rect) == background,"Empty input reproduces the naked plate: no ghost glyphs, borders or fill")
	field.input.add_theme_color_override("caret_color",caret)


static func check_written(test: SceneTree, field: Inline, rect: Rect2, background: PackedByteArray) -> void:
	if background.is_empty(): return
	var caret: Color = field.input.get_theme_color("caret_color")
	field.input.add_theme_color_override("caret_color",Color.TRANSPARENT)
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	var native := pixels(test.root,rect)
	test.check(native != background,"Edited text produces physical framebuffer ink")
	# A small synthetic placement can shrink the editor to (or below) unit density.
	# There is no upscaling to distinguish in that case.
	if field.input.get_screen_transform().y.length() < 1.15:
		field.input.add_theme_color_override("caret_color",caret); return
	field.input.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
	field.input.queue_redraw(); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	test.check(pixels(test.root,rect) != native,"Editor glyphs are not a scaled 1x raster")
	field.input.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	field.input.queue_redraw(); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	test.check(pixels(test.root,rect) == native,"Returning to native density restores exactly the glyphs")
	field.input.add_theme_color_override("caret_color",caret)
