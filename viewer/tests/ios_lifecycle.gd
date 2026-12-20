extends "res://tests/animator_gdext.gd"

const IOS = preload("res://common/ios_policy.gd")
const Manager = preload("res://common/audio_manager.gd")
const Profile = preload("res://common/player_profile.tscn")
const Identity = preload("res://common/player_identity.gd")
const Economy = preload("res://common/profile_economy.gd")
const State = preload("res://studio/studio_state.gd")
const Studio = preload("res://studio/studio.tscn")
const OUT := Node.NOTIFICATION_APPLICATION_FOCUS_OUT
const IN := Node.NOTIFICATION_APPLICATION_FOCUS_IN
const PAUSE := Node.NOTIFICATION_APPLICATION_PAUSED
const RESUME := Node.NOTIFICATION_APPLICATION_RESUMED
const LOW := Node.NOTIFICATION_OS_MEMORY_WARNING
var audio: Manager
var prefs: Node
var checks := 0

class Observer extends Node:
	var frames := 0
	var snapshots := []

	func _process(_delta: float) -> void: frames += 1

	func ios_trim() -> void:
		var path := "user://save_slots.dat"
		snapshots.append(FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "absent")


func _initialize() -> void:
	IOS.enabled = true
	IOS.simulate_focus = true
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	checks += 1
	return super(ok,message)


func send(events: Array) -> void:
	IOS.simulate_focus = false
	for what: int in events: root.propagate_notification(what)
	IOS.simulate_focus = true


func press_notice(caption: String) -> void:
	if not check(is_instance_valid(audio.lifecycle.notice) and audio.lifecycle.notice.is_inside_tree(),"Mounted notice for "+caption): return
	for button: Button in audio.lifecycle.notice.find_children("*","Button",true,false):
		if button.text == caption and button.is_visible_in_tree():
			button.pressed.emit()
			return
	check(false,"Missing notice action: "+caption)


func fixture_audio() -> void:
	# An unfocused Windows test window can receive a real OUT at startup.
	send([RESUME,IN])
	check(not paused and not audio.lifecycle.interrupted,"Start in foreground")
	var bank := Manager.Bank.new()
	var tone := AudioStreamWAV.new()
	tone.mix_rate = 11025
	var bytes := PackedByteArray()
	bytes.resize(11025*20)
	tone.data = bytes
	bank.roles["title"] = 30; bank.streams[30] = tone
	bank.roles["ui_click"] = 80; bank.streams[80] = tone
	audio.bind(bank); audio.play_context("home","title")
	audio.remaining = 7
	audio.music.seek(2.5)
	for i in Manager.POOL_SIZE: audio.effect("ui_click")
	refs.append_array([weakref(bank),weakref(tone),weakref(audio.music.get_stream_playback())])


func saved_slots(ui: Node, expected: String) -> bool:
	var file := Store.new(); file.save_path = ui.store.save_path
	var copy := session()
	return FileAccess.file_exists(file.save_path) and file.restore(copy).is_empty() and copy.get_field(0,0).value == expected and copy.get_meta(Store.Entities.META,{}) == ui.session.get_meta(Store.Entities.META,{})


