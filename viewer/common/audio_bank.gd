extends RefCounted

const Data = preload("res://scripts/draw_data.gd")
const SOURCE := "e593966fb0352765ede2dc534dd25fa8748737314092edcdf2edd1a59dc3bc37"
const MUSIC := {30:"title", 65:"gacha_pull", 91:"battle_1", 90:"battle_2", 85:"boss_1", 84:"boss_2", 77:"cutscene_1", 76:"cutscene_2"}
const EFFECT := {21:"skill_wind", 24:"wave_3", 25:"wave_2", 26:"wave_1", 28:"whack_usa", 29:"ui_close",
	31:"skill_techno_2", 32:"skill_techno_1", 33:"summon_3", 34:"summon_2", 35:"summon_1", 39:"skill_slash",
	41:"whack_duck", 48:"skill_lightning", 49:"summon_light", 50:"skill_light", 51:"enhance", 52:"level_up",
	53:"dance_round_clear", 54:"dance_miss", 55:"usagi_shot", 56:"usagi_reload", 58:"skill_ice", 60:"hit_3",
	61:"hit_2", 62:"hit_1", 63:"heal", 64:"game_complete", 67:"summon_fire", 68:"summon_explosion",
	69:"skill_explosion", 71:"drop", 72:"defeat", 74:"skill_darkness", 78:"critical_2", 79:"critical_1",
	80:"ui_click", 81:"memory_pair", 82:"memory_flip", 86:"skill_impact", 89:"whack_bella", 92:"skill_absorb"}
const COUNTS := ["DefineSound", "StartSound", "StartSound2", "DefineButtonSound", "SoundStreamHead", "SoundStreamHead2", "SoundStreamBlock"]
const FIELDS := ["id", "symbol", "category", "role", "codec_id", "sample_rate", "bits", "channels", "sample_count", "timeline_ref"]
var streams: Dictionary[int, AudioStream] = {}
var roles: Dictionary[String, int] = {}


static func in_range(value: Variant, low: int, high: int) -> bool:
	return Data.integer(value) and value >= low and value <= high


func read_index(path: String, source: String) -> String:
	var reader := Data.new()
	var index := reader.read_object(path)
	if not reader.error.is_empty(): return tr("The audio index is unreadable.")
	if index.size() != 5 or index.get("schema_version") != 1 or index.get("source_swf_sha256") != source or not index.get("sounds") is Array or not index.get("tag_counts") is Dictionary:
		return tr("The audio index header is invalid.")
	var counts: Dictionary = index.tag_counts
	if counts.size() != COUNTS.size() or not COUNTS.all(func(k): return Data.integer(counts.get(k)) and counts[k] >= 0) or counts.DefineSound != index.sounds.size():
		return tr("The audio tag counts are invalid.")
	var status := "unsupported_blocks" if counts.SoundStreamBlock > 0 else ("headers_only" if counts.SoundStreamHead + counts.SoundStreamHead2 > 0 else "absent")
	if index.get("stream_status") != status: return tr("The audio stream status is inconsistent.")
	var ids := {}
	for row: Variant in index.sounds:
		if not row is Dictionary or not row.has_all(FIELDS) or not in_range(row.id, 1, 65535) or ids.has(int(row.id)):
			return tr("Invalid sound definition or repeated ID.")
		var id := int(row.id)
		ids[id] = true
		if not in_range(row.codec_id, 0, 15) or not in_range(row.sample_count, 0, 4294967295) \
				or not Data.integer(row.bits) or int(row.bits) not in [8,16] or not in_range(row.channels, 1, 2) \
				or not Data.integer(row.sample_rate) or int(row.sample_rate) not in [5512,11025,22050,44100] \
				or not row.timeline_ref is bool or (row.symbol != null and (not row.symbol is String or row.symbol.is_empty())):
			return tr("Invalid metadata for sound %d.") % id
		if row.category != null or row.role != null:
			var known := MUSIC if row.category == "bgm" else EFFECT
			if source != SOURCE or row.category not in ["bgm", "sfx"] or not known.has(id) or known[id] != row.role:
				return tr("Unrecognized audio role for sound %d.") % id
		if int(row.codec_id) not in [0,1,2,3]:
			if row.size() != FIELDS.size() + 1 or row.get("diagnostic") != "unsupported_codec": return tr("Invalid codec diagnostic.")
			continue
		var mp3: bool = row.codec_id == 2
		var format := "mp3" if mp3 else "wav"
		var file := "%d.%s" % [id, format]
		if row.size() != FIELDS.size() + 3 or row.get("format") != format or row.get("file") != file or not row.get("sha256") is String:
			return tr("Invalid audio file for sound %d.") % id
		var issue := Data.check_file(path.get_base_dir(), file)
		if not issue.is_empty(): return issue
		var bytes := FileAccess.get_file_as_bytes(path.get_base_dir().path_join(file))
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		if bytes.is_empty() or hash.update(bytes) != OK or hash.finish().hex_encode() != row.sha256:
			return tr("SHA-256 mismatch: ") + file
		if not (valid_mp3(bytes) if mp3 else valid_wave(bytes)): return tr("Wrong format: ") + file
		var stream: AudioStream = AudioStreamMP3.load_from_buffer(bytes) if mp3 else AudioStreamWAV.load_from_buffer(bytes)
		if stream == null or stream.get_length() <= 0: return tr("Unreadable audio: ") + file
		if stream is AudioStreamWAV: stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		streams[id] = stream
		if row.role != null: roles[row.role] = id
	return ""


