extends SceneTree

# Run on a historical_matrix snapshot and case home. Only --captures writes PNGs.
const Economy = preload("res://common/profile_economy.gd")
const Nav = preload("res://hub/navigation.gd")
const Clips = preload("res://common/ui_clips.gd")
const HomePlane = preload("res://home/home_plane.gd")
var failures := 0
var shots := 0
var captures := ""
var language := "en"
var native := false
var profile: Economy
var prefs: Node


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures += 1; push_error(message)
	return ok


func norm(path: String) -> String: return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


func isolated() -> bool:
	var base := norm(OS.get_environment("MATRIX_CASE"))
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not FileAccess.file_exists(base.path_join(".gacha-qa")): return false
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		var dir := norm(OS.get_environment(key))
		if dir != base and not dir.begins_with(base+"/"): return false
	return norm(ProjectSettings.globalize_path("user://")).begins_with(base+"/") and root.has_node("MatrixGuard")


func inventory(path := "user://", prefix := "") -> Dictionary:
	var result := {}
	for name in DirAccess.get_files_at(path):
		if not (prefix.is_empty() and name == "ui_preferences.json"): result[prefix+name] = FileAccess.get_sha256(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		if name in ["logs","shader_cache","pipeline_cache"]: continue
		result.merge(inventory(path.path_join(name),prefix+name+"/"))
	return result


func fingerprint() -> String: return JSON.stringify(inventory()).sha256_text()


func settle() -> void:
	for i in 3: await process_frame


func snap(name: String) -> void:
	if captures.is_empty(): return
	await settle(); await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := captures.path_join("sandbox-%s-%dx%d-%s.png" % [language,root.size.x,root.size.y,name])
	if check(img != null and img.get_size() == root.size and img.save_png(path) == OK,"Capture "+name): shots += 1


func press(button: Button) -> bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"Missing enabled button: "+str(button)): return false
	var point := button.get_global_transform_with_canvas()*(button.size/2.0)
	if not check(root.get_visible_rect().has_point(point),"Button outside viewport: "+button.name): return false
	for down in [true,false]:
		var event := InputEventMouseButton.new(); event.position = point; event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down; root.push_input(event,true)
	return true


func hit(ui, key: String) -> bool: return press(ui.plane.hits.get(key))


func advanced(home) -> bool:
	if not press(home.get_node("%Options")): return false
	await settle()
	var art = home.get_node("%OptionsPanel/Art")
	if not press(art.hits.Advanced if art.art_mode else home.get_node("%Advanced")): return false
	return check(home.advanced != null,"Options > Advanced did not open")


func full_inventory() -> bool:
	var all_owned := range(1,278).all(func(id): return (profile.data.exchange_units if id in Economy.EXCHANGE_UNITS else profile.data.combat_units).get(str(id),-1)>=0)
	return check(all_owned and range(1,151).all(func(id): return profile.data.pets.get(str(id),0)>0) and profile.data.materials.size()==9 and profile.data.materials.min()>0,"Missing sandbox inventory")


func funded() -> bool:
	return check(Economy.BALANCES.all(func(key): return profile.progress()[key]==Economy.CAP) and profile.data.materials.count(Economy.CAP)==9,"Native/UI balances must remain spendable after every transaction")


func field(skin, host: Control, tree: Dictionary, key: String, value: String, overrides := [], frame := 1) -> bool:
	var place := Clips.resolve_address(tree,frame,key,overrides)
	var view = skin.views.get(host)
	return check(host.is_visible_in_tree() and view != null and not place.is_empty() and view.batch.items.any(func(cmd): return int(cmd.symbol_id)==place.id and Clips.Bundle.placement_matrix(cmd).is_equal_approx(place.xf) and cmd.get("text_value")==value),"Wrong visible balance: "+key+" expected "+value)


func home_wallet(home, amount: int) -> bool:
	var expected := "99,999,999" if amount == Economy.CAP else str(amount)
	if native: return field(home.skin,home.plane.hosts.top_bar,home.bundle.ui_tree("top_bar"),"gemsx",expected)
	var label: Label = home.get_node("%EconomyText")
	return check(label.is_visible_in_tree() and label.text.contains(expected),"Wrong visible Home balance: "+label.text)


