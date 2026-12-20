extends Control

signal caption_drawn(value: String)

const Bundle = preload("res://common/bundle.gd")
const Clips = preload("res://common/ui_clips.gd")
const Inline = preload("res://common/inline_field.gd")
const SafeArea = preload("res://common/safe_area.gd")
const Counters = preload("res://customizer/panel_counters.gd")
const Registration = preload("res://studio/registration.gd")
const Border = preload("res://studio/stage_layer.gd")
const ObjectGrid = preload("res://customizer/object_grid.gd")
const AREA := Rect2(0,0,900,500)
const NOTICE_BACK := Rect2(350,254,200,46)
const STAGE_INPUT := {"scene_tools":"studioleftbts","actor_tools":"rightsidebts","actor_slots":"rightcharbar"}
const PORTRAIT := preload("res://customizer/editor_plane.gd").CHANNELS

var clips := Clips.new()
var hosts := {}
var hits := {}
var blockers := []
var screen
var status := ""
var boxes := {}
var origins := {}
var border: Border
var animator_tab := Control.new()


func _ready() -> void:
	screen = get_parent()
	for row: Array in Registration.STAGE.values():
		var role := str(row[2]).get_slice(".",1)
		if role != "restore_ui" and (not str(row[2]).begins_with("studio.") or role == "narrator_display"): continue
		var host := Control.new()
		host.mouse_filter = MOUSE_FILTER_IGNORE
		host.name = role
		origins[role] = row[3].origin
		host.position = origins[role]
		add_child(host)
		hosts[role] = host
		host.hide()
	animator_tab.size=AREA.size
	animator_tab.mouse_filter=MOUSE_FILTER_IGNORE; add_child(animator_tab); animator_tab.hide()
	animator_tab.draw.connect(draw_animator_tab)


func plate(key: String, rect: Rect2, text: String, active := false) -> void:
	var font: Font = get_theme_default_font()
	if screen.bundle.fonts: font=screen.bundle.fonts.fonts.get("label",font)
	animator_tab.draw_rect(rect,Color("335b79") if active else Color("303b60")); animator_tab.draw_rect(rect,Color("70e2ef"),false,1)
	hits[key]=rect
	var field := get_node_or_null("InlineField") as Inline
	if field != null and not field.finished and field.get_meta(&"plate","") == key: return
	if caption_drawn.has_connections(): caption_drawn.emit(text)
	animator_tab.draw_string(font,rect.position+Vector2(3,rect.size.y/2+5),text,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x-6,15)


func edit_offset(value: String, callback: Callable) -> void:
	var key := "clip:offset"
	var field := Inline.begin(self,hits[key],value,false,15,callback)
	field.set_meta(&"plate",key)
	field.tree_exiting.connect(animator_tab.queue_redraw); animator_tab.queue_redraw()


func draw_animator_tab() -> void:
	if not screen.operational or not screen.preferences.animator_enabled: return
	if screen.panel=="animation":
		var e: Dictionary = screen.selection()
		var box := Rect2(238,45,424,372)
		animator_tab.draw_rect(box,Color("1c2540")); animator_tab.draw_rect(box,Color("70e2ef"),false,2)
		plate("clip:close",Rect2(250,55,400,28),"OC %02d   ·   %s    ×"%[screen.slot,tr("Assign clip")])
		plate("clip:static",Rect2(250,89,400,27),tr("None / Static pose"),e.animation_id=="")
		for i in mini(5,screen.clip_rows.size()-(screen.page-1)*5):
			var row: Dictionary = screen.clip_rows[(screen.page-1)*5+i]
			plate("clip:id="+row.id,Rect2(250,120+30*i,400,27),tr("Unavailable clip") if row.error else row.name,e.animation_id==row.id)
			if row.error: hits.erase("clip:id="+row.id)
		plate("clip:prev",Rect2(250,273,193,25),"‹   %d"%screen.page); plate("clip:next",Rect2(457,273,193,25),"%d   ›"%maxi(1,ceili(screen.clip_rows.size()/5.0)))
		plate("clip:loop",Rect2(250,306,193,29),tr("Loop")+": "+tr({"inherit":"Inherit","on":"On","off":"Off"}[e.loop_mode]))
		plate("clip:speed",Rect2(457,306,193,29),tr("Speed")+": %s×"%e.speed)
		plate("clip:offset",Rect2(250,341,400,28),tr("Start offset")+": %s s"%e.offset_sec)
		var error: String = screen.stage.rows[screen.slot-1].actor.clip_error
		var caption := tr("Clip unavailable; static pose.") if not error.is_empty() else ""
		if error.is_empty():
			for row: Dictionary in screen.clip_rows:
				if row.id == e.animation_id and row.error.is_empty(): caption = row.name; break
		if caption_drawn.has_connections(): caption_drawn.emit(caption)
		animator_tab.draw_string(get_theme_default_font(),Vector2(250,395),caption,HORIZONTAL_ALIGNMENT_CENTER,400,14)
		return
	var tabs := [["clip:play",66,tr("Pause") if screen.scene_playing else tr("Play"),screen.scene_playing],
		["clip:stop",62,tr("Stop"),false],["clip:audio",78,tr("Sync BGM"),screen.state.transport.sync_audio],
		["animator",120,tr("OC Animator"),false],["clip:export",89,tr("Export PNG"),false]]
	if screen.kind=="actor" and screen.slot: tabs.append(["clip:assign",116,tr("Assign clip"),false])
	var width := 3*(tabs.size()-1)
	for tab: Array in tabs: width += int(tab[1])
	var x := floorf((AREA.size.x-width)/2)
	for tab: Array in tabs:
		plate(tab[0],Rect2(x,6,tab[1],26),tab[2],tab[3]); x += int(tab[1])+3


