extends "res://common/save_screen.gd"

const Bundle = preload("res://common/bundle.gd")
const Nav = preload("res://hub/navigation.gd")
const Picker = preload("res://studio/studio_picker.gd")
const StudioPlane = preload("res://studio/studio_plane.gd")
const SafeArea = preload("res://common/safe_area.gd")
const EDITOR := "res://customizer/customizer.tscn"
const QUICK := [2,6,11,16,21,31,39,44,49,54,59,69,77,82,108]
const OFFSET := [0,30,75,120,160,200,240,280,320,360,400,440,480,520,560,600]
const CHAT_FIELDS := {"bubble":[237,3],"chatfont":[236,20],"namefont":[235,20],"chatstyle":[239,15],"emote":[238,12]}
const COLORS := {"namecolorbt":436,"chatcolorbt":437,"bubblecolorbt":438,"bubblecolorbt2":439}

var bundle := Bundle.new()
var state: RefCounted
var stage
var account := {}
var mapx := 34 # The shared pointer overlay suppresses the global click FX in Studio.
var animation_time := 0.0
var home_zoom := 0
var kind := ""
var slot := 0
var clean := false
var dragging := false
var panel := ""
var move_open := false
var subpanel := false
var page := 1
var mouth_page := 1
var saving := true
var last_memory := 0
var voice := 1
var copy_style := false
var typing_key := "message"
var operational := false
var passing_audio := false
var picker: Picker
var animator: Control
var last_clip := ""
var clip_rows := []
var scene_playing := false
var export_panel: Control
var status := ""
@onready var plane: StudioPlane = $Plane
@onready var audio = get_node("/root/ViewerAudio")
@onready var preferences := get_node("/root/I18n")


func _ready() -> void:
	super()
	set_process(false)
	SafeArea.mount(self)
	resized.connect(fit)
	fit()
	if session == null:
		Nav.load_native_if_present()
		if not Nav.can_use(&"CharaEditorSession"): report("Studio is unavailable."); return
	if not bundle.modules.has("studio") or session == null:
		report("", "Select game data that includes Studio."); return
	var binding := Bundle.bind_native(session)
	if not binding.is_empty(): report(binding); return
	var mods := Bundle.mod_manager()
	if mods: mods.catalog_changed.connect(mod_catalog_changed)
	state = preload("res://studio/studio_state.gd").new()
	state.changed.connect(schedule_scene_save)
	state.slots_changed.connect(mark_slots_dirty)
	var issue: String = state.bind(session,bundle)
	if not issue.is_empty(): report(issue); return
	var renderer := load("res://studio/studio_stage.gd") as GDScript
	if renderer == null or not renderer.can_instantiate(): report(tr("Studio renderer unavailable.")); return
	stage = renderer.new()
	stage.clips_enabled = preferences.animator_enabled
	preferences.animator_changed.connect(animator_preference_changed)
	plane.add_child(stage)
	plane.move_child(stage,0)
	issue = stage.setup(bundle,session,state)
	if not issue.is_empty(): report(issue); return
	operational = true
	audio.bind(bundle.audio); audio.play_context("studio","title")
	state.memory_loaded.connect(restore_transport)
	restore_transport()
	paint()
	set_process(operational and (scene_playing or not session.is_animation_paused()))


func mod_catalog_changed() -> void:
	if not operational: return
	stage.invalidate_mods(); plane.clips.requests.clear()
	paint()


func fit() -> void:
	var k := minf(size.x/900.0,size.y/500.0)
	plane.scale = Vector2.ONE*k
	plane.position = (size-StudioPlane.AREA.size*k)*0.5
	if is_instance_valid(animator): animator.scale=plane.scale; animator.position=plane.position


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and operational:
		refresh_language.call_deferred()


func refresh_language() -> void:
	if not operational or not is_inside_tree(): return
	plane.invalidate_text()
	paint()


func report(message: String, caption := "Studio is unavailable.") -> void:
	status = PlayerMessage.problem(message,caption)
	operational = false
	set_process(false)
	for child in plane.get_children():
		if child is CanvasItem: child.hide()
	plane.notice(status)


