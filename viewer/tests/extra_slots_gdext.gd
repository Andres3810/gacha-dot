extends SceneTree

const Home = preload("res://home/home.tscn")
const Nav = preload("res://hub/navigation.gd")
const Store = preload("res://common/local_store.gd")
const Chrome = preload("res://tests/plane_tooltips.gd")
const Entities = Store.Entities
var failures := 0
var base := ""
var mode := ""
var language := ""
var resolution := ""
var bundle_path := ""


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func norm(path: String) -> String: return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()


func isolated() -> bool:
	base = norm(OS.get_environment("EXTRA_SLOTS_QA_ROOT"))
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not FileAccess.file_exists(base.path_join(".gacha-qa")): return false
	for path in [OS.get_user_data_dir(),OS.get_temp_dir(),OS.get_config_dir(),OS.get_cache_dir(),OS.get_environment("APPDATA"),OS.get_environment("LOCALAPPDATA"),OS.get_environment("TEMP"),OS.get_environment("TMP")]:
		if norm(path) != base and not norm(path).begins_with(base+"/"): return false
	return true


func settle() -> void:
	for i in 3: await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw


func inventory() -> Dictionary:
	var pet := Entities.initial(true,20); pet.modelo = 5; pet.nombre = "QA pet"
	var object := Entities.initial(false,30); object.modelo = 9; object["desplazamiento Y"] = -267
	return {Entities.PET:{20:pet},Entities.OBJECT:{30:object}}


func session() -> RefCounted: return ClassDB.instantiate(&"CharaEditorSession")


func set_actor(g: RefCounted, slot: int, n: int) -> Dictionary:
	var edits := {}; var expected := {}
	for field: Dictionary in g.get_field_catalog():
		var i := int(field.index); var value: Variant
		if i < 10: value = str(n) if i==2 else "QA%d-%d" % [n,i]
		elif i >= 279: value = "0x%06X" % (0x123000+n*445+i)
		else:
			var lo := int(field.min) if field.min != null else 1
			var hi := int(field.max) if field.max != null else lo+4
			value = lo+posmod(n+i,mini(5,hi-lo+1))
		edits[i] = value; expected[field.name] = value
	var reply:Dictionary=g.set_fields(slot,edits)
	check(reply.ok and expected.size()==445 and g.get_all_fields(slot).fields==expected,"Create independent 445-field actor %d: %s" % [n,reply.get("error","")])
	return expected


func old_save(g: RefCounted) -> String:
	# Build the legacy ten-slot payload independently of the current writer.
	var records := PackedStringArray(["editor-v1|legacy|7|2|1"])
	var catalog: Array = g.get_field_catalog()
	for i in 10:
		var fields := set_actor(g,i,i+1); var values := PackedStringArray()
		for f: Dictionary in catalog: values.append(str(fields[f.name]))
		records.append("0||"+"|".join(values))
	return JSON.stringify({"version":2,"slots":"¦".join(records),"inventory":inventory()},"  ")


func bank(g: RefCounted) -> Array:
	var result := []
	for i in 90:
		var row: Dictionary = g.get_reserve_fields(i)
		if not check(row.get("ok",false) and row.fields.size()==445,"445 reserve fields at %d" % (i+1)): return []
		result.append(row.fields)
	return result


