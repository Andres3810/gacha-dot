extends RefCounted

const Geometry = preload("res://customizer/panel_geometry.gd")
const Clips = preload("res://common/ui_clips.gd")
const Bundle = Geometry.Bundle
const BANK := 27250
# G -> [familia de galería, campo de pieza, contenedor equipado, primer RGB, canales].
const PIECES := [[],
	[1,23,"rearhairx",281,3],[2,22,"fronthairx",284,3],[3,24,"backhairx",287,3],[4,25,"ponytailx",290,3],[5,26,"ahogex",293,3],
	[6,27,"eyesx",298,3],[7,28,"righteyex",301,3],[8,31,"pupilsx",304,2],[9,32,"rightpupilsx",306,2],
	[10,29,"eyebrowsx",308,2],[10,30,"righteyebrowsx",310,2],[11,33,"mouthx",328,3],[39,75,"nosex",326,2],
	[12,38,"hatx",331,3],[13,34,"glassesx",312,3],[14,39,"other1x",334,3],[14,40,"other2x",337,3],[14,41,"other3x",340,3],[14,42,"other4x",343,3],
	[15,35,"accx1",315,3],[15,36,"accx2",318,3],[15,37,"accx3",321,3],[16,60,"scarfx1",397,3],[16,61,"scarfx2",400,3],[17,92,"logox",325,1],
	[18,43,"shirtx",346,3],[19,44,"shirtexx",349,3],[20,45,"sleevesx",358,3],[21,46,"rightsleevex",361,3],[22,53,"beltx1",370,3],[22,54,"beltx2",373,3],
	[23,47,"pantsx",364,3],[23,48,"rightpantsx",367,3],[24,49,"socksx",388,3],[24,50,"rightsocksx",391,3],[25,51,"shoesx",382,3],[25,52,"rightshoesx",385,3],
	[26,59,"capex",394,3],[27,64,"tailx",409,3],[28,62,"wingsx",403,3],[29,63,"rightwingsx",406,3],[30,55,"glovesx",376,3],[31,56,"rightglovesx",379,3],
	[32,65,"shoulderx",352,3],[33,66,"rightshoulderx",355,3],[34,57,"wristsx",421,3],[35,58,"rightwristsx",424,3],[36,90,"kneex",427,3],[36,91,"rightkneex",430,3],
	[37,67,"weaponx",412,3],[37,68,"rightweaponx",415,3],[38,71,"shieldx",418,3],[40,-1,"",0,0],[41,-2,"",0,0],[46,97,"",0,0],[46,263,"",0,0]]
const SINGLE := {279:"skinx.colorx",280:"skinx.colorx2",296:"hairaccx.colorx",297:"hairhighx.colorx",324:"blushcolorx",433:"faceshadowcolor.colorx",434:"tintcolor",435:"tintspecialcolor",444:"tintspecialcolor",436:"namecol.colorx",437:"chatcol.colorx",438:"bubblecol.colorx",439:"bubblecol2.colorx"}
const SPECIAL := {"C142":"allbasex.colorx","C143":"allfadex.colorx","C155":"alloutlinex.colorx","C161":"petcol1.colorx","C162":"petcol2.colorx","C163":"petcol3.colorx","C164":"petcol4.colorx","C175":"tintpetcolor.colorx","C187":"petpopupchat.namecol.colorx","C188":"petpopupchat.chatcol.colorx","C189":"petpopupchat.bubblecol.colorx","C190":"petpopupchat.bubblecol2.colorx","C165":"objectcol1.colorx","C166":"objectcol2.colorx","C167":"objectcol3.colorx","C168":"objectcol4.colorx","C176":"tintobjectcolor.colorx"}
var cache := {}


static func chip_path(action: String, index: int) -> String:
	var path: String = SPECIAL.get(action.get_slice(" ",1), SINGLE.get(index,""))
	if not path.is_empty(): return path + ".colorx"
	for g in range(1,53):
		var p: Array = PIECES[g]
		if index >= p[3] and index < p[3] + p[4]: return "%s.colorx%d.colorx" % [p[2],index-p[3]+1]
	return ""


static func locate(tree: Dictionary, frame: int, path: String, states := {}) -> Dictionary:
	var id := int(tree.root)
	var xf := Transform2D.IDENTITY
	var depths := []
	for member in path.split("."):
		var p := Geometry.named(tree,id,frame,member)
		if p.is_empty() or p.get("visible") == false: return {}
		xf *= Bundle.placement_matrix(p)
		id = int(p.symbolId)
		depths.append(int(p.depth))
		frame = states.get(depths,1)
	return {"id":id,"xf":xf,"path":depths}


# Keep the original matrix for instance matching, independently of the local edit.
static func style_branch(tree: Dictionary, at: Dictionary, states: Dictionary, inks: Dictionary, edits: Dictionary, prefix := "", inherited := {}) -> void:
	if at.is_empty(): return
	var style := inherited.duplicate()
	style.merge(edits.get(prefix,{}),true)
	if not tree.frames.has(at.id):
		if not style.is_empty(): inks.get_or_add(at.id,[]).append([at.xf,style])
		return
	for p: Dictionary in Bundle.placements(tree,at.id,states.get(at.path,1)):
		if p.visible == false or p.clipDepth != null: continue
		var child := {"path":at.path+[int(p.depth)],"id":int(p.symbolId),"xf":at.xf*Bundle.placement_matrix(p)}
		var key := prefix+"."+str(p.instanceName) if p.instanceName != null else prefix
		style_branch(tree,child,states,inks,edits,key,style)


