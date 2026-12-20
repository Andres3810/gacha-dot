extends SceneTree

const Bundle = preload("res://common/bundle.gd")
const Bank = Bundle.AudioBank
const Manager = preload("res://common/audio_manager.gd")
const Nav = preload("res://hub/navigation.gd")
const Store = preload("res://common/local_store.gd")
const Fixture = preload("res://tests/gdext_parity.gd")
var failures := 0
var temp: DirAccess
var folder := ""
var external := false
var audio: Manager
var settings := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func write_json(name: String, data: Dictionary) -> void:
	check(Store.write_text(folder.path_join(name), JSON.stringify(data)).is_empty(), "Escribir " + name)


func fixture() -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(44100)
	for i in samples.size(): samples[i] = int(12 * sin(i * 0.05)) & 255
	wav.data = samples
	# MPEG-1 Layer III, 128 kbit/s, 44100 Hz; side information y espectro nulos.
	var frame := PackedByteArray([255,251,144,0])
	frame.resize(417)
	var index := {"schema_version":1, "source_swf_sha256":Bank.SOURCE, "sounds":[], "tag_counts":{}, "stream_status":"absent"}
	for key: String in Bank.COUNTS: index.tag_counts[key] = 0
	var manifest := {"schema_version":1, "source_swf_sha256":Bank.SOURCE, "scale":1, "modules":{"audio":{"index":"index.json"}}}
	for id: int in Bank.MUSIC.keys() + Bank.EFFECT.keys() + [40]:
		var music_role := Bank.MUSIC.has(id)
		wav.mix_rate = 11025 if music_role else 22050
		if music_role:
			var long_tone := PackedByteArray()
			long_tone.resize(11025 * 60)
			wav.data = long_tone
		else: wav.data = samples
		var mp3 := id == 55
		var file := "%d.%s" % [id, "mp3" if mp3 else "wav"]
		var path := folder.path_join(file)
		if mp3:
			var out := FileAccess.open(path, FileAccess.WRITE)
			for i in 24: out.store_buffer(frame)
			out.close()
		else: check(wav.save_to_wav(path) == OK, "Crear WAV")
		var music := Bank.MUSIC.has(id)
		index.sounds.append({"id":id, "symbol":null, "category":null if id == 40 else ("bgm" if music else "sfx"),
			"role":Bank.MUSIC.get(id, Bank.EFFECT.get(id)), "codec_id":2 if mp3 else 3, "bits":16 if mp3 else 8,
			"channels":2 if mp3 else 1, "sample_count":27648 if mp3 else wav.data.size(), "sample_rate":44100 if mp3 else wav.mix_rate,
			"timeline_ref":false, "format":file.get_extension(), "file":file, "sha256":FileAccess.get_sha256(path)})
	index.tag_counts.DefineSound = index.sounds.size()
	write_json("index.json", index)
	write_json("bundle.json", manifest)
	var b := Bundle.new()
	check(b.open_audio(folder) and b.audio != null and b.audio.roles.size() == 50 and b.audio.streams[55] is AudioStreamMP3, "Validar MP3/WAV y cachear por ID/rol: " + b.error)
	check(temp.rename("55.mp3", "held") == OK, "Apartar MP3")
	check(not b.open_audio(folder) and b.audio == null and not b.audio_issue.is_empty(), "Archivo ausente descarta toda la caché anterior")
	if Nav.can_use(&"CharaEngine"):
		write_json("leaves.json", {"schemaVersion":1, "swfSha256":Bank.SOURCE, "assets":{}, "unsupported":{}})
		write_json("tree.json", {"schemaVersion":2, "swfSha256":Bank.SOURCE, "rootSymbolId":1,
			"timelines":[Fixture.timeline(1, [[]])]})
		var visual := manifest.duplicate(true)
		visual.modules.combat = {"leaf_assets":"leaves.json", "timelines":{"arena":"tree.json"}}
		write_json("bundle.json", visual)
		check(b.open_combat(folder) and b.audio == null and b.modules.has("combat") and not b.modules.has("audio") and not b.audio_issue.is_empty(), "Audio defectuoso no bloquea un módulo visual válido: " + b.error)
		write_json("bundle.json", manifest)
	check(Store.write_text(folder.path_join("55.mp3"), "not MPEG").is_empty(), "Simular MP3 corrupto")
	check(not b.open_audio(folder) and b.audio_issue.contains("SHA-256"), "Detectar alteración de bytes")
	var bad := index.duplicate(true)
	for row: Dictionary in bad.sounds:
		if row.id == 55: row.sha256 = FileAccess.get_sha256(folder.path_join("55.mp3"))
	write_json("index.json", bad)
	check(not b.open_audio(folder) and b.audio_issue.contains("Wrong format"), "Cabecera corrupta incluso con hash coincidente")
	check(temp.remove("55.mp3") == OK and temp.rename("held", "55.mp3") == OK, "Restituir MP3 sintético")
	bad = index.duplicate(true)
	bad.sounds[-1].role = "whack_duck"
	bad.sounds[-1].category = "sfx"
	write_json("index.json", bad)
	check(not b.open_audio(folder), "No permitir disparar el ID no acreditado 40")
	bad = index.duplicate(true)
	bad.sounds[0].file = "../30.wav"
	write_json("index.json", bad)
	check(not b.open_audio(folder), "No salir de la carpeta del índice")
	write_json("index.json", index)
	var partial := manifest.duplicate(true)
	partial.modules = {"character":{}}
	write_json("bundle.json", partial)
	check(b.open_audio(folder) and b.audio == null and b.audio_issue.is_empty(), "Arranque directo sin audio no fuerza ningún árbol")
	write_json("bundle.json", manifest)