func core() -> void:
	var reference := session(); var data := old_save(reference)
	var store := Store.new(); var path := store.save_path
	if not check(Store.write_text(path,data).is_empty(),"Prepare a legacy ten-slot save"): return
	var g := session()
	if not check(store.restore(g).is_empty() and g.get_active_slot()==7 and g.get_scene_state().mode=="legacy" and g.get_scene_state().background==2 and g.get_scene_state().foreground==1,"Migrate the legacy save without changing scene or selection"): return
	var active := []
	for i in 10:
		active.append(reference.get_all_fields(i).fields); check(g.get_all_fields(i).fields==active[i],"Migrate active %d" % (i+1))
	check(g.get_meta(Entities.META,{})==inventory() and store.save(g,false).is_empty() and FileAccess.get_file_as_string(path)==data,"Opening old inventory must not rewrite it")
	var original := bank(g); var rows: Dictionary = g.get_reserve_summaries()
	if not check(original.size()==90 and rows.ok and rows.summaries.size()==90,"Migrate 90 reserves"): return
	for i in 90:
		check(rows.summaries[i].reserve==i and rows.summaries[i].label=="Default%d"%(i+1) and original[i].displayName==rows.summaries[i].label,"Address of initial reserve %d"%(i+1))
	var expected := []
	for i in 90:
		var slot := i%10; var actor := set_actor(g,slot,20+i); expected.append(actor)
		if not check(g.swap_reserve(slot,i).ok and g.get_all_fields(slot).fields==original[i] and g.get_reserve_fields(i).fields==actor,"All fields in both directions at %d"%(i+1)): return
		active[slot] = original[i]
	var before: String = g.export_save_payload().payload
	for invalid in [-1,90,91,"1",1.5,null]:
		check(not g.get_reserve_fields(invalid).ok and not g.swap_reserve(0,invalid).ok,"Reject reserve: "+str(invalid))
	for invalid in [-1,10,"0",null]: check(not g.swap_reserve(invalid,0).ok,"Reject active: "+str(invalid))
	check(g.export_save_payload().payload==before and g.get_active_slot()==7,"Rejected indices or reads changed state")
	if not check(store.save(g,false).is_empty(),"Write migrated bank"): return
	var other := session(); var read_store := Store.new()
	if not check(read_store.restore(other).is_empty(),"Restore migrated bank"): return
	rows = other.get_reserve_summaries(); var seen := {}
	for i in 90:
		var row: Dictionary = rows.summaries[i]
		check(row.reserve==i and row.label==expected[i].displayName and not seen.has(row.label),"90 distinct labels in physical order %d"%(i+1)); seen[row.label]=true
		check(other.get_reserve_fields(i).fields==expected[i],"All 445 fields in physical reserve %d (including 6, 60–69)"%(i+1))
	for i in 10: check(other.get_all_fields(i).fields==active[i],"No collateral active movement %d"%(i+1))
	check(other.get_active_slot()==7 and other.get_meta(Entities.META,{})==inventory(),"Inventory independent of reserve exchanges")
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var damaged: String = envelope.slots+"!"; envelope.slots=damaged
	check(not other.import_save_payload(damaged).ok and other.export_save_payload().payload==before,"Late corrupt reserve must not install a partial bank")
	var corrupt := JSON.stringify(envelope)
	check(Store.write_text(path,corrupt).is_empty(),"Prepare late corrupt reserve")
	var home = Home.instantiate(); root.add_child(home); current_scene=home
	check(home.store.protected_save,"Corrupt reserve protects the original file")
	var protected_state:String=home.session.export_save_payload().payload
	check(not home.transfer_reserve(0,59,"swap",1).is_empty() and home.session.export_save_payload().payload==protected_state,"Protected store refuses swap before either side is changed")
	home.notification(Node.NOTIFICATION_APPLICATION_PAUSED); home.free()
	check(FileAccess.get_file_as_string(path)==corrupt,"Pause/exit did not overwrite corrupt bank")
	check(DirAccess.remove_absolute(path)==OK,"Reset private corrupt fixture")
	home=Home.instantiate(); root.add_child(home); current_scene=home
	var outgoing:=set_actor(home.session,0,127); var incoming:Dictionary=home.session.get_reserve_fields(89).fields
	home.session.set_meta(Entities.META,inventory()); check(home.save(true).is_empty(),"Seed rollback baseline")
	var disk:=FileAccess.get_file_as_bytes(path); before=home.session.export_save_payload().payload
	home.store.save_path=base.path_join("does-not-exist/slots.dat")
	check(not home.transfer_reserve(0,89,"swap",1).is_empty() and home.session.export_save_payload().payload==before and FileAccess.get_file_as_bytes(path)==disk,"Failed replace rolls back complete bank and does not alter previous bytes")
	home.store.save_path=path
	check(home.transfer_reserve(0,89,"swap",1).is_empty() and home.session.get_all_fields(0).fields==incoming and home.session.get_reserve_fields(89).fields==outgoing and home.session.get_meta(Entities.META,{})==inventory(),"Retry exchanges actor and reserve exactly once")
	other=session(); read_store=Store.new()
	check(read_store.restore(other).is_empty() and other.export_save_payload().payload==home.session.export_save_payload().payload and other.get_meta(Entities.META,{})==inventory() and FileAccess.get_file_as_bytes(path)!=disk,"Successful retry persisted both halves and the inventory")
	home.free()


