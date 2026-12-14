extends "res://tests/sandbox_mode.gd"

const Files = preload("res://common/animation_store.gd")
const Edit = preload("res://animator/clip_edit.gd")
var refs: Array[WeakRef] = []


func arrived(path: String) -> bool:
	for i in 18:
		await process_frame
		if current_scene and current_scene.scene_file_path==path:
			await settle(); return true
	return check(false,"Navigation did not arrive at "+path)


func enter_studio(home):
	if not press(home.get_node("%Scenery")): return null
	if not await arrived(Nav.STUDIO): return null
	if not check(current_scene.scene_file_path==Nav.STUDIO and current_scene.operational,"Enter Studio from Home"): return null
	refs.append(weakref(current_scene)); return current_scene


func controls(studio, enabled: bool) -> bool:
	var keys := ["animator","clip:play","clip:stop","clip:assign","clip:audio","clip:export"]
	studio.kind="actor"; studio.slot=1; studio.paint(); await settle()
	if not check(not studio.plane.hits.has("navigation") and studio.plane.animator_tab.visible==enabled,"Unexpected Studio toolbar"): return false
	# Headless does not execute CanvasItem._draw; exercise command guards there instead.
	if DisplayServer.get_name()!="headless":
		var captions := []; var collect := func(text: String): captions.append(text)
		studio.plane.caption_drawn.connect(collect); studio.plane.animator_tab.queue_redraw(); await RenderingServer.frame_post_draw
		studio.plane.caption_drawn.disconnect(collect)
		if not check(not captions.has("Menu") and not captions.has("Menú") and keys.all(func(k): return studio.plane.hits.has(k)==enabled),"Actual Studio captions and receivers, enabled="+str(enabled)): return false
		if not check(not studio.plane.hits.values().any(func(rect: Rect2): return rect.has_point(Vector2(136,19))) and captions.has(tr("OC Animator"))==enabled,"Former tab captured stage input or Animator caption missing"): return false
	studio.activate("clip:export"); await settle()
	if not check(is_instance_valid(studio.export_panel)==enabled,"Export command gate"): return false
	if enabled: studio.export_panel.dismiss(); await settle()
	studio.activate("animator"); await settle()
	if not check(is_instance_valid(studio.animator)==enabled,"Animator command gate"): return false
	if enabled:
		if not check(studio.animator.operational,"Animator is functional"): return false
		studio.animator.close_editor(); await settle()
	return true


func exit_studio() -> bool:
	preload("res://tests/inline_witness.gd").key(root,KEY_ESCAPE)
	return await arrived(Nav.HOME)


func welcome(home) -> bool:
	profile = Economy.for_tree(self)
	if not check(not FileAccess.file_exists(profile.path) and [profile.data.gems,profile.data.gold,profile.data.bits]==[10000,80000,1500],"Unseeded welcome wallet"): return false
	var amounts := {"gems":"10,000", "gold":"80,000"}
	for key: String in amounts:
		if not field(home.skin,home.plane.hosts.top_bar,home.bundle.ui_tree("top_bar"),key+"x",amounts[key]): return false
	await snap("welcome"); if not press(home.get_node("%Minigames")): return false
	var menu = home.get_node("%GamePanel"); if not press(menu.shop_button): return false
	if not check(menu.registered_shop and menu.shop_fields.bitsx[0].command.text_value=="1,500","Welcome Bits in actual Exchange field"): return false
	await snap("exchange"); if not press(menu.shop_actions.closebt) or not press(menu.menu_back): return false
	await settle()
	if not press(home.get_node("%Gacha")): return false
	if not await arrived(Nav.GACHA): return false
	var ui = current_scene
	if not hit(ui,"draw1") or not check(ui.phase=="disc" and profile.data.gems==9995 and FileAccess.file_exists(profile.path),"Welcome funds directly usable in Gacha"): return false
	if not hit(ui,"start") or not hit(ui,"skip") or not hit(ui,"back") or not hit(ui,"home"): return false
	return await arrived(Nav.HOME)


