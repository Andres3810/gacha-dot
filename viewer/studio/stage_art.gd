extends RefCounted

const Visuals = preload("res://customizer/item_visuals.gd")
const Preview = preload("res://customizer/object_preview.gd")
const Clips = Visuals.Clips
const Bundle = Visuals.Bundle
const Layer = preload("res://studio/stage_layer.gd")
const ModArt = preload("res://customizer/mod_art.gd")

var bundle: Bundle
var clips := Clips.new()
var trees := {}
var anchors := {}
var samples := {}
var figure_origin := Vector2.ZERO
var emote_frames := {}
var pet_in_front := {}
var complete_loops := true
var error := ""


func bind(source: Bundle) -> String:
	bundle = source
	clips.bind(source)
	for role: String in ["pet_entity","object_entity","narrator_display"]:
		var tree: Dictionary = bundle.studio_tree(role)
		if tree.is_empty(): return "Missing studio." + role
		trees[role] = tree
	for role: String in ["actor","base","backdrop","foreground"]:
		if not bundle.modules.get(Bundle.HOME[role],{}).get("timelines",{}).has(role): return "Missing " + role
		trees[role] = bundle.tree_for(role)
	if bundle.texts:
		for placement: Array in preload("res://studio/registration.gd").STAGE.values():
			var suffix := str(placement[1]).trim_prefix("testfont")
			if suffix != placement[1] and suffix.is_valid_int():
				samples[suffix.to_int()] = bundle.texts.entries.get(placement[0],{})
	return ""


# Home retains only the layout it consumes. For these two small clips we also
# need the placement paths (base color channels and the inner foreground bank).
func layout(role: String) -> Dictionary:
	var tree: Dictionary = trees[role]
	if tree.frame_layout.has(tree.root): return tree
	var reader := Bundle.DrawData.new()
	var document := reader.read_object(tree.path)
	if not reader.error.is_empty(): error = reader.error; return {}
	var first := {}; var frames := {}
	for t: Dictionary in document.timelines:
		var placed := []
		for f: Dictionary in t.frames: placed.append(f.placements)
		first[int(t.symbolId)] = placed[0]; frames[int(t.symbolId)] = placed
	tree = tree.merged({"layout":first,"frame_layout":frames},true)
	trees[role] = tree
	return tree


# Retain only the head registration per pose, not another complete actor DOM.
func load_anchors() -> String:
	if not anchors.is_empty(): return ""
	var reader := Bundle.DrawData.new()
	var document := reader.read_object(trees.actor.path)
	if not reader.error.is_empty(): return reader.error
	var states := {}
	const RETURNS := [50,89,119,139,152,201,240,270,290,303,308]
	for t: Dictionary in document.timelines:
		states[int(t.symbolId)] = t.frames
		if complete_loops and t.frames.size() < RETURNS.back():
			for frame: Dictionary in t.frames:
				for label: String in frame.labels:
					var n := label.trim_prefix("ani").to_int()
					if label == "ani%d"%n and n in range(1,12) and t.frames.size() < RETURNS[n-1]: complete_loops = false
	var root: Array = states[int(document.rootSymbolId)]
	for i in root.size():
		var actor := named(root[i].placements,"char"); var pet := named(root[i].placements,"pet")
		if not actor.is_empty() and not pet.is_empty(): pet_in_front[i+1] = pet.depth > actor.depth
	var figure := named(root[0].placements,"char")
	if figure.is_empty(): return "Missing Studio actor figure"
	figure_origin = Bundle.placement_matrix(figure).origin
	var banks: Array = states[int(figure.symbolId)]
	var emote := named(banks[0].placements,"emote")
	if not emote.is_empty():
		var bank: Array = states[int(emote.symbolId)]
		for i in bank.size():
			var leaves := {}; collect_emote(states,bank[i].placements,Transform2D.IDENTITY,leaves)
			emote_frames[i+1] = leaves
	for i in banks.size():
		var pose := named(banks[i].placements,"char")
		if pose.is_empty(): continue
		var poses: Array = states[int(pose.symbolId)]
		for j in poses.size():
			var head := named(poses[j].placements,"head")
			if not head.is_empty(): anchors[i*25+j+1] = Bundle.placement_matrix(head).origin
	return "" if not anchors.is_empty() else "Missing Studio pose head placements"


func collect_emote(states: Dictionary, placements: Array, parent: Transform2D, leaves: Dictionary) -> void:
	for p: Dictionary in placements:
		var id := int(p.symbolId); var xf := parent*Bundle.placement_matrix(p)
		if states.has(id): collect_emote(states,states[id][0].placements,xf,leaves)
		else: leaves[id] = xf


static func named(rows: Array, member: String) -> Dictionary:
	for p: Dictionary in rows:
		if p.instanceName == member: return p
	return {}