func notice(message: String) -> void:
	status = message
	hits.clear(); boxes.clear(); blockers.clear()
	hits["back"] = NOTICE_BACK
	queue_redraw()


func invalidate_text() -> void:
	clips.requests.clear()
	for view: Clips.DrawView in clips.views.values(): view.clear_batch()


func _draw() -> void:
	if status.is_empty(): return
	draw_rect(AREA,Color("191c30"))
	var font: Font = ThemeDB.fallback_font
	draw_string(font,Vector2(30,226),status,HORIZONTAL_ALIGNMENT_CENTER,840,18)
	draw_rect(NOTICE_BACK,Color("303b60")); draw_rect(NOTICE_BACK,Color("70e2ef"),false,1)
	draw_string(font,Vector2(NOTICE_BACK.position.x,284),tr("Back to Home"),HORIZONTAL_ALIGNMENT_CENTER,NOTICE_BACK.size.x,19)


func refresh() -> String:
	clips.bind(screen.bundle)
	if SafeArea.IOS.enabled:
		if has_node("Restore"): $Restore.hide()
		if has_node("Recovery"): $Recovery.hide()
	hits.clear(); boxes.clear(); blockers.clear()
	animator_tab.visible = screen.preferences.animator_enabled and not screen.clean and not is_instance_valid(screen.picker) and screen.panel in ["","animation"]
	if animator_tab.visible: animator_tab.queue_redraw()
	for host: Control in hosts.values(): host.hide()
	var roles := [] if screen.clean else ["scene_tools","actor_slots"]
	if not screen.clean:
		if screen.kind == "actor" and screen.slot > 0: roles.insert(1,"actor_tools")
		if screen.move_open and screen.panel in ["pose","face"]: roles.append("move")
		if screen.panel not in ["","animation"]: roles.append(screen.panel)
		roles.append("stage_border")
	# A closed panel has no sampled pixels. In particular, do not retain the
	# fifteen memory masks and resize all of them on a fullscreen transition.
	for role: String in hosts:
		var host: Control = hosts[role]
		if role not in roles and clips.views.has(host):
			clips.views[host].free(); clips.views.erase(host); clips.requests.erase(host)
	if screen.clean:
		if SafeArea.IOS.enabled:
			if not has_node("Restore"):
				SafeArea.action(self, "Show interface", screen.activate.bind("restore_ui"), Rect2(12,12,190,42)).name = "Restore"
			$Restore.show()
			return ""
		var restore: Dictionary = screen.bundle.ui_tree("restore_ui")
		if restore.is_empty(): return tr("Studio needs the restore-view clip.")
		for p: Dictionary in Bundle.placements(restore,restore.root,2):
			var rect: Rect2 = screen.bundle.hit_rect(restore,p)
			rect.position += origins.restore_ui
			hits["restore_ui"] = rect.intersection(AREA)
		return "" if hits.has("restore_ui") else tr("Studio needs the restore-view clip.")
	var entity: Dictionary = screen.selection()
	for role: String in roles:
		var tree: Dictionary = screen.bundle.studio_tree(role)
		if tree.is_empty(): return "studio." + role
		var frame := 1 if role in ["scene_tools","actor_slots","actor_tools","stage_border"] else 2
		var host: Control = hosts[role]
		host.position = origins[role]
		if role == "stage_border":
			if border == null:
				border = Border.new(); border.cache_runs = false; host.add_child(border)
				var issue := border.paint(clips.compose("studio",tree,frame,[]))
				if not issue.is_empty(): return issue
			host.show(); continue
		if role in ["pets","objects"] and not entity.is_empty() and entity.x >= 600:
			frame = 3
			# Frame 3 exchanges the menu columns; put its grid on the free side.
			var close := Clips.resolve_address(tree,frame,"closebt",[])
			var right := Clips.resolve_address(tree,2,"closebt",[])
			if not right.is_empty() and not close.is_empty(): host.position.x = 900 - (origins[role].x + right.xf.origin.x) - close.xf.origin.x
		elif role in ["face","pose"] and not entity.is_empty() and entity.x >= 450:
			var bounds := panel_bounds(tree,frame)
			if bounds.has_area(): host.position.x = 900-host.position.x-2*bounds.get_center().x
		var frames := {}; var values := {}; var styles := {}
		prepare(role,frames,values,styles,entity)
		var overrides := []
		for path: String in frames:
			var at := Clips.resolve_address(tree,frame,path,overrides)
			if not at.is_empty() and tree.frames.has(at.id): overrides.append({"path":at.path,"frame":clampi(frames[path],1,tree.frames[at.id])})
		var decorate := Callable(); var records := []
		if role == "objects":
			for i in range(1,11): records.append(screen.state.get_record("object",(screen.page-1)*10+i))
			decorate = ObjectGrid.tiles.bind(tree,frame,"objectx",records,clips,"studio",screen.bundle.studio_tree("object_entity"))
		elif role == "pets":
			for i in range(1,11):
				var row: Dictionary = screen.state.get_record("pet",(screen.page-1)*10+i)
				if not Bundle.mod_entry(-1,row.modelo).is_empty():
					records.append({"path":"petx%d.petx"%i,"field":-1,"model":row.modelo,"ink":ObjectGrid.ModArt.entity_ink(row)})
			if not records.is_empty(): decorate = ObjectGrid.ModArt.replace.bind(screen.bundle,"studio",tree,frame,overrides,records)
		if not clips.screen_layer(host,role,frame,overrides,values,"studio",0,styles,decorate,records): return str(clips.issues.get(role,role))
		var field := get_node_or_null("InlineField") as Inline
		if field != null and not field.finished and field.get_meta(&"role", "") == role:
			field.bind_backing(Inline.presented(clips.views[host],field.get_meta(&"placement")))
		host.show()
		if role == screen.panel or role == "move": blockers.append([role,host.get_transform()*panel_bounds(tree,frame)])
		if role != "stage_border": receivers(role,tree,frame,overrides,host.position)
	if SafeArea.IOS.enabled: ensure_exit()
	return ""