func save_status(message: String) -> void:
	status = tr(message)


func schedule_scene_save() -> void:
	save_delay.start(LocalStore.SAVE_DELAY)


func save(explicit: bool) -> String:
	if operational and preferences.animator_enabled: state.checkpoint(stage.scene_seconds)
	var issue := super(explicit)
	if state != null and not state.protected_save:
		var scene_issue: String = state.flush()
		if not scene_issue.is_empty(): issue = scene_issue
	if not issue.is_empty() and issue != LocalStore.PROTECTED_NOTICE:
		if LocalStore.IOS.enabled: save_status(PlayerMessage.problem(issue,"Could not save changes."))
		else: report(issue)
	return issue


func ios_checkpoint() -> bool:
	dragging = false
	return super() and (state == null or not state.dirty)


func ios_revision_ok() -> bool:
	return super() and (state == null or state.revision_matches())


func ios_audio_time() -> float:
	if operational and scene_playing and state.transport.sync_audio: return stage.scene_seconds
	return -1.0


func ios_resume() -> void:
	if operational and plane.is_visible_in_tree():
		stage.reload_clips()
		paint()


func flush_pending_saves_sync() -> bool:
	if is_instance_valid(animator) and animator.is_inside_tree():
		if not finish_inline_fields() or not animator.flush(): return false
	if not super(): return false
	if LocalStore.IOS.enabled and state != null and state.protected_save and state.dirty: return false
	# The slot file and Studio file have independent corruption barriers.
	if store.protected_save and state != null and not state.protected_save:
		var issue: String = state.flush()
		if not issue.is_empty(): report(issue); return false
	return true


func _process(delta: float) -> void:
	if scene_playing:
		var problem: String = stage.sample_scene(stage.scene_seconds+delta)
		if problem != "": report(problem); return
	animation_time += delta
	var ticks := mini(floori(animation_time*24),65535)
	if ticks == 0: return
	animation_time -= ticks/24.0
	var issue: String = stage.advance(ticks)
	if not issue.is_empty(): report(issue)


func restore_transport() -> void:
	var row: Dictionary = state.transport
	scene_playing = preferences.animator_enabled and row.mode == "playing"; stage.scene_seconds = row.seconds
	stage.reload_clips()
	if preferences.animator_enabled and row.sync_audio: audio.studio_transport(row.mode,row.seconds)
	elif audio.studio_hold: audio.studio_transport("playing",0)
	set_process(scene_playing or not session.is_animation_paused())


func animator_preference_changed(enabled: bool) -> void:
	if not operational: return
	stage.clips_enabled = enabled
	if not enabled:
		if is_instance_valid(export_panel): export_panel.dismiss(); export_panel.hide()
		if is_instance_valid(animator): animator.close_editor()
		if panel == "animation": panel = ""
	restore_transport(); paint()


func transport(mode: String, sync: bool) -> void:
	if not preferences.animator_enabled: return
	var seconds: float = 0.0 if mode=="stopped" else stage.scene_seconds
	var was_sync: bool = state.transport.sync_audio
	if not changed(state.set_transport(mode,seconds,sync),false): return
	scene_playing = mode=="playing"
	if sync: audio.studio_transport(mode,seconds)
	elif was_sync: audio.studio_transport("playing",seconds)
	var issue: String = stage.sample_scene(seconds)
	if issue!="": report(issue); return
	set_process(scene_playing or not session.is_animation_paused()); paint()


func fields() -> Dictionary:
	return session.get_all_fields(slot-1).fields


func selection() -> Dictionary:
	return state.get_entity(kind,slot) if slot else {}


func paint() -> void:
	if not operational: return
	var issue: String = stage.refresh()
	if issue.is_empty(): issue = plane.refresh()
	if not issue.is_empty(): report(issue)


func changed(issue: String, redraw_ui := true) -> bool:
	if not issue.is_empty():
		status = issue
		push_warning(issue)
		return false
	schedule_scene_save()
	if redraw_ui: paint()
	else:
		issue = stage.refresh()
		if not issue.is_empty(): report(issue); return false
	return true


