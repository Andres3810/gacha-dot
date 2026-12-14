extends Control

const Nav = preload("res://hub/navigation.gd")
const Clips = preload("res://common/ui_clips.gd")
const ORIGIN := Vector2(450.1,466.1)
signal selected(key: String)

var artwork: Control
var buttons := {}
var drawn := false
var last_paint := []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	artwork = Control.new()
	artwork.position = ORIGIN; artwork.mouse_filter = MOUSE_FILTER_IGNORE; add_child(artwork)
	for key: String in Nav.TABS:
		var b := Button.new(); b.name = key
		b.pressed.connect(selected.emit.bind(key)); add_child(b); buttons[key] = b


func paint(skin: Clips, active: String, fallback := true) -> void:
	var stamp := [skin.bundle.get_instance_id(),active,TranslationServer.get_locale(),fallback]
	if stamp == last_paint and (not drawn or skin.views.has(artwork)): visible = drawn or fallback; return
	last_paint = stamp
	var doc := skin.bundle.ui_tree("navigation")
	var areas := {}; var poses := []
	for p: Dictionary in Clips.Bundle.placements(doc,25905):
		if p.instanceName == "selectx": poses.append({"path":[int(p.depth)],"frame":Nav.TABS.keys().find(active)+1})
		elif int(p.symbolId) == 24589 and p.instanceName is String:
			var rect := skin.bundle.hit_rect(doc,p)
			rect.position += ORIGIN
			if rect.has_area(): areas[p.instanceName] = rect.intersection(Rect2(0,0,900,500))
	drawn = Nav.TABS.keys().all(func(key): return areas.has(key+"bt") and areas[key+"bt"].has_area()) and not poses.is_empty() and skin.screen_layer(artwork,"navigation",1,poses,Nav.tab_fields(),"ui")
	artwork.visible = drawn
	visible = drawn or fallback
	for key: String in buttons:
		var b: Button = buttons[key]; var title := tr(str(Nav.TABS[key]))
		var box: Rect2 = areas[key+"bt"] if drawn else Rect2(5+127*Nav.TABS.keys().find(key),448,126,45)
		if drawn: Clips.hitbox(b)
		else:
			for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: b.remove_theme_stylebox_override(state)
		b.flat = drawn; b.position = box.position; b.size = box.size; b.accessibility_name = title
		b.text = "" if drawn else title
		b.disabled = key == active or not Nav.tab_available(skin.bundle,key)
