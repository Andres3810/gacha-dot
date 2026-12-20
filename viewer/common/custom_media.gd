extends RefCounted

signal music_changed

const Bank = preload("res://common/audio_bank.gd")
const Store = preload("res://common/local_store.gd")
const Files = preload("res://common/ios_files.gd")
const IOS = preload("res://common/ios_policy.gd")
const CONTEXTS := {"global":"Global BGM","title":"Title","home":"Home / Editor","studio":"Studio","arcade":"Mini Games","combat":"Battle"}
const AUDIO := ["mp3","ogg"]
const IMAGES := ["png","jpg","jpeg","webp"]
const CONFIG := "user://custom_media.json"
const MUSIC_DIR := "user://custom_audio/"
const BG_DIR := "user://custom_bgs/"
const AUDIO_LIMIT := 32 * 1024 * 1024
const IMAGE_LIMIT := 16 * 1024 * 1024
var tracks := {}
var backgrounds := {}
var issue := ""
var config_revision := "absent"
static var last_photo: WeakRef
static var last_photo_id := ""


static func valid_id(id: Variant, extensions: Array) -> bool:
	if not id is String or id.get_extension() not in extensions: return false
	var stem: String = id.get_basename()
	return stem.length() == 64 and stem == stem.to_lower() and stem.is_valid_hex_number(false) and stem[0] not in ["-","+"]


func restore() -> void:
	if IOS.enabled:
		config_revision = Files.revision(CONFIG,1024*1024)
		if config_revision.is_empty(): issue = tr("Custom media settings are unreadable."); return
	var f := FileAccess.open(CONFIG,FileAccess.READ)
	if not f and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND and not DirAccess.dir_exists_absolute(CONFIG): return
	issue = tr("Custom media settings are unreadable.")
	if not f or f.get_length() > 1024 * 1024: return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary or d.get("version") != 1 or not d.get("tracks") is Dictionary or not d.get("backgrounds") is Dictionary: return
	for key: String in d.tracks:
		var row: Variant = d.tracks[key]
		if key not in CONTEXTS or not row is Dictionary or not valid_id(row.get("id"),AUDIO) or not row.get("name") is String: return
	for id: String in d.backgrounds:
		if not valid_id(id,IMAGES) or not d.backgrounds[id] is String: return
	tracks = d.tracks; backgrounds = d.backgrounds; issue = ""


func commit(next: Dictionary, library: Dictionary) -> String:
	if not issue.is_empty(): return issue
	var text := JSON.stringify({"version":1,"tracks":next,"backgrounds":library})
	if text.to_utf8_buffer().size() > 1024 * 1024: return tr("Custom media library is full.")
	if IOS.enabled and Files.revision(CONFIG,1024*1024) != config_revision:
		return tr("Media settings changed in Files. Reopen the library.")
	var err := Store.write_text(CONFIG,text)
	if err.is_empty():
		if IOS.enabled: config_revision = text.sha256_text()
		var changed := tracks != next
		tracks = next; backgrounds = library
		if changed: music_changed.emit()
	return err


static func pick(image: bool, callback: Callable) -> String:
	if IOS.enabled: return TranslationServer.translate("Import from Files")
	var filters := PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Images;image/png,image/jpeg,image/webp"] if image else ["*.mp3,*.ogg;Audio;audio/mpeg,audio/ogg,application/ogg"])
	var err := DisplayServer.file_dialog_show(TranslationServer.translate("Choose file"),"","",false,DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,filters,callback)
	return "" if err == OK else TranslationServer.translate("File picker unavailable: ") + error_string(err)


static func ogg_complete(b: PackedByteArray) -> bool:
	var pos := 0
	var serial := 0
	var page := 0
	while pos + 27 <= b.size():
		if b.decode_u32(pos) != 0x5367674f or b[pos+4] != 0 or b.decode_u32(pos+18) != page: return false
		var count := b[pos+26]; var data := pos+27+count
		if data > b.size(): return false
		if page == 0:
			if not b[pos+5] & 2 or data+30 > b.size() or b.slice(data,data+7) != PackedByteArray([1,118,111,114,98,105,115]): return false
			serial = b.decode_u32(pos+14)
		elif b.decode_u32(pos+14) != serial: return false
		var end := data
		for i in count: end += b[pos+27+i]
		if end > b.size(): return false
		if b[pos+5] & 4: return page > 0 and end == b.size()
		pos = end; page += 1
	return false


