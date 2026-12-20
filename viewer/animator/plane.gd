extends Control

signal caption_drawn(value: String)

const Edit = preload("res://animator/clip_edit.gd")
const Inline = preload("res://common/inline_field.gd")
const VIEW := Rect2(146,43,563,273)
const PAPER := Color("242424")
const HEADER := Color("2c2c2c")
const TILE := Color("323232")
const EDGE := Color("3a3a3a")
const ICE := Color("f2f2f2")
const ROSE := Color("d94343")
const GOLD := Color("a8a8a8")
const NAMES := {"dx":"X","dy":"Y","rot_deg":"Rotation","scale_x":"Scale X","scale_y":"Scale Y","alpha":"Opacity","visible":"Visible","eyes_frame":"Eyes","mouth_frame":"Mouth","hand_left_frame":"L. hand","hand_right_frame":"R. hand"}
const CURVE_NAMES := ["Step","Linear","Ease In","Ease Out","Ease In-Out"]
const X0 := 149.0
const X1 := 882.0
const TIME_BAR := Rect2(227,481,158,12)
@onready var ed = get_parent()
var hits := {}
var part_page := 0
var lane_page := 0
var markers := []
var library := false
var rows := []
var lib_page := 0
var selected := -1
var confirm_delete := false
var drag := ""
var start := Vector2.ZERO
var pivot := Vector2.ZERO
var initial := {}
var parent_axes := Transform2D.IDENTITY
var handed := 1.0
var inline_key := ""
var cursor:=Control.new()
var buttons:=[]
var hover:=""
var pressed:=""
var tracing:=false
var vertices:=PackedVector2Array()
var cut_base:=true
var time_box:=Rect2()
var time_start := 0.0
var time_span := 0.0 # Zero fits the entire clip, including subsequent duration edits.
var thumb_grab := 0.0


func _ready() -> void:
	set_notify_transform(true)
	cursor.mouse_filter=MOUSE_FILTER_IGNORE; add_child(cursor); cursor.draw.connect(draw_cursor)
	for color:Color in [TILE,Color("3d3d3d"),Color("474747")]:
		var box:=StyleBoxFlat.new(); box.bg_color=color; box.border_color=Color("454545"); box.set_border_width_all(1); box.set_corner_radius_all(2); buttons.append(box)
	mouse_exited.connect(func(): hover=""; pressed=""; queue_redraw())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready(): queue_redraw()


func draw_cursor() -> void:
	if not ed.operational or library: return
	var x:=time_x(ed.t)
	if x>=X0 and x<=X1:
		cursor.draw_line(Vector2(x,368),Vector2(x,472),ROSE,1); cursor.draw_colored_polygon(PackedVector2Array([Vector2(x-4,365),Vector2(x+4,365),Vector2(x,372)]),ROSE)
	label(time_box,"%.3f s"%ed.t,16,ICE,false,cursor)


func label(r: Rect2, text: String, px := 15, color := ICE, left := false, target:Control=null) -> void:
	if caption_drawn.has_connections(): caption_drawn.emit(text)
	if target==null: target=self
	var font: Font = get_theme_default_font()
	if ed.bundle and ed.bundle.fonts: font = ed.bundle.fonts.fonts.get("label",font)
	var width:=maxf(1,r.size.x-8)
	while px>11 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width: px-=1
	var y := (r.size.y-font.get_height(px))/2+font.get_ascent(px)
	# draw_string retains its glyph run; rasterize at the fitted plane's screen density.
	var xf := target.get_screen_transform()
	var density := maxf(xf.x.length(),xf.y.length())
	target.draw_string(font,r.position+Vector2(4,y),text,HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER,width,px,color,TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_KASHIDA,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density)


func plate(key: String, x: float, y: float, w: float, h: float, text: String, hot := false, accent := ICE) -> void:
	var r := Rect2(x,y,w,h); hits[key]=r
	draw_style_box(buttons[2 if hot or key==pressed else 1 if key==hover else 0],r)
	if key!=inline_key: label(r,text,15,accent if hot else ICE)