func home_cycle() -> void:
	var home = Home.instantiate()
	root.add_child(home); current_scene = home
	var witness := Observer.new(); home.add_child(witness); IOS.watch(witness)
	var profile = Profile.instantiate(); home.add_child(profile); profile.open(home,null)
	refs.append_array([weakref(home),weakref(profile),weakref(witness),weakref(home.session)])
	var wallet: Economy = Economy.for_tree(self)
	check(wallet.arcade_receipt("memory","easy",123,{"bits":2,"gems":1}).is_empty(),"Real receipt")
	var receipt := FileAccess.get_sha256(wallet.path)
	await settle()
	fixture_audio()
	profile.begin_edit("name",profile.field_button("name"))
	profile.editor.input.text = "Offline"
	home.session.set_meta(Store.Entities.META,inventory())
	check(home.session.set_field(0,0,"Pending").ok,"Edit before debounce")
	home.mark_slots_dirty(); prefs.choose("es")
	# Let the mixer consume seek() without admitting host focus changes.
	OS.delay_msec(80)
	var position := audio.music.get_playback_position()
	var frames := witness.frames
	var gen := audio.lifecycle.generation
	check(position >= 2.4 and audio.effects.all(func(p): return p.playing),"Playing before loss of focus")
	send([OUT,OUT])
	check(paused and root.gui_disable_input and not home.can_process() and not audio.music.playing and audio.effects.all(func(p): return not p.playing),"Freeze input, scene, BGM and all six voices")
	check(not home.store.dirty and home.save_delay.is_stopped() and saved_slots(home,"Pending"),"Synchronous slot and inventory round trip on first focus loss")
	var id := Identity.new("user://player_identity.json"); id.restore()
	check(id.exists and id.issue.is_empty() and id.data.name == "Offline","Finish and save identity before suspension")
	check(not prefs.dirty and JSON.parse_string(FileAccess.get_file_as_string(prefs.prefs_path)).language == "es","Pending language on disk")
	audio.finish_music(); audio.start_music(); audio.effect("ui_click")
	send([PAUSE,PAUSE,RESUME,RESUME])
	await create_timer(0.15,true).timeout
	check(witness.frames == frames and paused and not audio.music.playing and audio.remaining == 7 and audio.next_effect == 0,"No ticks, starts, effects or completions before focus returns")
	check(audio.lifecycle.generation == gen + 1 and witness.snapshots == [FileAccess.get_sha256(home.store.save_path)],"One generation and trim after save")
	send([IN]); OS.delay_msec(80)
	var restored := audio.music.get_playback_position()
	check(not paused and not root.gui_disable_input and audio.music.playing and absf(restored-position) < 0.5,"Resume at saved position: %.3f -> %.3f" % [position,restored])
	await settle(); check(witness.frames > frames,"Foreground ticks resume")
	var resumed := weakref(audio.music.get_stream_playback()) as WeakRef
	send([IN,RESUME]); check(resumed.get_ref() == audio.music.get_stream_playback() and audio.remaining == 7,"No duplicate playback or pass consumption")
	send([PAUSE,OUT,IN]); check(paused and not audio.music.playing,"Focus before resume remains blocked")
	send([RESUME]); check(not paused and audio.music.playing and audio.effects.all(func(p): return not p.playing),"Second ordering, no replayed effects")
	check(receipt == FileAccess.get_sha256(wallet.path) and wallet.data.bits == 1502,"No duplicate economy receipt")
	check(home.session.set_field(0,0,"Pressure").ok,"Memory warning fixture"); home.mark_slots_dirty()
	send([LOW]); check(not paused and saved_slots(home,"Pressure") and witness.snapshots.back() == FileAccess.get_sha256(home.store.save_path),"Memory warning saves before trim without pausing the foreground")
	profile.free()
	var path: String = home.store.save_path
	var original := FileAccess.get_file_as_string(path)
	send([PAUSE]); check(Store.write_text(path,"external").is_empty(),"Replace in Files")
	send([RESUME]); await settle()
	check(audio.lifecycle.conflict and is_instance_valid(audio.lifecycle.notice) and audio.lifecycle.notice.is_inside_tree() and audio.lifecycle.notice.visible,"Revision conflict is visible before the next edit")
	check(home.session.set_field(0,0,"Retry").ok,"Pending local edit"); home.mark_slots_dirty()
	audio.lifecycle.retry(audio)
	check(home.store.dirty and FileAccess.get_file_as_string(path) == "external","Retry cannot overwrite a different revision")
	check(Store.write_text(path,original).is_empty(),"Restore exact prior version"); audio.lifecycle.retry(audio)
	check(not home.store.dirty and saved_slots(home,"Retry") and audio.lifecycle.notice == null,"Explicit retry commits once after repair")
	var blocked := Store.new(); blocked.save_path = "user://protected.dat"
	check(Store.write_text(blocked.save_path,"invalid").is_empty() and not blocked.restore(home.session).is_empty() and blocked.protected_save,"Protect unreadable slots")
	home.store = blocked; home.mark_slots_dirty(); prefs.choose("en")
	send([PAUSE,RESUME])
	check(blocked.dirty and blocked.protected_save and FileAccess.get_file_as_string(blocked.save_path) == "invalid" and not audio.lifecycle.failure.is_empty(),"Suspension preserves protected slots and the pending edit")
	check(not prefs.dirty and JSON.parse_string(FileAccess.get_file_as_string(prefs.prefs_path)).language == "en","Protected slots do not block unrelated preferences")
	await settle(); press_notice("Close")
	home.free()


