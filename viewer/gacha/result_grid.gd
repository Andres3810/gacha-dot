extends Node2D

const Clips = preload("res://common/ui_clips.gd")
const Numbers = preload("res://common/number_format.gd")
const Bundle = Clips.Bundle
const CARD = preload("res://gacha/card_mask.gdshader")
const Caption = preload("res://gacha/result_caption.gd")
var covers: Array[Sprite2D] = []
var poses := PackedInt32Array()
var cover_frames := []
var badges := PackedStringArray()
var artwork: Array = []
var cells: Array[Rect2] = []
var captions: Array[Caption] = []


func clear() -> void:
	for child in get_children(): child.free()
	covers.clear(); poses.clear(); cover_frames.clear(); badges.clear(); artwork.clear(); cells.clear(); captions.clear()


func badge(item: Dictionary) -> String:
	if int(item.gold) > 0:
		var amount := Numbers.grouped(item.gold)
		return tr("+%s gold") % amount
	match item.kind:
		"unit": return tr("New") if item.after == 0 else "LB.%d" % int(item.after)
		"pet": return tr("Lv.%d") % int(item.after)
		"ticket": return tr("Ticket ×%s") % Numbers.grouped(item.after)
		_: return tr("Material %d ×%s") % [int(item.id),Numbers.grouped(item.after)]


static func local_matrix(data: Bundle.DrawData, cmd: Dictionary) -> Transform2D:
	return Bundle.placement_matrix(cmd) * data.leaf_transform(str(int(cmd.symbol_id)))


func sprite(data: Bundle.DrawData, cmd: Dictionary) -> Sprite2D:
	var key := str(int(cmd.symbol_id))
	var leaf := Sprite2D.new(); leaf.centered = false; leaf.texture = data.textures[key]
	leaf.transform = local_matrix(data,cmd)
	var mat := ShaderMaterial.new(); mat.shader = CARD; leaf.material = mat
	Clips.DrawView.tint_material(mat,cmd)
	for i in cmd.masks.size():
		var mask: Dictionary = data.masks[int(cmd.masks[i])][0]
		var texture: Texture2D = data.textures[str(int(mask.symbol_id))]
		# ANGLE batches canvas quads. VERTEX is not a stable source-image
		# coordinate; UV is. Transform normalized image UV directly to stencil UV.
		var to_uv := Transform2D.IDENTITY.scaled(Vector2.ONE/texture.get_size()) * local_matrix(data,mask).affine_inverse() * leaf.transform.scaled_local(leaf.texture.get_size())
		var prefix := "outer" if i == 0 else "inner"
		mat.set_shader_parameter(prefix+"_mask",texture)
		mat.set_shader_parameter(prefix+"_u",Vector3(to_uv.x.x,to_uv.y.x,to_uv.origin.x))
		mat.set_shader_parameter(prefix+"_v",Vector3(to_uv.x.y,to_uv.y.y,to_uv.origin.y))
	mat.set_shader_parameter("mask_count",cmd.masks.size())
	add_child(leaf)
	return leaf


func caption(data: Bundle.DrawData, field: Dictionary, xf: Transform2D, value: String) -> void:
	var registration := Node2D.new(); registration.transform = xf; add_child(registration)
	var label := Caption.new(); label.setup(field,value,data.font_bank)
	registration.add_child(label); captions.append(label)