func channels() -> Array:
	var list := Edit.CHANNELS.slice(0,7)
	for c: String in Edit.CHANNELS.slice(7):
		if Edit.DISCRETE[c]==ed.part: list.append(c)
	return list


func follow_selection() -> void:
	var rows_now:=Edit.parts(ed.clip); part_page=0
	for j in rows_now.size():
		if rows_now[j][0]==ed.part: part_page=j/12; break
	lane_page=maxi(0,channels().find(ed.channel))/4


func _draw() -> void:
	hits.clear(); markers.clear()
	cursor.queue_redraw()
	if not ed.operational:
		draw_rect(Rect2(0,0,900,500),PAPER); label(Rect2(20,198,860,45),ed.status,22); plate("back",358,257,184,35,tr("Back to Home")); return
	for r: Rect2 in [Rect2(0,0,900,43),Rect2(0,43,146,273),Rect2(709,43,191,273),Rect2(0,316,900,184)]: draw_rect(r,PAPER)
	for r:Rect2 in [Rect2(0,0,900,43),Rect2(0,43,146,24),Rect2(0,316,900,34),Rect2(0,350,900,24)]: draw_rect(r,HEADER)
	for r:Rect2 in [Rect2(0,42,900,1),Rect2(145,43,1,273),Rect2(709,43,1,273),Rect2(0,316,900,1),Rect2(0,349,900,1)]: draw_rect(r,EDGE)
	plate("back",6,7,57,29,"‹ Studio"); plate("name",68,7,126,29,ed.clip.name+(" *" if ed.dirty else ""))
	plate("duration",199,7,113,29,tr("Duration")+": %s s"%ed.clip.duration_sec); plate("fps",317,7,59,29,"%d FPS"%ed.clip.fps_hint)
	plate("loop",381,7,54,29,tr("Loop"),ed.clip.loop); plate("pose",440,7,89,29,tr("Pose")+": "+(str(ed.clip.base_pose) if ed.clip.get("base_pose")!=null else tr("Inherit")),ed.clip.get("base_pose")!=null)
	plate("slot-",533,7,26,29,"‹"); label(Rect2(560,7,137,29),"%02d  %s"%[ed.slot+1,ed.fields.get("displayName","OC")]); plate("slot+",698,7,26,29,"›")
	plate("save",732,7,66,29,tr("Save")); plate("library",803,7,91,29,tr("Clip library"))
	var tree:=Edit.parts(ed.clip); var pages:=ceili(tree.size()/12.0); part_page=clampi(part_page,0,pages-1)
	plate("parts-",6,45,23,20,"‹"); label(Rect2(30,45,85,20),tr("Parts")+" %d/%d"%[part_page+1,pages]); plate("parts+",116,45,23,20,"›")
	for i in mini(12,tree.size()-part_page*12):
		var j:=part_page*12+i; var p: String=tree[j][0]; var r:=Rect2(6,67+i*20,134,19); hits["part:"+p]=r
		if p==ed.part: draw_rect(r,TILE)
		var d:int=tree[j][1]*5; label(Rect2(r.position+Vector2(d,0),r.size-Vector2(d,0)),tree[j][2],14,ICE if p==ed.part or ed.actor.anchors.has(p) else GOLD,true)
	for i in Edit.CHANNELS.size():
		var c: String=Edit.CHANNELS[i]; var p: String=ed.part if i<7 else Edit.DISCRETE[c]; var y:=46+i*19
		var r:=Rect2(714,y,94,18); hits["select:"+c]=r; label(r,tr(NAMES[c]),14,ICE if ed.channel==c and p==ed.part else Color.WHITE,true)
		var v: Variant=Edit.value(ed.clip if ed.draft.is_empty() else ed.draft,p,c,ed.t,ed.fields)
		var text:=str(v) if not v is float else String.num(v,2)
		if c=="visible": text=tr("On") if v else tr("Off")
		plate("value:"+c,810,y,82,18,text,ed.channel==c and p==ed.part)
	var region:=Edit.region(ed.clip,ed.part)
	var offset: Array=region.pivot if not region.is_empty() else Edit.track(ed.draft if not ed.draft.is_empty() else ed.clip,ed.part).get("pivot_offset",[0,0])
	plate("pivot:0",714,259,88,22,"Pivot X: "+String.num(offset[0],1)); plate("pivot:1",805,259,87,22,"Pivot Y: "+String.num(offset[1],1))
	plate("reset",714,285,83,25,tr("Reset part"));
	if ed.actor.anchors.has(ed.part) and region.is_empty(): plate("lasso",801,285,91,25,tr("Polygon cut"),tracing)
	if not region.is_empty(): plate("rename",801,285,91,25,tr("Rename")); plate("remove-region",447,48,73,21,tr("Delete")); plate("base",523,48,76,21,tr("Cut base"),region.cut_parent)
	if not ed.playing and not tracing: draw_gizmo()
	plate("bg",151,48,66,21,tr(["Grid","Neutral","Scene"][ed.actor.background])); plate("zoom-",221,48,22,21,"−"); plate("zoom+",246,48,22,21,"+")
	plate("onion",602,48,102,21,tr("Onion skin"),ed.onion)
	plate("export",268,48,84,21,tr("Export PNG"))
	var x:=6
	for row: Array in [["play",53,tr("Pause") if ed.playing else tr("Play")],["stop",42,"|◀"],["prev",34,"−1"],["next",34,"+1"],["rec",94,"●  AUTO-KEY"],["add",68,tr("+ Key")],["copy",51,tr("Copy")],["paste",51,tr("Paste")],["delete",53,tr("Delete")],["curve",102,tr(CURVE_NAMES[Edit.CURVES.find(display_curve())])],["undo",59,tr("Undo")],["redo",59,tr("Redo")]]:
		plate(row[0],x,321,row[1],27,row[2],(row[0]=="rec" and ed.rec) or (row[0]=="play" and ed.playing),ROSE if row[0]=="rec" else ICE); x+=row[1]+4
	time_box=Rect2(x,321,895-x,27)
	draw_timeline()
	label(Rect2(417,477,477,22),ed.status if not ed.status.is_empty() else (tr("Preview only · + Key to record") if not ed.draft.is_empty() else tr("Drag: move / ring: rotate / square: scale / middle: pan")),14,GOLD,true)
	if tracing: draw_lasso()
	if library: draw_library()