func audio_cycle() -> void:
	fixture_audio()
	audio.output_device = "Removed route"
	send([OUT,IN]); check(not audio.music.playing and is_instance_valid(audio.lifecycle.notice),"Lost output requires manual resume")
	await settle(); press_notice("Resume audio")
	check(audio.music.playing and audio.lifecycle.notice == null,"Manual resume once route is available")
	audio.music.stop(); send([PAUSE,RESUME]); check(not audio.music.playing,"Stopped playback stays stopped")
	audio.start_music(); send([OUT]); audio.set_level("bgm",43,true); send([IN])
	check(not audio.music.playing and JSON.parse_string(FileAccess.get_file_as_string(audio.prefs_path)).mute_bgm,"Respect intervening mute and persist levels")
	audio.set_level("bgm",43,false); audio.play_context("studio","title"); audio.studio_transport("paused",4.0)
	send([PAUSE,RESUME]); check(audio.studio_hold and not audio.music.playing,"Held transport stays silent")
	audio.play_context("home","title")
	var frame := PackedByteArray([255,251,144,0]); frame.resize(417)
	var bytes := PackedByteArray()
	for i in 128: bytes.append_array(frame)
	var path := "user://Imports/tone.mp3"
	check(Store.Sandbox.ensure("user://Imports") and Store.Sandbox.write_new(path,bytes) == OK,"Create synthetic media")
	var result := audio.media.import_file(path,"home")
	if check(result.has("id") and audio.custom_id == result.id and audio.music.playing,"Play managed MP3"):
		refs.append(weakref(audio.music.stream))
		send([PAUSE]); check(Store.write_text(Manager.Media.MUSIC_DIR+result.id,"altered").is_empty(),"Replace managed audio in Files")
		send([RESUME]); check(not audio.music.playing and audio.custom_id.is_empty() and audio.music.stream == audio.bank.streams[30],"Never restart changed custom audio")
		audio.manual_resume(); check(audio.music.playing,"Manual fallback to original bank")
	check(audio.media.reset_music("all").is_empty(),"Clear fixture selection")
	send([PAUSE]); audio.clear(); send([RESUME]); check(not audio.music.playing and audio.music.stream == null,"No resurrection after clear")


func studio_cycle() -> void:
	var studio = Studio.instantiate()
	studio.session = session(); check(studio.store.restore(studio.session).is_empty(),"Reopen slots")
	root.add_child(studio); current_scene = studio
	# Exercise the real save and transport methods without needing the HD scenery pack.
	studio.state = State.new(); check(studio.state.bind(studio.session,studio.bundle).is_empty(),"Bind Studio")
	studio.stage = load("res://studio/studio_stage.gd").new(); studio.plane.add_child(studio.stage)
	studio.plane.hide(); studio.operational = true; studio.scene_playing = true; studio.stage.scene_seconds = 6.25
	check(studio.state.set_transport("playing",1.0,true).is_empty() and studio.state.set_narrator({"message":"Checkpoint"}).is_empty(),"Dirty scene and transport")
	fixture_audio(); audio.play_context("studio","title")
	var ed = Editor.instantiate(); ed.session = studio.session
	ed.bundle = prepare_actor(OS.get_user_data_dir(),ed.session)
	studio.animator = ed; studio.add_child(ed)
	refs.append_array([weakref(studio),weakref(studio.session),weakref(studio.state),weakref(ed),weakref(ed.bundle)])
	check(ed.operational and ed.set_duration(12),"Synthetic nested Animator")
	var field = ed.plane.Inline.begin(ed.plane,Rect2(68,7,154,29),ed.clip.name,false,15,ed.plane.submit.bind("name"))
	field.input.text = "Nested"
	check(studio.session.set_field(0,0,"Nested").ok,"Edit shared slots"); studio.mark_slots_dirty()
	var lock: String = studio.state.path+".lock"
	check(DirAccess.make_dir_absolute(lock) == OK,"Stale lock fixture")
	send([PAUSE,PAUSE]); var clip := Files.new().read_clip(ed.session,ed.clip.id)
	check(not ed.dirty and clip.get("clip",{}).get("name") == "Nested" and saved_slots(studio,"Nested"),"Locked Studio does not block nested clip, draft or slots")
	check(studio.state.dirty and not FileAccess.file_exists(studio.state.path),"Failed checkpoint not acknowledged")
	check(audio.pending_music.position == 6.25 and audio.pending_music.playing,"Capture synchronized Studio time")
	send([RESUME]); OS.delay_msec(80)
	var actual := audio.music.get_playback_position()
	check(audio.music.playing and absf(actual-6.25) < 0.5,"Use Studio time, not the old music offset: %f" % actual)
	await settle()
	check(studio.operational and is_instance_valid(audio.lifecycle.notice) and audio.lifecycle.notice.is_inside_tree(),"Display save failure without disabling Studio")
	check(DirAccess.remove_absolute(lock) == OK,"Unlock"); press_notice("Retry")
	var reopened := State.new()
	check(not studio.state.dirty and reopened.bind(session(),null).is_empty() and reopened.narrator.message == "Checkpoint" and reopened.transport.seconds == 6.25,"Retry writes a complete Studio checkpoint")
	studio.free()


