extends "res://studio/stage_layer.gd"

const Bundle = preload("res://common/bundle.gd")
var version := 0
var rest := {}
var entries := []
var pieces := {}
var silhouettes := {}
var appearance := []
var last_warps := {}
var last_alphas := {}


static func leaf_geometry(bundle: Bundle) -> Dictionary:
	return bundle.actor_geometry()


func sample(bundle: Bundle, session: RefCounted, geometry: Dictionary, slot: int, t: float, regions: Array, onion := false) -> String:
	var r: Dictionary = session.sample_animator(slot,t,version)
	if not r.ok: return str(r.error)
	if r.has("draw_list"):
		var data := bundle.prepare("actor",r.draw_list)
		if not data.error.is_empty(): return data.error
		var changed := false
		for resource: String in data.mod_textures:
			var extent: Vector2 = data.mod_textures[resource].get_size(); var rect := Rect2(-extent/2,extent)
			if geometry.get(resource) != rect: geometry[resource] = rect; changed = true
		if changed:
			var installed: Dictionary = session.set_anim_geometry(geometry)
			if not installed.ok: return str(installed.error)
		var issue := configure(data,r,regions,onion)
		if not issue.is_empty(): return issue
	version = r.version; apply_frame(r); return ""


func reset_surface() -> void:
	if DrawData.IOS.enabled: hit_images.clear()
	for child: Sprite2D in pieces.values(): child.free()
	pieces.clear(); silhouettes.clear(); entries.clear(); appearance.clear(); version = 0
	if view: view.free(); view = null


func silhouette(points: Array) -> Dictionary:
	if silhouettes.has(points): return silhouettes[points]
	var poly := PackedVector2Array()
	for p: Array in points: poly.append(Vector2(p[0],p[1]))
	var box := Rect2(poly[0],Vector2.ZERO)
	for p in poly: box=box.expand(p)
	var density := minf(2.0,1020.0/maxf(box.size.x,box.size.y))
	var extent := Vector2i((box.size*density).ceil())+Vector2i(4,4)
	var origin := box.position-Vector2.ONE*2/density
	var image := Image.create_empty(extent.x,extent.y,false,Image.FORMAT_RGBA8)
	var pixels:=PackedVector2Array()
	for p in poly: pixels.append((p-origin)*density)
	fill_polygon(image,pixels)
	var err:=image.generate_mipmaps()
	if err!=OK: return {"error":error_string(err)}
	var result:={"texture":ImageTexture.create_from_image(image),"origin":origin,"step":Vector2.ONE*density/Vector2(extent)}
	if DrawData.IOS.enabled and not DrawData.IOS.hits.charge(result.texture,image.get_data_size(),16 * DrawData.IOS.MIB): return {"error":DrawData.IOS.PRESSURE}
	silhouettes[points]=result; return result


static func fill_polygon(image:Image, poly:PackedVector2Array) -> void:
	for y in image.get_height():
		var scan := y+0.5; var crossings := PackedFloat64Array()
		for i in poly.size():
			var a:=poly[i]; var b:=poly[(i+1)%poly.size()]
			if (a.y>scan)!=(b.y>scan): crossings.append(a.x+(scan-a.y)*(b.x-a.x)/(b.y-a.y))
		crossings.sort()
		for j in range(0,crossings.size()-1,2):
			var x0:=clampi(ceili(crossings[j]-0.5),0,image.get_width())
			var x1:=clampi(ceili(crossings[j+1]-0.5),0,image.get_width())
			if x1>x0: image.fill_rect(Rect2i(x0,y,x1-x0,1),Color.WHITE)


# Crop coverage is attached to the source leaf, after its color transform. One
# UV mask combines all base holes; the original HD texture is never rewritten.
func coverage(sprite: Sprite2D, source: Transform2D, regions: Array, inverted: bool) -> String:
	var ink:=sprite.material as ShaderMaterial
	ink.set_shader_parameter("region_mode",2 if inverted else 1)
	if regions.size()==1:
		var item:Dictionary=regions[0]; var mask:=silhouette(item.polygon)
		if mask.has("error"): return mask.error
		var xf:Transform2D=rest[item.parent_part].affine_inverse()*source
		var pixel:Vector2=mask.step
		ink.set_shader_parameter("region_u",Vector3(xf.x.x*pixel.x,xf.y.x*pixel.x,(xf.origin.x-mask.origin.x)*pixel.x))
		ink.set_shader_parameter("region_v",Vector3(xf.x.y*pixel.y,xf.y.y*pixel.y,(xf.origin.y-mask.origin.y)*pixel.y))
		ink.set_shader_parameter("region_mask",mask.texture)
	else:
		var key:=[sprite.texture,source,regions,rest[regions[0].parent_part]]
		if not silhouettes.has(key):
			var size_px:=sprite.texture.get_size(); var k:=minf(1,1024/maxf(size_px.x,size_px.y)); var extent:=Vector2i((size_px*k).ceil()).max(Vector2i.ONE)
			var img:=Image.create_empty(extent.x,extent.y,false,Image.FORMAT_RGBA8)
			var into_leaf:Transform2D=source.affine_inverse()*rest[regions[0].parent_part]
			for item:Dictionary in regions:
				var points:=PackedVector2Array()
				for p:Array in item.polygon:
					points.append((into_leaf*Vector2(p[0],p[1]))*Vector2(extent)/size_px)
				fill_polygon(img,points)
			var err:=img.generate_mipmaps()
			if err!=OK: return error_string(err)
			var texture := ImageTexture.create_from_image(img)
			if DrawData.IOS.enabled and not DrawData.IOS.hits.charge(texture,img.get_data_size(),16 * DrawData.IOS.MIB): return DrawData.IOS.PRESSURE
			silhouettes[key]=texture
		ink.set_shader_parameter("region_mask",silhouettes[key]); ink.set_shader_parameter("region_u",Vector3(1.0/sprite.texture.get_width(),0,0)); ink.set_shader_parameter("region_v",Vector3(0,1.0/sprite.texture.get_height(),0))
	return ""


