extends "res://tests/objects_103_gdext.gd"

const E = Store.Entities
const State = preload("res://studio/studio_state.gd")
const Chrome = preload("res://tests/plane_tooltips.gd")
const Child = preload("res://tests/mods_process.gd")
const MOD_DIR := "user://mods/object-probe"
const SLOT := 3
const WARM := Color("ee3418")
const COOL := Color("19e8df")


func mod_fixture() -> bool:
	if not check(not DirAccess.dir_exists_absolute(MOD_DIR) and DirAccess.make_dir_recursive_absolute(MOD_DIR)==OK,"Fresh synthetic mod folder"): return false
	var image := Image.create_empty(128,96,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(5,7,46,31),WARM); image.fill_rect(Rect2i(68,50,56,39),COOL)
	var doc := {"schema_version":1,"id":"object-probe","version":"1","name":"Object probe","author":"QA","description":"Private test",
		"entries":[{"entry_id":"corners","category":"object","mode":"add","image":"corners.png","tintable":false}]}
	if not check(image.save_png(MOD_DIR+"/corners.png")==OK and Store.write_text(MOD_DIR+"/mod.json",JSON.stringify(doc)).is_empty(),"Write synthetic asymmetric corners"): return false
	var mods := root.get_node("ViewerMods")
	return check(mods.reload_mods().is_empty() and mods.set_active("object-probe",true).is_empty(),"Activate asymmetric fixture")


func record_contract() -> void:
	var old := E.initial(false,1); var raw := {E.OBJECT:{"1":old}}; var out := {}
	check(E.decode(raw,out,true) and out[E.OBJECT][1]==old and E.object_scale(old)==Vector2.ONE,"Legacy inventory retains neutral object scale")
	var edits := {E.OBJECT_X:-711,E.OBJECT_Y:501,E.SCALE_X:15,E.SCALE_Y:300,E.FLIP_X:true,E.FLIP_Y:true}
	raw[E.OBJECT]["1"] = old.merged(edits,true)
	check(not E.decode(raw,{}),"Extended live fields are never valid in a bundle preset")
	check(E.decode(raw,out,true) and out[E.OBJECT][1]==raw[E.OBJECT]["1"],"Object-only local inventory accepts both extended axes")
	for bad: Dictionary in [{E.SCALE_X:0},{E.SCALE_Y:301},{E.FLIP_X:2},{E.OBJECT_X:0.5},{E.OBJECT_Y:-901}]:
		raw[E.OBJECT]["30"] = old.merged(bad,true)
		var before := out.duplicate(true)
		check(not E.decode(raw,out,true) and out==before,"No partial import from a malformed last row: "+str(bad))


func adjusted_read() -> void:
	var fresh: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var store := Store.new(); store.save_path = "user://slots.dat"
	var issue:=store.restore(fresh)
	if not check(issue.is_empty() and not store.protected_save,"Reopen stable object ID and adjustments: "+issue): return
	var r: Dictionary = fresh.get_meta(E.META,{})[E.OBJECT][SLOT]
	check(Bundle.mod_entry(-2,r.modelo).get("ref")=="object-probe:corners" and E.object_scale(r)==Vector2(-0.75,-1.25) and E.object_offset(r)==Vector2(50,50),"All inventory edits survive a new process")
	var s := State.new()
	check(s.bind(fresh,null).is_empty() and s.has_memory(7) and s.get_entity("object",SLOT).flip,"Separate scene flip and memory reopen")
	check(s.set_record("object",SLOT,{E.SCALE_X:100,E.FLIP_X:false}).is_empty() and s.set_entity("object",SLOT,{"flip":false}).is_empty(),"Change the current state, not the memory")
	check(s.load_memory(7).is_empty() and s.get_record("object",SLOT)==r and s.get_entity("object",SLOT).flip,"Recall restores inventory and placement independently")


