extends RefCounted

const Preview = preload("res://customizer/object_preview.gd")
const Visuals = Preview.Visuals
const Bundle = Visuals.Bundle
const MASK := 27849
const ModArt = preload("res://customizer/mod_art.gd")
const Entities = Preview.Entities


# Replace only the catalogue illustration, at its own depth under its own mask.
# Borders, selection cursor, copy instructions and hit targets stay in the panel.
static func draw(data: Bundle.DrawData, panel, records: Array) -> String:
	return tiles(data,panel.tree,100,"studioobject",records,panel.editor.skin,"ui",panel.tree)


static func tiles(data: Bundle.DrawData, clip: Dictionary, frame: int, prefix: String, records: Array, clips: Preview.Clips, module: String, models: Dictionary) -> String:
	var cards := {}; var emitted := {}; var result := []
	var coverage := []; var shared_mask := data.masks.size()
	for i in records.size():
		var holder := Visuals.locate(clip,frame,"%s%d.objectx"%[prefix,i+1])
		if holder.get("id") != 27851: continue
		for p: Dictionary in Bundle.placements(clip,holder.id):
			if p.symbolId == MASK: cards[holder.xf*Bundle.placement_matrix(p)] = records[i]
	for item: Dictionary in data.items:
		var group := -1
		for g: int in item.masks:
			if data.masks[g].size() == 1 and data.masks[g][0].symbol_id == MASK: group = g; break
		if group < 0: result.append(item); continue
		if emitted.has(group): continue
		var xf := Bundle.placement_matrix(data.masks[group][0]); var record := {}
		for transform: Transform2D in cards:
			if xf.is_equal_approx(transform): record = cards[transform]; break
		if record.is_empty(): return "Objects: unresolved tile mask"
		# Enlarged or displaced figures may cross another tile. Only neutral fits
		# can safely share the union of the thirty disjoint apertures.
		var axes := Entities.object_scale(record).abs()
		var overflow := maxf(axes.x,axes.y) > 1 or Entities.object_offset(record) != Vector2.ZERO
		if not overflow: coverage.append(data.masks[group][0])
		var issue := append_model(clips,module,models,record,data,xf,[group if overflow else shared_mask],result)
		if not issue.is_empty(): return issue
		emitted[group] = true
	if emitted.size() != records.size(): return "Objects: missing tile artwork"
	# Fitted figures never leave their disjoint apertures. One coverage texture for
	# their union avoids allocating thirty full-panel GPU render targets per redraw.
	if not coverage.is_empty():
		data.masks = data.masks.duplicate(); data.masks.append(coverage)
	for i in result.size(): result[i].z = i
	data.items = result
	return ""


static func append_model(clips: Preview.Clips, module: String, tree: Dictionary, obj: Dictionary, data: Bundle.DrawData, xf: Transform2D, masks: Array, result: Array) -> String:
	var leaf: Dictionary = data.assets[str(MASK)]
	var room := Rect2(leaf.offset_x,leaf.offset_y,leaf.width,leaf.height).grow(-6)
	if not Bundle.mod_entry(-2,obj.modelo).is_empty():
		var image := ModArt.compose(clips.bundle,module,tree,-2,obj.modelo,ModArt.entity_ink(obj),true)
		if not image.error.is_empty(): return image.error
		var box := ModArt.bounds(image)
		if box.has_area(): ModArt.append(data,image,xf*tile_transform(box,room,obj),masks,result)
		return ""
	var at := {"id":Preview.BANK,"path":[],"xf":Transform2D.IDENTITY}
	var states := {[]:obj.modelo}; var overrides := []; var inks := {}
	var shadow := Visuals.Geometry.named(tree,Preview.BANK,obj.modelo,"shadow")
	if not shadow.is_empty() and obj.sombra > 0:
		var path := [int(shadow.depth)]; states[path] = obj.sombra
		overrides.append({"path":path,"frame":obj.sombra})
	var batch: Bundle.DrawData = clips.compose(module,tree.merged({"root":Preview.BANK},true),obj.modelo,overrides)
	if not batch.error.is_empty(): return batch.error
	if not batch.masks.is_empty(): return "Objects: nested model mask not supported"
	Visuals.style_branch(tree,at,states,inks,Preview.appearance(obj))
	Preview.Clips.apply_leaf_colors(batch,inks)
	var bounds := Rect2()
	for cmd: Dictionary in batch.items:
		if cmd.color_transform.multipliers[3] == 0 and cmd.color_transform.offsets[3] == 0: continue
		var rect := clips.bundle.hit_rect(tree,{"symbolId":cmd.symbol_id,"matrix":cmd.matrix},1,[],module)
		if rect.has_area(): bounds = bounds.merge(rect) if bounds.has_area() else rect
	if not bounds.has_area(): return "Objects: empty model %d"%obj.modelo
	var place := xf*tile_transform(bounds,room,obj)
	for cmd: Dictionary in batch.items:
		var m := place*Bundle.placement_matrix(cmd)
		cmd.matrix = {"a":m.x.x,"b":m.x.y,"c":m.y.x,"d":m.y.y,"tx":m.origin.x,"ty":m.origin.y}
		cmd.masks = masks; result.append(cmd)
	return ""


static func tile_transform(bounds: Rect2, room: Rect2, obj: Dictionary) -> Transform2D:
	return Entities.adjusted(ModArt.fit(bounds,room),bounds.get_center(),Entities.object_scale(obj),Entities.object_offset(obj))