func display_curve() -> String:
	var keys: Array=Edit.track(ed.clip,ed.part).get(ed.channel,[]); var i:=Edit.index_at(keys,ed.t)
	return keys[i].curve if i>=0 else ("step" if ed.channel in Edit.DISCRETE else ed.curve)


func draw_gizmo() -> void:
	if not ed.actor.anchors.has(ed.part): return
	var p: Vector2=ed.actor.pivot(ed.part)
	if not VIEW.has_point(p): return
	# The clipped actor plane can put a joint close to the edge after pan or zoom.
	if not VIEW.grow(-32).has_point(p):
		draw_circle(p,4,ICE); return
	draw_arc(p,24,0,TAU,48,GOLD,1.5,true); draw_line(p,p+Vector2(32,0),GOLD,2); draw_line(p,p-Vector2(0,32),ICE,2)
	draw_circle(p,5,ICE); draw_circle(p+Vector2(32,0),3,GOLD); draw_circle(p-Vector2(0,32),3,ICE)
	draw_rect(Rect2(p+Vector2(16,16),Vector2(8,8)),ICE)


func span() -> float:
	return minf(time_span,ed.clip.duration_sec) if time_span>0 else float(ed.clip.duration_sec)


func time_x(seconds: float) -> float:
	return lerpf(X0,X1,(seconds-time_start)/span())


func set_start(seconds: float) -> void:
	var next := clampf(seconds,0,maxf(0,ed.clip.duration_sec-span()))
	if next!=time_start: time_start=next; queue_redraw()


func reveal(seconds: float) -> void:
	if seconds<time_start: set_start(seconds-span())
	elif seconds>time_start+span(): set_start(seconds)


func zoom_time(scale_by: float, anchor: float) -> void:
	var old:=span(); var u:=clampf((anchor-time_start)/old,0,1)
	time_span=clampf(old*scale_by,minf(0.1,ed.clip.duration_sec),ed.clip.duration_sec)
	if time_span>=ed.clip.duration_sec: time_span=0.0
	set_start(time_start+u*(old-span())); queue_redraw()