func repeat_budget() -> void:
	var probe := Manager.new()
	probe.prefs_path = temp.get_current_dir().path_join("unwritten.json")
	root.add_child(probe)
	var bank := Bank.new()
	var tiny := AudioStreamWAV.new()
	tiny.mix_rate = 22050
	var bytes := PackedByteArray()
	bytes.resize(441)
	tiny.data = bytes
	bank.roles["title"] = 30; bank.streams[30] = tiny
	probe.bind(bank); probe.play_music("title")
	check(probe.remaining == 999, "Presupuesto musical finito de 999")
	probe.remaining = 2
	for i in 120:
		if not probe.remaining: break
		await create_timer(0.02).timeout
	check(probe.remaining == 0 and not probe.music.playing, "Dos finales naturales agotan el presupuesto sin loop infinito")
	probe.free()


func isolate(node: Node) -> void:
	if "bundle" in node: node.bundle.config_path = temp.get_current_dir().path_join("remember.json")
	if "store" in node: node.store.save_path = temp.get_current_dir().path_join("slots.dat")


func arrived(path: String) -> bool:
	for i in 20:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path: return true
	return check(false, "No se llegó a " + path)


func layout() -> void:
	var panel: Control = current_scene.get_node("%OptionsPanel")
	for resolution in [Vector2i(1180,760), Vector2i(1280,720)]:
		root.size = resolution
		for i in 4: await process_frame
		var rect := panel.get_global_rect()
		check(panel.is_visible_in_tree() and Rect2(Vector2.ZERO, resolution).grow(0.01).encloses(rect) and panel.get_node("Routes").get_global_rect().end.y <= current_scene.options_navigation.buttons.home.get_global_rect().position.y, "Options controls stay above their own navigation at %s" % resolution)
		var previous := rect.position.y
		for control: Control in panel.get_node("Settings/Options").get_children():
			var bounds := control.get_global_rect()
			check(rect.encloses(bounds) and bounds.position.y >= previous, "Opciones sin recorte/solapamiento: " + control.name)
			previous = bounds.end.y
			if control is HBoxContainer:
				var mute: Control = control.get_child(0)
				var slider: Control = control.get_child(1)
				check(bounds.encloses(slider.get_global_rect()) and bounds.encloses(mute.get_global_rect()) and not mute.get_global_rect().intersects(slider.get_global_rect()), "Slider y mute independientes")


func latest(role: String) -> bool:
	var player := audio.effects[posmod(audio.next_effect - 1, Manager.POOL_SIZE)]
	return player.playing and player.stream == audio.bank.streams[audio.bank.roles[role]]


func music(role: String) -> bool:
	return audio.music.playing and audio.track == role and audio.music.stream == audio.bank.streams[audio.bank.roles[role]]


func preferences() -> void:
	var probe := Manager.new()
	probe.prefs_path = settings
	root.add_child(probe)
	check(probe.prefs.bgm == 37 and probe.prefs.sfx == 23 and probe.prefs.mute_sfx and not probe.prefs.mute_bgm, "Restaurar las cuatro preferencias al recrear el gestor")
	var refs := [weakref(probe), weakref(probe.music), weakref(probe.effects[0])]
	probe.free()
	check(refs.all(func(r): return r.get_ref() == null), "Liberar gestor y players")
	check(Store.write_text(settings, "{").is_empty(), "Preparar preferencias corruptas")
	probe = Manager.new()
	probe.prefs_path = settings
	root.add_child(probe)
	check(not probe.preference_issue.is_empty() and probe.prefs.bgm == 100 and not probe.prefs.mute_sfx and FileAccess.get_file_as_string(settings) == "{", "Config corrupta no se sobrescribe al abrir")
	probe.free()