func actor_edit(index: int, value: Variant) -> void:
	var reply: Dictionary = session.set_field(slot-1,index,value)
	changed("" if reply.ok else str(reply.error))


func choose(k: String, n: int) -> void:
	if kind == k and slot == n:
		kind = ""; slot = 0
		if panel not in ["pets","objects"]: panel = ""
		paint(); return
	kind = k; slot = n
	if not selection().on: changed(state.set_entity(k,n,{"on":true}))
	else: paint()


func ground(point: Vector2) -> void:
	if not operational or clean or subpanel or is_instance_valid(picker): return
	if panel not in ["","move","pose","face","pets","objects"]: return
	var picked: Dictionary = stage.pick(point)
	if not picked.is_empty() and (picked.kind != kind or picked.slot != slot):
		kind = picked.kind; slot = picked.slot
		panel = {"pet":"pets","object":"objects"}.get(kind,"")
		page = ceili(slot/10.0) if panel else 1
		paint()
	if slot:
		dragging = true
		drag(point)


func drag(point: Vector2) -> void:
	if not dragging or not operational: return
	var step: int = selection().step
	var dy: int = (OFFSET[step-1] if kind == "actor" else 20*(step-1)) if step <= 16 else 0
	var position_on_stage := point+Vector2(0,dy)
	var issue: String = state.set_entity(kind,slot,{"x":position_on_stage.x,"y":position_on_stage.y})
	if not issue.is_empty(): report(issue); return
	stage.reposition(kind,slot,position_on_stage)


func release_drag() -> void:
	if not dragging: return
	dragging = false
	paint()


func leave(frame := 0) -> void:
	var tree := get_tree()
	if not Nav.begin(tree): return
	var next := Nav.instance_for(tree,EDITOR if frame else Nav.HOME)
	if next == null: report(tr("Could not change scene: ")+Nav.HOME); return
	if frame:
		if kind == "actor" and slot:
			var reply: Dictionary = session.set_active_slot(slot-1)
			if not reply.ok:
				next.free(); tree.remove_meta(Nav.TRANSITION); report(reply.error); return
		next.panel_frame = frame
		if kind == "pet": next.panel_controls.selected_pet = slot
		if kind == "object": next.panel_controls.selected_object = slot
	else: next.stage_return = true
	next.session = session; next.bundle = bundle; next.store = store
	next.account = account; next.animation_time = animation_time; next.home_zoom = home_zoom
	passing_audio = true
	var err := Nav.switch_to(tree,next)
	if err != OK: passing_audio = false; report(error_string(err))


func open_panel(role: String) -> void:
	move_open = role == "move" or (move_open and role in ["face","pose"])
	panel = role
	subpanel = false; page = 1; mouth_page = 1; dragging = false
	if role in ["pets","objects"]:
		if kind == ("pet" if role == "pets" else "object"): page = ceili(slot/10.0)
		else: kind = ""; slot = 0
	elif role == "pose": page = clampi(ceili(fields().poseId/12.0),1,50)
	elif role == "face": page = clampi(ceili(fields().expressionPresetId/20.0),1,2)
	paint()


func set_clean(on: bool) -> void:
	clean = on; panel = ""; subpanel = false; dragging = false; move_open = false
	var issue: String = stage.set_clean(on)
	if not issue.is_empty(): report(issue); return
	paint()


func open_picker(color := 0) -> void:
	if is_instance_valid(picker): return
	plane.animator_tab.hide()
	picker = Picker.new()
	picker.studio = state; picker.actor_slot = maxi(0,slot-1); picker.narrator_palette = panel == "narrator"
	plane.add_child(picker)
	picker.failed.connect(report)
	picker.changed.connect(func(): changed("",false))
	picker.closed.connect(func(): picker = null; paint())
	if color: picker.open_palette(bundle,plane.clips,session,[color])
	else: picker.open_background(bundle,plane.clips,session)


