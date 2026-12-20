extends Node

const Bank = preload("res://common/audio_bank.gd")
const Store = preload("res://common/local_store.gd")
const Media = preload("res://common/custom_media.gd")
const IOS = preload("res://common/ios_policy.gd")
const Lifecycle = preload("res://common/ios_lifecycle.gd")
const POOL_SIZE := 6
const MUSIC_PASSES := 999
var prefs_path := "user://audio_preferences.json"
var prefs := {"bgm":100, "sfx":100, "mute_bgm":false, "mute_sfx":false}
var preference_issue := ""
var bank: Bank
var music: AudioStreamPlayer
var effects: Array[AudioStreamPlayer] = []
var next_effect := 0
var track := ""
var remaining := 0
var media := Media.new()
var context := "title"
var custom_id := ""
var studio_hold := false
var revision := Store.Revision.new(65536)
var levels_dirty := false
var lifecycle := Lifecycle.new()
var pending_music := {}
var output_device := ""
var route_check := 0.0


func _ready() -> void:
	music = AudioStreamPlayer.new()
	add_child(music)
	music.finished.connect(finish_music)
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		add_child(player)
		effects.append(player)
	media.restore()
	media.music_changed.connect(refresh_music)
	set_process(false)
	restore()


func restore() -> void:
	preference_issue = ""
	revision.capture(prefs_path)
	if IOS.enabled and revision.hash.is_empty():
		preference_issue = tr("Audio preferences are invalid; using defaults.")
	elif FileAccess.file_exists(prefs_path):
		var reader := Bank.Data.new()
		var saved := reader.read_object(prefs_path)
		if reader.error.is_empty() and saved.size() == 4 and Bank.in_range(saved.get("bgm"), 0, 100) and Bank.in_range(saved.get("sfx"), 0, 100) and saved.get("mute_bgm") is bool and saved.get("mute_sfx") is bool:
			prefs = saved
		else:
			preference_issue = tr("Audio preferences are invalid; using defaults.")
	apply_levels()


func set_level(channel: String, percent: int, muted: bool) -> void:
	assert(channel in ["bgm", "sfx"] and percent >= 0 and percent <= 100)
	var was_muted: bool = prefs["mute_" + channel]
	prefs[channel] = percent
	prefs["mute_" + channel] = muted
	apply_levels()
	if channel == "bgm":
		if was_muted and not muted: start_music()
		elif muted or percent == 0: music.stop()
		elif not music.playing and remaining > 0: start_music()
	levels_dirty = true
	flush_levels()


func flush_levels() -> bool:
	if levels_dirty:
		preference_issue = Store.write_text(prefs_path, JSON.stringify(prefs), revision)
		levels_dirty = not preference_issue.is_empty()
	return not levels_dirty


func apply_levels() -> void:
	music.volume_db = linear_to_db(prefs.bgm / 100.0) if prefs.bgm > 0 else -80.0
	for player in effects:
		if prefs.sfx == 0: player.stop()
		player.volume_db = linear_to_db(prefs.sfx / 100.0 * float(player.get_meta(&"gain", 1.0))) if prefs.sfx > 0 else -80.0


func bind(source: Bank) -> void:
	if source != bank:
		clear()
		bank = source


func clear() -> void:
	pending_music.clear()
	studio_hold = false
	track = ""
	custom_id = ""
	set_process(false)
	remaining = 0
	music.stop()
	music.stream = null
	for player in effects:
		player.stop()
		player.stream = null
	next_effect = 0
	bank = null


func play_context(scope: String, role: String) -> void:
	var release := studio_hold and scope != "studio"
	if release: studio_hold = false
	context = scope
	play_music(role)
	if release and not music.playing: start_music()


func studio_transport(mode: String, seconds: float) -> void:
	if context != "studio": return
	studio_hold = mode in ["paused","stopped"]
	music.stop()
	if lifecycle.interrupted or studio_hold or music.stream == null or prefs.mute_bgm or prefs.bgm == 0: return
	remaining = 1 if custom_id != "" else MUSIC_PASSES
	var length := music.stream.get_length()
	start_music(fposmod(seconds,length) if length>0 else 0.0)


func refresh_music() -> void:
	if not track.is_empty(): play_music(track)


func _process(delta: float) -> void:
	if lifecycle.interrupted or not pending_music.is_empty(): return
	if not custom_id.is_empty() and ((IOS.enabled and not Media.Files.safe(Media.MUSIC_DIR+custom_id)) or not FileAccess.file_exists(Media.MUSIC_DIR+custom_id)):
		refresh_music()
	if not IOS.enabled: return
	route_check -= delta
	if route_check > 0.0: return
	route_check = 1.0
	if music.playing and (not route_available(output_device) or AudioServer.get_time_since_last_mix() > 1.0):
		interrupt_music()
		lifecycle.show_notice(self)


