extends HBoxContainer

const DrawData = preload("res://scripts/draw_data.gd")
const Stage = preload("res://scripts/stage.gd")
const Navigation = preload("res://hub/navigation.gd")
const CONFIG := "user://viewer_config.json"
const OUTPUT := "user://last_drawlist.json"
const EXTENSION := "res://native/chara.gdextension"

@onready var panel: VBoxContainer = %Panel
@onready var stage: Stage = $Stage
var fields: Dictionary[String, LineEdit] = {}
var pose: SpinBox
var shirt: SpinBox
var status := Label.new()
var diagnostics := TextEdit.new()
var tree := Tree.new()
var detail := Label.new()
var config_notice: Label
var native_engine: RefCounted
var native_options := {}


func _ready() -> void:
	var args := Navigation.launch_args(get_tree())
	label(panel, "Gacha Dot").add_theme_font_size_override("font_size", 22)
	if args.is_empty():
		file_controls()
	else:
		label(panel, "Native mode · game engine")
		button(panel, "Recompose and reload leaves  [R]", reload_native)
	panel.add_child(HSeparator.new())
	var tools := HBoxContainer.new()
	panel.add_child(tools)
	button(tools, "Center [F]", stage.fit)
	var bg := OptionButton.new()
	for option in ["Dark", "Light", "Checkered"]:
		bg.add_item(option)
	tools.add_child(bg)
	bg.item_selected.connect(func(index: int): stage.background = index; stage.queue_redraw())
	var origin := CheckButton.new()
	origin.text = "Origin"
	origin.button_pressed = true
	tools.add_child(origin)
	origin.toggled.connect(func(on: bool): stage.origin_visible = on; stage.overlay.queue_redraw())
	var filter_row := HBoxContainer.new()
	panel.add_child(filter_row)
	label(filter_row, "Filter:")
	var filter := OptionButton.new()
	filter.add_item("Linear (mipmaps)")
	filter.add_item("Nearest")
	filter_row.add_child(filter)
	filter.item_selected.connect(func(index: int): stage.set_nearest(index == 1))
	var masks := CheckButton.new()
	masks.text = "Apply masks"
	masks.button_pressed = true
	panel.add_child(masks)
	masks.toggled.connect(set_masks)
	label(panel, "Pan: middle or right button · Zoom: wheel")
	panel.add_child(HSeparator.new())
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = "Choose a batch and its DrawList to begin."
	panel.add_child(status)
	diagnostics.editable = false
	diagnostics.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	diagnostics.custom_minimum_size.y = 86
	panel.add_child(diagnostics)
	label(panel, "Items by Z · check to show")
	tree.hide_root = true
	tree.custom_minimum_size.y = 176
	panel.add_child(tree)
	tree.item_selected.connect(select_item)
	tree.item_edited.connect(toggle_item)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(detail)
	if args.is_empty():
		restore_config()
	elif not open_native(args):
		push_error(status.text)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)
	else:
		print("gdext: ", status.text)


func file_controls() -> void:
	config_notice = Label.new()
	pose = SpinBox.new()
	shirt = SpinBox.new()
	path_field(panel, "folder", "Folder with leaf-assets.json", FileDialog.FILE_MODE_OPEN_DIR)
	path_field(panel, "draw", "DrawList JSON", FileDialog.FILE_MODE_OPEN_FILE, "*.json")
	button(panel, "Load / Reload  [R]", reload_batch)
	panel.add_child(config_notice)
	config_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	config_notice.hide()
	var toggle := CheckButton.new()
	toggle.text = "Generate with chara-cli"
	panel.add_child(toggle)
	var cli := VBoxContainer.new()
	panel.add_child(cli)
	cli.hide()
	toggle.toggled.connect(cli.set_visible)
	path_field(cli, "cli", "chara-cli executable (trusted)", FileDialog.FILE_MODE_OPEN_FILE)
	path_field(cli, "timelines", "Timelines v2", FileDialog.FILE_MODE_OPEN_FILE, "*.json")
	var selectors := HBoxContainer.new()
	cli.add_child(selectors)
	selector(selectors, "Pose", pose, 1, 603)
	selector(selectors, "Shirt", shirt, 0, 97)
	button(cli, "Compose and load", compose)


func label(parent: Control, text: String) -> Label:
	var node := Label.new()
	node.text = text
	parent.add_child(node)
	return node


func button(parent: Control, text: String, action: Callable) -> void:
	var node := Button.new()
	node.text = text
	node.pressed.connect(action)
	parent.add_child(node)