func standalone_cycle() -> void:
	var ed = Editor.instantiate(); ed.session = session(); ed.bundle = prepare_actor(OS.get_user_data_dir(),ed.session)
	root.add_child(ed); current_scene = ed; refs.append_array([weakref(ed),weakref(ed.session),weakref(ed.bundle)])
	check(ed.operational and ed.set_duration(12),"Standalone Animator")
	ed.play(true); await settle()
	var field = ed.plane.Inline.begin(ed.plane,Rect2(68,7,154,29),"12",false,15,ed.plane.submit.bind("duration"))
	field.input.text = "bad"
	var t: float = ed.t
	send([OUT,PAUSE]); await create_timer(0.25,true).timeout
	var saved := Files.new().read_clip(ed.session,ed.clip.id)
	check(ed.t == t and not ed.dirty and saved.get("clip",{}).get("duration_sec") == 12,"Freeze ticks and commit previous valid clip despite veto")
	send([IN,RESUME]); check(not field.finished and field.input.text == "bad" and is_instance_valid(audio.lifecycle.notice),"Invalid draft retained and surfaced")
	check(ed.start_sec == t and ed.playing,"Rebase monotonic playback, do not replay background time")
	await settle()
	check(audio.lifecycle.notice.is_inside_tree() and field.input.has_focus(),"Retry is visible and draft regains focus")
	field.input.text = "14"; press_notice("Retry")
	await settle()
	saved = Files.new().read_clip(ed.session,ed.clip.id)
	check(saved.clip.duration_sec == 14 and not ed.dirty and audio.lifecycle.notice == null,"Explicit retry accepts corrected standalone draft")
	var path: String = Files.DIR.path_join(ed.clip.id+".json")
	var text := FileAccess.get_file_as_string(path)
	send([OUT]); check(Store.write_text(path,"{}").is_empty(),"External clip edit"); send([IN])
	check(audio.lifecycle.conflict and ed.set_duration(15) and not ed.flush() and ed.dirty and FileAccess.get_file_as_string(path) == "{}","Revalidate clip revision and protect external bytes")
	await settle()
	check(Store.write_text(path,text).is_empty(),"Restore clip baseline"); press_notice("Retry")
	check(not ed.dirty and Files.new().read_clip(ed.session,ed.clip.id).clip.duration_sec == 15,"Clip revision recovered")
	await settle()
	ed.free()


func run() -> void:
	if not check(preload("res://tests/preset_card_cache_checks.gd").isolated(),"Requires an isolated MATRIX_CASE and .gacha-qa"): quit(1); return
	Nav.load_native_if_present()
	if not check(Nav.can_use(&"CharaEditorSession"),"Native editor session required"): quit(1); return
	audio = root.get_node("ViewerAudio"); prefs = root.get_node("I18n")
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(prefs.choose_animator(true),"Opt into Animator")
	await home_cycle()
	await audio_cycle()
	await studio_cycle()
	await standalone_cycle()
	audio.clear(); IOS.trim()
	for i in 100:
		await create_timer(0.02,true).timeout
		if refs.all(func(r): return r.get_ref() == null): break
	for i in refs.size(): check(refs[i].get_ref() == null,"Released scene/session/stream %d: %s" % [i,refs[i].get_ref()])
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0,"Zero orphan nodes before and after interruptions")
	print("iOS lifecycle %s: %d checks, %d failures, %d -> %d orphans" % [DisplayServer.get_name(),checks,failures,before,after])
	quit(1 if failures else 0)