func migration() -> void:
	var source:=session(); var old:=old_save(source); var path:=Store.new().save_path
	if not check(Store.write_text(path,old).is_empty(),"Legacy save migration fixture"): return
	var home=await home_with_bundle(); if home==null: return
	var g:RefCounted=home.session; check(g.get_meta(Entities.META,{})==inventory(),"Bundle migration preserves sparse inventory")
	for i in 10: check(g.get_all_fields(i).fields==source.get_all_fields(i).fields,"Bundle migration preserves active %d"%(i+1))
	var index:=bundle_path.path_join("extra_slots/index.json"); var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(index))
	if not check(doc.has_all(["names","template_tail"]),"Missing candidate source template"): home.free(); return
	for i in 90: check(g.get_reserve_code(i).code==doc.names[i]+"|"+doc.template_tail,"Legacy save migration uses bundle template %d"%(i+1))
	var pieces:PackedStringArray=g.export_save_payload().payload.split("¦"); var code:String=g.get_reserve_code(59).code
	pieces[70]="Independent metadata|"+code
	if not check(g.import_save_payload("¦".join(pieces)).ok and home.save(true).is_empty(),"Install reserve label independent of displayName"): home.free(); return
	var panel=await front(home)
	if panel!=null:
		hit(panel,"pagebt"); await settle(); surface(panel,1,g)
		check(panel.art.get_node("extraslot15").accessibility_name.ends_with(" · Independent metadata"),"Cell reads saved label, not decoded character name")
		hit(panel,"closebt"); await settle()
	home.free()


func click(button: Control) -> bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree(),"Visible pointer receiver"): return false
	var at := button.get_global_transform_with_canvas()*(button.size/2)
	if not check(Rect2(Vector2.ZERO,root.size).has_point(at),"Hit outside viewport: "+str(button.name)): return false
	var motion := InputEventMouseMotion.new(); motion.position=at; motion.global_position=at; root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new(); event.position=at; event.global_position=at; event.button_index=MOUSE_BUTTON_LEFT; event.pressed=down; root.push_input(event,true)
	return true


func front(home) -> Control:
	var b: Button = home.plane.controls.get("slotsbt")
	if not check(is_instance_valid(b),"Home tool strip lacks slots receiver"): return null
	var original:Array=home.skin.views[home.plane.hosts.slots].batch.items.duplicate(true)
	click(b); await settle(); var panel = home.get("extra_slots")
	if not check(is_instance_valid(panel) and panel.is_visible_in_tree() and panel.page==0,"Open actual first page: "+home.get_node("%SaveStatus").text): return null
	compare_bars(original,panel_bar(panel),panel.tree)
	return panel


func hit(panel, key: String) -> bool: return click(panel.art.get_node_or_null(key))


func panel_bar(panel) -> Array:
	var items:Array=panel.clips.views[panel.art].batch.items
	var first:=items.find_custom(func(c): return c.symbol_id==25681)
	var after:=items.find_custom(func(c): return c.symbol_id==28157)
	return items.slice(first,after).duplicate(true) if first>=0 and after>first else []


