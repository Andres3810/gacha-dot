extends RefCounted

const Visuals = preload("res://customizer/item_visuals.gd")
const ModArt = preload("res://customizer/mod_art.gd")
const Clips = Visuals.Clips
const Bundle = Visuals.Bundle
const Entities = preload("res://common/editor_entities.gd")
const HOLDER := 27872
const BANK := 4271
const MODAL_POSITION := Vector2(-560,-10)


class StageWindow extends Control:
	var obscured := {}

	func focus_object(items: Array) -> void:
		for item: CanvasItem in items:
			if not obscured.has(item): obscured[item] = item.visible
			item.hide()

	func _exit_tree() -> void:
		for item: CanvasItem in obscured:
			if is_instance_valid(item): item.visible = obscured[item]
		obscured.clear()


# Fit once before applying edits: never recenter an intentionally displaced object.
static func style(bundle: Bundle, clip: Dictionary, holder: Transform2D, at: Dictionary, states: Dictionary, obj: Dictionary, inks: Dictionary) -> void:
	var local: Transform2D = holder.affine_inverse() * at.xf
	var anchor := Vector2(local.origin.x,176)
	var factor := 1.0
	var bounds := Rect2()
	for p: Dictionary in Bundle.placements(clip,at.id,states.get(at.path,1)):
		if p.visible == false or p.clipDepth != null: continue
		var frame: int = states.get(at.path+[int(p.depth)],1)
		var r := bundle.hit_rect(clip,p,frame)
		if r.has_area(): bounds = bounds.merge(r) if bounds.has_area() else r
	for p: Dictionary in Bundle.placements(clip,HOLDER):
		if p.clipDepth == null or not bounds.has_area(): continue
		var room := bundle.hit_rect(clip,p).grow(-4)
		if not room.has_area(): continue
		factor = minf(1.0,minf(room.size.x/bounds.size.x,room.size.y/bounds.size.y))
		anchor = anchor.clamp(room.position-bounds.position*factor,(room.end-bounds.end*factor).max(room.position-bounds.position*factor))
		break
	var neutral := Transform2D(0,Vector2.ONE*factor,0,anchor)
	var fitted := Entities.adjusted(neutral,bounds.get_center(),Entities.object_scale(obj),Entities.object_offset(obj))
	var edits := appearance(obj)
	edits[""].move = holder*fitted*at.xf.affine_inverse()
	Visuals.style_branch(clip,at,states,inks,edits)


static func appearance(obj: Dictionary) -> Dictionary:
	var edits := {"":{"tint":Color(obj["RGB del tinte"].substr(2)),"strength":obj["intensidad del tinte"]/20.0},".shadow":{"hide":obj.sombra == 0}}
	for i in range(1,5): edits[".c%d"%i] = {"rgb":Color(obj["color %d"%i].substr(2)),"hide":i == 4 and obj.contorno != 1}
	return edits


static func paint_modal(editor, clip: Dictionary, panel: Control, modal: Control, obj: Dictionary) -> void:
	var bundle: Bundle = editor.bundle
	var model: int = obj.modelo
	var modded := not Bundle.mod_entry(-2,model).is_empty()
	var p := Visuals.Geometry.named(clip,HOLDER,1,"objectx")
	if p.get("symbolId") != BANK or model < 1 or (not modded and model > clip.frames.get(BANK,0)): return
	var display := modal.get_node_or_null("ObjectPreview") as StageWindow
	if not display:
		display = StageWindow.new(); display.name = "ObjectPreview"; display.mouse_filter = Control.MOUSE_FILTER_IGNORE
		modal.add_child(display)
		var xf := modal.get_transform().affine_inverse()*Transform2D(0,MODAL_POSITION)
		display.position = xf.origin; display.scale = xf.get_scale()
	var path := [int(p.depth)]
	var edits := [] if modded else [{"path":path,"frame":model}]; var states := {path:model}; var inks := {}
	var shadow := Visuals.Geometry.named(clip,BANK,model,"shadow")
	if not modded and not shadow.is_empty() and obj.sombra > 0:
		var child := path+[int(shadow.depth)]
		edits.append({"path":child,"frame":obj.sombra}); states[child] = obj.sombra
	var requests := []; var decorate := Callable()
	if modded:
		requests.append({"path":"objectx","field":-2,"model":model,"ink":ModArt.entity_ink(obj),"axes":Entities.object_scale(obj),"offset":Entities.object_offset(obj),"thumb":false})
		decorate = ModArt.replace.bind(bundle,"ui",clip.merged({"root":HOLDER},true),1,edits,requests)
	else: style(bundle,clip,Transform2D.IDENTITY,{"path":path,"id":BANK,"xf":Bundle.placement_matrix(p)},states,obj,inks)
	var xf := panel.get_transform()*modal.get_transform()*display.get_transform()
	if modal.clips.registered_ui(display,"customizer",xf.affine_inverse()*Rect2(0,0,900,500),edits,null,1,{},inks,HOLDER,decorate,requests):
		apply_masks(modal.clips.views[display])
		# The modal replaces the actor workspace, not the backdrop or the editable entity.
		var hidden := [editor.stage.views[1],editor.plane.hosts.editor_slot,editor.plane.hosts.tool_strip,editor.plane.hosts.navigation]
		var controls: Control = editor.panel_controls.layer.get_node_or_null("ObjectAdjust")
		if controls: hidden.append(controls)
		display.focus_object(hidden)


static func apply_masks(view: Clips.DrawView) -> void:
	# Both the catalogue tile and the aperture store geometric coverage at 2/255.
	for group: int in view.mask_views:
		var leaves: Array = view.batch.masks[group]
		for i in leaves.size():
			if int(leaves[i].symbol_id) in [27849,27871]:
				view.set_ink(view.mask_views[group].get_child(i),"geometry_mask",true)