# One registered batch for the whole layout. Cards sample their two local stencil
# textures directly; forty full-screen mask render targets would exhaust VRAM.
func build(skin: Clips, items: Array, elements: Array) -> String:
	clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tree := skin.bundle.gacha_tree("results")
	var frame := [1,10,40].find(items.size())+1
	var overrides := []; var values := {}; var attachments := []; var extra_fields := []; var faces := {}
	cells.resize(items.size())
	for item: Dictionary in items: badges.append(badge(item)); artwork.append([])
	for p: Dictionary in Bundle.placements(tree,tree.root,frame):
		var card := int(p.symbolId) == 30104
		var index := str(p.instanceName).trim_prefix("gachapull" if card else "revealx").to_int()-1
		if index < 0 or index >= items.size(): return "Invalid result registration"
		var item: Dictionary = items[index]; var path := [int(p.depth)]
		if not card:
			overrides.append({"path":path,"frame":9}); attachments.append([p,index]); continue
		var face := 1 if item.kind == "pet" else (2 if item.kind == "unit" else 3)
		var portrait := 10 if item.kind == "ticket" else int(item.id)
		var card_xf := Bundle.placement_matrix(p)
		var stencil: Dictionary = Bundle.placements(tree,30104,face)[1]
		cells[index] = card_xf * skin.bundle.hit_rect(tree,stencil,1,[],"gacha")
		var border := 1 if face == 1 else (2+int(elements[index]) if face == 2 else (11 if portrait >= 7 else 10))
		overrides.append({"path":path,"frame":face})
		for q: Dictionary in Bundle.placements(tree,30104,face):
			if q.instanceName in ["char","borderx"]: overrides.append({"path":path+[int(q.depth)],"frame":portrait if q.instanceName == "char" else border})
			if q.instanceName == "char":
				var face_leaves := {}
				skin.style_leaves(face_leaves,tree,int(q.symbolId),portrait,card_xf*Bundle.placement_matrix(q),[],[],{})
				for id: int in face_leaves:
					for row: Array in face_leaves[id]: faces.get_or_add(id,[]).append([row[0],index])
		if face != 3:
			values[str(p.instanceName)+".borderx.lbx"] = badges[index]
		else: extra_fields.append([Bundle.placement_matrix(p),badges[index]])
	var data := skin.compose("gacha",tree,frame,overrides)
	if not data.error.is_empty(): return data.error
	for m: Array in data.masks:
		if m.size() != 1 or int(m[0].symbol_id) not in [25170,30069]: return "Unknown card stencil"
	var fields := {}
	for address: String in values:
		var field := Clips.resolve_address(tree,frame,address,overrides)
		if not field.is_empty(): fields.get_or_add(field.id,[]).append([field.xf,{"text_value":values[address]}])
	Clips.apply_leaf_colors(data,fields)
	for cmd: Dictionary in data.items:
		var key := str(int(cmd.symbol_id))
		if data.text_bank != null and data.text_bank.entries.has(int(cmd.symbol_id)):
			caption(data,data.text_bank.entries[int(cmd.symbol_id)],Bundle.placement_matrix(cmd),cmd.text_value)
		elif data.textures.has(key):
			var leaf := sprite(data,cmd)
			for row: Array in faces.get(int(cmd.symbol_id),[]):
				if Bundle.placement_matrix(cmd).is_equal_approx(row[0]): artwork[row[1]].append(leaf); break
	# Material/ticket border frames have no text recipient. Reuse the sibling
	# card's authored field and registration, behind the separately placed covers.
	if data.text_bank != null:
		var place: Dictionary = Bundle.placements(tree,30102,1)[1]
		for field: Array in extra_fields:
			caption(data,data.text_bank.entries[int(place.symbolId)],field[0]*Bundle.placement_matrix(place),field[1])
	var index_data: Bundle.DrawData = skin.bundle.indices[skin.bundle.modules.gacha.leaf_assets]
	for i in range(1,9): cover_frames.append(Bundle.placements(tree,30114,i)[0])
	covers.resize(items.size()); poses.resize(items.size()); poses.fill(1)
	for pair: Array in attachments:
		var i: int = pair[1]; var p: Dictionary = pair[0]
		var style := 1+int(elements[i]) if items[i].kind == "unit" else 1
		var face: Dictionary = Bundle.placements(tree,30113,style)[0]; var id := int(face.symbolId)
		var overlay := Sprite2D.new(); overlay.centered = false
		overlay.texture = skin.bundle.scene_leaf("gacha",tree,id)
		if overlay.texture == null: overlay.free(); return "Missing cover %d" % id
		overlay.transform = Bundle.placement_matrix(p)*Bundle.placement_matrix(cover_frames[0])*Bundle.placement_matrix(face)*index_data.leaf_transform(str(id))
		var ink := ShaderMaterial.new(); ink.shader = CARD; overlay.material = ink
		add_child(overlay); covers[i] = overlay
	return ""


func set_cover(index: int, frame: int) -> void:
	poses[index] = frame; covers[index].visible = frame < 9
	if frame < 9: Clips.DrawView.tint_material(covers[index].material,{"color_transform":cover_frames[frame-1].colorTransform})


func advance() -> void:
	for i in poses.size():
		if poses[i] > 1 and poses[i] < 9: set_cover(i,poses[i]+1)
