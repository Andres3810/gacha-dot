extends RefCounted

const Visuals = preload("res://customizer/item_visuals.gd")
const Bundle = Visuals.Bundle
const DrawData = Bundle.DrawData


static func ink(colors: Array, outline: bool) -> Dictionary:
	var record := {"base":"0xFFFFFF","sub":"0xFFFFFF","outline":"0x202020","show_outline":outline,"tint_step":0,"tint_rgb":"0x000000"}
	for i in mini(3,colors.size()):
		if colors[i] is Color: record[["base","outline","sub"][i]] = "0x"+colors[i].to_html(false).to_upper()
	return record


static func entity_ink(row: Dictionary) -> Dictionary:
	return {"base":row["color 1"],"sub":row["color 2"],"outline":row["color 4"],"show_outline":row.contorno == 1,
		"tint_step":row["intensidad del tinte"],"tint_rgb":row["RGB del tinte"]}


static func compose(bundle: Bundle, module: String, tree: Dictionary, field: int, model: int, record: Dictionary, thumb := false) -> DrawData:
	var mods := Bundle.mod_manager()
	var entry := Bundle.mod_entry(field,model)
	var data := DrawData.new()
	if entry.is_empty(): return data
	if thumb and mods.has_thumbnail(entry.ref):
		var key: String = entry.ref+"/thumbnail"; var tex: Texture2D = mods.texture(key)
		if not tex: data.error = TranslationServer.translate("Mod image unavailable: %s") % key; return data
		data.mod_textures[key] = tex
		data.items = [{"z":0,"symbol_id":0,"mod_resource":key,"is_image":true,"visible":true,"masks":[],
			"matrix":{"a":1,"b":0,"c":0,"d":1,"tx":0,"ty":0},"color_transform":{"multipliers":[1,1,1,1],"offsets":[0,0,0,0]}}]
		return data
	var engine := bundle.clip_engine(tree)
	if not engine: data.error = bundle.error; return data
	var reply: Dictionary = engine.compose_mod_item(mods.category_for_field(field),model,record)
	if not reply.ok: data.error = str(reply.error); return data
	return bundle.prepare_module(module,reply.draw_list)


static func bounds(data: DrawData) -> Rect2:
	var box := Rect2()
	for cmd: Dictionary in data.items:
		var tex := data.texture_for(cmd)
		if not tex: continue
		var local := Rect2(-tex.get_size()/2,tex.get_size())
		var r: Rect2 = Bundle.placement_matrix(cmd)*local
		box = box.merge(r) if box.has_area() else r
	return box


static func fit(box: Rect2, room: Rect2) -> Transform2D:
	var ratio := room.size/box.size; var k := minf(ratio.x,ratio.y)
	return Transform2D(0,Vector2.ONE*k,0,room.get_center()-box.get_center()*k)


static func append(data: DrawData, image: DrawData, place: Transform2D, masks: Array, out: Array) -> void:
	data.mod_textures.merge(image.mod_textures,true)
	for source: Dictionary in image.items:
		var cmd := source.duplicate(); var m := place*Bundle.placement_matrix(cmd)
		cmd.matrix = {"a":m.x.x,"b":m.x.y,"c":m.y.x,"d":m.y.y,"tx":m.origin.x,"ty":m.origin.y}
		cmd.masks = masks; out.append(cmd)


static func thumbnail(cell: Control, image: DrawData) -> void:
	cell.clip_contents = true
	if not image.error.is_empty(): cell.accessibility_description = preload("res://common/player_message.gd").problem(image.error,"Some artwork is unavailable."); return
	var box := bounds(image)
	if not box.has_area(): return
	var holder := Node2D.new(); holder.name = "ItemArt"; cell.add_child(holder)
	for cmd: Dictionary in image.items:
		var sprite := Sprite2D.new(); sprite.texture = image.texture_for(cmd); sprite.transform = Bundle.placement_matrix(cmd)
		var material := ShaderMaterial.new(); material.shader = Visuals.Clips.DrawView.TINT
		Visuals.Clips.DrawView.tint_material(material,cmd); sprite.material = material; holder.add_child(sprite)
	var resize := func(): holder.transform = fit(box,Rect2(Vector2(2,2),(cell.size-Vector2(4,18)).max(Vector2.ONE)))
	cell.resized.connect(resize); resize.call()


# Identify the exact authored branch by its placed leaves, not a symbol shared by other tiles.
# Substitute at its existing Z/masks; do not overlay sprites on top of labels or selection rings.
static func replace(data: DrawData, bundle: Bundle, module: String, tree: Dictionary, frame: int, overrides: Array, requests: Array) -> String:
	var lookup := {}; var states := {}; var inserted := {}
	for o: Dictionary in overrides: states[o.path] = o.frame
	for i in requests.size():
		var r: Dictionary = requests[i]; var at := Visuals.locate(tree,frame,r.path,states)
		if at.is_empty(): continue
		var stamps := {}
		Visuals.style_branch(tree,at,states,stamps,{"":{"hide":true}})
		for id: int in stamps:
			var list: Array = lookup.get_or_add(id,[])
			for stamp: Array in stamps[id]: list.append([stamp[0],i])
	var out := []
	for cmd: Dictionary in data.items:
		var which := -1
		for stamp: Array in lookup.get(int(cmd.symbol_id),[]):
			if stamp[0].is_equal_approx(Bundle.placement_matrix(cmd)): which = stamp[1]; break
		if which < 0: out.append(cmd); continue
		if inserted.has(which): continue
		inserted[which] = true
		var r: Dictionary = requests[which]; var at := Visuals.locate(tree,frame,r.path,states)
		var image := compose(bundle,module,tree,r.field,r.model,r.ink,r.get("thumb",true))
		if not image.error.is_empty(): return image.error
		var box := bounds(image)
		if not box.has_area(): continue
		var room: Rect2 = r.get("room",Rect2())
		if not room.has_area() and not cmd.masks.is_empty():
			for mask: Dictionary in data.masks[cmd.masks.back()]:
				var rect := bundle.hit_rect(tree,{"matrix":mask.matrix,"symbolId":mask.symbol_id},1,[],module)
				room = room.merge(rect) if room.has_area() else rect
		if not room.has_area():
			for p: Dictionary in Bundle.placements(tree,at.id,states.get(at.path,1)):
				if p.visible == false: continue
				var rect: Rect2 = at.xf*bundle.hit_rect(tree,p,1,[],module)
				if rect.has_area(): room = room.merge(rect) if room.has_area() else rect
		var place: Transform2D = at.xf
		if room.has_area():
			var margin := minf(4,minf(room.size.x,room.size.y)*0.05); room = room.grow(-margin)
			if r.has("axes") and not r.get("thumb",true):
				var ratio := room.size/box.size; var k := minf(at.xf.x.length(),minf(ratio.x,ratio.y))
				var lo := room.position-box.position*k
				place = Transform2D(0,Vector2.ONE*k,0,at.xf.origin.clamp(lo,(room.end-box.end*k).max(lo)))
			else: place = fit(box,room)
		if r.has("axes"):
			var offset: Vector2 = r.offset
			if r.get("thumb",true): offset *= at.xf.x.length()
			place = preload("res://common/editor_entities.gd").adjusted(place,box.get_center(),r.axes,offset)
		append(data,image,place,cmd.masks,out)
	for i in out.size(): out[i].z = i
	data.items = out
	return ""
