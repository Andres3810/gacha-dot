extends Node

const Bank = preload("res://common/audio_bank.gd")
const Store = preload("res://common/local_store.gd")
const Media = preload("res://common/custom_media.gd")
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
	if FileAccess.file_exists(prefs_path):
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
	preference_issue = Store.write_text(prefs_path, JSON.stringify(prefs))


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
	if studio_hold or music.stream == null or prefs.mute_bgm or prefs.bgm == 0: return
	remaining = 1 if custom_id != "" else MUSIC_PASSES
	var length := music.stream.get_length()
	music.play(fposmod(seconds,length) if length>0 else 0.0)


func refresh_music() -> void:
	if not track.is_empty(): play_music(track)


func _process(_delta: float) -> void:
	if not FileAccess.file_exists(Media.MUSIC_DIR+custom_id): refresh_music()


func play_music(role: String, restart := false) -> void:
	var row: Dictionary = media.tracks.get(context,media.tracks.get("global",{}))
	var id: String = row.get("id","") if role != "defeat" else ""
	if not id.is_empty() and not FileAccess.file_exists(Media.MUSIC_DIR+id): id = ""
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
		music.stream = Media.decode_audio(Media.read_bytes(Media.MUSIC_DIR+id,Media.AUDIO_LIMIT),id.get_extension())
		if music.stream:
			custom_id = id; remaining = 1; set_process(true); start_music(); return
	if bank == null or not bank.roles.has(role): return
	var original: int = bank.roles[role]
	if not Bank.MUSIC.has(original) and role != "defeat": return
	music.stream = bank.streams[original]
	remaining = 1 if role == "defeat" else MUSIC_PASSES
	start_music()


func start_music() -> void:
	if not studio_hold and remaining > 0 and not prefs.mute_bgm and prefs.bgm > 0: music.play()


func finish_music() -> void:
	remaining -= 1
	start_music()


func effect(role: String) -> void:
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


func _notification(what: int) -> void:
	if not is_instance_valid(music): return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		music.stop()
		for player in effects: player.stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		start_music()


func _exit_tree() -> void:
	clear()
	effects.clear()
