extends Control

signal returning(last_id: String)
const Edit = preload("res://animator/clip_edit.gd")
const Store = preload("res://common/animation_store.gd")
const Actor = preload("res://animator/actor_view.gd")
const Nav = preload("res://hub/navigation.gd")
const PlayerMessage = preload("res://common/player_message.gd")
var files := Store.new()
var session: RefCounted
var bundle: Actor.Bundle
var stage: Node
var slot := 0
var fields := {}
var clip := {}
var revision := ""
var undo := []
var redo := []
var copied := {}
var draft := {}
var before_drag := {}
var part := "head"
var channel := "rot_deg"
var curve := "linear"
var t := 0.0
var playing := false
var clock_start := 0
var start_sec := 0.0
var rec := false
var onion := false
var generation := 0
var dirty := false
var operational := false
var status := ""
var last_id := ""
var export_panel: Control
var delay := Timer.new()
@onready var actor: Actor = $Actor
@onready var plane = $Plane


const SafeArea = preload("res://common/safe_area.gd")


func _ready() -> void:
	if get_parent() is Window: SafeArea.mount(self, SafeArea.STAGE, true)
	if Store.Local.IOS.enabled: add_to_group(&"ios_documents")
	set_process(false)
	set_notify_transform(true); get_viewport().size_changed.connect(queue_redraw)
	delay.one_shot = true; delay.ignore_time_scale = true; delay.wait_time = Store.Local.SAVE_DELAY
	add_child(delay); delay.timeout.connect(flush)
	if not session or not bundle or not bundle.modules.has("character") or not session.has_method("get_anim_part_anchors"):
		actor.hide(); notice(tr("Select game data with characters to use the Animator.")); return
	var issue := actor.bind(bundle,session,stage)
	if not issue.is_empty(): notice(PlayerMessage.problem(issue,"Could not display this character.")); return
	clip = Edit.fresh(tr("Untitled clip")); operational = true
	if not last_id.is_empty():
		var saved := files.read_clip(session,last_id)
		if saved.has("error"): notice(PlayerMessage.problem(saved.error,"Could not load this clip."))
		else: clip = saved.clip; revision = saved.revision
	var mods := Actor.Bundle.mod_manager()
	if mods: mods.catalog_changed.connect(refresh_slot)
	if install(clip): refresh_slot()


func notice(message: String) -> bool:
	status = message; plane.queue_redraw(); return false


func _draw() -> void:
	var visible_area:=get_global_transform_with_canvas().affine_inverse()*get_viewport_rect()
	draw_rect(visible_area,Color("1b1b1b"))


func _notification(what:int) -> void:
	if what==NOTIFICATION_TRANSFORM_CHANGED and is_node_ready(): queue_redraw()


func install(doc: Dictionary) -> bool:
	var result: Dictionary = session.load_animation_json(JSON.stringify(doc,"",true,true))
	if not result.ok: return notice(PlayerMessage.problem(result.error,"Could not update this clip."))
	generation += 1
	return true


func refresh_slot() -> void:
	var r: Dictionary = session.get_all_fields(slot)
	if not r.ok: notice(PlayerMessage.problem(r.error,"Could not display this character.")); return
	fields = r.fields; actor.need_fit = true; actor.ghost_key.clear(); actor.body.version=0; actor.ghost.version=0; actor.body.silhouettes.clear(); actor.ghost.silhouettes.clear(); show_pose()


func show_pose() -> void:
	var prior := Edit.previous(clip,t) if onion else -1.0
	var issue := actor.pose(slot,t,prior,generation,not playing,clip.get("custom_regions",[]))
	if not issue.is_empty(): playing=false; set_process(false); notice(PlayerMessage.problem(issue,"Could not display this character."))
	if not playing: plane.queue_redraw()
	plane.cursor.queue_redraw()


func play(on: bool) -> void:
	if on:
		if not discard_draft(): return
		if t>=clip.duration_sec: t=0.0
		clock_start=Time.get_ticks_usec(); start_sec=t
	var stopped:=playing and not on
	playing=on; set_process(on); plane.queue_redraw(); plane.cursor.queue_redraw()
	if stopped: show_pose()


func _process(_delta: float) -> void:
	var seconds := start_sec+(Time.get_ticks_usec()-clock_start)/1000000.0
	t = fposmod(seconds,clip.duration_sec) if clip.loop else minf(seconds,clip.duration_sec)
	plane.reveal(t)
	if not clip.loop and t>=clip.duration_sec: play(false)
	show_pose()


func seek(seconds: float) -> void:
	play(false)
	if not discard_draft(): return
	t=clampf(seconds,0,clip.duration_sec); plane.reveal(t); show_pose()


func discard_draft() -> bool:
	if draft.is_empty(): return true
	if not install(clip): return false
	draft.clear(); return true


func current(c: String) -> Variant:
	return Edit.value(draft if not draft.is_empty() else clip,part,c,t,fields)


func remember(old: Dictionary) -> void:
	undo.append(old); redo.clear()
	if undo.size()>64: undo.pop_front()