func markers(image: Image, label_text: String) -> Vector2:
	var warm := Vector2.ZERO; var cool := Vector2.ZERO; var n := 0; var m := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x,y)
			if absi(c.r8-WARM.r8)<9 and absi(c.g8-WARM.g8)<9 and absi(c.b8-WARM.b8)<9:
				warm += Vector2(x,y); n+=1
			elif absi(c.r8-COOL.r8)<9 and absi(c.g8-COOL.g8)<9 and absi(c.b8-COOL.b8)<9:
				cool += Vector2(x,y); m+=1
	if not check(n>=8 and m>=8,label_text+" distinct pigment samples: "+str([n,m])): return Vector2.ZERO
	return warm/n-cool/m


func mirror(a: Vector2, b: Vector2, axes: Vector2, context: String) -> void:
	check(absf(a.x)>3 and absf(a.y)>3 and a.sign()*axes==b.sign(),context+" asymmetric pixel order: "+str([a,b]))


func tile(ui, member: String, frame: int) -> Image:
	var panel = ui.panel_controls
	var holder := Visuals.locate(panel.tree,frame,member)
	for p: Dictionary in Bundle.placements(panel.tree,holder.get("id",0)):
		if p.symbolId == 27849:
			return stage_crop(Rect2i(panel.host.get_global_transform_with_canvas()*holder.xf*ui.bundle.hit_rect(panel.tree,p)))
	check(false,"Missing tile mask: "+member); return Image.create_empty(1,1,false,Image.FORMAT_RGBA8)


func adjust_click(ui, key: String) -> void:
	button_input(ui.panel_controls.layer.get_node("ObjectAdjust/"+key)); await settle()


func panel_cases(ui) -> void:
	var panel = ui.panel_controls; var observation := {}
	for sz: Vector2i in [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)]:
		root.size=sz; await settle()
		for lang in ["en","es"]:
			root.get_node("I18n").apply(lang); await settle()
			var tag := "objects-flip-%dx%d-%s" % [sz.x,sz.y,lang]
			var view: Control = panel.layer.get_node("ObjectAdjust")
			check(view.get_node("FlipX").accessibility_name==("Invertir X" if lang=="es" else "Flip X") and view.get_node("Reset").accessibility_name==("Restablecer" if lang=="es" else "Reset"),"Localized EN/ES actions")
			Chrome.inspect_node(ui,ui,tag,observation)
			var a := aperture(ui,false); var before := markers(stage_crop(a),tag)
			var icon := markers(tile(ui,"objecta",103),tag+" icon")
			await adjust_click(ui,"FlipX"); await quiet(); var x := markers(stage_crop(a),tag+" X")
			mirror(before,x,Vector2(-1,1),tag+" Flip X"); mirror(icon,markers(tile(ui,"objecta",103),tag+" icon X"),Vector2(-1,1),tag+" tile X")
			check(panel.layer.get_node("ObjectAdjust/FlipX").button_pressed,"Visible active toggle")
			capture_frame(tag); await adjust_click(ui,"FlipY"); await quiet()
			var xy := markers(stage_crop(a),tag+" XY"); mirror(x,xy,Vector2(1,-1),tag+" Flip Y")
			await adjust_click(ui,"Reset"); await quiet()
			check(markers(stage_crop(a),tag+" reset").distance_to(before)<0.15 and not panel.layer.get_node("ObjectAdjust/FlipX").button_pressed and not panel.layer.get_node("ObjectAdjust/FlipY").button_pressed,"Reset restores both display axes and indicators")
	check(observation.is_empty(),"No native chrome/tooltip in all six cases: "+str(observation))