func compare_bars(main: Array, embedded: Array, tree: Dictionary) -> void:
	if not check(main.size()>10 and main.size()==embedded.size(),"Rendered rack command count differs: %d / %d"%[main.size(),embedded.size()]): return
	var placement:=preload("res://customizer/item_visuals.gd").locate(tree,2,"charbar")
	var names:=0
	for i in main.size():
		var a:Dictionary=main[i].duplicate(true); var b:Dictionary=embedded[i].duplicate(true)
		var xf:Transform2D=placement.xf*preload("res://common/bundle.gd").placement_matrix(a)
		var bx:=preload("res://common/bundle.gd").placement_matrix(b); a.erase("matrix"); b.erase("matrix")
		if a.has("text_value"): names+=1
		if not check(a==b and xf.is_equal_approx(bx),"Rack leaf %d: identity/tint/text/registered transform differs"%i): return
	check(names>=10,"All ten active name leaves must be present in the live rack")


func actor_pixels(home) -> Image:
	var vp:SubViewport=home.stage.views[1].view
	var image:=vp.get_texture().get_image(); check(image.get_used_rect().has_area(),"Live actor has no visual ink")
	return image


func changed_ink(a: Image, b: Image) -> bool:
	if a.get_size()!=b.get_size(): return false
	var count:=0
	for y in range(0,a.get_height(),3):
		for x in range(0,a.get_width(),3):
			var p:=a.get_pixel(x,y); var q:=b.get_pixel(x,y)
			if (p.a8>64 or q.a8>64) and (abs(p.a8-q.a8)>32 or abs(p.r8-q.r8)+abs(p.g8-q.g8)+abs(p.b8-q.b8)>64):
				count+=1
				if count>=120: return true
	return false


func surface(panel, expected_page: int, g: RefCounted) -> void:
	var observed := {}; Chrome.inspect_node(panel,panel,str(expected_page),observed)
	check(observed.is_empty() and Chrome.check_visible(panel),"Visible native chrome/tooltip: "+str(observed))
	var cells := {}; var rows: Array = g.get_reserve_summaries().summaries
	for i in 45:
		var b: Control = panel.art.get_node_or_null("extraslot%d"%(i+1))
		if not check(is_instance_valid(b) and b.is_visible_in_tree(),"Missing reserve cell %d"%(i+1)): return
		var expected: String = rows[expected_page*45+i].label
		check(b.accessibility_name.ends_with(" · "+expected.get_slice("\n",0)),"Incorrect reserve label/address %d"%(expected_page*45+i+1))
		cells[b.get_global_rect().get_center()]=true
	check(panel.page==expected_page and cells.size()==45,"45 separate reserve targets")
	for i in 10:
		var b: Control = panel.art.get_node_or_null("slotbt%d"%(i+1))
		check(is_instance_valid(b) and b.is_visible_in_tree() and not b.accessibility_name.is_empty(),"Active cell %d"%(i+1))


func copy_choices(home, panel) -> void:
	var g:RefCounted=home.session; var catalog:Array=g.get_field_catalog(); var prior:Dictionary=g.get_reserve_fields(59).fields
	# Drive mode/policy transitions by actual buttons; compare all fields, not internal selector flags.
	for row:Array in [["copyclothesbt",1,"clothes"],["copycolorsbt",2,"clothes"],["copycolorsbt",3,"colors"],
		["copyhairbt",3,"hair"],["copycolorsbt",1,"swap"],["copycolorsbt",2,"swap"],["copybt",2,"full"],["copycolorsbt",3,"colors"],["copyhairbt",3,"hair"]]:
		var before:=set_actor(g,9,41+int(row[1])); var incoming:Dictionary=g.get_reserve_fields(59).fields; var expected:=before.duplicate()
		hit(panel,row[0]); hit(panel,"extraslot15")
		for f:Dictionary in catalog:
			var i:int=f.index; var take:=false
			match row[2]:
				"swap": take=true
				"full": take=i<279 or row[1]!=2
				"colors": take=i>=281
				"clothes": take=(i>=43 and i<=66) or (i>=192 and i<=201) or (row[1]==1 and i>=346 and i<=411)
				"hair": take=(i>=22 and i<=26) or (i>=204 and i<=215) or (row[1]==1 and i>=281 and i<=297)
			if take: expected[f.name]=incoming[f.name]
		if row[2]=="swap": prior=before
		check(g.get_all_fields(9).fields==expected and g.get_reserve_fields(59).fields==prior,"GUI copy/swap masks: %s, policy %d"%[row[2],row[1]])