func ensure_exit() -> void:
	var fallback := get_node_or_null("Recovery") as Button
	if fallback: fallback.hide()
	var role: String = screen.panel
	if role == "animation" or is_instance_valid(screen.picker): return
	if role.is_empty():
		if hits.has("scene_tools:homebt"): return
	else:
		for key: String in hits:
			if key.begins_with(role + ":") and key.ends_with("bt") and ("closebt" in key or "donebt" in key): return
	if not fallback:
		fallback = SafeArea.action(self, "Close", recover, Rect2(12,42,170,42))
		fallback.name = "Recovery"
	fallback.text = "Back to Home" if role.is_empty() else "Close"
	fallback.show()


func recover() -> void:
	screen.activate("scene_tools:homebt" if screen.panel.is_empty() else screen.panel + ":closebt")


func panel_bounds(tree: Dictionary, frame: int) -> Rect2:
	var placements := Bundle.placements(tree,tree.root,frame)
	return screen.bundle.hit_rect(tree,placements[0],1,[],"studio") if not placements.is_empty() else Rect2()


func portrait(path: String, fields: Dictionary, frames: Dictionary, styles: Dictionary) -> void:
	frames[path] = fields.iconId
	frames[path+".c3"] = fields.hairHighlightFrame
	for channel: String in PORTRAIT: styles[path+"."+channel] = {"rgb":Color(str(fields[PORTRAIT[channel]]).trim_prefix("0x"))}