func preview_cases(ui) -> void:
	var panel = ui.panel_controls; var picker = panel.picker
	var large := aperture(ui,false); var base := markers(stage_crop(large),"neutral detail")
	await press(ui,"subobjectsbt"); var grid := markers(tile(ui,"studioobject3.objectx",100),"inventory")
	await press(ui,"objectbt3"); await press(ui,"changeobjectbt"); var lateral := aperture(ui,true)
	var preview := markers(stage_crop(lateral),"neutral gallery preview"); button_input(picker.surface.buttons.closebt); await quiet()
	await adjust_click(ui,"FlipY"); await press(ui,"changeobjectbt")
	mirror(preview,markers(stage_crop(lateral),"inverted gallery preview"),Vector2(1,-1),"Gallery inherits inventory")
	button_input(picker.surface.buttons.closebt); await quiet(); await press(ui,"subobjectsbt")
	mirror(grid,markers(tile(ui,"studioobject3.objectx",100),"inverted inventory"),Vector2(1,-1),"Grid inherits inventory")
	await press(ui,"objectbt3"); await adjust_click(ui,"Reset"); await adjust_click(ui,"Step"); await adjust_click(ui,"Step")
	for i in 4: await adjust_click(ui,"ScaleXMinus")
	await quiet(); var narrow := markers(stage_crop(large),"minimum width")
	check(absf(narrow.x)<absf(base.x)*0.3 and absf(narrow.y-base.y)<2,"Minimum width changes actual ink without changing height")
	await adjust_click(ui,"ScaleYPlus"); await quiet(); var taller := markers(stage_crop(large),"125% height")
	check(absf(taller.y)>absf(base.y)*1.10,"Independent Y scale changes actual vertical ink spacing")
	for i in 7: await adjust_click(ui,"ScaleYPlus")
	check(E.object_scale(panel.entity()).is_equal_approx(Vector2(0.15,3)) and panel.layer.get_node("ObjectAdjust/ScaleXMinus").disabled and panel.layer.get_node("ObjectAdjust/ScaleYPlus").disabled,"Reach extended scale endpoints without wrapping")
	await adjust_click(ui,"Reset"); var original: Dictionary = panel.entity().duplicate(true)
	panel.set_entity("modelo",40); await quiet(); var vanilla := stage_crop(large)
	await adjust_click(ui,"FlipX"); await quiet(); changed_pixels(vanilla,stage_crop(large),"Vanilla inventory X",120)
	await adjust_click(ui,"Reset"); await quiet(); check(vanilla.get_data()==stage_crop(large).get_data(),"Vanilla reset, pixel exact")
	panel.set_entity("modelo",original.modelo); await settle(); await adjust_click(ui,"ScaleXMinus"); await adjust_click(ui,"ScaleYPlus")
	await adjust_click(ui,"OffsetXPlus"); await press(ui,"objectb1"); await adjust_click(ui,"FlipX"); await adjust_click(ui,"FlipY")
	check(E.object_scale(panel.entity())==Vector2(-0.75,-1.25) and E.object_offset(panel.entity())==Vector2(50,50),"Coarse position and scale with independent reflection")


