extends Control

const Bundle = preload("res://common/bundle.gd")
const Clips = preload("res://common/ui_clips.gd")
const EditorPlane = preload("res://customizer/editor_plane.gd")
const ThemeColors = preload("res://common/gacha_dot_theme.gd")

var portrait: Clips.DrawView


func show_slot(bundle: Bundle, fields: Dictionary) -> void:
	if fields.is_empty(): return
	var tree := bundle.ui_tree("slots")
	if not tree.get("frames", {}).has(25831): tree = bundle.ui_tree("editor_slot")
	if not tree.get("frames", {}).has(25831): return
	var icon := clampi(fields.iconId, 1, tree.frames[25831])
	var overrides := []
	var states := {}
	for p: Dictionary in Bundle.placements(tree, 25831, icon):
		var id := int(p.symbolId)
		if p.visible != false and p.instanceName == "c3" and tree.frames.has(id):
			var path := [int(p.depth)]
			states[path] = clampi(fields.hairHighlightFrame, 1, tree.frames[id])
			overrides.append({"path":path, "frame":states[path]})
	var engine := bundle.clip_engine(tree)
	if engine == null: return
	var result: Dictionary = engine.call(&"compose_clip", 25831, icon, overrides)
	if not result.ok: return
	var data := bundle.prepare_module("ui", result.draw_list)
	if not data.error.is_empty() or not data.masks.is_empty(): return
	var channels := []
	EditorPlane.portrait_leaves(tree, 25831, icon, [], states, "", channels)
	if channels.size() != data.items.size() or channels.is_empty(): return
	for i in channels.size():
		if channels[i] == "": continue
		var color := Color(str(fields[channels[i]]).trim_prefix("0x"))
		var tint: Dictionary = data.items[i].color_transform
		tint.multipliers = [0, 0, 0, tint.multipliers[3]]
		tint.offsets = [color.r8, color.g8, color.b8, tint.offsets[3]]
	portrait = Clips.VIEW.instantiate()
	add_child(portrait)
	portrait.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	portrait.display(data)
	if not portrait.has_bounds:
		portrait.free()
		portrait = null
	queue_redraw()


func _draw() -> void:
	if is_instance_valid(portrait): return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.38
	draw_circle(center, radius, ThemeColors.RAISED, true, -1, true)
	draw_circle(center - Vector2(0, radius * 0.20), radius * 0.28, ThemeColors.DIM, true, -1, true)
	draw_line(center + Vector2(-0.38, 0.42)*radius, center + Vector2(0.38, 0.42)*radius, ThemeColors.DIM, radius * 0.18, true)
