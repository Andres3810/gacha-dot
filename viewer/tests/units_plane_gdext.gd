extends SceneTree

const Screen = preload("res://units/units.gd")
const Nav = Screen.Nav
const Profile = Screen.Economy
var failures := 0
var shots := 0
var output := ""
var graphical := false
var ui: Screen
var wallet: Profile


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures+=1; push_error(message)
	return ok


func norm(path: String) -> String: return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


func guarded() -> bool:
	var base := norm(OS.get_environment("UNITS_QA_ROOT")); var name := base.get_file()
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not name.begins_with(".q612-") or name.length()!=14: return false
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		if norm(OS.get_environment(key))!=base: return false
	if not FileAccess.file_exists(base.path_join(".units-qa")): return false
	var marker:=FileAccess.get_file_as_string(base.path_join(".units-qa"))
	return norm(OS.get_user_data_dir()).begins_with(base+"/") and marker.length()==32 and marker.substr(0,8)==name.trim_prefix(".q612-")


func settle() -> void:
	for i in 3: await process_frame
	if graphical: await RenderingServer.frame_post_draw


func click(b: Control) -> void:
	var point := b.get_global_transform_with_canvas()*(b.size/2.0)
	for down in [true,false]:
		var e := InputEventMouseButton.new(); e.position=point; e.global_position=point; e.button_index=MOUSE_BUTTON_LEFT; e.pressed=down
		root.push_input(e,true)


func visible_hit(key: String) -> bool:
	return is_instance_valid(ui) and ui.plane.hits.has(key) and ui.plane.hits[key].is_visible_in_tree()


func hit(key: String) -> bool:
	if not check(visible_hit(key),"Missing registered Units receiver %s (frame %d, %s, %s)"%[key,ui.scene_frame,ui.modal,ui.error]): return false
	click(ui.plane.hits[key]); return true


func chrome(n: Node, authored := false) -> void:
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is Screen.UnitsPlane.Clips.DrawView.TextLeaf: authored=true
	if n is Control:
		check(n.tooltip_text.is_empty(),"Unexpected tooltip: "+str(n.get_path()))
		if n is Button: check(n.flat and n.text.is_empty() and n.get_theme_stylebox("focus") is StyleBoxEmpty,"Visible native button")
		if not authored: check(not (n is Panel or n is PanelContainer or n is Label or n is LineEdit or n is Range or n is TabBar),"Exposed native control: "+str(n.get_path()))
	if n is SubViewport: check(n.render_target_update_mode in [SubViewport.UPDATE_DISABLED,SubViewport.UPDATE_ONCE],"A static surface redraws continuously")
	for child in n.get_children(): chrome(child,authored)


func snap(label: String) -> void:
	chrome(ui); check(ui.plane.issue.is_empty(),"Units render error: "+ui.plane.issue)
	if output.is_empty(): return
	await settle(); var image := root.get_texture().get_image(); var path := output.path_join("%s-%dx%d-%s.png"%[TranslationServer.get_locale(),root.size.x,root.size.y,label])
	if check(image!=null and image.get_size()==root.size and image.save_png(path)==OK,"Cannot capture "+label): shots+=1


func field(role: String, key: String) -> String:
	var place := Screen.UnitsPlane.address(ui.plane.tree(role),ui.plane.frames[role],key,ui.plane.poses[role]); if place.is_empty(): return ""
	var view: Screen.UnitsPlane.Clips.DrawView = ui.plane.skin.views[ui.plane.hosts[role]]
	for cmd: Dictionary in view.batch.items:
		if int(cmd.symbol_id)==int(place.id) and Screen.Bundle.placement_matrix(cmd).is_equal_approx(place.xf): return str(cmd.get("text_value",""))
	return ""


func card_ink(prefix: String, count: int) -> void:
	if not graphical: return
	await settle(); var before:=root.get_texture().get_image(); var leaves:=[]; var boxes:=[]; var views:=[]
	for i in count:
		var slot: Control = ui.plane.card_slots[prefix+str(i+1)]
		var view: Screen.UnitsPlane.Clips.DrawView = ui.plane.skin.views[slot]
		# Masked image only, not frames, level text or element badges.
		for j in view.batch.items.size():
			if view.batch.items[j].masks.is_empty(): continue
			var sprite := view.sprites[j]; leaves.append(sprite); sprite.hide()
		view.invalidate(); views.append(view)
		boxes.append(Rect2i(view.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,view.size)).intersection(Rect2i(Vector2i.ZERO,root.size)))
	await settle(); var without:=root.get_texture().get_image()
	for leaf in leaves: leaf.show()
	for view: Screen.UnitsPlane.Clips.DrawView in views: view.invalidate()
	await settle(); var restored:=root.get_texture().get_image()
	check(before.get_data()==restored.get_data(),"Restoring portrait ink changed the frame")
	for box: Rect2i in boxes:
		var count_ink:=0
		for y in range(box.position.y,box.end.y,3):
			for x in range(box.position.x,box.end.x,3):
				var a:=before.get_pixel(x,y); var b:=without.get_pixel(x,y)
				if maxi(absi(a.r8-b.r8),maxi(absi(a.g8-b.g8),absi(a.b8-b.b8)))>=14: count_ink+=1
		check(count_ink>=maxi(12,box.get_area()/700),"Missing portrait ink at %s (%d samples)"%[box,count_ink])


