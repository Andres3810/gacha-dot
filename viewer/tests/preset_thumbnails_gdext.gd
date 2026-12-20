extends "res://tests/club_presets_gdext.gd"

const Thumbs = preload("res://customizer/preset_thumbnails.gd")
const Checks = preload("res://tests/preset_card_cache_checks.gd")
const CardStore = Checks.Store
const WITNESS := "user://cache/presets/cold-qa.json"
var refs: Array[WeakRef] = []
var pass_kind := "visual"
var witness := {}
var last_full := {}


func run() -> void:
	if not check(Checks.isolated(),"Preset QA requires a marked isolated case profile"): quit(1); return
	var args := OS.get_cmdline_user_args()
	if "--card-cache-check" in args:
		var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		await Checks.verify(self,check)
		await process_frame
		var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		check(before==0 and after==0,"Cache helper lifetimes")
		print("CARD_CACHE failures=%d orphans=%d->%d"%[failures,before,after]); quit(1 if failures else 0); return
	if "--card-pass" in args:
		var i := args.find("--card-pass")+1
		if not check(i < args.size() and args[i] in ["cold","warm","repair"],"Expected cold, warm or repair pass"): quit(1); return
		pass_kind = args[i]
	if not check(DisplayServer.get_name()!="headless" and "--external-bundle" in args,"Real bundle and graphical process required"): quit(1); return
	if pass_kind == "cold":
		if not check(not DirAccess.dir_exists_absolute(CardStore.ROOT) or DirAccess.get_files_at(CardStore.ROOT).is_empty(),"Cold pass requires a truly empty cache"): quit(1); return
	elif pass_kind in ["warm","repair"]:
		if not check(FileAccess.file_exists(WITNESS),"Cold-process witness required"): quit(1); return
		witness = Bundle.DrawData.new().read_object(WITNESS)
		if not check(witness.get("pid",OS.get_process_id())!=OS.get_process_id() and witness.get("size")==str(root.size),"Same physical window, different OS process"): quit(1); return
		if pass_kind == "repair":
			var dir := CardStore.directory(false); var names: Array = CardStore.list_entries(dir).get(witness.repair_key,[])
			if not check(names.size()==1 and Checks.bytes_at(CardStore.ROOT.path_join(names[0]),PackedByteArray([1,2,3])),"Damage exactly one committed thumbnail"): quit(1); return
	await super()


func inspect_page(ui, started: int, label_text: String) -> void:
	var panel = ui.panel_controls; var visible_count := 9 if panel.preset_family==1 and panel.preset_page in [1,7] else 10
	var tiles: Thumbs = panel.thumbs
	if not check(is_instance_valid(tiles),"HD layer missing"): return
	var seen := 0; var peak := 0; var total := 0; var draws := 0; var worst := 0; var last := started
	var first := -1; var partial := false
	while tiles.cards.size()!=visible_count and Time.get_ticks_usec()-started<60000000 and tiles.issue.is_empty():
		await process_frame
		var now := Time.get_ticks_usec(); worst=maxi(worst,now-last); last=now
		var views := tiles.find_children("*","SubViewport",true,false); seen=maxi(seen,views.size())
		partial = partial or tiles.cards.size() not in [0,visible_count]
		if not tiles.cards.is_empty() and first < 0: first = now-started
		if tiles.loads and (refs.is_empty() or refs.back().get_ref()!=tiles.loads): refs.append(weakref(tiles.loads))
		if not views.is_empty() and (refs.is_empty() or refs.back().get_ref()!=views[0]): refs.append(weakref(views[0]))
		peak=maxi(peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)); total=maxi(total,root.find_children("*","SubViewport",true,false).size()); draws=maxi(draws,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var elapsed := Time.get_ticks_usec()-started
	if not check(tiles.cards.size()==visible_count and tiles.issue.is_empty(),"All verified cards baked: "+tiles.issue): return
	check(not partial and tiles.stats.presentations==1,"Page presented together")
	if pass_kind in ["cold","warm","repair"]:
		var misses := visible_count if pass_kind=="cold" else int(pass_kind=="repair" and panel.preset_page==1)
		check(tiles.stats.ram_hits==0 and tiles.stats.bakes==misses and tiles.stats.disk_hits==visible_count-misses,"Measured actual disk hits and rebakes")
		if misses==0: check(seen==0 and tiles.stats.leaf_decodes==0,"Disk hit skips viewport and source leaves")
	seen = maxi(seen,int(tiles.stats.get("baker_created",false))) # A one-frame repair may fall between samples.
	await settle(); check(not tiles.baker and seen<=1 and tiles.cache.size()<=40,"Single temporary target, bounded texture cache")
	var row := {"page":label_text,"pass":pass_kind,"pid":OS.get_process_id(),"ms":elapsed/1000.0,"first_ms":(first if first>=0 else elapsed)/1000.0,"worst_frame_ms":worst/1000.0,"bakers_peak":seen,"resident":root.find_children("*","SubViewport",true,false).size(),"total_peak":total,"draws_peak":draws,"vram_bytes":maxi(peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)),"width":tiles.pixels.x,"height":tiles.pixels.y}
	row.merge(tiles.stats); print("CARD_BENCH ",JSON.stringify(row))
	var hd := capture_frame(label_text); tiles.hide(); await settle(); var flat := capture_frame(label_text+"-flat")
	var xf := tiles.get_global_transform_with_canvas()
	var required := Vector2i((Thumbs.ROOM*Vector2(xf.x.length(),xf.y.length())).round()); var digests := PackedStringArray()
	for cell in 10:
		var room := Thumbs.aperture(cell); var area := Rect2i(xf*room.grow(-2))
		var desired: Dictionary = ui.bundle.preset_clubs[panel.preset_family-1].entries[(panel.preset_page-1)*10+cell]
		var a := hd.get_region(area); var b := flat.get_region(area)
		if not desired.has("code"): check(a.get_data()==b.get_data() and not tiles.cards.has(cell),"Untouched exception"); continue
		if not check(tiles.cards.has(cell),"Missing verified card %d"%cell): continue
		var tex: Image = tiles.cards[cell].get_image(); var samples := 0; var matching := 0
		check(tex.get_size()==required and tex.has_mipmaps() and a.get_data()!=b.get_data(),"Distinct physical framebuffer ink in cell %d"%cell)
		if pass_kind!="visual": digests.append(CardStore.digest(tex.get_data()))
		for y in range(4,tex.get_height()-4,2):
			for x in range(4,tex.get_width()-4,2):
				var c := tex.get_pixel(x,y)
				if c.a8!=255 or c!=tex.get_pixel(x+2,y) or c!=tex.get_pixel(x,y+2): continue
				var screen := Vector2i(xf*(room.position+(Vector2(x,y)+Vector2(0.5,0.5))*room.size/Vector2(required))); var ink := hd.get_pixelv(screen)
				samples+=1; matching+=int(absf(c.r-ink.r)+absf(c.g-ink.g)+absf(c.b-ink.b)<0.06)
		check(samples>30 and matching>samples*0.90,"Composited pigment reaches cell %d: %d/%d"%[cell,matching,samples])
		var strip := Rect2i(xf*Rect2(room.position+Vector2(3,room.size.y+4),Vector2(room.size.x-6,19)))
		check(hd.get_region(strip).get_data()==flat.get_region(strip).get_data(),"Printed name preserved")
	if pass_kind!="visual":
		var tag := str(panel.preset_page); last_full[tag] = "-".join(digests).sha256_text()
		if pass_kind != "cold": check(last_full[tag]==witness.pages[tag],"Disk/rebaked portrait pixels match cold process")
		elif tag=="1": witness.repair_key = tiles.keys_by_cell[1]
	tiles.show(); await settle()