func capture(tag: String) -> void:
	if mode!="capture": return
	await settle(); var image := root.get_texture().get_image()
	var path := base.path_join("cap").path_join("%s-%s-%s.png"%[language,resolution,tag])
	check(image!=null and image.get_size()==root.size and "%dx%d"%[root.size.x,root.size.y]==resolution and image.save_png(path)==OK,"Physical screenshot "+tag)


func measure(home, state: String) -> void:
	await settle(); for i in 30: await process_frame
	var start := Time.get_ticks_usec(); var last := start; var times := PackedFloat64Array(); var draws := 0; var mem := 0
	while last-start<5_000_000 or times.size()<60:
		await process_frame; var now := Time.get_ticks_usec(); times.append(now-last); last=now
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		mem=maxi(mem,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var n:=times.size(); times.sort(); var tail:=ceili(n*0.01); var slow:=0.0
	for i in tail: slow+=times[n-1-i]
	var pixels:=0; var views:Array=home.find_children("*","SubViewport",true,false)
	for vp: SubViewport in views: pixels+=vp.size.x*vp.size.y
	var size := "%dx%d"%[root.size.x,root.size.y]
	check(size==resolution and (root.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN])==(size=="1920x1080"),"Physical window: "+size+" mode "+str(root.mode))
	print("EXTRA_BENCH ",JSON.stringify({"state":state,"resolution":size,"window_mode":root.mode,"frames":n,"fps":n*1e6/(last-start),"low_1pct_fps":tail*1e6/slow,"viewports":views.size(),"viewport_pixels":pixels,"draw_calls_mean":float(draws)/n,"vram_peak_bytes":mem}))


func home_with_bundle():
	var home = Home.instantiate(); root.add_child(home); current_scene=home
	home.select_folder(bundle_path,false); await settle()
	if not check(home.stage.nominal,"Real Home bundle: "+home.get_node("%BundleStatus").text): home.free(); return null
	return home