func time_thumb() -> Rect2:
	var width:=maxf(12,TIME_BAR.size.x*span()/ed.clip.duration_sec)
	var travel:float=ed.clip.duration_sec-span()
	var offset:float=(TIME_BAR.size.x-width)*time_start/travel if travel>0 else 0.0
	return Rect2(TIME_BAR.position+Vector2(offset,0),Vector2(width,TIME_BAR.size.y))


func drag_time_bar(x: float) -> void:
	var travel:=TIME_BAR.size.x-time_thumb().size.x
	if travel>0: set_start((x-thumb_grab-TIME_BAR.position.x)/travel*(ed.clip.duration_sec-span()))


func draw_timeline() -> void:
	var lanes:=channels(); var pages:=ceili(lanes.size()/4.0); lane_page=clampi(lane_page,0,pages-1)
	plate("lanes-",6,352,22,22,"‹"); label(Rect2(28,352,85,22),tr("Tracks")+" %d/%d"%[lane_page+1,pages]); plate("lanes+",114,352,22,22,"›")
	label(Rect2(4,475,76,23),tr("Timeline"),14,GOLD,true)
	plate("time-",81,476,24,22,"−"); plate("time+",108,476,24,22,"+"); plate("time-fit",136,476,61,22,tr("Fit")); plate("time-left",201,476,22,22,"‹"); plate("time-right",389,476,22,22,"›")
	draw_rect(TIME_BAR,TILE); draw_rect(time_thumb(),GOLD)
	var window:=span(); var end:=time_start+window; var step:=pow(10.0,floorf(log(window)/log(10.0)))
	if window/step<2: step/=5.0
	elif window/step<4: step/=2.0
	for i in range(ceili(time_start/step),ceili(end/step)):
		var x:=time_x(i*step); draw_line(Vector2(x,371),Vector2(x,472),EDGE)
		if x<X1-100: label(Rect2(x-4,349,72,21),String.num(i*step,3)+"s",13,Color.WHITE,true)
	label(Rect2(X1-63,349,69,21),String.num(end,3)+"s",13,GOLD)
	var track:=Edit.track(ed.clip,ed.part)
	for j in mini(4,lanes.size()-lane_page*4):
		var c:String=lanes[lane_page*4+j]; var y:=380+j*24; var selected_lane:bool=c==ed.channel
		draw_rect(Rect2(4,y-5,889,22),TILE if selected_lane else PAPER); label(Rect2(8,y-5,129,22),tr(NAMES[c]),14,ICE if selected_lane else GOLD,true); hits["lane:"+c]=Rect2(4,y-5,136,22)
		for k:Dictionary in track.get(c,[]):
			if k.t<time_start or k.t>end: continue
			var x:=time_x(k.t); var p:=Vector2(x,y+5); markers.append([p,c,k.t]); var color:=GOLD if selected_lane and absf(k.t-ed.t)<0.0000001 else ICE
			draw_colored_polygon(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,0),p+Vector2(0,5),p+Vector2(-5,0)]),color)
			if x<X1-70: label(Rect2(x+6,y-5,65,20),tr(CURVE_NAMES[Edit.CURVES.find(k.curve)]),11,GOLD,true)


func refresh_library() -> void:
	var r:Dictionary=ed.files.library(ed.session)
	if r.has("error"): ed.notice(ed.PlayerMessage.problem(r.error,"Could not load this clip.")); return
	rows=r.rows; selected=-1; confirm_delete=false; lib_page=clampi(lib_page,0,maxi(0,(rows.size()-1)/8)); library=true; ed.play(false); queue_redraw()