static func decode_audio(b: PackedByteArray, ext: String) -> AudioStream:
	var stream: AudioStream
	if ext == "mp3" and Bank.valid_mp3(b): stream = AudioStreamMP3.load_from_buffer(b)
	elif ext == "ogg" and ogg_complete(b): stream = AudioStreamOggVorbis.load_from_buffer(b)
	if not stream or not is_finite(stream.get_length()) or stream.get_length() <= 0: return null
	var playback := stream.instantiate_playback()
	if not playback: return null
	playback.start()
	var samples := playback.mix_audio(1,mini(256,maxi(1,floori(stream.get_length()*22050))))
	playback.stop()
	if samples.is_empty() or not samples[0].is_finite(): return null
	if stream is AudioStreamMP3: stream.loop = true
	elif stream is AudioStreamOggVorbis: stream.loop = true
	return stream


static func u16be(b: PackedByteArray, i: int) -> int: return b[i]*256+b[i+1]


# Bound allocation before calling a native image decoder (compressed byte size is not a pixel limit).
static func dimensions(b: PackedByteArray, ext: String) -> Vector2i:
	if b.size() < 24: return Vector2i.ZERO
	if ext == "png" and b.slice(0,16) == PackedByteArray([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82]):
		return Vector2i(u16be(b,16)*65536+u16be(b,18),u16be(b,20)*65536+u16be(b,22))
	if ext in ["jpg","jpeg"] and u16be(b,0) == 0xffd8:
		var at := 2
		while at+9 <= b.size() and b[at] == 255:
			if b[at+1] == 255: at += 1; continue
			var length := u16be(b,at+2)
			if length < 2 or at+2+length > b.size(): break
			if b[at+1] in [192,193,194] and length >= 8: return Vector2i(u16be(b,at+7),u16be(b,at+5))
			at += 2+length
	if ext == "webp" and b.decode_u32(0) == 0x46464952 and b.decode_u32(4)+8 == b.size() and b.decode_u32(8) == 0x50424557:
		var at := 12
		while at+8 <= b.size():
			var chunk := b.decode_u32(at); var length := b.decode_u32(at+4); at += 8
			if at+length > b.size(): break
			if chunk == 0x58385056 and (length != 10 or b[at] & 2 or not allowed_size(Vector2i((b.decode_u32(at+4)&0xffffff)+1,(b.decode_u32(at+6)>>8)+1))): break
			if chunk == 0x20385056 and length >= 10: return Vector2i(b.decode_u16(at+6)&16383,b.decode_u16(at+8)&16383)
			if chunk == 0x4c385056 and length >= 5 and b[at] == 47:
				var bits := b.decode_u32(at+1); return Vector2i(1+(bits&16383),1+((bits>>14)&16383))
			at += length+(length&1)
	return Vector2i.ZERO


static func allowed_size(s: Vector2i) -> bool:
	return s.x > 0 and s.y > 0 and s.x <= 4096 and s.y <= 4096 and s.x*s.y <= 8388608


static func read_bytes(path: String, limit: int) -> PackedByteArray:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length() <= 0 or f.get_length() > limit: return PackedByteArray()
	var n := f.get_length()
	if IOS.enabled and (n <= 0 or n > limit): return PackedByteArray()
	var b := f.get_buffer(n)
	return b if b.size() == n and (not IOS.enabled or f.get_length() == n) else PackedByteArray()


static func managed(id: String, image: bool) -> bool:
	if not valid_id(id,IMAGES if image else AUDIO): return false
	var path := (BG_DIR if image else MUSIC_DIR)+id
	if not IOS.enabled: return FileAccess.file_exists(path)
	return Files.revision(path,IMAGE_LIMIT if image else AUDIO_LIMIT) == id.get_basename()


static func audio_stream(id: String) -> AudioStream:
	if not IOS.enabled: return decode_audio(read_bytes(MUSIC_DIR+id,AUDIO_LIMIT),id.get_extension())
	if not valid_id(id,AUDIO): return null
	var n := Files.length(MUSIC_DIR+id)
	if n <= 0 or n > AUDIO_LIMIT or not IOS.reserve(n*2): return null
	var bytes := read_bytes(MUSIC_DIR+id,n)
	var stream := decode_audio(bytes,id.get_extension()) if bytes.size() == n and Files.digest(bytes) == id.get_basename() else null
	IOS.release(n*2)
	return stream