func pet_ink() -> void:
	var view: Screen.UnitsPlane.Clips.DrawView=ui.plane.skin.views[ui.plane.hosts.pets]
	var marker:=Screen.UnitsPlane.address(ui.plane.tree("pets"),1,"petx.chatpos.1",ui.plane.poses.pets)
	for i in view.batch.items.size():
		var cmd: Dictionary=view.batch.items[i]
		if cmd.symbol_id==marker.id and Screen.Bundle.placement_matrix(cmd).is_equal_approx(marker.xf):
			check(cmd.color_transform.multipliers[3]==0 and cmd.color_transform.offsets[3]==0,"Pet chat registration marker has visible ink")
		if int(cmd.symbol_id)!=29293: continue
		var leaf: Screen.UnitsPlane.Clips.DrawView.TextLeaf=view.sprites[i]; var label: Label=leaf.layout.get_child(0)
		check(label.text=="+2%" and label.oversampling_with_scale==CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED,"Pet DEF total lost its stable glyph registration")
		if not graphical: return
		await settle(); var img:=root.get_texture().get_image(); var xf: Transform2D=ui.plane.hosts.pets.get_global_transform_with_canvas()*leaf.transform
		var region:=Rect2i(xf*Rect2(Vector2.ZERO,leaf.box.size)).intersection(Rect2i(Vector2i.ZERO,root.size)); var color:=label.get_theme_color("font_color"); var ink:=Rect2i(); var total:=0
		for y in range(region.position.y,region.end.y):
			for x in range(region.position.x,region.end.x):
				var c:=img.get_pixel(x,y)
				if maxi(absi(c.r8-color.r8),maxi(absi(c.g8-color.g8),absi(c.b8-color.b8)))>33: continue
				var pixel:=Rect2i(x,y,1,1); ink=ink.merge(pixel) if total else pixel; total+=1
		check(total>10 and total<float(ink.get_area())*.67,"Pet DEF appears as solid glyph quads instead of +2%")
		return
	check(false,"Missing pet DEF field")


func button_ink() -> void:
	var view: Screen.UnitsPlane.Clips.DrawView=ui.plane.skin.views[ui.plane.hosts.enhance]
	for key: String in ["enhancebt","skillbt","awakenbt"]:
		var face:=Screen.UnitsPlane.address(ui.plane.tree("enhance"),2,key+".4",ui.plane.poses.enhance)
		var index:=view.batch.items.find_custom(func(cmd): return cmd.symbol_id==face.id)
		if not check(index>=0,"Missing button face: "+key): continue
		var caption:=view.sprites[index].get_node_or_null("Caption") as Screen.UnitsPlane.Caption
		if TranslationServer.get_locale()=="es":
			check(caption!=null and caption.visible and caption.caption=={"skillbt":"Mejorar habilidad","awakenbt":"Despertar","enhancebt":"Mejorar"}[key],"Untranslated ES face: "+key)
		else: check(caption==null or not caption.visible,"English button face was altered")