func tour() -> void:
	var home = await home_with_bundle(); if home==null: return
	var g:WeakRef=weakref(home.session); var bundle:WeakRef=weakref(home.bundle); var old:WeakRef=weakref(home)
	var selected:=2 if mode=="capture" else 9
	if mode=="capture": home.pause_animation(true); await settle()
	if mode=="bench":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0
		await measure(home,"home")
	var panel = await front(home); if panel==null: home.free(); return
	var panel_ref:WeakRef=weakref(panel); var button_ref:WeakRef=weakref(panel.art.get_node("pagebt")); var vps:Array=panel.find_children("*","SubViewport",true,false)
	var view_ref:WeakRef=weakref(vps[0]) if not vps.is_empty() else null
	if mode=="bench":
		await measure(home,"page1"); hit(panel,"pagebt"); await settle(); check(panel.page==1,"Benchmark page 2"); await measure(home,"page2")
	else:
		surface(panel,0,home.session); await capture("page1")
		if mode=="legacy":
			var rows:Array=home.session.get_reserve_summaries().summaries
			for i in 90: check(rows[i].label=="Default%d"%(i+1),"v1 defaults in order")
		else:
			var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(bundle_path.path_join("bundle.json")))
			if check(doc.modules.has("extra_slots"),"Candidate is missing extra_slots module"):
				var idx: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(bundle_path.path_join(doc.modules.extra_slots.index)))
				for i in 90: check(home.session.get_reserve_code(i).code==idx.names[i]+"|"+idx.template_tail,"Authentic 445-token reserve %d"%(i+1))
		hit(panel,"slotbt%d"%(selected+1)); await settle(); check(home.session.get_active_slot()==selected and panel==home.extra_slots,"Changing active character does not dismiss the picker")
		var audio_index:int=home.audio.next_effect
		hit(panel,"pagebt"); await settle(); surface(panel,1,home.session); await capture("page2")
		check(home.audio.next_effect==audio_index,"Paging silently refreshes cells")
		var active: Dictionary=home.session.get_all_fields(selected).fields; var reserve: Dictionary=home.session.get_reserve_fields(59).fields
		var before:Image=actor_pixels(home) if mode=="capture" else null
		hit(panel,"swapbt"); hit(panel,"extraslot15"); await settle()
		check(home.session.get_all_fields(selected).fields==reserve and home.session.get_reserve_fields(59).fields==active,"Physical page 2 cell 15 swaps reserve 60 with selected actor")
		if before: check(changed_ink(before,actor_pixels(home)),"Swapping active 3 changes character framebuffer, not just caption or highlight")
		surface(panel,1,home.session); await capture("after-swap")
		if mode=="ui": copy_choices(home,panel)
		hit(panel,"pagebt"); await settle(); check(panel.page==0,"Page wraps without leaving chooser")
	var rendered_bar:=panel_bar(panel); var geometry:Dictionary=panel.tree
	var actor_after:Array=home.stage.views[1].batch.items.duplicate(true)
	var audit:={}; Chrome.inspect_node(home,home,"entire Home under chooser",audit)
	check(audit.is_empty(),"Home exposed chrome while chooser open: "+str(audit))
	hit(panel,"closebt"); await settle()
	check(panel_ref.get_ref()==null and button_ref.get_ref()==null and (view_ref==null or view_ref.get_ref()==null),"Panel, button and render target released on close")
	check(home.plane.controls.slotsbt.is_visible_in_tree() and home.session==g.get_ref() and home.bundle==bundle.get_ref(),"Close restores same Home/session/bundle")
	compare_bars(home.skin.views[home.plane.hosts.slots].batch.items,rendered_bar,geometry)
	if mode=="capture": check(home.stage.views[1].batch.items==actor_after and actor_pixels(home)!=null,"Restored Home renders the exchanged actor")
	await capture("back-home")
	if mode=="ui":
		var saved: String=home.session.export_save_payload().payload
		click(home.plane.controls.cheadbt); await settle()
		if check(current_scene!=null and current_scene.scene_file_path=="res://customizer/customizer.tscn" and old.get_ref()==null,"Navigate to customizer"):
			current_scene.get_node("%BackHome").pressed.emit(); await settle(); home=current_scene
			check(home.scene_file_path==Nav.HOME and home.session==g.get_ref() and home.bundle==bundle.get_ref() and home.session.export_save_payload().payload==saved,"Customizer return preserves session, bundle and bank")
	if is_instance_valid(current_scene): current_scene.free()
	await settle(); check(g.get_ref()==null and bundle.get_ref()==null,"Final release of editor and bundle")


func paused_writer() -> void:
	var home=await home_with_bundle(); if home==null: quit(1); return
	var panel=await front(home); if panel==null: home.free(); quit(1); return
	var refs:Dictionary = inventory(); home.session.set_meta(Entities.META,refs)
	var expected:Dictionary = set_actor(home.session,0,15)
	var incoming:Dictionary=home.session.get_reserve_fields(5).fields
	hit(panel,"swapbt"); hit(panel,"extraslot6")
	check(home.session.get_all_fields(0).fields==incoming and home.session.get_reserve_fields(5).fields==expected,"Physical swap before pause")
	# A distinct unsaved edit makes the pause boundary independently observable after killing the process.
	check(home.session.set_field(0,3,"paused draft").ok,"Prepare unsaved draft"); home.mark_slots_dirty()
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(Store.write_text(base.path_join("expected"),home.session.export_save_payload().payload).is_empty(),"Write independent live-state witness")
	if failures: home.free(); quit(1); return
	check(Store.write_text(base.path_join("paused"),str(OS.get_process_id())).is_empty(),"Publish completed pause")
	OS.delay_msec(90000); quit(1)