func activate(address: String) -> void:
	if not operational:
		if address == "back": leave()
		return
	if is_instance_valid(picker) or is_instance_valid(animator) or is_instance_valid(export_panel): return
	if not finish_inline_fields(): return
	if clean:
		if address == "restore_ui": audio.effect("ui_click"); set_clean(false)
		return
	if address == "animator": open_animator(); return
	if address.begins_with("clip:"):
		clip_action(address.trim_prefix("clip:")); return
	if not address.contains(":"): return
	var role := address.get_slice(":",0)
	var path := address.get_slice(":",1)
	var key := path.get_slice(".",path.get_slice_count(".")-1)
	audio.effect("ui_close" if role in ["objects","pets"] and key == "closebt" else "ui_click")
	if role == "scene_tools":
		match key:
			"homebt": leave()
			"viewbt": set_clean(true)
			"bgbt": open_picker()
			"presetsbt": open_panel("scene_slots")
			"petsbt","objectsbt","narratorbt": open_panel(key.trim_suffix("bt"))
		return
	if role == "actor_slots":
		open_panel(""); choose("actor",key.trim_prefix("slotbt").to_int()); return
	if key in ["closebt","closebt2"]:
		if subpanel: subpanel = false; paint()
		elif role == "move" and panel != "move": move_open = false; paint()
		elif role in ["face","pose"] and move_open: open_panel("move")
		else: open_panel("")
		return
	if role == "scene_slots":
		if key == "savescenebt" or key == "loadscenebt": saving = key == "savescenebt"; paint()
		elif key == "copycodebt" and state.has_memory(last_memory):
			if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD): DisplayServer.clipboard_set(state.scene_snippet(last_memory))
		elif key.begins_with("savebt"):
			var n := key.trim_prefix("savebt").to_int()
			if not saving and state.memory_background(n) == 0: return
			if preferences.animator_enabled: state.checkpoint(stage.scene_seconds)
			var issue: String = state.save_memory(n) if saving else state.load_memory(n)
			if issue.is_empty(): last_memory = n
			changed(issue)
		return
	if role == "narrator": narrator_action(key,address); return
	if key == "pagebt": page = wrapi(page+1,1,3 if role == "pets" else 4); paint(); return
	for k: String in ["pet","object"]:
		if key.begins_with(k+"bt"):
			choose(k,(page-1)*10+key.trim_prefix(k+"bt").to_int()); return
	if slot == 0: return
	var e := selection()
	match key:
		"removebt":
			if path.begins_with("mouthopen."): actor_edit(33,0); return
			var issue: String = state.set_entity(kind,slot,{"on":false})
			slot = 0; kind = ""
			if panel not in ["pets","objects"]: panel = ""
			changed(issue)
		"flipbt": changed(state.set_entity(kind,slot,{"flip":not e.flip}))
		"scaledownbt","scaleupbt": changed(state.set_entity(kind,slot,{"step":wrapi(e.step+(1 if key == "scaleupbt" else -1),1,23)}))
		"rotdownbt","rotupbt":
			var delta := 3 if kind == "actor" else 5
			changed(state.set_entity(kind,slot,{"rotation":posmod(int(e.rotation)+(delta if key == "rotupbt" else -delta),360)}))
		"yposupbt","yposdownbt":
			var limits := LocalStore.Entities.OFFSET_RANGE
			var y: int = state.get_record(kind,slot)[LocalStore.Entities.OBJECT_Y]
			changed(state.set_record(kind,slot,{LocalStore.Entities.OBJECT_Y:clampi(y+(-3 if key == "yposupbt" else 3),limits.x,limits.y)}))
		"movebt","facebt","posebt": open_panel(key.trim_suffix("bt"))
		"editbt": open_panel("quick_edit")
		"editpetbt","editobjectbt": leave(97 if key == "editpetbt" else 103)
		"chatbt":
			if kind == "pet": subpanel = true; paint()
			else: open_panel("chat")
		"typex": start_typing(address)
		"donebt","closekeyboardbt":
			if subpanel: subpanel = false; paint()
			else: open_panel("")
		"deletebt": write_text(true,"")
		"petvisiblebt":
			var visible_step: int = state.get_record("pet",slot).get("visibilidad",1)
			changed(state.set_record("pet",slot,{"visibilidad":3-visible_step}))
		_:
			if role == "quick_edit" and key.begins_with("editbt"): leave(QUICK[key.trim_prefix("editbt").to_int()-1])
			elif role == "face": face_action(key)
			elif role == "pose": pose_action(key)
			elif role == "chat": chat_action(key)