# Decode exactly the validated snapshot, never reopen a Files path in a decoder.
static func decode_picture(bytes: PackedByteArray, ext: String) -> Image:
	var size := dimensions(bytes,ext)
	if not allowed_size(size): return null
	var img := Image.new()
	var err := ERR_INVALID_DATA
	match ext:
		"png":
			if bytes.slice(-12) == PackedByteArray([0,0,0,0,73,69,78,68,174,66,96,130]): err = img.load_png_from_buffer(bytes)
		"jpg","jpeg":
			if u16be(bytes,bytes.size()-2) == 0xffd9: err = img.load_jpg_from_buffer(bytes)
		"webp": err = img.load_webp_from_buffer(bytes)
	return img if err == OK and img.get_size() == size else null


static func bg_texture(id: String) -> Texture2D:
	if IOS.enabled and last_photo and id == last_photo_id and managed(id,true):
		var cached: Texture2D = last_photo.get_ref()
		if cached: return cached
	var image := bg_image(id)
	if not image: return null
	if not IOS.enabled: return ImageTexture.create_from_image(image)
	var cost := IOS.rgba(image.get_size(),image.has_mipmaps())
	if not IOS.reserve(cost*2): return null
	var texture := ImageTexture.create_from_image(image)
	IOS.release(cost*2)
	if not texture or not IOS.admit(texture,cost): return null
	last_photo = weakref(texture); last_photo_id = id
	return texture


static func bg_image(id: String) -> Image:
	if not valid_id(id,IMAGES): return null
	if IOS.enabled:
		var n := Files.length(BG_DIR+id)
		if n <= 0 or n > IMAGE_LIMIT or not IOS.reserve(n): return null
		var bytes := read_bytes(BG_DIR+id,n)
		var image: Image
		var size := dimensions(bytes,id.get_extension())
		if bytes.size() == n and Files.digest(bytes) == id.get_basename() and allowed_size(size):
			var cost := IOS.rgba(size,false)*2
			if IOS.reserve(cost):
				image = decode_picture(bytes,id.get_extension())
				IOS.release(cost)
		IOS.release(n)
		return image
	var path := BG_DIR+id
	if not FileAccess.file_exists(path): return null
	var b := read_bytes(path,IMAGE_LIMIT)
	if not allowed_size(dimensions(b,id.get_extension())): return null
	return Image.load_from_file(path)


