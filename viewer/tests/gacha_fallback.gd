extends "res://tests/home_bundle_persistence_gdext.gd"


func run() -> void:
	var app := OS.get_environment("GACHA_QA_ROOT").replace("\\","/").simplify_path().to_lower().trim_suffix("/")
	if not check(app.is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(app) and OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower().begins_with(app+"/") and FileAccess.file_exists(app.path_join(".gacha-qa")),"Refusing a non-isolated economy"): quit(1); return
	var empty := "--without-dll" in OS.get_cmdline_user_args()
	Navigation.load_native_if_present()
	if not check(Navigation.can_use(&"GachaSession") != empty,"Unexpected extension availability"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	temp = DirAccess.create_temp("capsule-legacy-"); folder=temp.get_current_dir()
	if not empty and not fixture(): quit(1); return
	var home = HOME.instantiate(); root.add_child(home); current_scene=home
	if not empty:
		home.select_folder(folder,false)
		check(home.bundle.folder == folder and not home.bundle.modules.has("gacha") and home.session != null,"Older v1 opens without Gacha")
	var inventory=home.economy.data.duplicate(true)
	var configured=weakref(home.bundle); var session=home.session
	for locale in ["en","es"]:
		root.get_node("I18n").choose(locale)
		await process_frame
		home.get_node("%Gacha").pressed.emit(); await process_frame
		check(current_scene==home and home.bundle==configured.get_ref() and home.session==session,"Fallback retains editor and bundle")
		var toast: Label=home.get_node("%Toast")
		var message:=tr("Gacha is unavailable.") if empty else tr("Select game data that includes Gacha.")
		check(toast.is_visible_in_tree() and toast.text==message,"Localized fallback %s: visible=%s, got '%s', expected '%s'"%[locale,toast.is_visible_in_tree(),toast.text,message])
		check(home.economy.data==inventory and not FileAccess.file_exists(home.economy.path),"Fallback cannot simulate or persist a purchase")
	home.free(); session=null; temp=null; await process_frame
	var after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(configured.get_ref()==null and before==0 and after==0,"Retained fallback context")
	print("Capsule fallback: %d failure(s), %d -> %d orphans"%[failures,before,after]); quit(1 if failures else 0)