func face_action(key: String) -> void:
	if key == "mouthbt": subpanel = true; mouth_page = maxi(1,ceili(fields().mouthId/21.0)); paint()
	elif key == "facepagebt": page = 3-page; paint()
	elif key in ["leftbt","rightbt"]: mouth_page = wrapi(mouth_page+(-1 if key == "leftbt" else 1),1,14); paint()
	elif key.begins_with("faceprebt"):
		var n := key.trim_prefix("faceprebt").to_int()
		if subpanel:
			n += 21*(mouth_page-1)
			if n <= 254: actor_edit(33,n)
		else: actor_edit(203,n+20*(page-1))


func pose_action(key: String) -> void:
	if key.begins_with("posebt"): actor_edit(16,(page-1)*12+key.trim_prefix("posebt").to_int()); return
	var d := -1 if key.begins_with("left") else 1
	if key.ends_with("pagebt"): page = wrapi(page+d,1,51); paint()
	elif key.ends_with("posebt"):
		page = StudioPlane.Counters.POSE_STARTS[posmod(StudioPlane.Counters.pose_family(page)+d,14)]; paint()
	else:
		var idx := 79 if "head" in key else (82 if "lefthand" in key else 83)
		if "hand" in key: d = -1 if key.ends_with("1") else 1
		actor_edit(idx,wrapi(int(session.get_field(slot-1,idx).value)+d,1,23))


func chat_action(key: String) -> void:
	if key in COLORS: open_picker(COLORS[key]); return
	var id := key.trim_prefix("left").trim_prefix("right").trim_suffix("bt")
	if id in CHAT_FIELDS:
		var row: Array = CHAT_FIELDS[id]
		actor_edit(row[0],wrapi(int(session.get_field(slot-1,row[0]).value)+(-1 if key.begins_with("left") else 1),1,row[1]+1))


func narrator_action(key: String, address: String) -> void:
	var modes := ["offbt","viewonlybt","alwaysbt"]; var positions := ["bottombtbt","midbt","topbt"]
	if key in modes: changed(state.set_narrator({"mode":modes.find(key)+1}))
	elif key in positions: changed(state.set_narrator({"position":positions.find(key)+1}))
	elif key in ["custombt","chatbt"]:
		typing_key = "name" if key == "custombt" else "message"
		if typing_key == "name": voice = 3
		subpanel = true; paint()
	elif key == "typex": start_typing(address)
	elif key == "deletebt": write_text(true,"")
	elif key == "donebt": subpanel = false; paint()
	elif key == "copystylebt": copy_style = not copy_style; paint()
	elif key in ["nonebt","narratorbt"]:
		voice = 1 if key == "nonebt" else 2
		changed(state.set_narrator({"name":"" if voice == 1 else tr("Narrator")}))
	elif key.begins_with("charbt"):
		var n := key.trim_prefix("charbt").to_int(); voice = n+3
		var f: Dictionary = session.get_all_fields(n-1).fields
		var edits := {"name":f.displayName}
		if copy_style: edits.merge({"name_font":f.nameFontId,"message_font":f.chatFontId,"name_color":f.nameRgb,"message_color":f.chatRgb,"name_bg":f.bubbleSecondaryRgb,"message_bg":f.bubbleRgb})
		changed(state.set_narrator(edits))
	elif key in COLORS or key == "namebubblecolorbt":
		open_picker(439 if key == "bubblecolorbt" else (438 if key == "namebubblecolorbt" else COLORS[key]))
	elif key.begins_with("left") or key.begins_with("right"):
		var field := "name_font" if "namefont" in key else ("message_font" if "chatfont" in key else "size")
		changed(state.set_narrator({field:wrapi(int(state.narrator[field])+(-1 if key.begins_with("left") else 1),1,5 if field == "size" else 21)}))


