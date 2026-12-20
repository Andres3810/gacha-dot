extends SceneTree

# Prefer run_gacha_plane.ps1: it sets all four Windows paths before autoloads run.
# --external-bundle PATH [--es] [--full] [--captures PRIVATE_DIR | --budget]
const Nav = preload("res://hub/navigation.gd")
const Screen = preload("res://gacha/gacha.gd")
const Profile = Screen.Economy
var failures := 0
var captures := ""
var graphical := false
var shots := 0
var ui: Screen


class Wallet extends Profile:
	var tape: Variant
	var writes := 0
	func gacha_purchase(game: RefCounted, page: int, pulls: int, _fixture: Variant = null) -> Dictionary:
		var reply := super(game,page,pulls,tape); tape = null
		if reply.ok: writes += 1
		return reply


func _initialize() -> void: run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	if not ok: failures += 1; push_error(detail)
	return ok


func normalize(path: String) -> String:
	return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


func guarded() -> bool:
	var base := normalize(OS.get_environment("GACHA_QA_ROOT"))
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not normalize(OS.get_user_data_dir()).begins_with(base+"/"): return false
	for name in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		var dir := normalize(OS.get_environment(name))
		if dir != base and not dir.begins_with(base+"/"): return false
	return FileAccess.file_exists(base.path_join(".gacha-qa"))


func settle() -> void:
	for i in 3: await process_frame
	if graphical: await RenderingServer.frame_post_draw


func click(point: Vector2) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new(); e.position = point; e.global_position = point; e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		root.push_input(e,true)


func hit(key: String, label := "") -> bool:
	var b: Button = ui.plane.hits.get(key)
	if not check(b != null and b.is_visible_in_tree(),"Missing physical Gacha receiver: "+key+" / "+ui.phase): return false
	var box := b.get_global_rect(); var center := box.get_center()
	if not check(ui.plane.get_global_rect().grow(1).encloses(box),"Offstage receiver: "+key): return false
	if not label.is_empty(): check(b.accessibility_name == label,"Receiver language: "+key)
	click(center); return true


func snap(name: String) -> void:
	chrome(ui)
	if captures.is_empty(): return
	await settle()
	var img := root.get_texture().get_image()
	var path := captures.path_join("%s-%dx%d-%s.png"%[TranslationServer.get_locale(),root.size.x,root.size.y,name])
	if check(img != null and img.get_size()==root.size and img.save_png(path)==OK,"Capture failed: "+path): shots += 1


func chrome(n: Node, authored := false) -> void:
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is Screen.CapsulePlane.Clips.DrawView.TextLeaf: authored = true
	if n is Control:
		check(n.tooltip_text.is_empty(),"Tooltip in capsule UI: "+str(n.get_path()))
		if n is Button: check(n.flat and n.text.is_empty() and n.get_theme_stylebox("focus") is StyleBoxEmpty,"Exposed native button: "+str(n.get_path()))
		if not authored: check(not (n is Panel or n is Label or n is PanelContainer or n is Range or n is TabBar or n is LineEdit),"Native chrome: "+str(n.get_path()))
	for child in n.get_children(): chrome(child,authored)


func ticks(n: int) -> void:
	for i in n: ui.tick()


func skip_to_results() -> bool:
	return hit("start") and hit("skip") and check(ui.phase == "results", "Global skip did not finish")


func ink(shown: Image, under: Image, box: Rect2i) -> int:
	var count := 0
	for y in range(box.position.y,box.end.y,3):
		for x in range(box.position.x,box.end.x,3):
			var a := shown.get_pixel(x,y); var b := under.get_pixel(x,y)
			if maxi(absi(a.r8-b.r8),maxi(absi(a.g8-b.g8),absi(a.b8-b.b8))) >= 24: count += 1
	return count


func frame_ink() -> void:
	if not graphical: return
	var grid=ui.plane.grid; await settle(); var shown := root.get_texture().get_image()
	for group: Array in grid.artwork:
		for leaf in group: leaf.hide()
	await settle(); var under := root.get_texture().get_image()
	for group: Array in grid.artwork:
		for leaf in group: leaf.show()
	await settle(); var restored := root.get_texture().get_image()
	check(shown.get_data()==restored.get_data(),"Grid framebuffer changed after restoring only prize ink")
	var smallest := 100000
	for i in ui.pulls:
		var box := Rect2i(grid.get_global_transform_with_canvas()*grid.cells[i].grow(-5)).intersection(Rect2i(Vector2i.ZERO,root.size))
		var dots := ink(shown,under,box); smallest=mini(smallest,dots)
		check(not grid.artwork[i].is_empty() and dots>=maxi(18,floori(box.get_area()/9.0*0.045)),"Reward artwork missing: %s slot %d/%d (%d changed samples in %s)"%[ui.receipt.items[i].kind,i+1,ui.pulls,dots,box])
	print("GACHA_CARD_INK count=",ui.pulls," minimum=",smallest," kind=",ui.receipt.items[0].kind)
	await caption_ink()


