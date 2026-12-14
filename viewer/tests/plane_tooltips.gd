extends RefCounted

const Inline = preload("res://common/inline_field.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")


static func inspect_node(node: Node, ui: Node, page: String, observations: Dictionary) -> void:
	if node is Window and not node.visible: return
	if node is CanvasItem and not node.visible: return
	if node is TextLeaf: return # Its layout draws the SWF glyphs.
	var detail := ""
	if node is Window: detail = "popup"
	elif node is Control and not node.tooltip_text.is_empty(): detail = "tooltip"
	elif node is OptionButton or node is CheckButton or node is CheckBox: detail = "native indicator"
	elif node is Button:
		if not node.text.is_empty() or node.icon != null: detail = "caption/icon"
		else:
			for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
				if not node.get_theme_stylebox(state) is StyleBoxEmpty: detail = state; break
	elif node is LineEdit or node is TextEdit:
		if not node.get_parent() is Inline: detail = "permanent native input"
		else:
			for state in ["normal","focus","read_only"]:
				if not node.get_theme_stylebox(state) is StyleBoxEmpty: detail = state; break
	elif node is ScrollBar and node.get_parent() is TextEdit and node.get_parent().get_parent() is Inline:
		for state in ["scroll","scroll_focus","grabber","grabber_highlight","grabber_pressed"]:
			if not node.get_theme_stylebox(state) is StyleBoxEmpty: detail = state; break
	elif node is Label and not node.text.is_empty(): detail = "native text"
	elif node is ColorRect or node is Panel or node is PanelContainer or node is Range or node is TabBar or node is ItemList: detail = "native surface"
	if not detail.is_empty(): observations["%s %s (%s)" % [ui.get_path_to(node),node.get_class(),detail]] = page
	for child in node.get_children(true): inspect_node(child,ui,page,observations)


static func check_visible(plane: Control) -> bool:
	var controls := plane.find_children("*", "Control", true, false)
	controls.append(plane)
	var interactive := 0
	for control: Control in controls:
		if not control.is_visible_in_tree(): continue
		if not control.tooltip_text.is_empty():
			push_error("Native tooltip on " + str(control.get_path()))
			return false
		if control is ItemList:
			for i in control.item_count:
				if control.is_item_tooltip_enabled(i):
					push_error("Native item tooltip on " + str(control.get_path()))
					return false
		if control.mouse_filter != Control.MOUSE_FILTER_IGNORE: interactive += 1
	return interactive > 0