func draw_library() -> void:
	hits.clear(); markers.clear(); draw_rect(Rect2(0,0,900,500),Color(0.08,0.08,0.08,0.86)); draw_rect(Rect2(167,50,566,398),PAPER); draw_rect(Rect2(167,50,566,50),HEADER); draw_rect(Rect2(167,50,566,398),EDGE,false,1)
	label(Rect2(189,58,400,40),tr("Clip library"),25,ICE,true); plate("dismiss",680,62,36,26,"×")
	for i in mini(8,rows.size()-lib_page*8):
		var j:=lib_page*8+i; var row:Dictionary=rows[j]; plate("row:"+str(j),188,102+i*30,524,27,tr("Unavailable clip") if row.error else str(row.name),selected==j,ICE)
	plate("lib-",188,347,29,22,"‹"); label(Rect2(218,347,58,22),str(lib_page+1)); plate("lib+",276,347,29,22,"›")
	label(Rect2(310,347,400,22),ed.PlayerMessage.problem(rows[selected].error,"Could not load this clip.") if selected>=0 and rows[selected].error else ed.status,13,GOLD)
	if confirm_delete:
		label(Rect2(185,383,240,37),tr("Delete selected clip?"),18,ICE); plate("confirm",431,383,132,33,tr("Delete"),true,ICE); plate("cancel",573,383,138,33,tr("Cancel"))
	else:
		for i in 4: plate(["new","load","duplicate","remove"][i],188+i*132,383,126,33,tr(["New clip","Load clip","Duplicate","Delete"][i]))


func command(key: String) -> void:
	var arg:=key.get_slice(":",1); var op:=key.get_slice(":",0)
	match op:
		"lasso":
			ed.play(false); tracing=true; vertices.clear(); cut_base=true
		"abort-cut": tracing=false; vertices.clear()
		"finish-cut": finish_cut()
		"base":
			if tracing: cut_base=not cut_base
			else:
				var doc:Dictionary=ed.clip.duplicate(true); var r:=Edit.region(doc,ed.part); r.cut_parent=not r.cut_parent; ed.changed(doc)
		"rename": edit_field(key,Edit.region(ed.clip,ed.part).name)
		"remove-region":
			var doc:Dictionary=ed.clip.duplicate(true); var r:=Edit.region(doc,ed.part); var parent:String=r.parent_part
			doc.custom_regions.erase(r); doc.tracks.erase(Edit.track(doc,ed.part)); if ed.changed(doc): ed.select(parent)
		"back": ed.close_editor(); return
		"part": ed.select(arg)
		"select","value","lane":
			ed.select(Edit.DISCRETE.get(arg,ed.part) if arg.ends_with("_frame") else ed.part,arg)
			if op=="value":
				if arg=="visible": ed.set_values({arg:not ed.current(arg)})
				else: edit_field(key,str(ed.current(arg)))
		"name","duration","pivot":
			var v:Variant=ed.clip.name if op=="name" else ed.clip.duration_sec
			if op=="pivot": v=Edit.region(ed.clip,ed.part).get("pivot",Edit.track(ed.clip,ed.part).get("pivot_offset",[0,0]))[int(arg)]
			edit_field(key,str(v))
		"fps","loop","pose":
			var doc:Dictionary=ed.clip.duplicate(true)
			if op=="fps": doc.fps_hint=[24,30,60][([24,30,60].find(int(doc.fps_hint))+1)%3]
			elif op=="loop": doc.loop=not doc.loop
			else: doc.base_pose=null if doc.get("base_pose")!=null else int(ed.fields.poseId)
			ed.play(false); ed.changed(doc)
		"slot-","slot+": ed.seek(ed.t); ed.slot=posmod(ed.slot+(1 if op=="slot+" else -1),10); ed.refresh_slot()
		"bg": ed.actor.background=(ed.actor.background+1)%(3 if ed.actor.has_scenery else 2); ed.actor.scenery.visible=ed.actor.background==2; ed.actor.queue_redraw()
		"zoom-","zoom+": ed.actor.magnify(1.2 if op=="zoom+" else 1/1.2,VIEW.size/2)
		"time-","time+": zoom_time(0.5 if op=="time+" else 2.0,ed.t if ed.t>=time_start and ed.t<=time_start+span() else time_start+span()/2)
		"time-fit": time_span=0; set_start(0)
		"time-left","time-right": set_start(time_start+span()*(0.5 if op=="time-right" else -0.5))
		"onion": ed.onion=not ed.onion; ed.show_pose()
		"rec": ed.rec=not ed.rec
		"play": ed.play(not ed.playing)
		"stop": ed.seek(0)
		"prev","next": ed.seek(ed.t+(1.0 if op=="next" else -1.0)/ed.clip.fps_hint)
		"parts-","parts+": part_page=posmod(part_page+(1 if op=="parts+" else -1),ceili(Edit.parts(ed.clip).size()/12.0))
		"lanes-","lanes+": lane_page=posmod(lane_page+(1 if op=="lanes+" else -1),ceili(channels().size()/4.0))
		"add","copy","delete","paste": ed.key_action(op)
		"curve":
			if ed.channel not in Edit.DISCRETE: ed.curve=Edit.CURVES[(Edit.CURVES.find(display_curve())+1)%5]; ed.key_action("curve")
		"undo","redo": ed.history(op=="undo")
		"reset":
			var doc:Dictionary=ed.clip.duplicate(true); doc.tracks.erase(Edit.track(doc,ed.part)); ed.play(false); ed.changed(doc)
		"save": ed.save_now()
		"export": ed.open_export()
		"library": refresh_library()
		"dismiss": library=false
		"row": selected=int(arg); confirm_delete=false
		"lib-","lib+": lib_page=clampi(lib_page+(1 if op=="lib+" else -1),0,maxi(0,(rows.size()-1)/8)); selected=-1; confirm_delete=false
		"new":
			if ed.flush(): ed.open_document(Edit.fresh(tr("Untitled clip")),""); library=false
		"duplicate":
			if ed.duplicate_clip(): library=false
		"load":
			if selected>=0 and ed.flush():
				var r:Dictionary=ed.files.read_clip(ed.session,rows[selected].id)
				if r.has("error"): ed.notice(ed.PlayerMessage.problem(r.error,"Could not load this clip."))
				else: ed.open_document(r.clip,r.revision); library=false
		"remove": confirm_delete=selected>=0 and rows[selected].error.is_empty()
		"cancel": confirm_delete=false
		"confirm":
			if confirm_delete and selected>=0:
				var row:Dictionary=rows[selected]; var issue:String=ed.files.remove_clip(ed.session,row.id,row.revision)
				if not issue.is_empty(): ed.notice(ed.PlayerMessage.problem(issue,"Could not save changes."))
				else:
					if row.id==ed.clip.id: ed.open_document(Edit.fresh(tr("Untitled clip")),"")
					refresh_library()
	queue_redraw()