func caption_ink() -> void:
	var grid := ui.plane.grid
	if not check(grid.captions.size()==ui.pulls,"One physical caption per registered card"): return
	var shown := root.get_texture().get_image()
	for label in grid.captions: label.hide()
	await settle(); var under := root.get_texture().get_image()
	for label in grid.captions:
		var box := Rect2i(label.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,label.size)).intersection(Rect2i(Vector2i.ZERO,root.size))
		check(label.get_viewport()==root and ink(shown,under,box)>=5,"Missing high-contrast caption in "+str(box)); label.show()
	var first := grid.captions[0]; var probe := Control.new(); first.get_parent().add_child(probe)
	probe.position=first.position; probe.size=first.size; probe.clip_contents=true; probe.mouse_filter=Control.MOUSE_FILTER_IGNORE; probe.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	var xf := probe.get_screen_transform(); var density := [maxf(xf.x.length(),xf.y.length())]
	probe.draw.connect(func():
		probe.draw_string_outline(first.font,first.baseline,first.value,first.alignment,first.width,first.font_size,1,Color("151822"),3,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density[0])
		probe.draw_string(first.font,first.baseline,first.value,first.alignment,first.width,first.font_size,first.color,3,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density[0]))
	first.hide(); await settle(); var region := Rect2i(xf*Rect2(Vector2.ZERO,first.size)); var pixels := shown.get_region(region).get_data()
	check(pixels==root.get_texture().get_image().get_region(region).get_data(),"Native framebuffer glyph reference x%d"%ui.pulls)
	density[0]=1.0; probe.queue_redraw(); await settle()
	if not is_equal_approx(xf.x.length(),1.0): check(pixels!=root.get_texture().get_image().get_region(region).get_data(),"Logical-density control indistinguishable x%d"%ui.pulls)
	probe.free(); first.show(); await settle()
	print("GACHA_CAPTION_DENSITY count=",ui.pulls," scale=",xf.x.length()," crop=",region)


func preview_ink() -> void:
	if not graphical: return
	var host: Control=ui.plane.hosts.preview; var view=ui.plane.skin.views[host]
	var path=Screen.CapsulePlane.Clips.resolve_address(ui.plane.tree("preview"),ui.preview_frame,"char",ui.plane.poses.preview)
	var candidates: Dictionary={}; ui.plane.skin.style_leaves(candidates,ui.plane.tree("preview"),path.id,path.frame,path.xf,path.path,ui.plane.poses.preview,{})
	var portraits := []; await settle(); var shown:=root.get_texture().get_image()
	for i in view.batch.items.size():
		var cmd:Dictionary=view.batch.items[i]
		if candidates.get(int(cmd.symbol_id),[]).any(func(row):return Screen.Bundle.placement_matrix(cmd).is_equal_approx(row[0])):
			portraits.append(view.sprites[i]); view.sprites[i].hide()
	view.invalidate(); await settle(); var under:=root.get_texture().get_image()
	for leaf in portraits: leaf.show()
	view.invalidate(); await settle(); var restored:=root.get_texture().get_image()
	var box:=Rect2i(ui.plane.get_global_transform_with_canvas()*Rect2(5,85,191,245))
	var dots:=ink(shown,under,box); print("GACHA_PREVIEW_INK frame=",ui.preview_frame," samples=",dots)
	check(dots>=120 and shown.get_data()==restored.get_data(),"Preview offstage/missing during notice or changing framebuffer")