func crash_cycle() -> void:
	var launch := PackedStringArray(["--path",ProjectSettings.globalize_path("res://"),"--headless","--audio-driver","Dummy","--script",get_script().resource_path,"--","writer",language,resolution,bundle_path])
	var pid := OS.create_process(OS.get_executable_path(),launch)
	if not check(pid>0,"Create owned pause writer"): return
	var deadline:=Time.get_ticks_msec()+100000; var ready:=base.path_join("paused")
	while OS.is_process_running(pid) and not FileAccess.file_exists(ready) and Time.get_ticks_msec()<deadline: await create_timer(0.05).timeout
	var paused_ok:=OS.is_process_running(pid) and FileAccess.file_exists(ready) and FileAccess.get_file_as_string(ready)==str(pid)
	if OS.is_process_running(pid): check(OS.kill(pid)==OK,"Kill only owned writer PID")
	deadline=Time.get_ticks_msec()+3000
	while OS.is_process_running(pid) and Time.get_ticks_msec()<deadline: await process_frame
	if not check(paused_ok and not OS.is_process_running(pid),"Writer terminated after pause, before any clean shutdown"): return
	launch[launch.find("writer")]="reader"; var output:=[]
	var rc:=OS.execute(OS.get_executable_path(),launch,output,true); var text:="".join(output)
	check(rc==0 and "EXTRA_REOPEN_OK" in text and not "ERROR:" in text,"Independent reader: "+text)


func reopen() -> void:
	var home=Home.instantiate(); root.add_child(home); current_scene=home
	var expected:=FileAccess.get_file_as_string(base.path_join("expected"))
	check(not expected.is_empty() and not home.store.protected_save and home.session.export_save_payload().payload==expected and home.session.get_field(0,3).value=="paused draft" and home.session.get_reserve_fields(5).fields.displayName=="QA15-0" and home.session.get_meta(Entities.META,{})==inventory(),"Reread after abrupt death: every actor/reserve, draft and inventory")
	home.free(); if failures==0: print("EXTRA_REOPEN_OK")


func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not check(isolated() and args.size()==4,"Use the isolated reserve slot test runner"): quit(1); return
	mode=args[0]; language=args[1]; resolution=args[2]; bundle_path=args[3]
	if DisplayServer.get_name()=="headless": root.size=Vector2i(resolution.get_slice("x",0).to_int(),resolution.get_slice("x",1).to_int())
	if not check(language in ["en","es"] and bundle_path.is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(bundle_path),"Invalid QA fixture"): quit(1); return
	Nav.load_native_if_present(); var available:=Nav.can_use(&"CharaEditorSession")
	if not check(available==(mode!="no-dll"),"Unexpected DLL availability"): quit(1); return
	var start:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	root.get_node("I18n").apply(language)
	if mode=="smoke": await home_with_bundle(); if failures: quit(1)
	if mode=="smoke": return
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	match mode:
		"core": core()
		"migration": await migration()
		"no-dll":
			var home=Home.instantiate(); root.add_child(home); current_scene=home; await settle()
			var button:Button=home.get_node("%ExtraFallback"); check(button.is_visible_in_tree() and button.disabled,"No-DLL fallback button disabled")
			click(button); await settle(); check(not is_instance_valid(home.extra_slots) and not FileAccess.file_exists(home.store.save_path),"Disabled receiver opens/writes nothing"); home.free()
		"legacy","ui","capture","bench": await tour()
		"crash": await crash_cycle()
		"writer": await paused_writer(); return
		"reader": reopen()
		_: check(false,"Unknown QA mode")
	await settle(); var end:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(start==0 and end==0,"Orphaned scene nodes")
	print("EXTRA_SLOTS %s failures=%d orphans=%d->%d"%[mode,failures,start,end]); quit(int(failures>0))