func stage_import(path: String, image: bool, n: int, expected: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	var bytes := read_bytes(path,n)
	var sha := Files.digest(bytes)
	if bytes.size() != n or (expected != "" and sha != expected): return {"error":tr("The file changed. Refresh and try again.")}
	if image:
		var size := dimensions(bytes,ext)
		if not allowed_size(size): return {"error":tr("Invalid or oversized image.")}
		var cost := IOS.rgba(size,false)*2
		if not IOS.reserve(cost): return {"error":tr("Not enough memory.")}
		var valid := decode_picture(bytes,ext) != null
		IOS.release(cost)
		if not valid: return {"error":tr("Invalid or oversized image.")}
	elif decode_audio(bytes,ext) == null: return {"error":tr("Invalid or unsupported audio file.")}
	var dir := BG_DIR if image else MUSIC_DIR
	var id := sha+"."+ext
	if not Files.ensure(dir.trim_suffix("/")) or Files.revision(path,n) != sha: return {"error":tr("The file changed. Refresh and try again.")}
	var existing := managed(id,image)
	if not existing:
		var err := Files.write_new(dir+id,bytes)
		if err != OK: return {"error":error_string(err)}
	return {"id":id,"existing":existing}


func import_file(path: String, context := "", expected := "") -> Dictionary:
	if not issue.is_empty(): return {"error":issue}
	var image := context.is_empty(); var ext := path.get_extension().to_lower()
	if IOS.enabled:
		if path.get_base_dir() != Files.IMPORTS or ext not in (IMAGES if image else AUDIO) or (not image and context not in CONTEXTS):
			return {"error":tr("Import from Files")}
		var n := Files.length(path)
		if n <= 0 or n > (IMAGE_LIMIT if image else AUDIO_LIMIT): return {"error":tr("File is empty, inaccessible or too large.")}
		var charge := n if image else n*2
		if not IOS.reserve(charge): return {"error":tr("Not enough memory.")}
		var staged := stage_import(path,image,n,expected)
		IOS.release(charge)
		if staged.has("error"): return staged
		return register_file(path,context,staged.id,staged.existing)
	var b := read_bytes(path,IMAGE_LIMIT if image else AUDIO_LIMIT)
	if b.is_empty(): return {"error":tr("File is empty, inaccessible or too large.")}
	if path.begins_with("content://") and ext not in (IMAGES if image else AUDIO):
		for candidate: String in (IMAGES if image else AUDIO):
			if (allowed_size(dimensions(b,candidate)) if image else (Bank.valid_mp3(b) if candidate == "mp3" else ogg_complete(b))): ext = candidate; break
	var size_px := dimensions(b,ext) if image else Vector2i.ZERO
	if image and (ext not in IMAGES or not allowed_size(size_px)): return {"error":tr("Invalid or oversized image.")}
	if not image and (context not in CONTEXTS or ext not in AUDIO or decode_audio(b,ext) == null): return {"error":tr("Invalid or unsupported audio file.")}
	var dir := BG_DIR if image else MUSIC_DIR
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK: return {"error":error_string(err)}
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(b)
	var id := hash.finish().hex_encode()+"."+ext
	var existing := FileAccess.file_exists(dir+id)
	var tmp := dir+".import-%d-%d.%s" % [OS.get_process_id(),Time.get_ticks_usec(),ext]
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if not f: return {"error":error_string(FileAccess.get_open_error())}
	var written := f.store_buffer(b); f.flush(); err = f.get_error(); f.close()
	var reason := ""
	if not written or err != OK: reason = error_string(err if err != OK else ERR_FILE_CANT_WRITE)
	elif image:
		var decoded := Image.load_from_file(tmp)
		if not decoded or decoded.get_size() != size_px: reason = tr("Invalid or oversized image.")
	if reason.is_empty():
		err = DirAccess.rename_absolute(tmp,dir+id)
		if err != OK: reason = error_string(err)
	if not reason.is_empty():
		err = DirAccess.remove_absolute(tmp)
		return {"error":reason if err == OK else reason+" / "+error_string(err)}
	return register_file(path,context,id,existing)


func register_file(path: String, context: String, id: String, existing: bool) -> Dictionary:
	var image := context.is_empty()
	var dir := BG_DIR if image else MUSIC_DIR
	var label := path.get_file().left(100)
	var reason := ""
	if IOS.enabled and not managed(id,image): reason = tr("File is empty, inaccessible or too large.")
	elif image: reason = commit(tracks,backgrounds.merged({id:label},true))
	else: reason = commit(tracks.merged({context:{"id":id,"name":label}},true),backgrounds)
	if not reason.is_empty() and not existing:
		var err := Files.remove_owned(dir+id,id.get_basename()) if IOS.enabled else DirAccess.remove_absolute(dir+id)
		if err != OK: reason += " / "+error_string(err)
	return {"id":id} if reason.is_empty() else {"error":reason}


func reset_music(context: String) -> String:
	var next := tracks.duplicate(); next.erase(context)
	return commit({} if context == "all" else next,backgrounds)


func remove_bg(id: String) -> String:
	if not backgrounds.has(id) or not valid_id(id,IMAGES): return tr("Unknown background.")
	if not issue.is_empty(): return issue
	var path := BG_DIR+id; var tmp := path+".%d.%d.tmp"%[OS.get_process_id(),Time.get_ticks_usec()]
	if IOS.enabled and (not Files.vacant(tmp) or (not Files.vacant(path) and not managed(id,true))):
		return tr("Background file not found.")
	var staged := FileAccess.file_exists(path)
	if staged:
		var err := DirAccess.rename_absolute(path,tmp)
		if err != OK: return error_string(err)
	var next := backgrounds.duplicate(); next.erase(id)
	var problem := commit(tracks,next)
	if staged:
		if IOS.enabled and (Files.revision(tmp,IMAGE_LIMIT) != id.get_basename() or (not problem.is_empty() and not Files.vacant(path))):
			return tr("Could not save changes.")
		var err := DirAccess.remove_absolute(tmp) if problem.is_empty() else DirAccess.rename_absolute(tmp,path)
		if err != OK: return problem+" "+error_string(err)
	return problem