func sandbox_units(home) -> void:
	if not press(home.get_node("%Units")): return
	await settle(); var ui = current_scene
	if not check(ui != null and ui.scene_file_path==Nav.UNITS and ui.scene_frame==21,"Missing Units scene: "+str(ui.scene_file_path if ui else "none")): return
	if not hit(ui,"slot2") or not hit(ui,"switch") or not hit(ui,"family1") or not hit(ui,"prev"): return
	if not check(ui.page==24 and not ui.plane.hits.unit2.is_visible_in_tree(),"Sandbox-only partial page for the 277th unit") or not hit(ui,"unit1") or not hit(ui,"equip"): return
	if not check(ui.model.team()[1]==277,"Native team edit was lost on refresh"): return
	if not hit(ui,"slot2") or not hit(ui,"open_enhance") or not hit(ui,"material1") or not hit(ui,"enhance") or not hit(ui,"upgrade"): return
	if not check(ui.model.state.xp[276]>0 and ui.model.state.active[276]==2 and funded(),"Native enhancement/skill receipt"): return
	var price: Dictionary=ui.bundle.units_data.awaken[0]
	for i in 12:
		if profile.data.unit_progress.xp[276]>=price.cap_xp: break
		var batch := {"kind":"enhance","id":277,"items":[0,0,int(ui.bundle.units_data.enhance.max_items)]}
		if not check(ui.write(batch),"Sandbox XP progression"): return
	ui.paint()
	if not hit(ui,"awaken") or not check(profile.data.unit_progress.xp[276]==price.next_xp and funded(),"Native awakening receipt"): return
	if not hit(ui,"close") or not hit(ui,"pets") or not hit(ui,"pslot2") or not hit(ui,"prev") or not hit(ui,"animal10"): return
	if not check(ui.model.team(true)[1]==150,"Native pet team edit") or not hit(ui,"back"): return
	field(ui.plane.skin,ui.plane.hosts.top_bar,ui.plane.tree("top_bar"),"goldx","99,999,999",ui.plane.poses.top_bar)
	await snap("units-team")
	hit(ui,"home"); await settle()


func sandbox_draws(home) -> void:
	if not press(home.get_node("%Gacha")): return
	await settle(); var ui = current_scene
	if not check(ui != null and ui.scene_file_path==Nav.GACHA and ui.phase=="selector","Missing Gacha scene"): return
	for n in [1,10,40]:
		if not hit(ui,"draw%d"%n) or not check(ui.phase=="disc" and ui.receipt.items.size()==n,"Failed native purchase x%d"%n): return
		if not hit(ui,"start") or not hit(ui,"skip") or not check(ui.phase=="results" and funded(),"Failed native settlement x%d"%n): return
		field(ui.plane.skin,ui.plane.hosts.result_actions,ui.plane.tree("result_actions"),"gemsx.gemsx","×99,999,999",ui.plane.poses.result_actions,12)
		if n==40: await snap("gacha-x40")
		if not hit(ui,"back"): return
	for offer: Array in [[7,[900,0,0]],[8,[811,0]]]:
		var paid := profile.gacha_purchase(ui.session,offer[0],1,offer[1])
		if not check(paid.ok and funded(),"Ticket and gold banners also use the funded wallet: "+str(paid.get("error",""))): return
	hit(ui,"home"); await settle()


func reopen(args: PackedStringArray) -> bool:
	prefs.restore(); profile = Economy.for_tree(self)
	if not check(prefs.sandbox_mode and profile.sandbox_mode and full_inventory() and funded() and not profile.data.has("unit_progress") and profile.data.gacha_counter==0 and profile.data.exchange_units["31"]==0,"Restart must recreate the overlay, not recover sandbox progress"): return false
	if not check(fingerprint()==args[1] and FileAccess.get_sha256(prefs.prefs_path)==args[2],"Disk changed across restart"): return false
	if not check(prefs.choose_sandbox(false) and not profile.sandbox_mode and profile.data.gems==17 and profile.data.bits==7 and profile.data.exchange_units.is_empty(),"OFF in restarted process must load the real file"): return false
	return check(fingerprint()==args[1] and FileAccess.get_sha256(prefs.prefs_path)==args[3],"OFF changed real bytes after restart")