func forms() -> void:
	check(ui.scene_frame==21 and not visible_hit("switch"),"Party must not open with a switch marker")
	check(field("heading","textx")==("Unidades" if TranslationServer.get_locale()=="es" else "Units"),"Units heading locale")
	await snap("party"); await card_ink("unitx",7)
	var native := ui.bundle.units_session; var editor: RefCounted = ui.get_meta(Nav.RETURN_HOME).session
	var home_music: String = ui.audio.track; var first: Array = ui.model.team().duplicate()
	hit("team_prev"); check(ui.model.state.party==10 and ui.slot==1,"Unit formation wrap"); hit("team_next")
	hit("pet_prev"); check(ui.model.state.pet_party==6 and ui.scene_frame==21,"Pet summary arrow must not open Pets"); hit("pet_next")
	hit("slot2"); if not hit("switch"): return
	check(ui.scene_frame==26 and ui.inspected==first[1],"Switch opened incorrect inventory")
	hit("family1"); check(ui.page==1 and not visible_hit("unit5") and not visible_hit("equip"),"Inventory compacted or retained marker")
	await snap("inventory"); await card_ink("cunit",12)
	var misses := ui.plane.cards.misses; hit("next"); hit("prev"); check(ui.plane.cards.misses<=misses+12,"Returning to cached cards recomposed them")
	hit("prev"); check(ui.page==23,"Inventory should wrap to page 23"); hit("next"); hit("family8"); check(ui.page==22,"Last family should open page 22")
	hit("family1"); hit("unit1"); hit("equip"); check(ui.scene_frame==26 and ui.model.team()==first,"Moved a protected leader")
	hit("unit2"); check(ui.inspected==2 and ui.model.team()==first,"Selecting an inventory card equipped it"); hit("explain"); await snap("inventory-skill"); hit("explain")
	hit("open_enhance"); await snap("inventory-enhance"); hit("close"); check(ui.scene_frame==26 and visible_hit("equip"),"Enhance lost inventory selection")
	hit("equip"); check(ui.scene_frame==21 and ui.model.team()[1]==2,"Equip did not commit and return")
	hit("slot2"); hit("switch"); hit("remove"); check(ui.scene_frame==21 and ui.model.team()[1]==0 and not ui.plane.hosts.detail.visible,"Empty slot drew a substitute detail")
	hit("pets"); check(ui.scene_frame==29 and ui.pet_slot==0 and ui.plane.hosts.pet_notice.visible,"Pet selector starts with a destination selected")
	check(field("pet_heading","textx")==("Mascotas" if TranslationServer.get_locale()=="es" else "Pets"),"Pets heading locale"); await snap("pets")
	hit("pslot2"); var old:=ui.model.team(true).duplicate(); hit("animal1"); check(ui.model.team(true)==old,"Moved protected pet leader")
	hit("prev"); check(ui.page==8 and not visible_hit("animal11"),"Partial last pet page")
	hit("legendary"); check(ui.page==7,"Pet legendary jump"); hit("common"); hit("remove_pet"); check(ui.model.team(true)[1]==0,"Pet removal")
	hit("animal2"); check(ui.model.team(true)[1]==2 and ui.pet_slot==2,"Pet equip must be immediate"); await pet_ink(); await snap("pets-selected")
	hit("pet_next"); check(ui.pet_slot==0 and ui.model.state.pet_party==2,"Changing pet team retained slot"); hit("back")
	check(ui.bundle.units_session==native and ui.get_meta(Nav.RETURN_HOME).session==editor and ui.audio.track==home_music,"Internal navigation replaced editor, native session or BGM")


func upgrades() -> void:
	hit("slot1"); if not hit("open_enhance"): return
	var rules:=ui.bundle.units_data; var id:=ui.inspected; var before:=wallet.data.duplicate(true); var limit:=int(rules.enhance.max_items)
	var amount:int=wallet.data.gold; var digest:=FileAccess.get_sha256(wallet.path); wallet.data.gold=0; ui.model.refresh(wallet); ui.paint()
	hit("material1"); hit("enhance"); check(ui.quantity()==1 and wallet.data.gold==0 and FileAccess.get_sha256(wallet.path)==digest,"Unfunded batch changed the wallet")
	await snap("insufficient"); hit("reset"); wallet.data.gold=amount; ui.model.refresh(wallet); ui.paint()
	for i in limit+1: hit("material1")
	check(ui.quantity()==limit and before==wallet.data,"Reservation exceeded limit or charged early"); hit("reset"); check(ui.quantity()==0 and wallet.data==before,"Reset touched stock")
	hit("material1"); hit("close"); hit("open_enhance"); check(ui.quantity()==0,"Closing retained reserved materials")
	hit("material1"); hit("enhance"); check(wallet.data.gold==before.gold-int(rules.enhance.gold_each) and ui.model.state.xp[id-1]==int(rules.enhance.xp[0]),"Enhance receipt did not refresh the real model")
	var sound: AudioStreamPlayer=ui.audio.effects[posmod(ui.audio.next_effect-1,ui.audio.effects.size())]
	check(sound.stream==ui.bundle.audio.streams[51],"Enhance level gain did not request sound 51")
	hit("passive"); var rank:=int(ui.model.state.passive[id-1]); hit("upgrade"); check(ui.model.state.passive[id-1]==rank+1 and ui.model.state.active[id-1]==1,"Skill changed the wrong series")
	hit("active"); for i in 4: hit("upgrade")
	check(ui.model.state.active[id-1]==5 and not visible_hit("upgrade"),"Maximum rank still offers upgrade"); await snap("max-skill")
	hit("illustration"); check(ui.secret_frame==0 and not visible_hit("fight"),"Wrong unit offered secret"); await snap("illustration"); hit("full")
	check(field("illustration","artistnamex")==Screen.Text.text("Full illustration unavailable offline"),"Missing offline explanation or invented external art")
	hit("close_art"); hit("close"); sound=ui.audio.effects[posmod(ui.audio.next_effect-1,ui.audio.effects.size())]; check(sound.stream==ui.bundle.audio.streams[29],"Wrong modal close sound")
	# The second acquired unit starts exactly on the first cap in this isolated fixture.
	hit("slot2"); hit("switch"); hit("family1"); hit("unit2"); hit("open_enhance")
	check(visible_hit("awaken") and not visible_hit("enhance"),"Level cap locks reversed"); hit("awaken")
	check(ui.model.state.xp[1]==int(rules.awaken[0].next_xp) and visible_hit("enhance") and not visible_hit("awaken"),"Awakening did not replace cap and XP")
	button_ink(); await snap("awakened"); hit("close"); hit("back")