func configure(data: DrawData, frame: Dictionary, regions: Array, onion: bool) -> String:
	for child:Sprite2D in pieces.values(): child.free()
	pieces.clear(); entries.clear(); last_warps.clear(); last_alphas.clear(); rest=frame.rest
	var shape_key:=[]
	for r:Dictionary in regions: shape_key.append([r.parent_part,r.polygon,r.cut_parent])
	if shape_key!=appearance: silhouettes.clear(); appearance=shape_key
	var issue:=paint(data,true)
	if not issue.is_empty() or view==null: return issue
	for i in data.items.size():
		var s:=view.sprites[i]; var part:String=frame.owners[i]
		if not s: continue
		var cmd:Dictionary=data.items[i]; var xf:=view.command_matrix(cmd.matrix)*data.leaf_transform(DrawData.leaf_key(cmd)); var holes:=[]; var at:=s.get_index()+1
		s.material.set_shader_parameter("region_mode",0)
		entries.append([s,part,xf,cmd.color_transform,null])
		for r:Dictionary in regions:
			if r.parent_part!=part: continue
			if is_zero_approx(rest[part].determinant()) or is_zero_approx(xf.determinant()): continue
			var child:=Sprite2D.new(); child.centered=false; child.texture=s.texture; child.material=s.material.duplicate(); child.visible=s.visible
			s.get_parent().add_child(child); s.get_parent().move_child(child,at); at+=1; pieces[[i,r.region_id]]=child
			issue=coverage(child,xf,[r],false)
			if not issue.is_empty(): return issue
			entries.append([child,r.region_id,xf,cmd.color_transform,null]); if r.cut_parent: holes.append(r)
		if not holes.is_empty():
			issue=coverage(s,xf,holes,true)
			if not issue.is_empty(): return issue
	for index:int in view.mask_views:
		var vp:SubViewport=view.mask_views[index]
		for j in vp.get_child_count():
			var s:Sprite2D=vp.get_child(j); var cmd:Dictionary=data.masks[index][j]
			entries.append([s,frame.mask_owners[index][j],view.command_matrix(cmd.matrix)*data.leaf_transform(DrawData.leaf_key(cmd)),cmd.color_transform,vp])
	if onion:
		for e:Array in entries:
			if e[4]==null: e[3]={"multipliers":[0,0,0,e[3].multipliers[3]*0.28],"offsets":[180,180,180,e[3].offsets[3]*0.28]}
	return ""


func hit(point: Vector2) -> bool:
	if not visible or not view: return false
	for i in range(entries.size()-1,-1,-1):
		var e: Array = entries[i]; var sprite: Sprite2D = e[0]
		if e[4]!=null or not sprite.visible or last_alphas.get(e[1],0.0)<=0: continue
		if not covers(sprite,{"color_transform":e[3]},point): continue
		var ink := sprite.material as ShaderMaterial
		var mode := int(ink.get_shader_parameter("region_mode"))
		if mode!=0:
			var pixel: Vector2 = sprite.transform.affine_inverse()*point
			var local := Vector3(pixel.x,pixel.y,1)
			var u: Vector3 = ink.get_shader_parameter("region_u"); var v: Vector3 = ink.get_shader_parameter("region_v")
			var uv := Vector2(u.dot(local),v.dot(local)); var mask: Texture2D = ink.get_shader_parameter("region_mask")
			var inside := false
			if Rect2(0,0,1,1).has_point(uv):
				var img := hit_image(mask)
				inside = img != null and img.get_pixelv(Vector2i(uv*mask.get_size())).a8>0
			if inside!=(mode==1): continue
		return true
	return false


func apply_frame(frame:Dictionary) -> void:
	if not view: return
	var dirty_masks:={}; var bounds:=Rect2(); var dirty:=false
	for e:Array in entries:
		var s:Sprite2D=e[0]; var p:String=e[1]; var xf:Transform2D=frame.warps[p]; var a:float=frame.alphas[p]; var changed:=false
		if last_warps.get(p)!=xf: s.transform=xf*e[2]; changed=true
		if last_alphas.get(p)!=a:
			var mul:Array=e[3].multipliers; var off:Array=e[3].offsets
			s.material.set_shader_parameter("color_mul",Vector4(mul[0],mul[1],mul[2],mul[3]*a)); s.material.set_shader_parameter("color_add",Vector4(off[0],off[1],off[2],off[3]*a)); changed=true
		if changed and e[4]!=null: dirty_masks[e[4]]=true
		dirty=dirty or changed
		if view.view and e[4]==null:
			var box:=s.transform*s.get_rect(); bounds=bounds.merge(box) if bounds.has_area() else box
	last_warps=frame.warps; last_alphas=frame.alphas
	if view.view and dirty:
		for vp:SubViewport in dirty_masks: vp.render_target_update_mode=SubViewport.UPDATE_ONCE
		view.invalidate()
		if bounds.has_area():
			var box:=Rect2(bounds.position.floor()-Vector2.ONE,bounds.end.ceil()-bounds.position.floor()+Vector2.ONE*2)
			view.position=box.position; view.size=box.size; view.shared_bounds=box; view.fit()
