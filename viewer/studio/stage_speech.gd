extends RefCounted

const Art = preload("res://studio/stage_art.gd")
const Layer = Art.Layer
const Visuals = Art.Visuals
const Bundle = Art.Bundle
# Name offsets/styles and figure dimensions: spec/character-mapping.md §6.
const NAME_Y := [0,2,0,0,2,2,1,1,3,3,2,2,-1,2,1,0,1,0,0,3]
const NAME_STYLE := {1:29,3:0,6:-6,8:30,11:0,13:29}
const FIGURE := [1,1.03,1.06,1.09,1.12,1.15,1.18,1.21,1.24,1.27,0.70,0.73,0.76,0.79,0.82,0.85,0.88,0.91,0.94,0.97,0.65,0.60,0.55,0.50,0.45,1.30,1.35,1.40,1.45,1.50]


static func actor_format(f: Dictionary, message: String) -> Dictionary:
	return {"name":f.displayName,"message":message,"name_font":f.nameFontId,"message_font":f.chatFontId,
		"style":f.chatStyleId,"bubble":f.bubbleId,"name_color":f.nameRgb,"message_color":f.chatRgb,
		"fill":f.bubbleRgb,"edge":f.bubbleSecondaryRgb}


static func pet_format(r: Dictionary) -> Dictionary:
	return {"name":r.nombre,"message":r.mensaje,"name_font":r["fuente del nombre"],"message_font":r["fuente del mensaje"],
		"style":r["estilo de diálogo"],"bubble":r.bocadillo,"name_color":r["RGB del nombre"],"message_color":r["RGB del mensaje"],
		"fill":r["RGB de bocadillo 1"],"edge":r["RGB de bocadillo 2"]}


static func metrics(art: Art, field: Dictionary, font: int) -> Dictionary:
	var target: Dictionary = art.bundle.texts.entries.get(field.id,{}) if art.bundle.texts and not field.is_empty() else {}
	var sample: Dictionary = art.samples.get(font,{})
	var unit: Dictionary = art.samples.get(1,{})
	var size := float(target.get("font_height",ThemeDB.fallback_font_size))
	if not sample.is_empty() and not unit.is_empty(): size *= float(sample.font_height)/maxf(1,unit.font_height)
	return {"font_id":int(sample.get("font_id",target.get("font_id",0))),"font_height":maxi(1,roundi(size))}


# Moves in style_branch are root-space deltas relative to the authored leaves.
static func set_y(tree: Dictionary, frame: int, address: String, states: Dictionary, y: float, style: Dictionary) -> void:
	var at := Visuals.locate(tree,frame,address,states)
	if at.is_empty(): return
	var parent := Transform2D.IDENTITY
	if address.contains("."): parent = Visuals.locate(tree,frame,address.get_basename(),states).xf
	var local: Transform2D = parent.affine_inverse()*at.xf
	local.origin.y = y
	style.get_or_add("."+address,{})["move"] = parent*local*at.xf.affine_inverse()


static func wraps(message: String, font: Font, fs: int, width: float) -> int:
	var count := 0
	for line: String in message.replace("\r\n","\n").replace("\r","\n").split("\n"):
		var paragraph := TextParagraph.new()
		paragraph.width = maxf(1,width)
		paragraph.add_string(line,font,fs)
		count += maxi(1,paragraph.get_line_count())
	return count


static func balloon_frame(message: String, font: Font, fs: int, width: float) -> int:
	var count := wraps(message,font,fs,width)
	if count >= 2: return mini(8,count+3)
	var length := message.to_utf16_buffer().size() / 2
	return 1 if length <= 5 else (2 if length <= 7 else (3 if length <= 10 else 4))


# Label starts at the field's box, not its Flash registration. Center the
# measured lines on this frame's fill, like the editor's single-line preview.
static func fit_message(art: Art, tree: Dictionary, frame: int, states: Dictionary, font: Font, message: String, style: Dictionary) -> void:
	var at := Visuals.locate(tree,frame,"chatx.chatx.chatx",states)
	var layout := Visuals.locate(tree,frame,"chatx.chatx",states)
	if at.is_empty() or layout.is_empty() or not art.bundle.texts: return
	var fill := Visuals.Geometry.named(tree,layout.id,states[layout.path],"c1")
	var box: Rect2 = art.bundle.edit_box(at.id,at.xf)
	if fill.is_empty() or not box.has_area(): return
	var bounds: Rect2 = layout.xf * art.bundle.hit_rect(tree,fill,1,[],"studio")
	if not bounds.has_area(): return
	var text: Dictionary = style[".chatx.chatx.chatx"]
	var row: Dictionary = art.bundle.texts.entries[at.id]
	# Restrict both wrap width and line height to the intersection of the
	# authored field and this exact fill, transformed back to field units.
	var k: Vector2 = Vector2(at.xf.x.length(),at.xf.y.length())
	var room := bounds.size/k
	var extent := (box.size/k).min(room) - Vector2(4+row.left_margin+row.right_margin+row.indent,4)
	var fs: int = text.font_height
	var height: float
	while true:
		var count := wraps(message,font,fs,extent.x)
		height = count*font.get_height(fs)+(count-1)*float(row.leading)
		if fs <= 1 or height <= extent.y: break
		fs -= 1
	text.font_height = fs
	var center: float = box.position.y+(2+minf(height,extent.y)/2)*k.y
	text.move = Transform2D(0,Vector2(0,bounds.get_center().y-center))