func path_field(parent: Control, key: String, title: String, mode: FileDialog.FileMode, filter := "") -> void:
	label(parent, title)
	var row := HBoxContainer.new()
	parent.add_child(row)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.placeholder_text = "Local path…"
	row.add_child(edit)
	fields[key] = edit
	edit.text_changed.connect(func(_value: String): save_config())
	button(row, "…", browse.bind(edit, title, mode, filter))


func browse(edit: LineEdit, title: String, mode: FileDialog.FileMode, filter: String) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.title = title
	if not filter.is_empty():
		dialog.add_filter(filter)
	var current := edit.text.strip_edges()
	if not current.is_empty():
		var directory := current if mode == FileDialog.FILE_MODE_OPEN_DIR else current.get_base_dir()
		if DirAccess.dir_exists_absolute(directory):
			dialog.current_dir = directory
	var choose := func(path: String):
		edit.text = path
		save_config()
		dialog.queue_free()
	dialog.file_selected.connect(choose)
	dialog.dir_selected.connect(choose)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.75)


func selector(row: Control, title: String, spin: SpinBox, low: int, high: int) -> void:
	label(row, title)
	spin.min_value = low
	spin.max_value = high
	spin.value = 1
	row.add_child(spin)


func config_error(message: String) -> void:
	config_notice.text = message
	config_notice.visible = not message.is_empty()


func restore_config() -> void:
	if not FileAccess.file_exists(CONFIG):
		return
	var reader := DrawData.new()
	var paths := reader.read_object(CONFIG)
	if not reader.error.is_empty():
		config_error(reader.error)
		return
	for key in fields:
		if paths.get(key) is String:
			fields[key].text = paths[key]
		elif paths.has(key):
			config_error(tr("Settings: the path for %s is not text.") % key)


func save_config() -> void:
	var paths := {}
	for key in fields:
		paths[key] = fields[key].text.strip_edges()
	var file := FileAccess.open(CONFIG, FileAccess.WRITE)
	if file == null:
		config_error(tr("Could not save %s: %s") % [CONFIG, error_string(FileAccess.get_open_error())])
	elif not file.store_string(JSON.stringify(paths)):
		config_error(tr("Error writing %s: %s") % [CONFIG, error_string(file.get_error())])
	else:
		config_error("")


func load_error(message: String) -> bool:
	tree.clear()
	detail.text = ""
	diagnostics.text = ""
	stage.clear_batch()
	status.text = message
	return false


func open_native(args: PackedStringArray) -> bool:
	native_engine = null
	native_options.clear()
	for i in range(0, args.size(), 2):
		var flag := args[i]
		if flag not in Navigation.INSPECTOR_FLAGS:
			return load_error("Unknown native argument. Use --timelines, --leaves, --offline-code, --offline-file or --compat.")
		if native_options.has(flag) or i + 1 == args.size():
			return load_error(tr("Option repeated or without a value: %s") % flag)
		native_options[flag] = args[i + 1]
	if native_options.get("--timelines", "").is_empty() or native_options.get("--leaves", "").is_empty():
		return load_error("Native mode needs --timelines and --leaves (a folder with leaf-assets.json).")
	if native_options.has("--offline-code") == native_options.has("--offline-file"):
		return load_error("Choose a single input: --offline-code or --offline-file.")
	var loaded := GDExtensionManager.load_extension(EXTENSION)
	if loaded not in [GDExtensionManager.LOAD_STATUS_OK, GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] or not ClassDB.can_instantiate(&"CharaEngine") or not ClassDB.class_has_method(&"CharaEngine", &"load_timelines"):
		return load_error("The game engine is unavailable. Build gdext or open the Inspector without arguments to load a DrawList JSON.")
	native_engine = ClassDB.instantiate(&"CharaEngine")
	var result: Dictionary = native_engine.call(&"load_timelines", native_options["--timelines"])
	if not result.ok:
		return load_error(result.error)
	return reload_native()


func reload_native() -> bool:
	if native_engine == null or not native_engine.call(&"is_timelines_loaded"):
		return load_error("No timelines are loaded. Check the launch arguments.")
	var compat: String = native_options.get("--compat", "")
	var result: Dictionary
	if native_options.has("--offline-file"):
		result = native_engine.call(&"compose_offline_file", native_options["--offline-file"], compat)
	else:
		result = native_engine.call(&"compose_offline", native_options["--offline-code"], compat)
	if not result.ok:
		return load_error(result.error)
	var data := DrawData.new()
	if not data.load_draw_list(native_options["--leaves"], result.draw_list):
		return load_error(data.error)
	display_batch(data)
	return true