func edit_field(key: String, value: String) -> void:
	ed.play(false); inline_key=key
	var field:=Inline.begin(self,hits[key],value,false,15,submit.bind(key)); field.input.add_theme_color_override("selection_color",Color("555555")); field.input.add_theme_constant_override("outline_size",0); queue_redraw()


func submit(accepted: bool, text: String, key: String) -> bool:
	var ok:=true
	if accepted:
		var doc:Dictionary=ed.clip.duplicate(true); var c:=key.get_slice(":",1)
		if key=="name": doc.name=text; ok=ed.changed(doc)
		elif key=="rename": Edit.region(doc,ed.part).name=text; ok=ed.changed(doc)
		elif not text.is_valid_float() or not is_finite(text.to_float()): ok=ed.notice(tr("Enter a finite number."))
		elif key=="duration": ok=ed.set_duration(text.to_float())
		elif key.begins_with("pivot:"):
			var r:=Edit.region(doc,ed.part)
			if not r.is_empty():
				r.pivot[int(c)]=text.to_float(); ok=ed.changed(doc)
				if ok: inline_key=""; queue_redraw()
				return ok
			var row:=Edit.track(doc,ed.part)
			if row.is_empty(): Edit.put(doc,ed.part,"dx",ed.t,0,"linear"); row=Edit.track(doc,ed.part)
			var offset:Array=row.get_or_add("pivot_offset",[0,0]); offset[int(c)]=text.to_float(); ok=ed.changed(doc)
		else: ok=ed.set_values({c:text.to_float()})
	if ok: inline_key=""; queue_redraw()
	return ok