func exercise() -> void:
	var h := new_home(); current_scene=h; h.select_folder(external_bundle,false); h.pause_animation(true)
	if not check(h.stage.nominal,"Real registered 900×500 plane"): h.free(); return
	button_input(h.plane.controls.cobjectsbt); await scene_changed; await quiet()
	var ui=current_scene; await press(ui,"objectbt3")
	var mods := root.get_node("ViewerMods"); var id: int=mods.effective_max("object",386)
	ui.panel_controls.set_entity("modelo",id); ui.panel_controls.set_entity("intensidad del tinte",0); await quiet()
	await panel_cases(ui); await preview_cases(ui)
	if not button_input(ui.plane.buttons.studiobts): return
	await scene_changed; await quiet(); var studio=current_scene
	if not check(studio.operational,"Studio bound"): return
	studio.choose("object",SLOT); studio.open_panel("objects")
	check(studio.state.set_entity("object",SLOT,{"x":225,"y":260}).is_empty(),"Place object beside Studio selector"); studio.paint(); await quiet()
	var area := Rect2i(studio.plane.get_global_transform_with_canvas()*Rect2(70,105,310,290))
	var inherited := markers(stage_crop(area),"Studio inherited")
	check(inherited.x>0 and inherited.y>0,"Both inventory reflections propagate to stage")
	var hit: Rect2 = studio.plane.hits["objects:flipbt"]
	click_at(studio.plane.get_global_transform_with_canvas()*hit.get_center()); await quiet()
	mirror(inherited,markers(stage_crop(area),"Studio own flip"),Vector2(-1,1),"Placement flip composes, not overwrites")
	var expected: Dictionary = studio.state.get_record("object",SLOT)
	check(expected[E.FLIP_X] and expected[E.FLIP_Y] and studio.selection().flip,"Studio click left both inventory flags intact")
	check(studio.state.save_memory(7).is_empty() and studio.save(true).is_empty(),"Durable scene/memory and separate slots")
	var invalid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(studio.state.path)); var separate: State = State.new()
	var env: PackedStringArray = invalid.extrascenestring.split("¦",true)
	env[6]=env[6].replace('"escala X":75','"escala X":0'); invalid.extrascenestring="¦".join(env); invalid.erase("sha256")
	invalid.version=1; invalid.object_adjust["3"][E.SCALE_X]=75; invalid.object_adjust["3"][E.SCALE_Y]=125; invalid.object_adjust["3"][E.OBJECT_X]=50
	invalid.sha256=JSON.stringify(invalid).sha256_text(); var bytes:=JSON.stringify(invalid); separate.path="user://invalid-memory.dat"
	var blank: RefCounted=ClassDB.instantiate(&"CharaEditorSession")
	check(Store.write_text(separate.path,bytes).is_empty() and not separate.bind(blank,null).is_empty() and separate.protected_save and not blank.has_meta(E.META) and not separate.flush().is_empty() and FileAccess.get_file_as_string(separate.path)==bytes,"Bad memory extension with valid checksum fails atomically")
	var logs := []; var args := PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--reopen"])
	var rc := Child.execute(args,logs,true)
	check(rc==0 and "OBJECTS_ADJUST_REOPEN 0" in str(logs),"Independent process round-trip: "+str(logs))
	studio.free(); await quiet()


func run() -> void:
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not check(app.is_absolute_path() and app==OS.get_environment("MATRIX_CASE").replace("\\","/").simplify_path() and not preload("res://tests/qa_paths.gd").is_profile(app) and FileAccess.file_exists(app.path_join(".gacha-qa")) and ProjectSettings.globalize_path("user://").begins_with(app+"/"),"Marked isolated APPDATA/MATRIX_CASE required"): quit(1); return
	record_contract()
	if "--contract" in OS.get_cmdline_user_args():
		print("Object inventory contract: ",failures," failures"); quit(int(failures>0)); return
	Navigation.load_native_if_present()
	if not check(Navigation.can_use(&"CharaEditorSession"),"Native session required"): quit(1); return
	if "--reopen" in OS.get_cmdline_user_args():
		adjusted_read(); print("OBJECTS_ADJUST_REOPEN ",failures); quit(int(failures>0)); return
	if not check(DisplayServer.get_name()!="headless" and not DirAccess.dir_exists_absolute(MOD_DIR) and not FileAccess.file_exists("user://slots.dat") and not FileAccess.file_exists("user://studio_state.dat") and not FileAccess.file_exists("user://mods_config.json"),"OpenGL and fresh profile required"): quit(1); return
	if not check("--external-bundle" in OS.get_cmdline_user_args(),"External bundle required") or not fixture() or external_bundle.is_empty(): quit(1); return
	set_meta(Navigation.FROM_MENU,true); private_dir=ProjectSettings.globalize_path("user://")
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if mod_fixture(): await exercise()
	if is_instance_valid(current_scene): current_scene.free()
	await settle(); var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before==0 and after==0,"No orphan nodes")
	for file in ["corners.png","mod.json"]: DirAccess.remove_absolute(MOD_DIR+"/"+file)
	DirAccess.remove_absolute(MOD_DIR)
	print("Objects adjust: failures=",failures," orphans=",before,"->",after); quit(int(failures>0))