func prepare(role: String, frames: Dictionary, values: Dictionary, styles: Dictionary, e: Dictionary) -> void:
	var state = screen.state
	var slot: int = screen.slot
	var fields: Dictionary = screen.fields() if screen.kind == "actor" and slot > 0 else {}
	match role:
		"actor_slots", "narrator":
			for n in range(1,11):
				var data: Dictionary = screen.session.get_all_fields(n-1).fields
				var path := "charslot%d" % n
				var head := path+".char" if role == "actor_slots" else "char%d"%n
				portrait(head,data,frames,styles)
				if role == "actor_slots":
					values[path+".namex"] = data.displayName
					frames[path+".lightx"] = 2 if state.get_entity("actor",n).on else 1
			if role == "actor_slots": frames.selectx = slot if screen.kind == "actor" and slot else 11
			else:
				var v: Dictionary = state.narrator
				frames.merge({"starttype":2 if screen.subpanel else 1,"displayx":v.mode,"positionx":v.position,"copystylebt":2 if screen.copy_style else 1,"selectx":screen.voice})
				values.merge({"chatx.namex.namex.namex":v.name,"chatx.chatx.chatx":v.message,"starttype.typex":v[screen.typing_key],"namefontxx":str(v.name_font),"chatfontxx":str(v.message_font),"chatsizexx":str(v.size)})
		"actor_tools", "move":
			values.scalex = str(e.step); values.rotatex = "%d°"%int(e.rotation)
		"pets", "objects":
			var pet := role == "pets"
			var k := "pet" if pet else "object"
			var selected := slot if screen.kind == k else 0
			for i in range(1,11):
				var n: int = (screen.page-1)*10+i
				var path := "%sx%d"%[k,i]
				if pet: frames[path+".petx"] = state.get_record(k,n).modelo
				frames[path+".lightx"] = 2 if state.get_entity(k,n).on else 1
			frames.selectx = (selected-1)%10+1 if selected > 0 and ceili(selected/10.0) == screen.page else 21
			styles.disablex = {"visible":selected == 0}
			values.pagex = "%d / %d" % [screen.page,2 if pet else 3]
			if selected:
				values.scalex = str(e.step); values.rotatex = "%d°"%int(e.rotation)
				if not pet: values.ypos = str(state.get_record(k,selected)["desplazamiento Y"])
				else:
					frames.chatgo = 2 if screen.subpanel else 1
					values["chatgo.typex"] = state.get_record(k,selected).get("mensaje","")
		"scene_slots":
			frames.pageshow = 1 if screen.saving else 2
			styles.copycodebt = {"visible":screen.last_memory != 0}
			for n in range(1,16):
				var id: int = state.memory_background(n)
				frames["savex%d.bgx"%n] = maxi(1,id)
				frames["savex%d.bgx2"%n] = clampi(id,1,30)
		"chat":
			values.merge({"typex":e.chat,"namefontxx":str(fields.nameFontId),"chatfontxx":str(fields.chatFontId),"chatstylexx":str(fields.chatStyleId),"emotexx":str(fields.emoteId),"bubbletypexx":str(fields.bubbleId)})
			frames.emote = fields.emoteId
			for i in range(1,11): styles["hider%d"%i] = {"visible":not state.get_entity("actor",i).on}
			styles.closekeyboardbt = {"visible":false}
			for p: String in {"namecol":"nameRgb","chatcol":"chatRgb","bubblecol":"bubbleRgb","bubblecol2":"bubbleSecondaryRgb"}:
				var f: String = {"namecol":"nameRgb","chatcol":"chatRgb","bubblecol":"bubbleRgb","bubblecol2":"bubbleSecondaryRgb"}[p]
				styles[p] = {"rgb":Color(str(fields[f]).trim_prefix("0x"))}
		"face":
			frames.preshow = screen.page
			frames.faceselectx = (int(fields.expressionPresetId)-1)%20+1 if ceili(fields.expressionPresetId/20.0) == screen.page else 22
			frames.mouthopen = 2 if screen.subpanel else 1
			values.pagexx = "%d / 2"%screen.page; values.mouthxx = str(fields.mouthId)
			frames["custx.mouthx"] = maxi(1,fields.mouthId)
			if screen.subpanel:
				values["mouthopen.pagex"] = "%d / 13" % screen.mouth_page
				for i in range(1,22): frames["mouthopen.mouthx%d.mouthx"%i] = i+(screen.mouth_page-1)*21
		"pose":
			frames["posesx.poseall"] = screen.page
			frames["posesx.selectx"] = (int(fields.poseId)-1)%12+1 if ceili(fields.poseId/12.0) == screen.page else 13
			values.merge({"posesx.pagex":"%d / 50"%screen.page,"posesx.posex":tr(Counters.Labels.POSES[Counters.pose_family(screen.page)]),"headflipxx":str(fields.headOrientationFrame),"handleftxx":str(fields.nearHandId),"handrightxx":str(fields.farHandId)})