func secret() -> void:
	var origin: RefCounted=ui.bundle; var editor: RefCounted=ui.get_meta(Nav.RETURN_HOME).session
	hit("battle"); await settle(); var battle=current_scene
	if not check(battle.scene_file_path==Nav.GAMES.Battle[0] and battle.real_party and battle.plane.stage_frame==32,"Battle route did not start at selector 32"): return
	await preload("res://tests/units_battle_qa.gd").run(self,battle,output)
	var receiver: Control=battle.plane.hits.get("botnav:unitsbt"); if not check(receiver!=null,"Battle Units receiver missing"): return
	click(receiver); await settle(); ui=current_scene as Screen
	if not check(ui!=null and ui.bundle==origin and ui.get_meta(Nav.RETURN_HOME).session==editor,"Battle → Units lost the Home context"): return
	hit("slot1"); hit("switch"); hit("family5"); hit("unit3"); check(ui.inspected==147,"ID 147 must not be compacted")
	hit("open_enhance"); hit("illustration"); check(ui.secret_frame==0 and not visible_hit("fight"),"Low-level DJ received the secret encounter")
	hit("close_art"); hit("close"); hit("back"); hit("home"); await settle()
	if not check(current_scene.scene_file_path==Nav.HOME and current_scene.bundle==origin and current_scene.session==editor,"Units → Home did not restore editor"): return
	wallet.data.account_xp=int(origin.units_data.levels[99].start); click(current_scene.get_node("%Units")); await settle(); ui=current_scene as Screen
	if not check(ui!=null and ui.model.account.level>=100,"DJ fixture did not reach the unlock"): return
	hit("slot1"); hit("switch"); hit("family5"); hit("unit3"); 	hit("open_enhance"); hit("illustration"); ui.set_process(false)
	check(ui.secret_frame>=2 and not visible_hit("fight"),"Secret choice bypassed its timeline")
	advance_secret(291); check(not visible_hit("close_art") and visible_hit("run") and visible_hit("fight"),"Missing authored secret choice")
	await snap("secret-choice"); hit("run"); advance_secret(0); check(visible_hit("close_art") and not visible_hit("fight"),"Run did not restore the illustration")
	hit("close_art"); hit("illustration"); advance_secret(291); hit("fight"); await settle()
	if not check(current_scene.scene_file_path==Nav.GAMES.Battle[0],"Fight did not leave Units"): return
	var result=current_scene
	check(result.real_party and result.secret_fight and result.board.stage!=null and result.board.stage.mode=="secret" and
		(result.plane.stage_frame==84 or (result.prep_error==2109 and result.receipt.is_empty())),
		"Secret route: frame=%d phase=%s error=%d stage=%s"%[result.plane.stage_frame,result.board.phase,result.prep_error,str(result.board.stage)])


func advance_secret(target: int) -> void:
	ui.set_process(false)
	for i in 425:
		if ui.secret_frame==target: return
		ui._process(Screen.STEP*4)
	check(false,"Secret timeline stalled")


