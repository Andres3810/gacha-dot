@tool
extends EditorPlugin

class RawExport extends EditorExportPlugin:
	const ROOT := "res://embedded_data"

	func _get_name() -> String: return "RawGameData"

	func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if not DirAccess.dir_exists_absolute(ROOT): return
		if not FileAccess.file_exists(ROOT + "/.gdignore") or not FileAccess.file_exists(ROOT + "/bundle.json"):
			get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Game data", "Staging requires .gdignore and bundle.json")
			return
		collect(ROOT)

	func collect(folder: String) -> void:
		var dir := DirAccess.open(folder)
		if not dir:
			get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Game data", "Cannot open " + folder); return
		for name in dir.get_directories():
			if dir.is_link(name): get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Game data", "Refusing link: " + name)
			else: collect(folder.path_join(name))
		for name in dir.get_files():
			if name == ".gdignore": continue
			if dir.is_link(name) or name.get_extension() not in ["json", "png", "webp", "mp3", "wav", "ttf"]:
				get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Game data", "Unexpected file: " + name); continue
			var path := folder.path_join(name)
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.is_empty(): get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Game data", "Empty or unreadable: " + path)
			else: add_file(path, bytes, false)

var exporter := RawExport.new()

func _enter_tree() -> void: add_export_plugin(exporter)
func _exit_tree() -> void: remove_export_plugin(exporter)