static func valid_wave(b: PackedByteArray) -> bool:
	if b.size() < 44 or b.decode_u32(0) != 0x46464952 or b.decode_u32(4) + 8 != b.size() or b.decode_u32(8) != 0x45564157: return false
	var pos := 12
	var pcm := false
	var data := false
	while pos + 8 <= b.size():
		var kind := b.decode_u32(pos)
		var size := b.decode_u32(pos + 4)
		pos += 8
		if pos + size > b.size(): return false
		if kind == 0x20746d66:
			pcm = size >= 16 and b.decode_u16(pos) == 1 and b.decode_u16(pos + 2) in [1,2] and b.decode_u32(pos + 4) > 0 and b.decode_u16(pos + 14) in [8,16,24,32]
		elif kind == 0x61746164: data = size > 0
		pos += size + (size % 2)
	return pcm and data and pos == b.size()


# Validar los límites de las tramas Layer III antes de entregar bytes al decodificador.
static func valid_mp3(b: PackedByteArray) -> bool:
	var pos := 0
	var end := b.size()
	if end >= 10 and b.slice(0,3) == "ID3".to_ascii_buffer():
		for i in range(6,10):
			if b[i] >= 128: return false
			pos = pos * 128 + b[i]
		pos += 20 if b[5] & 16 else 10
	if end >= 128 and b.slice(end-128,end-125) == "TAG".to_ascii_buffer(): end -= 128
	var frames := 0
	while pos + 4 <= end:
		var version := (b[pos+1] >> 3) & 3
		var rate := (b[pos+2] >> 2) & 3
		var bitrate := b[pos+2] >> 4
		if b[pos] != 255 or b[pos+1] & 0xe6 != 0xe2 or version == 1 or rate == 3 or bitrate not in range(1,15): return false
		var kbps: int = [0,32,40,48,56,64,80,96,112,128,160,192,224,256,320][bitrate] if version == 3 else [0,8,16,24,32,40,48,56,64,80,96,112,128,144,160][bitrate]
		var hz: int = [44100,48000,32000][rate] >> (0 if version == 3 else (1 if version == 2 else 2))
		@warning_ignore("integer_division")
		pos += (144000 if version == 3 else 72000) * kbps / hz + ((b[pos+2] >> 1) & 1)
		frames += 1
	return frames > 0 and pos == end