func batch(module: String, tree: Dictionary, root: int, frame: int, states := {}, style := {}) -> Bundle.DrawData:
	var clip := tree.merged({"root":root},true)
	var edits := []
	for path: Array in states:
		if not path.is_empty(): edits.append({"path":path,"frame":states[path]})
	var data := clips.compose(module,clip,frame,edits)
	if not data.error.is_empty() or style.is_empty(): return data
	var inks := {}
	var at := {"id":root,"path":[],"xf":Transform2D.IDENTITY}
	Visuals.style_branch(clip,at,states.merged({[]:frame},true),inks,style)
	Clips.apply_leaf_colors(data,inks)
	return data


static func axis(step: int) -> float:
	return 1.0 + (step-1)*0.05 if step <= 11 else 0.55 + (step-12)*0.05


func scenery(base: Layer, back: Layer, front: Layer, bg: Dictionary) -> String:
	var id := int(bg.id)
	var two_colors := id >= 2 and id <= 30
	var base_frame := id if two_colors else 1
	var request := [base_frame,bg.base1,bg.base2]
	if base.key != request:
		var tree := layout("base")
		if tree.is_empty(): return error
		var styles := {".bg1":{"rgb":Visuals.rgb(bg.base1)},".bg2":{"rgb":Visuals.rgb(bg.base2)}}
		var issue := base.paint(batch("backgrounds",tree,tree.root,base_frame,{},styles))
		if not issue.is_empty(): return issue
		base.key = request
	base.position = Vector2(449,252)
	back.position = Vector2(450+bg.x,250+bg.y)
	back.scale = Vector2(axis(bg.step_x),axis(bg.step_y))
	request = [id,bg.tint,bg.intensity] if not two_colors else [id]
	if back.key != request:
		var tree: Dictionary = trees.backdrop
		var data := batch("backgrounds",tree,tree.root,id)
		if not two_colors: tint(data,bg.tint,bg.intensity)
		var issue := back.paint(data)
		if not issue.is_empty(): return issue
		back.key = request
	front.position = Vector2(450,250)
	front.visible = bg.foreground >= 2
	request = [bg.foreground,bg.foreground_tint,bg.foreground_intensity]
	if front.visible and front.key != request:
		var tree := layout("foreground")
		if tree.is_empty(): return error
		var selector := Visuals.Geometry.named(tree,tree.root,2,"fgx")
		if selector.is_empty(): return "Missing foreground selector"
		var data := batch("backgrounds",tree,tree.root,2,{[int(selector.depth)]:bg.foreground})
		tint(data,bg.foreground_tint,bg.foreground_intensity)
		var issue := front.paint(data)
		if not issue.is_empty(): return issue
		front.key = request
	return ""


static func tint(data: Bundle.DrawData, rgb: String, step: int) -> void:
	if step == 0: return
	var style := {"tint":Visuals.rgb(rgb),"strength":step/20.0}
	for item: Dictionary in data.items: Clips.apply_instance_style(item,Transform2D.IDENTITY,style)


func inventory(layer: Layer, kind: String, row: Dictionary, degrees: float) -> String:
	var pet := kind == "pet"
	var tree: Dictionary = trees.pet_entity if pet else trees.object_entity
	var at := Visuals.locate(tree,1,"pet" if pet else "objectx")
	if at.is_empty(): return "Missing Studio model bank: " + kind
	var xf: Transform2D = at.xf
	if not pet: xf.origin = Vector2(xf.origin.x,0)+Preview.Entities.object_offset(row)
	var neutral := Transform2D(deg_to_rad(degrees),xf.get_scale(),xf.get_skew(),xf.origin)
	layer.visible = not pet or row.visibilidad == 1
	var style := Preview.appearance(row)
	if pet: style[".chatpos"] = {"hide":true}
	var request := [row.modelo,row.sombra,style]
	if layer.visible and layer.key != request:
		var field := -1 if pet else -2
		if not Bundle.mod_entry(field,row.modelo).is_empty():
			var data := ModArt.compose(bundle,"studio",tree,field,row.modelo,ModArt.entity_ink(row))
			var issue := layer.paint(data)
			if not issue.is_empty(): return issue
		else:
			var states := {}
			var shadow := Visuals.Geometry.named(tree,at.id,row.modelo,"shadow")
			if not shadow.is_empty() and row.sombra > 0: states[[int(shadow.depth)]] = row.sombra
			var issue := layer.paint(batch("studio",tree,at.id,row.modelo,states,style))
			if not issue.is_empty(): return issue
		layer.key = request
	# Studio's flip and zoom live on the entity parent, not on this inventory layer.
	layer.transform = Preview.Entities.adjusted(neutral,layer.view.bounds.get_center(),Preview.Entities.object_scale(row),Vector2.ZERO) if not pet and layer.view else neutral
	return ""