func exercise(args: PackedStringArray) -> void:
	var restarting := args.has("--reopen"); prefs.restore()
	if not check(prefs.animator_enabled==restarting,"Animator preference at process start"): return
	prefs.apply(language); set_meta(Nav.FROM_MENU,true)
	var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene=home
	home.select_folder(args[args.find("--external-bundle")+1],false); await settle()
	if not restarting and not await welcome(home): return
	home=current_scene; var studio = await enter_studio(home); if not studio: return
	if not await controls(studio,restarting): return
	if not restarting:
		var clip := Edit.fresh("Toggle QA"); clip.id="toggle-qa"
		if not check(not Files.new().write_clip(studio.session,clip,"").has("error") and studio.state.assign(1,{"animation_id":clip.id})=="" and studio.state.save_memory(1)=="" and studio.flush_pending_saves_sync(),"Seed a valid clip and Studio memory"): return
	var files := [Files.DIR+"/toggle-qa.json",studio.state.path,"user://profile_economy.json","user://save_slots.dat"]
	var hashes := PackedStringArray(); for path: String in files: hashes.append(FileAccess.get_sha256(path))
	if not check(not hashes.has(""),"Missing durable neighbor"): return
	if restarting and not check(",".join(hashes)==args[-1],"Saved files changed on restart"): return
	await snap("studio-on" if restarting else "studio-off")
	if not await exit_studio(): return
	home=current_scene
	if not await advanced(home): return
	var button: Button=home.advanced.buttons.Animator
	if not check(button.accessibility_name.begins_with("Animador de OC (Beta)" if language=="es" else "OC Animator (Beta)") and button.button_pressed==restarting,"Localized toggle state"): return
	if not press(button) or not check(prefs.animator_enabled!=restarting and button.button_pressed!=restarting,"Preference published after durable write"): return
	await snap("advanced"); if not press(home.advanced.buttons.Close): return
	studio = await enter_studio(home); if not studio or not await controls(studio,not restarting): return
	await snap("studio-off" if restarting else "studio-on")
	if not check(studio.state.get_entity("actor",1).animation_id=="toggle-qa" and studio.state.has_memory(1),"Clip assignment and memory preserved"): return
	for i in files.size(): check(FileAccess.get_sha256(files[i])==hashes[i],"Toggle changed "+str(files[i]))
	if restarting: print("ANIMATOR_TOGGLE_REOPEN_OK"); return
	var out := []; var cmd := PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--language",language,"--external-bundle",args[args.find("--external-bundle")+1],"--reopen",",".join(hashes)])
	if not check(OS.execute(OS.get_executable_path(),cmd,out,true)==0 and "ANIMATOR_TOGGLE_REOPEN_OK" in "".join(out),"Fresh ON process must switch back to OFF: "+"".join(out)): return
	if not await exit_studio(): return
	home=current_scene
	if not await advanced(home) or not press(home.advanced.buttons.Animator) or not press(home.advanced.buttons.Close): return
	studio=await enter_studio(home); if studio: await controls(studio,false)
	for i in files.size(): check(FileAccess.get_sha256(files[i])==hashes[i],"OFF changed "+str(files[i]))


func run() -> void:
	if not check(isolated(),"Requires isolated matrix profile"): quit(1); return
	var args := OS.get_cmdline_user_args(); prefs=root.get_node("I18n"); native=true; Nav.load_native_if_present()
	language=args[args.find("--language")+1]
	if args.has("--captures"): captures=OS.get_environment("MATRIX_CASE").path_join("cap")
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	var before:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); await exercise(args)
	if current_scene: current_scene.free()
	await settle(); check(refs.all(func(ref): return ref.get_ref()==null),"Retained Studio screen")
	var after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before==0 and after==0,"Leaked nodes")
	print("WELCOME_ANIMATOR failures=%d captures=%d orphans=%d->%d"%[failures,shots,before,after]); quit(int(failures>0))