func scrub(x: float) -> void:
	ed.seek(time_start+clampf(inverse_lerp(X0,X1,x),0,1)*span())


func part_transform() -> Transform2D:
	return ed.actor.get_transform()*ed.actor.camera.transform*ed.actor.anchors[ed.part].local_to_plane


func draw_lasso() -> void:
	hits.clear(); markers.clear()
	plate("base",154,286,106,25,tr("Cut base") if cut_base else tr("Keep base"),cut_base)
	plate("abort-cut",518,286,85,25,tr("Cancel")); plate("finish-cut",607,286,96,25,tr("Finish cut"),vertices.size()>=3)
	if ed.actor.anchors.has(ed.part):
		var points:=part_transform()*vertices
		if points.size()>1: draw_polyline(points,ICE,1.5,true)
		for p in points: draw_circle(p,3,ICE)
		if points.size()>0: draw_arc(points[0],6,0,TAU,24,ICE,1,true)


func finish_cut() -> void:
	if vertices.size()<3: ed.notice(tr("Place at least three points.")); return
	var polygon:=[]; var center:=Vector2.ZERO
	for p in vertices: polygon.append([p.x,p.y]); center+=p
	center/=vertices.size()
	var doc:Dictionary=ed.clip.duplicate(true); var id:="region-"+Crypto.new().generate_random_bytes(8).hex_encode()
	doc.get_or_add("custom_regions",[]).append({"region_id":id,"name":tr("Cutout"),"parent_part":ed.part,"pivot":[center.x,center.y],"polygon":polygon,"cut_parent":cut_base})
	if ed.changed(doc): tracing=false; vertices.clear(); ed.select(id)


func add_vertex(p:Vector2) -> void:
	var xf:=part_transform()
	if is_zero_approx(xf.determinant()): ed.notice(tr("Parent scale is zero.")); return
	if vertices.size()>=3 and (xf*vertices[0]).distance_to(p)<7: finish_cut(); return
	if vertices.size()>=128: ed.notice(tr("Polygon limit: 128 points.")); return
	vertices.append(xf.affine_inverse()*p); queue_redraw()


func begin_gizmo(p: Vector2) -> void:
	if not ed.actor.anchors.has(ed.part): return
	pivot=ed.actor.pivot(ed.part); var v:=p-pivot
	if not VIEW.has_point(pivot): return
	if v.length()<8: drag="move"
	elif v.distance_to(Vector2(20,20))<7: drag="scale"
	elif absf(v.y)<5 and v.x>0 and v.x<38: drag="x"
	elif absf(v.x)<5 and v.y<0 and v.y> -38: drag="y"
	elif absf(v.length()-24)<5: drag="rotate"
	else: return
	ed.play(false); start=p; initial={}
	for c:String in ["dx","dy","rot_deg","scale_x","scale_y"]: initial[c]=ed.current(c)
	ed.before_drag=ed.clip
	if drag=="scale": ed.channel="scale_x"; follow_selection(); return
	# Measure the parent basis and registration handedness in the active rig, including mirrors.
	var doc:Dictionary=(ed.clip if ed.draft.is_empty() else ed.draft).duplicate(true)
	var axes:=[]; var a0:Array=ed.actor.anchors[ed.part].pivot; var origin:=Vector2(a0[0],a0[1])
	var offset:Array=Edit.track(doc,ed.part).get("pivot_offset",[0,0])
	for i in (4 if drag=="rotate" else 2):
		var probe:=doc.duplicate(true); var c:String=["dx","dy","dx","dy"][i]
		var step:float=-1.0 if (initial[c] if i<2 else offset[i-2])>=4095 else 1.0
		Edit.put(probe,ed.part,c,ed.t,initial[c]+(step if i<2 else 0.0),ed.curve)
		if i>=2:
			var row:=Edit.track(probe,ed.part); row.pivot_offset=offset.duplicate(); row.pivot_offset[i-2]+=step
		var r:Dictionary=ed.session.load_animation_json(JSON.stringify(probe,"",true,true))
		if r.ok: r=ed.session.get_anim_part_anchors(ed.slot,ed.t)
		if not r.ok or not r.anchors.has(ed.part): ed.notice(ed.PlayerMessage.problem(str(r.get("error","")),"Part is not visible.")); break
		var a:Array=r.anchors[ed.part].pivot; axes.append((Vector2(a[0],a[1])-origin)/step)
	if not ed.install(doc) or axes.size()!=(4 if drag=="rotate" else 2): drag=""; ed.end_drag(); return
	parent_axes=Transform2D(axes[0],axes[1],Vector2.ZERO)
	if absf(parent_axes.determinant())<0.00001: drag=""; ed.end_drag(); ed.notice(tr("Parent scale is zero.")); return
	if drag=="rotate": handed=signf(axes[2].cross(axes[3])*parent_axes.determinant())
	ed.channel={"rotate":"rot_deg","scale":"scale_x","y":"dy"}.get(drag,"dx"); follow_selection()