static func leaves(tree: Dictionary, id: int, frame: int, xf: Transform2D, channels: Dictionary, channel: String, color: Variant, inks: Dictionary) -> void:
	if not tree.frames.has(id):
		if color is Color: inks.get_or_add(id,[]).append([xf,color])
		return
	for p: Dictionary in Bundle.placements(tree,id,frame):
		if p.get("visible") == false or p.get("clipDepth") != null: continue
		var key := channel + ("." + str(p.instanceName) if p.instanceName != null else "")
		var next: Variant = channels.get(key,color)
		if next == null and not channels.keys().any(func(k): return str(k).begins_with(key+".")): continue
		leaves(tree,int(p.symbolId),1,xf*Bundle.placement_matrix(p),channels,key,next,inks)


static func rgb(raw: Variant) -> Variant:
	var text := str(raw).trim_prefix("0x")
	return Color(text) if text.length() == 6 and text.is_valid_hex_number(false) else null


static func tint_map(g: int, colors: Array, paired: bool, equipped: bool) -> Dictionary:
	var out := {}
	if colors.is_empty(): return out
	var part: Array = PIECES[g]
	for member: String in (["itemx","itemx2"] if paired else ["itemx"]):
		var prefix := member
		if g in [6,7]: prefix += ".eye%d" % (g-5)
		for i in part[4]:
			var key := prefix + ".c%d" % (5 if g <= 5 and i == 2 else i+1)
			if g == 25: key = prefix
			var c: Variant = colors[i]
			if g in [10,11] and not equipped: c = colors[(2 if member == "itemx2" else 0)+i]
			if g <= 5 and i == 2 and not equipped and c == Color.BLACK: c = Color.TRANSPARENT
			if c != null: out[key] = c
		if g in [2,3,4] and colors[4] != null: out[member+".c3"] = colors[4]
		if g in [1,3,4] and colors[3] != null: out[member+".c4"] = colors[3]
		if equipped and g in [6,7]: out[prefix+".pupil.pupil"] = Color.TRANSPARENT
	return out


static func colors_for(g: int, read: Callable, equipped: bool) -> Array:
	var out := []
	var part: Array = PIECES[g]
	if g in [10,11] and not equipped:
		for i in range(308,312): out.append(rgb(read.call(i)))
		return out
	for i in part[4]: out.append(rgb(read.call(part[3]+i)))
	if g <= 5: out.append_array([rgb(read.call(296)),rgb(read.call(297))])
	return out


static func family(g: int, equipped: bool) -> int:
	return g+33 if equipped and g in [10,11] else int(PIECES[g][0])


static func parts(tree: Dictionary, g: int, n: int, colors: Array, equipped: bool, origin: Dictionary, overrides: Array, inks: Dictionary) -> bool:
	var f := family(g,equipped)
	var children := Bundle.placements(tree,BANK,f)
	var main := Geometry.named(tree,BANK,f,"itemx")
	if main.is_empty(): return false
	var channels := tint_map(g,colors,children.size() == 2,equipped)
	if not origin.path.is_empty(): overrides.append({"path":origin.path,"frame":f})
	var valid := n > 0 and n <= int(tree.frames.get(int(main.symbolId),0))
	for p: Dictionary in children:
		if p.instanceName not in ["itemx","itemx2"]: continue
		var id := int(p.symbolId)
		var present: bool = valid and n <= int(tree.frames.get(id,0))
		if present: overrides.append({"path":origin.path+[int(p.depth)],"frame":n})
		var key := str(p.instanceName)
		leaves(tree,id,n if present else 1,origin.xf*Bundle.placement_matrix(p),channels if present else {},key,channels.get(key) if present else Color.TRANSPARENT,inks)
	return valid


func thumbnail(bundle: Bundle, tree: Dictionary, cell: Control, g: int, n: int, colors: Array) -> void:
	var key := [g,n,colors]
	var data: Bundle.DrawData = cache.get(key)
	if data == null:
		var edits := []; var inks := {}
		if not parts(tree,g,n,colors,false,{"path":[],"xf":Transform2D.IDENTITY},edits,inks): return
		var engine := bundle.clip_engine(tree)
		if engine == null: cell.accessibility_description = preload("res://common/player_message.gd").problem(bundle.error,"Some artwork is unavailable."); return
		var reply: Dictionary = engine.call(&"compose_clip",BANK,family(g,false),edits)
		if not reply.ok: cell.accessibility_description = preload("res://common/player_message.gd").problem(str(reply.error),"Some artwork is unavailable."); return
		data = bundle.prepare_module("ui",reply.draw_list)
		if not data.error.is_empty(): cell.accessibility_description = preload("res://common/player_message.gd").problem(data.error,"Some artwork is unavailable."); return
		if data.items.is_empty(): return
		Clips.apply_leaf_colors(data,inks)
		if Bundle.DrawData.IOS.enabled: Bundle.DrawData.IOS.cache(self,"cache",key,data,"items",20)
		else:
			if cache.size() >= 60: cache.erase(cache.keys().front())
			cache[key] = data
	var picture: Clips.DrawView = Clips.VIEW.instantiate()
	picture.name = "ItemArt"
	cell.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_bottom = -14
	picture.origin_visible = false
	picture.home_masks = true
	picture.display(data)
	picture.view.render_target_update_mode = SubViewport.UPDATE_ONCE
	picture.resized.connect(func(): picture.view.render_target_update_mode = SubViewport.UPDATE_ONCE)