func exercise() -> void:
	var args:=OS.get_cmdline_user_args(); var lang:=args[args.find("--language")+1] if "--language" in args else "en"; root.get_node("I18n").apply(lang)
	var home := new_home(); current_scene=home; home.select_folder(external_bundle,false)
	home.open_editor(EDITOR,0,"",6); await scene_changed; var ui=current_scene; ui.pause_animation(true); var panel=ui.panel_controls
	var prefix:="%dx%d-%s-"%[root.size.x,root.size.y,lang]; var start:=Time.get_ticks_usec(); ui.panel_go(2)
	refs.append_array([weakref(ui),weakref(ui.bundle),weakref(ui.session),weakref(panel.thumbs)])
	await inspect_page(ui,start,prefix+"1-1")
	if failures: ui.free(); return
	if pass_kind!="visual":
		start=Time.get_ticks_usec(); button_input(panel.layer.get_node("presetrightbt")); await inspect_page(ui,start,prefix+"1-2")
		var extent: Vector2i = panel.thumbs.pixels
		if panel.thumbs.cards.has(1): refs.append(weakref(panel.thumbs.cards[1]))
		ui.free(); await create_timer(0.6).timeout; await settle()
		check(refs.all(func(w):return w.get_ref()==null),"Fresh process released cards, workers, viewports and contexts")
		if pass_kind=="cold" and failures==0:
			witness.merge({"pid":OS.get_process_id(),"size":str(root.size),"pages":last_full})
			check(Checks.bytes_at(WITNESS,JSON.stringify(witness).to_utf8_buffer()),"Save isolated cold-process witness")
		elif pass_kind=="repair" and failures==0:
			var dir := CardStore.directory(false)
			check(CardStore.read(dir,CardStore.list_entries(dir).get(witness.repair_key,[]),extent)!=null,"Replacement remains readable on disk after teardown")
		return
	await pick(ui,2,"first",false)
	var previous: String=fields(ui)[0]; button_input(panel.layer.get_node("presetbt1")); await settle(); check(ui.modal and ui.modal.subclip==26526,"Randomizer hit unchanged"); ui.modal.close(); await settle()
	start=Time.get_ticks_usec(); button_input(panel.layer.get_node("presetrightbt")); await inspect_page(ui,start,prefix+"1-2")
	for i in 5: panel.preset_nav(2)
	await inspect_page(ui,Time.get_ticks_usec(),prefix+"1-7"); button_input(panel.layer.get_node("presetbt7")); check(fields(ui)[0]==previous,"Unverified slot does not equip")
	for family: int in [2,40]:
		button_input(panel.layer.get_node("presetclubbt")); await settle(); start=Time.get_ticks_usec(); button_input(panel.picker.surface.buttons["clubbt%d"%family]); await inspect_page(ui,start,prefix+"%d-1"%family)
		if family==40:
			button_input(panel.layer.get_node("presetbt2")); await settle(); capture_frame(prefix+"confirm"); button_input(panel.picker.surface.buttons.closebt); await settle()
		await pick(ui,2,"equip",false)
	var tile: Thumbs=panel.thumbs; var cached: Texture2D=tile.cards[1]; refs.append(weakref(cached))
	panel.preset_nav(3); panel.preset_nav(2)
	check(tile.cards.get(1)==cached and tile.work.is_empty() and tile.baker==null,"Cached page switch needs no GPU target")
	cached=null; tile=null
	ui.free(); await create_timer(0.6).timeout; await settle(); check(refs.all(func(w):return w.get_ref()==null),"Baker, cards, catalog and contexts released")