func exercise(wallet: Wallet) -> void:
	wallet.data.gems = 0 # Exercise the insufficient-funds path independently of the welcome balance.
	var bank = root.get_node("ViewerAudio"); var session := ui.session; var initial := wallet.data.duplicate(true)
	check(ui.phase == "selector" and bank.track == "title", "Home music must survive capsule entry")
	await snap("selector")
	if not hit("preview"): return
	check(ui.preview == 1,"Preview did not advance")
	hit("draw1"); check(ui.notice_frame == 2 and wallet.data == initial and wallet.writes == 0 and not FileAccess.file_exists(wallet.path),"Unfunded selector changed profile")
	ticks(8); await preview_ink(); await snap("insufficient"); ticks(26)
	hit("prev"); check(ui.page == 1 and ui.group == 5 and not ui.plane.hits.page3.visible,"Group arrows auto-select or expose reserved banners")
	hit("page2"); check(ui.page == 18,"Last banner missing"); ticks(20); await preview_ink(); await snap("featured-18")
	hit("info"); check(ui.rates and ui.plane.frames.rates == 10,"Featured rates must reuse the only physical panel"); await snap("featured-rates"); hit("close_rates")
	hit("next"); hit("page2"); hit("info"); check(ui.plane.frames.rates == 3,"Elemental rates state"); await snap("element-rates"); hit("close_rates")
	hit("next"); hit("page4"); check(ui.page == 8 and ui.plane.hosts.materials.visible and not ui.plane.hosts.preview.visible,"Materials replace the unit preview")
	await snap("gold"); wallet.data.gold = 1000; wallet.tape = [1000]; hit("draw1")
	if not check(ui.phase=="disc" and wallet.data.tickets==1 and wallet.writes==1 and bank.track=="gacha_pull","Exact-price gold ticket not persisted at disc"): return
	await snap("disc"); if not skip_to_results(): return
	check(ui.plane.grid.badges[0] == ui.tr("Ticket ×%s")%"1","Ticket caption and quantity"); await frame_ink(); await snap("gold-ticket")
	var digest := FileAccess.get_sha256(wallet.path); hit("again")
	check(ui.phase == "results" and ui.notice_frame == 0 and not ui.plane.hosts.insufficient.visible and FileAccess.get_sha256(wallet.path)==digest,"Insufficient repeat must stay without selector notice")
	hit("back"); wallet.data.gold=1000; wallet.tape=[811,0]; hit("draw1"); if not skip_to_results(): return
	check(ui.receipt.items[0].kind=="material" and ui.plane.grid.badges[0] == ui.tr("Material %d ×%s")%[4,"1"],"Material ID, quantity and card")
	await frame_ink(); await snap("gold-material"); hit("back"); hit("page3"); check(ui.page==7 and not ui.plane.hits.draw40.visible,"Ticket ×40 must be inaccessible")
	wallet.tape = [900,0,0]; hit("draw1"); digest = FileAccess.get_sha256(wallet.path)
	if not check(ui.phase == "disc" and wallet.writes==3 and wallet.data.tickets==0,"Ticket purchase was not durable before the first touch"): return
	hit("start"); ticks(29); await snap("animation"); hit("disc_skip"); check(ui.cinematic==149,"Disc-local skip must go to 149, not results")
	ticks(13); if not check(ui.phase=="grid" and ui.waiting==16,"Missing grid delay"): return
	hit("speed"); ticks(15); check(ui.revealed==0 and ui.fast,"Speed should not charge or skip the initial wait")
	ticks(1); if not check(ui.phase=="unit" and ui.unit_frame==2,"Guaranteed unit missing large reveal"): return
	ticks(30); await snap("unit-reveal"); hit("dismiss_unit"); check(ui.unit_frame==61,"Large reveal shortcut")
	ticks(14); check(ui.phase=="results" and ui.plane.grid.covers.size()==1,"Single unit result")
	await frame_ink(); await snap("single-unit"); check(FileAccess.get_sha256(wallet.path)==digest,"Cinematic input rewrote the economic receipt")
	hit("back"); if not check(bank.track=="title" and ui.phase=="selector" and ui.page==7,"Exit from results must restore selector/music"): return
	wallet.data.tickets=10; wallet.tape=[]
	for i in 10: wallet.tape.append_array([900,0,0])
	hit("draw10"); if not skip_to_results(): return
	check(ui.plane.grid.covers.size()==10 and wallet.writes==4,"Ticket ×10 grid"); await frame_ink(); await snap("ticket-ten"); hit("back")
	hit("prev"); hit("page1"); wallet.data.gems=400; wallet.tape=[]
	var pools: Dictionary = ui.bundle.gacha_data.pools; wallet.data.pets[str(int(pools[ui.banner().bands[0].pools[0]].first))]=100
	wallet.data.pets[str(int(pools[ui.banner().bands[1].pools[0]].first))]=100
	for i in 40: wallet.tape.append_array(([800,0] if i%4==1 else [900,0]) if i%2 else [901,0,0])
	hit("draw40"); hit("start"); ticks(8); hit("disc_skip"); ticks(13); ticks(16); ticks(12)
	if not hit("skip"): return
	check(ui.plane.grid.covers.size()==40 and ui.revealed==40 and wallet.writes==5,"Forty-cell layout or duplicate write")
	var observed := {}
	for i in 40:
		var item: Dictionary = ui.receipt.items[i]; var tag := ui.plane.grid.badges[i]
		if item.gold>0: observed[int(item.gold)]=tag; check(tag.begins_with("+") and tag!=ui.tr("Lv.%d")%int(item.after),"Overflow must identify gold on that card")
		elif item.kind=="unit" and item.before==19: check(tag=="LB.20","Reaching LB20 is not overflow"); observed[0]=tag
	check(observed.has_all([0,200,500,2000]),"Missing boundary or overflow badge: %s"%[observed])
	check(observed.get(2000) == ui.tr("+%s gold") % "2,000", "Overflow gold keeps comma grouping in both languages")
	await frame_ink(); await snap("mixed-forty"); var amount: int = wallet.data.gems
	hit("again"); check(ui.phase=="retry" and ui.plane.hosts.retry_plate.visible and wallet.data.gems==amount-200 and wallet.writes==6,"Repeat must use same mode via frame 64")
	ticks(1); if not skip_to_results(): return
	check(ui.session==session and bank.track=="gacha_pull" and ui.plane.issue.is_empty(),"Repetition replaced session or lost artwork: "+ui.plane.issue)
	hit("back"); var good_path := wallet.path; wallet.path=good_path.path_join("impossible.json"); wallet.data.gems=5; wallet.tape=[800,0]
	var snapshot:=wallet.data.duplicate(true); hit("draw1"); check(wallet.data==snapshot and ui.phase=="selector" and ui.plane.error_field!=null and not ui.plane.status.visible,"Write failure must not charge or show native chrome")
	await snap("write-error"); wallet.path=good_path; check(wallet.restore().is_empty(),"Recover last durable wallet before opening Home")


