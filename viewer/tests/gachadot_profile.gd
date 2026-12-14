extends "res://tests/extra_slots_gdext.gd"


func run() -> void:
	if not check(isolated(),"Needs disposable profile"): quit(1); return
	var dir := norm(OS.get_user_data_dir()); var legacy := "Inspector"+" DrawList"
	check(dir==norm(OS.get_environment("APPDATA")).path_join("gachadot") and not dir.contains(legacy.to_lower()),"Windows profile path")
	check(dir==norm(ProjectSettings.globalize_path("user://")) and root.title=="Gacha Dot","Window title and virtual root")
	var bundle := preload("res://common/bundle.gd").new(); var eco := preload("res://common/profile_economy.gd").new(); var studio := preload("res://studio/studio_state.gd").new()
	var media = preload("res://common/custom_media.gd"); var mods = root.get_node("ViewerMods")
	for sub: String in [mods.ROOT,preload("res://common/animation_store.gd").DIR,media.MUSIC_DIR,media.BG_DIR]:
		check(DirAccess.make_dir_recursive_absolute(sub)==OK,"Create "+sub)
		var name := sub.trim_suffix("/").get_file(); var path := sub.path_join("profile-probe")
		check(Store.write_text(path,name).is_empty() and FileAccess.get_file_as_string(dir.path_join(name).path_join("profile-probe"))==name,"Media/clip directory roundtrip")
	for path: String in [bundle.config_path,Store.new().save_path,eco.path,studio.path,root.get_node("I18n").prefs_path,root.get_node("ViewerAudio").prefs_path]:
		check(norm(ProjectSettings.globalize_path(path))==dir.path_join(path.get_file()),"Save path: "+path)
	var language_manager=root.get_node("I18n"); language_manager.choose("es"); check(language_manager.flush_pending(),"Save UI preference"); language_manager.apply("en"); language_manager.restore(); check(language_manager.language=="es","Reload UI preference")
	var audio=root.get_node("ViewerAudio"); audio.set_level("sfx",41,true); audio.prefs.sfx=99; audio.restore(); check(audio.prefs.sfx==41 and audio.prefs.mute_sfx,"Reload audio preference")
	check(bundle.remember(base).is_empty() and bundle.recalled_folder()==base,"Reload selected folder")
	var starting_gems: int = eco.data.gems
	check(eco.combat_receipt({"gems":37,"earned_xp":0,"gold":0}).is_empty() and eco.restore().is_empty() and eco.data.gems==starting_gems+37,"Reload economy")
	Nav.load_native_if_present()
	if Nav.can_use(&"CharaEditorSession"):
		var writer:=session(); var reader:=session(); var store:=Store.new()
		check(store.restore(writer).is_empty() and writer.set_field(3,0,"Profile QA").ok and store.save(writer,true).is_empty() and Store.new().restore(reader).is_empty() and reader.get_all_fields(3).fields.displayName=="Profile QA","Reload equipped slot")
		check(studio.bind(writer,null).is_empty() and studio.set_entity("actor",1,{"x":341}).is_empty() and studio.flush().is_empty() and studio.bind(reader,null).is_empty() and studio.get_entity("actor",1).x==341,"Reload Studio scene")
		var files:=preload("res://common/animation_store.gd").new(); var clip:=preload("res://animator/clip_edit.gd").fresh("Profile QA")
		check(files.write_clip(writer,clip,"").has("revision") and files.read_clip(reader,clip.id).get("clip",{}).get("name")=="Profile QA","Reload clip")
	print("GACHADOT_PROFILE failures=",failures); quit(int(failures!=0))