func receivers(role: String, tree: Dictionary, frame: int, overrides: Array, origin: Vector2) -> void:
	var prefix := ""
	if role == "pose": nested_receivers(role,tree,frame,"posesx",overrides,origin)
	if screen.subpanel and role == screen.panel:
		prefix = str({"pets":"chatgo","face":"mouthopen","narrator":"starttype"}.get(role,""))
	if not prefix.is_empty(): nested_receivers(role,tree,frame,prefix,overrides,origin); return
	collect(role,tree,tree.root,frame,"",Transform2D(0,origin),origin)


func nested_receivers(role: String, tree: Dictionary, frame: int, path: String, overrides: Array, origin: Vector2) -> void:
	var at := Clips.resolve_address(tree,frame,path,overrides)
	if not at.is_empty(): collect(role,tree,at.id,at.frame,path+".",Transform2D(0,origin)*at.xf,origin)


func collect(role: String, tree: Dictionary, id: int, frame: int, prefix: String, parent_xf: Transform2D, origin: Vector2) -> void:
	var events: Dictionary = Registration.EVENTS.get(id,{}).get(2 if id in [31311,31332] else frame,{})
	var receivers_down: Array = events.get("MOUSE_DOWN",[])
	for p: Dictionary in Bundle.placements(tree,id,frame):
		if not p.instanceName is String or p.visible == false: continue
		var key: String = p.instanceName
		if role in STAGE_INPUT:
			if not (STAGE_INPUT[role]+"."+key) in Registration.EVENTS[0][91].MOUSE_DOWN: continue
		elif key not in receivers_down: continue
		if role == "scene_slots" and key == "copycodebt" and not screen.last_memory: continue
		if role == "chat" and key == "closekeyboardbt" and not is_instance_valid(get_node_or_null("InlineField")): continue
		var address := role+":"+prefix+key
		var rect: Rect2
		if key == "typex":
			var xf := parent_xf*Bundle.placement_matrix(p)
			rect = screen.bundle.edit_box(int(p.symbolId),xf)
			boxes[address] = {"id":int(p.symbolId),"xf":Transform2D(0,-origin)*xf}
		else:
			rect = parent_xf*screen.bundle.hit_rect(tree,p,1,[],"studio")
		rect = rect.intersection(AREA)
		if rect.has_area(): hits[address] = rect


func input_field(address: String, text: String, callback: Callable) -> void:
	if not hits.has(address) or not boxes.has(address): return
	var at: Dictionary = boxes[address]; var rect: Rect2 = hits[address]
	var row: Dictionary = screen.bundle.texts.entries[at.id]
	var host: Control = hosts[address.get_slice(":",0)]
	var view: Clips.DrawView = clips.views[host]
	var field := Inline.begin_leaf(self,rect,text,row.multiline,Inline.presented(view,at),callback)
	if field != null:
		field.set_meta(&"role",address.get_slice(":",0)); field.set_meta(&"placement",at)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if not event.pressed: screen.release_drag(); return
		if animator_tab.visible:
			for address: String in hits:
				if (address == "animator" or address.begins_with("clip:")) and hits[address].has_point(event.position): screen.activate(address); return
			if screen.panel == "animation": return
		var keys := hits.keys(); keys.reverse()
		for address: String in keys:
			if not hits[address].has_point(event.position): continue
			var role := address.get_slice(":",0)
			var roles := blockers.map(func(b): return b[0])
			var depth := roles.find(role)
			for i in range(blockers.size()-1,depth,-1):
				if blockers[i][1].has_point(event.position): return
			screen.activate(address); return
		if not blockers.any(func(b): return b[1].has_point(event.position)): screen.ground(event.position)
	elif event is InputEventMouseMotion and screen.dragging:
		accept_event(); screen.drag(event.position)


func _exit_tree() -> void:
	clips.clear()