func games() -> void:
	for title: String in Nav.GAMES:
		var path: String = Nav.GAMES[title][0]
		current_scene.open_game(title)
		if not await arrived(path): return
		var ui = current_scene
		ui.set_process(false)
		var dt := 1.0 / 32
		if title != "Battle": ui.tick_hz = 32
		match title:
			"Mascot Whack!":
				check(music("battle_2"), "BGM Whack")
				ui.seed = 472
				ui.start_run()
				for i in 300:
					var hit := false
					for h: Dictionary in ui.last_holes:
						if h.kind != "empty":
							ui.queue_hit(h.id); ui.queue_hit(h.id)
							ui._process(dt)
							hit = check(latest({"duck":"whack_duck", "mascot_a":"whack_bella", "mascot_b":"whack_usa"}[h.kind]), "Whack: objetivo aceptado")
							break
					if hit: break
					ui._process(dt)
				check(audio.next_effect != 0, "Whack emitió SFX")
			"Lemo & Yuni Dance!":
				check(music("battle_2"), "BGM baile")
				ui.begin(ui.session.start("easy", 472))
				for i in 200:
					if ui.board.state == "response": break
					ui._process(dt)
				if not check(ui.board.state == "response", "Baile abrió la entrada"): return
				ui.press_note("left", ui.board.left.targets[0]); check(latest("drop"), "Baile: acierto 71")
				ui.press_note("right", 1 + ui.board.right.targets[0] % 4); check(latest("dance_miss"), "Baile: error 54")
				ui._process(dt); check(latest("dance_round_clear"), "Baile: fin de ronda 53")
			"Memory Match":
				check(music("cutscene_1"), "BGM Memory")
				ui.begin(ui.session.start("easy", 472)); ui._process(113 * dt)
				ui.press(0); check(latest("memory_flip"), "Memory: giro válido")
				var cursor := audio.next_effect
				ui.press(0); check(audio.next_effect == cursor, "Memory: no repetir giro rechazado")
				for card: Dictionary in ui.board.cards:
					if card.index != 0 and card.face_id == ui.board.cards[0].face_id: ui.press(card.index); break
				ui._process(2 * dt); check(latest("memory_pair"), "Memory: par resuelto en check")
			"Usagi vs. Neko":
				check(music("battle_1"), "BGM Usagi")
				ui.start_run(); ui.send("fire"); check(audio.next_effect == 0, "Puerta inicial cerrada")
				ui._process(52 * dt); ui.send("fire"); check(latest("usagi_shot"), "Usagi: disparo aceptado")
				ui.send("reload"); check(latest("usagi_reload"), "Usagi: recarga")
			"Battle":
				check(music("title"), "Ficha de combate no solicita batalla")
				ui.select_stage(); ui.start_attempt(false); ui.advance()
				check(music("battle_1") and latest("wave_1"), "Primera onda de Historia")
				ui.advance(); ui.advance(); ui.advance()
				var hit := false
				for player in audio.effects:
					for id in [60,61,62,78,79]:
						if player.stream == audio.bank.streams[id]: hit = true
				check(hit, "Variante de impacto solicitada por la sesión")
				ui.confirm_exit(true); ui.advance()
				check(music("defeat") and audio.remaining == 1, "Derrota corta en música")
		if external: print("MP3 / ", title, ": BGM y evento de sesión")
		ui.get_node("%BackToHub").pressed.emit()
		if not await arrived(Nav.HOME): return
		check(music("title"), "Restaurar Home desde " + title)