func measure(label: String, seconds: float) -> void:
	var expected := root.size; var mode := root.mode; var times := PackedFloat64Array(); var draws := 0.0
	var start := Time.get_ticks_usec(); var last := start
	var peak := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	while last-start < seconds*1e6 or times.size() < 60:
		await process_frame
		var now := Time.get_ticks_usec(); times.append((now-last)/1000.0); last=now
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		peak = maxi(peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var n:=times.size(); times.sort(); var tail:=ceili(n*0.01); var slow:=0.0
	for i in tail: slow += times[n-1-i]/tail
	var targets := []
	for vp: SubViewport in root.find_children("*","SubViewport",true,false): targets.append([str(root.get_path_to(vp)),vp.size.x,vp.size.y])
	check(ui==current_scene and expected==root.size and mode==root.mode,"Window changed during measurement")
	print("GACHA_BUDGET ",JSON.stringify({"state":label,"locale":TranslationServer.get_locale(),"resolution":str(root.size),"mode":root.mode,"frames":n,"mean_ms":(last-start)/1000.0/n,"fps":n*1e6/(last-start),"low_1pct_fps":1000.0/slow,"p95_ms":times[ceili(n*.95)-1],"draw_calls_mean":draws/n,"vram_peak_bytes":peak,"subviewports":targets.size(),"targets":targets}))


func budget(wallet: Wallet) -> void:
	root.gui_disable_input=true; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0
	ui.set_process(true); await settle()
	for i in 60: await process_frame
	await measure("selector",5.0)
	wallet.data.gems=50; wallet.tape=[]
	for i in 10: wallet.tape.append_array([800,0] if i%2 else [901,0,0])
	ui.act("draw10"); ui.act("start"); ui.act("skip"); await settle(); await measure("results-10",5.0); ui.act("back")
	wallet.data.gems=200; wallet.tape=[]
	for i in 40: wallet.tape.append_array([901,0,0] if i%2 else [800,0])
	ui.act("draw40"); ui.act("start"); await measure("invocation-to-grid",6.0)
	ui.act("skip"); if not check(ui.phase=="results", "Missing measured result grid"): return
	await settle(); await measure("results-40",5.0); ui.act("back"); root.gui_disable_input=false


func run() -> void:
	if not check(guarded(),"Refusing non-isolated QA profile; use run_gacha_plane.ps1"): quit(1); return
	var initial_orphans:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if not check(initial_orphans==0,"QA begins with orphan nodes"): quit(1); return
	var args := OS.get_cmdline_user_args(); graphical = DisplayServer.get_name() != "headless"
	if not check(args.size()>=2 and args[0]=="--external-bundle" and args[1].is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(args[1]),"Pass a read-only bundle"): quit(1); return
	if "--captures" in args:
		var i:=args.find("--captures")+1
		if not check(i<args.size(),"Missing capture destination"): quit(1); return
		captures=args[i]
		if not check(normalize(captures).begins_with(normalize(OS.get_environment("GACHA_QA_ROOT"))+"/") and DirAccess.dir_exists_absolute(captures),"Capture folder must be inside QA root"): quit(1); return
	if not check((captures.is_empty() and "--budget" not in args) or graphical,"Captures/budget require a real framebuffer"): quit(1); return
	if not check(captures.is_empty() or "--budget" not in args,"Run captures and benchmarks separately"): quit(1); return
	if "--full" in args: root.mode = Window.MODE_FULLSCREEN
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	root.get_node("I18n").choose("es" if "--es" in args else "en")
	var wallet := Wallet.new(); wallet.path="user://capsule-qa-wallet.json"; set_meta(Profile.ACTIVE,wallet); set_meta(Nav.FROM_MENU,true)
	Nav.load_native_if_present()
	if not check(Nav.can_use(&"GachaSession"),"Debug GachaSession DLL required"): quit(1); return
	var home = load(Nav.HOME).instantiate(); root.add_child(home); current_scene=home; home.select_folder(args[1],false)
	if not check(home.stage.nominal and not home.bundle.gacha_data.is_empty(),"Home rejected the capsule bundle: "+home.get_node("%BundleStatus").text): home.free(); quit(1); return
	var art=weakref(home.bundle); var editor=weakref(home.session); var old=weakref(home); await settle()
	click(home.get_node("%Gacha").get_global_rect().get_center()); await settle(); ui=current_scene as Screen
	if not check(ui!=null and old.get_ref()==null and ui.bundle==art.get_ref() and ui.phase=="selector","Physical Home capsule did not enter real plane"): current_scene.free(); quit(1); return
	var screen_ref: WeakRef = weakref(ui); var draw_ref: WeakRef = weakref(ui.session)
	ui.set_process(false)
	if "--budget" in args: await budget(wallet)
	else: await exercise(wallet)
	if ui.phase=="selector":
		hit("home"); await settle(); check(current_scene.scene_file_path==Nav.HOME and current_scene.session==editor.get_ref() and current_scene.bundle==art.get_ref(),"Return lost Home session or bundle")
		if current_scene.scene_file_path==Nav.HOME:
			var bar=current_scene.skin.views[current_scene.plane.hosts.top_bar].batch
			for k in ["gems","gold"]:
				var field=Screen.CapsulePlane.Clips.resolve_address(current_scene.bundle.ui_tree("top_bar"),1,k+"x",[])
				check(not field.is_empty() and bar.items.any(func(cmd): return int(cmd.symbol_id)==field.id and cmd.get("text_value")==Screen.HomePlane.grouped(wallet.data[k])),"Home did not repaint live "+k)
			if "--budget" not in args:
				var last_hash:=FileAccess.get_sha256(wallet.path); wallet.issue="QA: wallet inaccessible"
				current_scene.get_node("%Gacha").pressed.emit(); await settle(); ui=current_scene as Screen
				if check(ui!=null and ui.phase=="unavailable","Protected wallet cannot enter the selector"):
					chrome(ui); check(ui.plane.error_field!=null and not ui.plane.status.visible,"Use the SWF error field with an active bundle")
					hit("home"); await settle()
				check(current_scene.scene_file_path==Nav.HOME and FileAccess.get_sha256(wallet.path)==last_hash,"Read error returned Home without changing the wallet")
	else: check(false,"Suite did not return to selector")
	current_scene.free(); await settle()
	check(art.get_ref()==null and editor.get_ref()==null and screen_ref.get_ref()==null and draw_ref.get_ref()==null,"Retained Home context or capsule session")
	var orphans:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(orphans==0,"Leaked nodes: %d"%orphans)
	print("GACHA_PLANE failures=%d captures=%d purchases=%d orphans=%d->%d"%[failures,shots,wallet.writes,initial_orphans,orphans]); quit(1 if failures else 0)
