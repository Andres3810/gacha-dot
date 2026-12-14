extends RefCounted

# Snapshot-only adapter: every Godot/CLI child receives a new Windows profile.
# Reopen readers get copies of the prior player's data, never a shared APPDATA.
static func copy_data(src: String, dst: String) -> bool:
	var dir := DirAccess.open(src)
	if not dir: return false
	if DirAccess.make_dir_recursive_absolute(dst) != OK: return false
	for file in dir.get_files():
		if dir.is_link(file) or DirAccess.copy_absolute(src.path_join(file),dst.path_join(file)) != OK: return false
	for folder in dir.get_directories():
		if folder in ["logs","shader_cache","pipeline_cache"]: continue
		if dir.is_link(folder) or not copy_data(src.path_join(folder),dst.path_join(folder)): return false
	return true


static func launch(exe: String, src: PackedStringArray, output: Array, stderr: bool, spawn_child: bool) -> int:
	var parent := OS.get_environment("MATRIX_CASE").replace("\\","/").simplify_path()
	if not parent.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(parent) or not FileAccess.file_exists(parent.path_join(".gacha-qa")): return -1
	var child := parent.path_join("c%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(child) != OK: return -1
	var marker := FileAccess.open(child.path_join(".gacha-qa"),FileAccess.WRITE)
	if not marker: return -1
	marker.close()
	var args := src.duplicate(); var godot := exe == OS.get_executable_path()
	var data := ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path().trim_suffix("/")
	var app := OS.get_config_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not data.to_lower().begins_with(app.to_lower()+"/") or not data.to_lower().begins_with(parent.to_lower()+"/"): return -1
	# Window-close QA passes a user:// fixture to several writers/readers. Preserve
	# that explicit test directory, not the child's independent default profile.
	var close_at := args.find("--close-child")
	if close_at >= 0:
		if close_at+4 != args.size() or not args[-1].begins_with("user://"): return -1
		var fixture := ProjectSettings.globalize_path(args[-1]).replace("\\","/").simplify_path()
		if not fixture.to_lower().begins_with(data.to_lower()+"/") or not DirAccess.dir_exists_absolute(fixture): return -1
		args[-1] = fixture
	var child_data := child.path_join(data.substr(app.length()+1))
	var writer := OS.get_environment("MODS_QA_WRITER")
	var capture := args.has("--reopen") or args.has("reader") or args.has("fallback-reader")
	if capture:
		var source := writer if args.has("reader") and not writer.is_empty() else data
		if not source.to_lower().begins_with(parent.to_lower()+"/") or not copy_data(source,child_data): return -1
	if spawn_child and args.has("writer"): OS.set_environment("MODS_QA_WRITER",child_data)
	var log := parent.path_join("child-"+child.get_file()+".log")
	if godot:
		var sep := args.find("--"); sep = args.size() if sep < 0 else sep
		var engine := args.slice(0,sep); var tail := args.slice(sep); var pos := engine.find("--log-file")
		if pos < 0: engine.append_array(["--log-file",log])
		else: engine[pos+1] = log
		if not engine.has("--headless") and not engine.has("--rendering-driver"): engine.append_array(["--rendering-driver","opengl3_angle"])
		engine.append_array(tail); args = engine
	var previous := {}
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP","HOME","USERPROFILE","MATRIX_CASE"]:
		previous[key] = OS.get_environment(key); OS.set_environment(key,child)
	var rc := OS.create_process(exe,args) if spawn_child else OS.execute(exe,args,output,stderr)
	for key: String in previous: OS.set_environment(key,previous[key])
	return rc


static func execute(args: PackedStringArray, output: Array, stderr := false) -> int:
	return launch(OS.get_executable_path(),args,output,stderr,false)


static func spawn(args: PackedStringArray) -> int:
	return launch(OS.get_executable_path(),args,[],false,true)


static func cli(exe: String, args: PackedStringArray, output: Array) -> int:
	return launch(exe,args,output,false,false)