func run() -> void:
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	temp = DirAccess.create_temp("viewer-audio-")
	folder = temp.get_current_dir()
	var args := OS.get_cmdline_user_args()
	Nav.load_native_if_present()
	external = args.size() == 2 and args[0] == "--external-bundle"
	if external: folder = args[1]
	else:
		fixture()
		await repeat_budget()
	var native := not "--without-dll" in args
	check(Nav.can_use(&"CharaEngine") == native, "Perfil de DLL correcto")
	audio = root.get_node("ViewerAudio")
	settings = "user://audio-test-%d.json" % OS.get_process_id()
	audio.prefs_path = settings
	var config := temp.get_current_dir().path_join("remember.json")
	check(Store.write_text(config, JSON.stringify({"folder":folder})).is_empty(), "Recordar carpeta de prueba")
	node_added.connect(isolate)
	set_meta(Nav.FROM_MENU, true)
	change_scene_to_file(Nav.HOME)
	if not await arrived(Nav.HOME): quit(1); return
	var home = current_scene
	home.get_node("%Options").pressed.emit()
	await layout()
	var slots: String = home.store.save_path
	var slot_hash := FileAccess.get_sha256(slots) if FileAccess.file_exists(slots) else ""
	home.get_node("%BGM").value = 37; home.get_node("%SFX").value = 23; home.get_node("%MuteSFX").button_pressed = true
	preferences()
	check((FileAccess.get_sha256(slots) if FileAccess.file_exists(slots) else "") == slot_hash, "Preferencias no escriben los slots")
	if not native:
		check(audio.bank == null and not audio.music.playing and home.get_node("%AudioStatus").text == "Sound unavailable.", "Sin DLL: silencio y controles operativos")
	elif check(audio.bank != null, "Home: " + home.get_node("%BundleStatus").text + " · " + home.get_node("%AudioStatus").text):
		if external:
			check(audio.bank.streams.size() == 73 and audio.bank.roles.size() == 50, "73 MP3, 50 roles")
			for stream in audio.bank.streams.values():
				var decoded: AudioStreamPlayback = stream.instantiate_playback()
				decoded.start()
				check(stream is AudioStreamMP3 and decoded.mix_audio(1.0, 128).size() == 128, "Decodificar muestras del MP3 real")
				decoded.stop()
			print("MP3 / Home: 73 streams, 50 roles y muestras decodificadas")
		check(music("title") and is_equal_approx(audio.music.volume_db, linear_to_db(0.37)), "BGM y ganancia")
		home.get_node("%BGM").value = 0; check(not audio.music.playing, "0% es silencio total")
		home.get_node("%BGM").value = 37; home.get_node("%MuteBGM").button_pressed = true
		check(not audio.music.playing, "Mute BGM corta el canal")
		home.get_node("%MuteBGM").button_pressed = false; check(music("title"), "Reactivar BGM solicita título")
		audio.effect("ui_click"); check(audio.next_effect == 0, "Mute SFX no consume voces")
		home.get_node("%MuteSFX").button_pressed = false
		home.get_node("%Slots").get_child(1).pressed.emit(); check(latest("ui_click"), "Cambio aceptado de slot")
		home.close_panel(); check(latest("ui_close"), "Cerrar panel")
		for i in 20: audio.effect("ui_click")
		check(audio.effects.size() == Manager.POOL_SIZE and audio.get_child_count() == 1 + Manager.POOL_SIZE and latest("ui_click"), "Pool acotado")
		var playback := weakref(audio.music.get_stream_playback()) as WeakRef
		home.open_editor(home.CUSTOMIZER)
		if not await arrived(home.CUSTOMIZER): quit(1); return
		check(playback.get_ref() == audio.music.get_stream_playback(), "Home → Personalizador no reinicia el canal")
		var search: LineEdit = current_scene.get_node("%Search")
		search.text = "shirtRgb1"; search.text_changed.emit(search.text)
		current_scene.get_node("%Palette").get_child(1).pressed.emit()
		check(latest("ui_click"), "Color aceptado en el Personalizador")
		current_scene.open_editor(Nav.HOME)
		if not await arrived(Nav.HOME): quit(1); return
		check(playback.get_ref() == audio.music.get_stream_playback(), "Personalizador → Home no reinicia el canal")
		await games()
		current_scene.get_node("%Options").pressed.emit()
		current_scene.get_node("%BackToHub").pressed.emit()
		if not await arrived(Nav.HUB): quit(1); return
		check(music("title") and current_scene.bundle.modules.has("audio"), "Hub conserva el banco de Home y restaura el título")
		Nav.open_destination(self, Nav.HOME, false)
		if not await arrived(Nav.HOME): quit(1); return
		var stream_ref := weakref(audio.music.stream) as WeakRef
		var bank_ref := weakref(audio.bank) as WeakRef
		current_scene.clear_folder()
		for i in 50:
			if stream_ref.get_ref() == null: break
			await create_timer(0.02).timeout
		check(not audio.music.playing and audio.music.stream == null and audio.bank == null, "Limpiar detiene BGM y desconecta el banco")
		check(bank_ref.get_ref() == null, "Limpiar libera el banco")
		check(stream_ref.get_ref() == null, "Limpiar libera el stream tras drenarse el mezclador")
		check(current_scene.get_node("%AudioStatus").text == "Sound unavailable.", "Estado sin módulo")
	unload_current_scene()
	for i in 4: await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before == 0 and after == 0, "Huérfanos al cerrar audio")
	check(DirAccess.remove_absolute(settings) == OK, "Limpiar preferencias de prueba")
	temp = null
	print("Audio %s (%s): %d fallo(s), %d -> %d huérfanos" % ["MP3 externo" if external else "sintético", DisplayServer.get_name(), failures, before, after])
	quit(1 if failures else 0)
