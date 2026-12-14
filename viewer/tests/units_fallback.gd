extends "res://tests/home_bundle_persistence_gdext.gd"


func run() -> void:
	var base := OS.get_environment("UNITS_QA_ROOT").replace("\\","/").simplify_path().to_lower().trim_suffix("/")
	if not check(base.is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(base) and OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base+"/") and FileAccess.file_exists(base.path_join(".units-qa")),"Isolated profile required"): quit(1); return
	var no_dll := "--without-dll" in OS.get_cmdline_user_args()
	Navigation.load_native_if_present()
	if not check(Navigation.can_use(&"UnitsSession") != no_dll,"Unexpected DLL availability"): quit(1); return
	temp = DirAccess.create_temp("units-legacy-"); folder=temp.get_current_dir()
	if not no_dll and not fixture(): quit(1); return
	var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var home = HOME.instantiate(); root.add_child(home); current_scene=home
	if not no_dll:
		home.select_folder(folder,false)
		check(home.bundle.folder==folder and not home.bundle.modules.has("units"),"Legacy v1 opens without Units")
	var configured: WeakRef = weakref(home.bundle); var inventory: Dictionary = home.economy.data.duplicate(true)
	for locale in ["en","es"]:
		root.get_node("I18n").choose(locale); await process_frame
		home.get_node("%Units").pressed.emit(); await process_frame
		var message := tr("Units is unavailable.") if no_dll else tr("Select game data that includes Units.")
		check(current_scene==home and home.bundle==configured.get_ref() and home.get_node("%Toast").text==message and home.economy.data==inventory and not FileAccess.file_exists(home.economy.path),"Fallback without purchase or reload: "+locale)
	home.free(); temp=null; await process_frame
	var end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(configured.get_ref()==null and baseline==0 and end==0,"Release fallback")
	print("UNITS_FALLBACK failures=%d orphans=%d->%d"%[failures,baseline,end]); quit(int(failures>0))