func changed(doc: Dictionary, record := true) -> bool:
	if not install(doc): return false
	if record and before_drag.is_empty() and doc!=clip: remember(clip)
	clip=doc; draft={}; dirty=true; status=""; delay.start()
	if not part in Edit.PARTS and Edit.region(doc,part).is_empty(): part="head"; plane.follow_selection()
	t=minf(t,clip.duration_sec); plane.set_start(plane.time_start); show_pose(); return true


func set_duration(seconds: float) -> bool:
	if not is_finite(seconds) or seconds<0.1 or seconds>300.0: return notice(tr("Duration must be 0.1–300 seconds."))
	if seconds==clip.duration_sec: return true
	if seconds<clip.duration_sec:
		for row: Dictionary in clip.tracks:
			for c: String in Edit.CHANNELS:
				if row.has(c) and row[c].back().t>seconds: return notice(tr("Move or delete later keys before shortening the clip."))
	var doc := clip.duplicate(true); doc.duration_sec=seconds
	return changed(doc)


func end_drag() -> void:
	if not before_drag.is_empty() and clip!=before_drag: remember(before_drag)
	before_drag={}


func set_values(values: Dictionary, force_key := false) -> bool:
	play(false)
	var doc: Dictionary = (clip if draft.is_empty() else draft).duplicate(true)
	for c: String in values:
		var keys: Array = Edit.track(doc,part).get(c,[]); var i := Edit.index_at(keys,t)
		Edit.put(doc,part,c,t,values[c],keys[i].curve if i>=0 else curve)
	if rec or force_key: return changed(doc)
	if not install(doc): return false
	draft=doc; show_pose(); return true


func select(p: String, c := "rot_deg") -> void:
	play(false)
	part=p; channel=c; plane.follow_selection(); plane.queue_redraw()


func key_action(action: String) -> void:
	play(false)
	var row := Edit.track(clip,part); var keys: Array=row.get(channel,[]); var i:=Edit.index_at(keys,t)
	match action:
		"add": set_values({channel:current(channel)},true)
		"paste":
			if copied.get("channel")!=channel: notice(tr("Copy a key from the same channel first.")); return
			var doc := clip.duplicate(true); Edit.put(doc,part,channel,t,copied.key.v,copied.key.curve); changed(doc)
		"copy","delete","curve":
			if i<0:
				if action!="curve": notice(tr("Select a key first."))
				return
			if action=="copy": copied={"channel":channel,"key":keys[i].duplicate()}; return
			var doc := clip.duplicate(true)
			if action=="delete": Edit.erase(doc,part,channel,t)
			else: Edit.track(doc,part)[channel][i].curve=curve
			changed(doc)


func history(back: bool) -> void:
	play(false); end_drag()
	var source := undo if back else redo; var dest := redo if back else undo
	if source.is_empty(): return
	var old := clip
	if changed(source.back(),false): dest.append(old); source.pop_back()


func flush() -> bool:
	if not dirty: return true
	delay.stop(); var r := files.write_clip(session,clip,revision)
	if r.has("error"): return notice(PlayerMessage.problem(r.error,"Could not save changes."))
	revision=r.revision; dirty=false; plane.queue_redraw(); return true


func ios_checkpoint() -> bool:
	end_drag()
	plane.drag = ""
	return flush()


func ios_revision_ok() -> bool:
	return not operational or (revision.is_empty() and not dirty) or files.check_revision(session,clip.id,revision).is_empty()


func ios_resume() -> void:
	# Playback uses a monotonic clock, unlike the delta-driven Studio timeline.
	if playing:
		clock_start = Time.get_ticks_usec()
		start_sec = t
	if operational and is_visible_in_tree(): show_pose()


func save_now() -> bool:
	dirty=true; return flush()


func open_export() -> void:
	if is_instance_valid(export_panel) or not discard_draft(): return
	play(false); export_panel = preload("res://common/png_export_panel.gd").new(); export_panel.configure(self,false); add_child(export_panel)


func open_document(doc: Dictionary, rev: String) -> void:
	play(false); end_drag()
	if not install(doc): return
	clip=doc; draft={}; revision=rev; dirty=false; status=""; delay.stop(); undo.clear(); redo.clear(); copied.clear(); t=0.0; part="head"; plane.time_span=0.0; plane.set_start(0); plane.follow_selection(); show_pose()


func duplicate_clip() -> bool:
	var copy := clip.duplicate(true); copy.id=Edit.fresh("").id; copy.name=(str(copy.name).left(119)+" ("+tr("Copy")+")").left(128)
	var r := files.write_clip(session,copy,"")
	if r.has("error"): return notice(PlayerMessage.problem(r.error,"Could not save changes."))
	open_document(copy,r.revision); return true


func close_editor() -> void:
	if not flush(): return
	if returning.has_connections(): returning.emit(str(clip.get("id","")) if not revision.is_empty() else "")
	elif Nav.change_scene(get_tree(),Nav.HOME) not in [OK,ERR_BUSY]: notice(tr("Could not return to Home."))


func _exit_tree() -> void:
	if operational:
		if not flush(): push_warning(status)
		var r: Dictionary = session.clear_animation()
		if not r.ok: push_error(r.error)