func motion(p: Vector2) -> void:
	var delta:=p-start
	match drag:
		"scrub": scrub(p.x)
		"time-bar": drag_time_bar(p.x)
		"pan": ed.actor.pan=initial.pan+delta; ed.actor.place_camera()
		"move","x","y":
			if drag=="x": delta.y=0
			if drag=="y": delta.x=0
			delta=parent_axes.affine_inverse()*(delta/ed.actor.camera.scale); ed.set_values({"dx":initial.dx+delta.x,"dy":initial.dy+delta.y})
		"scale": ed.set_values({"scale_x":initial.scale_x+delta.x/40,"scale_y":initial.scale_y+delta.y/40})
		"rotate":
			var inverse:=parent_axes.affine_inverse(); var angle:=rad_to_deg((inverse*(start-pivot)).angle_to(inverse*(p-pivot)))
			ed.set_values({"rot_deg":initial.rot_deg+angle*handed})
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not drag.is_empty(): motion(event.position); accept_event(); return
	if event is InputEventMouseMotion:
		var key_now:=""
		for key:String in hits:
			if hits[key].has_point(event.position): key_now=key; break
		if hover!=key_now: hover=key_now; queue_redraw()
		return
	if not event is InputEventMouseButton: return
	var p:Vector2=event.position
	if not event.pressed:
		if not pressed.is_empty(): pressed=""; queue_redraw()
		if not drag.is_empty(): drag=""; ed.end_drag(); accept_event()
		return
	if event.button_index==MOUSE_BUTTON_LEFT:
		for key:String in hits:
			if hits[key].has_point(p): pressed=key; accept_event(); command(key); return
	if tracing:
		if event.button_index==MOUSE_BUTTON_LEFT and VIEW.has_point(p): add_vertex(p)
		accept_event(); return
	if library or not ed.operational: return
	if TIME_BAR.grow(4).has_point(p) and event.button_index==MOUSE_BUTTON_LEFT:
		var thumb:=time_thumb(); thumb_grab=p.x-thumb.position.x if thumb.has_point(Vector2(p.x,thumb.get_center().y)) else thumb.size.x/2
		drag="time-bar"; drag_time_bar(p.x)
	elif VIEW.has_point(p):
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN: ed.actor.magnify(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.15,p-VIEW.position)
			MOUSE_BUTTON_MIDDLE: drag="pan"; start=p; initial={"pan":ed.actor.pan}
			MOUSE_BUTTON_LEFT:
				ed.play(false)
				begin_gizmo(p)
				if drag.is_empty():
					var picked:String=ed.actor.pick(p)
					if not picked.is_empty(): ed.select(picked)
	elif Rect2(X0-6,349,X1-X0+12,127).has_point(p):
		if event.button_index==MOUSE_BUTTON_LEFT:
			for marker:Array in markers:
				if p.distance_to(marker[0])<8: ed.select(ed.part,marker[1]); ed.seek(marker[2]); accept_event(); return
			drag="scrub"; scrub(p.x)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
			var left:bool=event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT]
			if event.ctrl_pressed: zoom_time(0.5 if left else 2.0,time_start+inverse_lerp(X0,X1,p.x)*span())
			else: set_start(time_start+span()*(-0.2 if left else 0.2))
	queue_redraw(); accept_event()