func reload_batch() -> void:
	var data := DrawData.new()
	var folder := fields.folder.text.strip_edges()
	var draw_path := fields.draw.text.strip_edges()
	if folder.is_empty() or draw_path.is_empty():
		load_error("The batch folder or the DrawList path is missing.")
		return
	if not data.load_batch(folder, draw_path):
		load_error(data.error)
		return
	display_batch(data)


func display_batch(data: DrawData) -> void:
	tree.clear()
	detail.text = ""
	stage.display(data)
	var root := tree.create_item()
	for i in data.items.size():
		var cmd: Dictionary = data.items[i]
		var key := str(int(cmd.symbol_id))
		var row := tree.create_item(root)
		row.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		row.set_checked(0, true)
		row.set_editable(0, true)
		row.set_metadata(0, i)
		var tag := ""
		if data.unsupported.has(key):
			tag = " · unsupported"
		elif data.missing.has(key):
			tag = tr(" · no texture")
		elif not cmd.masks.is_empty():
			tag = tr(" · mask")
		row.set_text(0, "Z %d   ·   ID %s%s" % [i, key, tag])
	refresh_report()


func refresh_report() -> void:
	var data := stage.batch
	if data == null:
		return
	var lines := data.warnings.duplicate()
	for key in data.unsupported:
		lines.append("unsupported %s: %s" % [key, data.unsupported[key]])
	for key in data.missing:
		lines.append("ID %s: %s" % [key, data.missing[key]])
	var skipped := 0
	for i in data.items.size():
		if stage.apply_masks and stage.sprites[i] and not data.items[i].masks.is_empty() and stage.mask_status(i) != "applied":
			skipped += 1
			lines.append(tr("Z %d hidden: %s (%s)") % [i, tr(stage.mask_status(i)), data.items[i].masks])
	var summary := tr("Pose %d · Shirt %d · %d draw calls\nUnsupported (batch): %d · Missing textures: %d") % [
		int(data.parameters.pose), int(data.parameters.shirt), data.items.size(), data.unsupported.size(), data.missing.size()]
	if skipped:
		summary += tr("\n%d item(s) without a verifiable clip; hidden.") % skipped
	if data.hash_mismatch:
		summary = tr("WARNING: swfSha256 does not match.\n") + summary
	status.text = summary
	diagnostics.text = "\n".join(lines)


func set_masks(on: bool) -> void:
	stage.apply_masks = on
	stage.refresh_masks()
	refresh_report()
	select_item()


func select_item() -> void:
	var row := tree.get_selected()
	if row == null or stage.batch == null:
		return
	var i: int = row.get_metadata(0)
	stage.selected = i
	stage.overlay.queue_redraw()
	var cmd: Dictionary = stage.batch.items[i]
	var key := str(int(cmd.symbol_id))
	var entry: Dictionary = stage.batch.assets.get(key, {})
	detail.text = tr("Z %d · symbol_id %s · is_image %s\nPNG: %s\nInstance path/label: not exported\nM [a,b,c,d,tx,ty]: %s\nRGBA mul: %s\nRGBA add (bytes): %s\nMasks: %s · %s") % [
		i, key, cmd.is_image, entry.get("png", "—"), [cmd.matrix.a, cmd.matrix.b, cmd.matrix.c, cmd.matrix.d, cmd.matrix.tx, cmd.matrix.ty],
		cmd.color_transform.multipliers, cmd.color_transform.offsets, cmd.masks, tr(stage.mask_status(i))]


func toggle_item() -> void:
	var row := tree.get_edited()
	var i: int = row.get_metadata(0)
	stage.enabled[i] = row.is_checked(0)
	stage.update_item(i)


func compose() -> void:
	save_config()
	var exe := fields.cli.text.strip_edges()
	var timelines := fields.timelines.text.strip_edges()
	if not exe.is_absolute_path() or not FileAccess.file_exists(exe) or not FileAccess.file_exists(timelines):
		status.text = "To compose, choose the local executable and existing timelines."
		return
	var output := ProjectSettings.globalize_path(OUTPUT)
	var args := PackedStringArray(["compose", timelines, "--pose", str(int(pose.value)), "--shirt", str(int(shirt.value)), "--format", "json", "--out", output])
	var messages := []
	var code := OS.execute(exe, args, messages, true)
	if code != 0:
		status.text = tr("chara-cli exited with code %d; the view was not reloaded.") % code
		diagnostics.text = "\n".join(messages)
		return
	fields.draw.text = output
	save_config()
	reload_batch()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed() and not event.alt_pressed:
		match event.keycode:
			KEY_R:
				if fields.is_empty():
					reload_native()
				else:
					reload_batch()
			KEY_F: stage.fit()
			_: return
		get_viewport().set_input_as_handled()