func start_typing(address: String) -> void:
	var text: String = state.narrator[typing_key] if panel == "narrator" else (state.get_record("pet",slot).get("mensaje","") if kind == "pet" else selection().chat)
	plane.input_field(address,text,write_text)


func write_text(accepted: bool, text: String) -> bool:
	if not accepted: return true
	if panel == "narrator": return changed(state.set_narrator({typing_key:text}))
	if kind == "pet": return changed(state.set_record(kind,slot,{"mensaje":text}))
	return changed(state.set_entity(kind,slot,{"chat":text}))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"): return
	get_viewport().set_input_as_handled()
	if is_instance_valid(export_panel): export_panel.dismiss()
	elif is_instance_valid(animator) and is_instance_valid(animator.export_panel): animator.export_panel.dismiss()
	elif is_instance_valid(animator):
		if animator.plane.library: animator.plane.command("dismiss")
		else: animator.close_editor()
	elif not operational: leave()
	elif clean: set_clean(false)
	elif panel: open_panel("")
	else: leave()


func open_animator() -> void:
	if not operational or not preferences.animator_enabled or is_instance_valid(animator) or not flush_pending_saves_sync(): return
	if scene_playing: transport("paused",state.transport.sync_audio)
	animator = preload("res://animator/animator.tscn").instantiate()
	animator.session=session; animator.bundle=bundle; animator.stage=stage; animator.last_id=last_clip
	animator.slot=slot-1 if kind=="actor" and slot else session.get_active_slot()
	animator.returning.connect(close_animator); set_process(false); plane.hide(); add_child(animator); fit()


func close_animator(id: String) -> void:
	last_clip=id; remove_child(animator); animator.queue_free(); animator=null
	stage.reload_clips(); plane.show(); set_process(scene_playing or not session.is_animation_paused()); paint()


func clip_action(action: String) -> void:
	if not preferences.animator_enabled: return
	match action:
		"play": transport("paused" if scene_playing else "playing",state.transport.sync_audio)
		"stop": transport("stopped",state.transport.sync_audio)
		"audio": transport(state.transport.mode,not state.transport.sync_audio)
		"export":
			export_panel = preload("res://common/png_export_panel.gd").new(); export_panel.configure(self,true); plane.add_child(export_panel)
		"assign":
			if kind!="actor" or not slot: return
			var r := preload("res://common/animation_store.gd").new().library(session)
			if r.has("error"): report(r.error); return
			clip_rows = r.rows; stage.reload_clips(); open_panel("animation")
		"close": open_panel("")
		"prev","next": page = wrapi(page+(1 if action=="next" else -1),1,maxi(1,ceili(clip_rows.size()/5.0))+1); paint()
		"static": changed(state.assign(slot,{"animation_id":""}))
		"loop":
			var values := ["inherit","on","off"]; changed(state.assign(slot,{"loop_mode":values[(values.find(selection().loop_mode)+1)%3]}))
		"speed":
			var values := [0.5,1.0,2.0]; changed(state.assign(slot,{"speed":values[(values.find(selection().speed)+1)%3]}))
		"offset": plane.edit_offset(str(selection().offset_sec),submit_clip_offset)
		_:
			if action.begins_with("id="): changed(state.assign(slot,{"animation_id":action.trim_prefix("id=")}))


func submit_clip_offset(accepted: bool, text: String) -> bool:
	if not accepted: return true
	if not text.is_valid_float(): return changed(tr("Enter a finite number."))
	return changed(state.assign(slot,{"offset_sec":text.to_float()}))


func _exit_tree() -> void:
	super()
	if not passing_audio and is_instance_valid(audio): audio.clear(); get_node("/root/ViewerFonts").clear()
	set_process(false)
	state = null; bundle = null; session = null