static func balloon(art: Art, layer: Layer, f: Dictionary, pet: bool) -> String:
	var show_name := not str(f.name).is_empty() and (pet or NAME_STYLE.has(int(f.style)))
	layer.visible = not str(f.message).is_empty() or (not pet and show_name)
	if not layer.visible or layer.key == [f,pet]: return ""
	var full: Dictionary = art.trees.pet_entity
	var at := Visuals.locate(full,1,"chatx")
	if at.is_empty(): return "Missing Studio balloon"
	var tree := full.merged({"root":at.id},true)
	var frame := clampi(f.style,1,15)
	var states := {}; var style := {}
	var nf := clampi(f.name_font,1,20)
	if not show_name: style[".namex"] = {"hide":true}
	else:
		var name_text := metrics(art,Visuals.locate(tree,frame,"namex.namex",states),nf)
		name_text.text_value = f.name
		style[".namex.namex2"] = name_text
		style[".namex.namex"] = name_text.merged({"rgb":Visuals.rgb(f.name_color)})
		set_y(tree,frame,"namex",states,4+NAME_Y[nf-1]+NAME_STYLE.get(frame,0),style)
	if str(f.message).is_empty(): style[".chatx"] = {"hide":true}
	else:
		var bubble := Visuals.locate(tree,frame,"chatx")
		if bubble.is_empty(): return "Missing Studio balloon type"
		states[bubble.path] = int(f.bubble)
		var layout := Visuals.locate(tree,frame,"chatx.chatx",states)
		if layout.is_empty(): return "Missing Studio balloon layout"
		var recipient := Visuals.locate(tree,frame,"chatx.chatx.chatx",states)
		if recipient.is_empty(): return "Missing Studio balloon text"
		var text := metrics(art,recipient,f.message_font)
		var font: Font = art.bundle.fonts.font_for_id(text.font_id,"studio") if art.bundle.fonts else ThemeDB.fallback_font
		var field_box := art.bundle.edit_box(recipient.id,Transform2D.IDENTITY)
		var n := balloon_frame(f.message,font,text.font_height,field_box.size.x-4)
		states[layout.path] = n
		style[".chatx.chatx.c1"] = {"rgb":Visuals.rgb(f.fill)}
		style[".chatx.chatx.c2"] = {"rgb":Visuals.rgb(f.edge)}
		style[".chatx.chatx.chatx"] = text.merged({"text_value":f.message,"rgb":Visuals.rgb(f.message_color)})
		fit_message(art,tree,frame,states,font,f.message,style)
	var issue := layer.paint(art.batch("studio",tree,at.id,frame,states,style))
	if issue.is_empty(): layer.key = [f.duplicate(),pet]
	return issue


static func narrator(art: Art, layer: Layer, f: Dictionary, clean: bool) -> String:
	layer.visible = f.mode == 3 or (f.mode == 2 and clean)
	layer.position = Vector2(1305.45,[453,267,131][int(f.position)-1])
	var request := [f.name_font,f.message_font,f.size,f.name,f.message,f.name_color,f.name_bg,f.message_color,f.message_bg]
	if not layer.visible or layer.key == request: return ""
	var tree: Dictionary = art.trees.narrator_display
	var name_field := Visuals.locate(tree,2,"chatx.namex.namex.namex")
	var message_field := Visuals.locate(tree,2,"chatx.chatx.chatx")
	if name_field.is_empty() or message_field.is_empty(): return "Missing Studio narrator text"
	var name_text := metrics(art,name_field,f.name_font)
	var message_text := metrics(art,message_field,f.message_font)
	# The four modes fit progressively fewer lines in the authored field (the
	# fourth is the compact size). No font-specific pixel sizes are persisted.
	var lines: int = [3,2,1,4][clampi(f.size-1,0,3)]
	var field_box := art.bundle.edit_box(message_field.id,Transform2D.IDENTITY)
	var font: Font = art.bundle.fonts.font_for_id(message_text.font_id,"studio") if art.bundle.fonts else ThemeDB.fallback_font
	var normal: float = message_text.font_height
	if field_box.has_area():
		var fit := floori((field_box.size.y-4)*normal/(lines*font.get_height(roundi(normal))))
		message_text.font_height = maxi(1,fit)
	var style := {".chatx.namex.namex.namex":name_text.merged({"text_value":f.name,"rgb":Visuals.rgb(f.name_color)}),
		".chatx.namex.bgx":{"rgb":Visuals.rgb(f.name_bg)},".chatx.bgx":{"rgb":Visuals.rgb(f.message_bg)},
		".chatx.chatx.chatx":message_text.merged({"text_value":f.message,"rgb":Visuals.rgb(f.message_color)})}
	var issue := layer.paint(art.batch("studio",tree,tree.root,2,{},style))
	if issue.is_empty(): layer.key = request
	return issue
