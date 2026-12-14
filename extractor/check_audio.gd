extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Indicar la ruta absoluta al indice de audio tras --")
		quit(1)
		return
	var index = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not index is Dictionary or not index.get("sounds") is Array:
		push_error("Indice de audio ilegible")
		quit(1)
		return
	var loaded := 0
	for row in index.sounds:
		if row.has("diagnostic"):
			continue
		var path := args[0].get_base_dir().path_join(row.file)
		var stream: AudioStream
		match row.format:
			"mp3": stream = AudioStreamMP3.load_from_file(path)
			"wav": stream = AudioStreamWAV.load_from_file(path)
		if not stream or stream.get_length() <= 0:
			push_error("No se pudo cargar: " + path)
			quit(1)
			return
		var playback := stream.instantiate_playback()
		playback.start()
		if playback.mix_audio(1.0, 32).is_empty():
			push_error("No hay muestras decodificadas: " + path)
			quit(1)
			return
		playback.stop()
		loaded += 1
	print("Audio: %d streams cargados y decodificados" % loaded)
	quit(0)