func play_music(role: String, restart := false) -> void:
	var row: Dictionary = media.tracks.get(context,media.tracks.get("global",{}))
	var id: String = row.get("id","") if role != "defeat" else ""
	if not id.is_empty() and not Media.managed(id,false): id = ""
	if id == custom_id and ((role == track and not restart) or not id.is_empty()):
		track = role
		return
	music.stop()
	music.stream = null
	track = role
	remaining = 0
	custom_id = ""
	set_process(false)
	if not id.is_empty():
		music.stream = Media.audio_stream(id)
		if music.stream:
			custom_id = id; remaining = 1; set_process(true); start_music(); return
	if bank == null or not bank.roles.has(role): return
	var original: int = bank.roles[role]
	if not Bank.MUSIC.has(original) and role != "defeat": return
	music.stream = bank.streams[original]
	remaining = 1 if role == "defeat" else MUSIC_PASSES
	start_music()


func start_music(position := 0.0) -> void:
	if lifecycle.interrupted or not pending_music.is_empty(): return
	if not studio_hold and remaining > 0 and not prefs.mute_bgm and prefs.bgm > 0:
		music.play(position)
		if IOS.enabled:
			output_device = AudioServer.output_device
			route_check = 1.0
			set_process(true)


func finish_music() -> void:
	if IOS.enabled and (lifecycle.interrupted or not pending_music.is_empty() or music.playing or remaining <= 0): return
	remaining -= 1
	start_music()


func effect(role: String) -> void:
	if lifecycle.interrupted or not pending_music.is_empty(): return
	if prefs.mute_sfx or prefs.sfx == 0 or bank == null or not bank.roles.has(role): return
	var id: int = bank.roles[role]
	if not Bank.EFFECT.has(id) or role == "defeat": return
	var player := effects[next_effect]
	next_effect = (next_effect + 1) % effects.size()
	player.stop()
	var gain := 0.7 if role in ["critical_1", "critical_2"] else 1.0
	player.set_meta(&"gain", gain)
	player.volume_db = linear_to_db(prefs.sfx / 100.0 * gain)
	player.stream = bank.streams[id]
	player.play()


func media_current() -> bool:
	return not media.config_revision.is_empty() and Media.Files.revision(Media.CONFIG,1024*1024) == media.config_revision


func route_available(device: String) -> bool:
	return device == AudioServer.output_device and (device == "Default" or device in AudioServer.get_output_device_list())


func interrupt_music() -> void:
	if pending_music.is_empty():
		var position := music.get_playback_position() if music.playing else 0.0
		var scene := get_tree().current_scene
		if context == "studio" and scene and scene.has_method("ios_audio_time"):
			var seconds: float = scene.ios_audio_time()
			if seconds >= 0.0: position = seconds
		pending_music = {"context":context,"track":track,"custom_id":custom_id,"position":position,
			"playing":music.playing,"passes":remaining,"hold":studio_hold,"device":output_device,
			"stream":music.stream.get_instance_id() if music.stream else 0}
	music.stop()
	for player in effects: player.stop()


func resume_music(manual := false) -> void:
	if lifecycle.interrupted or pending_music.is_empty(): return
	var saved := pending_music
	pending_music = {}
	if saved.context != context or saved.track != track or saved.custom_id != custom_id or not music.stream or saved.stream != music.stream.get_instance_id(): return
	var eligible: bool = saved.playing and not saved.hold and not studio_hold and not prefs.mute_bgm and prefs.bgm > 0 and saved.passes > 0
	if not custom_id.is_empty() and (not media_current() or not Media.managed(custom_id,false)):
		# Never resume changed bytes. Prepare the original without starting it
		# until the player explicitly accepts the replacement.
		music.stream = null
		custom_id = ""
		set_process(false)
		remaining = 0
		if bank and Bank.MUSIC.has(bank.roles.get(track)):
			music.stream = bank.streams[bank.roles[track]]
			remaining = MUSIC_PASSES
		if eligible and music.stream:
			saved.merge({"stream":music.stream.get_instance_id(),"custom_id":"","position":0.0,"passes":remaining},true)
			pending_music = saved
		return
	if not eligible: return
	if not route_available(AudioServer.output_device if manual else saved.device):
		pending_music = saved
		return
	remaining = saved.passes
	var length := music.stream.get_length()
	start_music(fposmod(saved.position,length) if length > 0 else 0.0)
	if not music.playing: pending_music = saved


func manual_resume() -> void:
	resume_music(true)
	lifecycle.show_notice(self)


func _notification(what: int) -> void:
	if not is_instance_valid(music): return
	if IOS.enabled:
		if is_inside_tree() and IOS.accepts(what) and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_OS_MEMORY_WARNING]:
			lifecycle.handle(self,what)
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		music.stop()
		for player in effects: player.stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		start_music()


func _exit_tree() -> void:
	lifecycle.dismiss()
	clear()
	effects.clear()