func exercise(args: PackedStringArray) -> void:
	var real := Economy.initial(); real.gems=17; real.gold=23; real.bits=7; real.tickets=3; real.records.dance.hard=19
	profile = Economy.for_tree(self)
	if not check(not profile.sandbox_mode and not prefs.sandbox_mode and not FileAccess.file_exists(profile.path) and not FileAccess.file_exists(prefs.prefs_path),"Fresh default OFF"): return
	if not check(Economy.Store.write_text(profile.path,JSON.stringify(real,"\t")+"\n").is_empty() and profile.restore().is_empty(),"Seed isolated disk profile"): return
	prefs.apply(language); prefs.choose_fps(90); prefs.persist(true)
	var off_hash := FileAccess.get_sha256(prefs.prefs_path)
	set_meta(Nav.FROM_MENU,true)
	var home=load(Nav.HOME).instantiate(); root.add_child(home); current_scene=home
	if native:
		home.select_folder(args[args.find("--external-bundle")+1],false)
		if not check(home.stage.nominal and home.bundle.units_session!=null and not home.bundle.gacha_data.is_empty() and home.flush_pending_saves_sync(),"Need Units/Gacha bundle and clean editor before baseline"): return
	for name: String in ["studio_state.dat","player_identity.json","audio_preferences.json","save_slots.dat"]:
		var path := "user://"+name
		if not FileAccess.file_exists(path) and not check(Economy.Store.write_text(path,"Sandbox integrity witness").is_empty(),"Seed "+name): return
	await settle(); var base := fingerprint()
	if not home_wallet(home,17) or not await advanced(home): return
	var toggle: Button = home.advanced.buttons.Sandbox
	if not check(toggle.accessibility_name.begins_with("Modo Sandbox" if language=="es" else "Sandbox Mode") and not toggle.button_pressed,"Localized OFF toggle"): return
	await snap("advanced-off")
	var location: String = prefs.prefs_path; prefs.prefs_path=location.path_join("blocked")
	press(toggle); prefs.prefs_path=location
	if not check(not prefs.sandbox_mode and not profile.sandbox_mode and not toggle.button_pressed and FileAccess.get_sha256(location)==off_hash,"Failed preference write published ON"): return
	profile.data.gems=101 # OFF must read the disk image, not recover a cached model.
	if not press(toggle) or not check(toggle.button_pressed and prefs.sandbox_mode and profile.sandbox_mode and funded() and full_inventory(),"Enable sandbox via Advanced"): return
	var on_hash := FileAccess.get_sha256(location)
	await snap("advanced-on")
	if not press(home.advanced.buttons.Close) or not home_wallet(home,Economy.CAP): return
	await snap("balance")
	if not press(home.get_node("%Minigames")): return
	var menu = home.get_node("%GamePanel")
	if not press(menu.shop_button) or not press(menu.offers[0]) or not check(profile.data.exchange_units["31"]==1 and funded(),"Exchange must advance LB in memory"): return
	if not press(menu.shop_actions.closebt) or not press(menu.menu_back): return
	await settle()
	if native:
		await sandbox_units(home)
		if failures: return
		await sandbox_draws(current_scene)
		if failures: return
	if not check(profile.arcade_receipt("dance","hard",820,{"bits":47,"gems":9}).is_empty() and profile.data.records.dance.hard==820 and funded(),"Arcade receipt in overlay"): return
	if not check(fingerprint()==base and FileAccess.get_sha256(location)==on_hash,"Operations changed files, including preferences"): return
	var out := []; var cmd := PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--reopen",base,on_hash,off_hash])
	var rc := OS.execute(OS.get_executable_path(),cmd,out,true)
	if not check(rc==0 and "SANDBOX_REOPEN_OK" in "".join(out) and not "ERROR:" in "".join(out),"Restart failed: "+"".join(out)): return
	home=current_scene
	if not await advanced(home): return
	toggle=home.advanced.buttons.Sandbox; prefs.prefs_path=location.path_join("blocked")
	press(toggle); prefs.prefs_path=location
	if not check(profile.sandbox_mode and toggle.button_pressed,"Failed OFF write discarded the overlay") or not press(toggle): return
	if not check(not toggle.button_pressed and not profile.sandbox_mode and profile.data==real and prefs.fps_limit==90 and prefs.welcome_seen,"OFF did not restore real progress/preferences"): return
	press(home.advanced.buttons.Close); home_wallet(home,17)
	check(fingerprint()==base and FileAccess.get_sha256(location)==off_hash,"OFF changed real file bytes or added an unexpected file")


func run() -> void:
	if not check(isolated(),"Use the isolated historical_matrix snapshot and case environment"): quit(1); return
	prefs=root.get_node("I18n"); var args := OS.get_cmdline_user_args()
	if args.size()==4 and args[0]=="--reopen":
		if reopen(args): print("SANDBOX_REOPEN_OK")
		quit(int(failures>0)); return
	Nav.load_native_if_present(); var i := args.find("--external-bundle"); native=i>=0
	var j := args.find("--language")
	if not check(j>=0 and j+1<args.size() and args[j+1] in ["en","es"],"--language en|es required"): quit(1); return
	language=args[j+1]
	if not check((native and i+1<args.size() and args[i+1].is_absolute_path() and Nav.can_use(&"UnitsSession")) or (not native and args.has("--without-dll") and not Nav.can_use(&"UnitsSession")),"--external-bundle PATH or --without-dll required"): quit(1); return
	i=args.find("--captures")
	if i>=0:
		captures=OS.get_environment("MATRIX_CASE").path_join("cap")
		if not check(i+1<args.size() and norm(captures)==norm(args[i+1]) and DisplayServer.get_name()!="headless" and DirAccess.dir_exists_absolute(captures),"Expected graphical --captures MATRIX_CASE/cap"): quit(1); return
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	await exercise(args)
	if current_scene: current_scene.free()
	await settle(); var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(orphans==0,"Leaked nodes")
	print("SANDBOX failures=%d captures=%d orphans=0->%d"%[failures,shots,orphans]); quit(int(failures>0))