func measure(state: String) -> void:
	await settle(); for i in 30: await process_frame
	var times:=PackedFloat64Array(); var draws:=0.0; var peak:=0; var start:=Time.get_ticks_usec(); var last:=start; var window:=root.size
	while last-start<5_000_000 or times.size()<60:
		await process_frame; var now:=Time.get_ticks_usec(); times.append((now-last)/1000.0); last=now
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); peak=maxi(peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var n:=times.size(); times.sort(); var tail:=ceili(n*.01); var low:=0.0; var targets:=0; var pixels:=0
	for i in tail: low+=times[n-i-1]/tail
	for vp: SubViewport in ui.find_children("*","SubViewport",true,false):
		targets+=1; pixels+=vp.size.x*vp.size.y; check(vp.render_target_update_mode!=SubViewport.UPDATE_ALWAYS,"Unbounded viewport")
	check(window==root.size and current_scene==ui,"Invalid bench sample")
	print("UNITS_BENCH ",JSON.stringify({"state":state,"locale":TranslationServer.get_locale(),"resolution":str(root.size),"window_mode":root.mode,"frames":n,"fps":n*1e6/(last-start),"mean_ms":(last-start)/1000.0/n,"p95_ms":times[ceili(n*.95)-1],"low_1pct_fps":1000.0/low,"draw_calls_mean":draws/n,"vram_peak_bytes":peak,"targets":targets,"target_pixels":pixels,"cached_cards":ui.plane.cards.entries.size()}))


func bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0
	await measure("party"); hit("slot1"); hit("switch"); await measure("inventory"); hit("open_enhance"); await measure("enhance"); hit("close"); hit("back"); hit("pets"); hit("pslot2"); await measure("pets")


func run() -> void:
	if not check(guarded(),"Refusing non-isolated environment; use run_units_plane.ps1"): quit(1); return
	var initial:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); var args:=OS.get_cmdline_user_args(); graphical=DisplayServer.get_name()!="headless"
	if not check(args.size()>=4 and args[0]=="--external-bundle" and args[1].is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(args[1]) and args[2]=="--language" and args[3] in ["en","es"],"Missing bundle or locale"): quit(1); return
	root.get_node("I18n").apply(args[3]); Nav.load_native_if_present()
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	if "--fallback" in args:
		var screen: Screen=load(Nav.UNITS).instantiate(); root.add_child(screen); current_scene=screen; await settle()
		check(screen.scene_frame==0 and not screen.error.is_empty() and screen.plane.hits.is_empty(),"Missing modules silently entered Units or invented a receiver"); chrome(screen); screen.free()
	else:
		if not check(Nav.can_use(&"UnitsSession"),"Integrated UnitsSession DLL required"): quit(1); return
		if not check(("--captures" not in args and "--bench" not in args) or graphical,"A graphical framebuffer is required"): quit(1); return
		if "--captures" in args: output=OS.get_environment("UNITS_QA_ROOT").path_join("captures"); DirAccess.make_dir_recursive_absolute(output)
		wallet=Profile.new(); wallet.path="user://units-qa-wallet.json"; set_meta(Profile.ACTIVE,wallet); set_meta(Nav.FROM_MENU,true)
		var home=load(Nav.HOME).instantiate(); root.add_child(home); current_scene=home; home.select_folder(args[1],false)
		if not check(home.stage.nominal and not home.bundle.units_data.is_empty(),"Home rejected Units bundle: "+home.get_node("%BundleStatus").text): home.free(); quit(1); return
		var art: WeakRef=weakref(home.bundle); var editor: WeakRef=weakref(home.session); var music:String=home.audio.track
		var ready:=wallet.units_open(home.bundle); if not check(ready.ok,str(ready)): home.free(); quit(1); return
		wallet.data.combat_units["2"]=0; wallet.data.combat_units["147"]=0; wallet.data.unit_progress.xp[1]=int(home.bundle.units_data.awaken[0].cap_xp)
		wallet.data.gold=99999999; wallet.data.materials.fill(9999)
		await settle(); click(home.get_node("%Units")); await settle(); ui=current_scene as Screen
		if not check(ui!=null and ui.scene_frame==21 and ui.audio.track==music and ui.bundle==art.get_ref(),"Physical Home Units button did not enter the shared plane"): current_scene.free(); quit(1); return
		if "--bench" in args: await bench()
		else:
			await forms(); if failures==0: await upgrades()
			if failures==0: await secret()
		current_scene.free(); ui=null; await settle(); check(art.get_ref()==null and editor.get_ref()==null,"Retained shared bundle/editor")
	await settle(); var orphans:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(orphans==0 and initial==0,"Leaked nodes")
	print("UNITS_PLANE failures=%d captures=%d orphans=%d->%d"%[failures,shots,initial,orphans]); quit(1 if failures else 0)
