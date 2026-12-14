extends "res://tests/extra_slots_gdext.gd"

const Editor = preload("res://animator/animator.tscn")
const Edit = preload("res://animator/clip_edit.gd")
const Files = preload("res://common/animation_store.gd")
const Bundle = preload("res://common/bundle.gd")
const Fixture = preload("res://tests/gdext_parity.gd")
const Process = preload("res://tests/mods_process.gd")
var refs: Array[WeakRef] = []
var gl := false


func prepare_actor(folder: String, native: RefCounted) -> Bundle:
	var head:=Fixture.placed(1,4,"head"); head.matrix.ty=-60
	var arm:=Fixture.placed(2,5,"shoulder"); arm.matrix.tx=-40; arm.matrix.ty=-20
	var defs:=[Fixture.timeline(24343,[[Fixture.placed(1,2,"char")]]),Fixture.timeline(2,[[Fixture.placed(1,3,"char")]]),Fixture.timeline(3,[[head,arm]]),Fixture.timeline(4,[[Fixture.placed(1,6,"head")]]),Fixture.timeline(6,[[Fixture.placed(1,7,"mouth")]]),Fixture.timeline(7,[[Fixture.placed(1,101)],[Fixture.placed(1,103)]]),Fixture.timeline(5,[[Fixture.placed(1,102)]])]
	var hair:=Fixture.placed(2,108,"fronthair"); hair.matrix.ty=-90
	defs[4]=Fixture.timeline(6,[[Fixture.placed(1,7,"mouth"),hair,Fixture.placed(3,8,"eye1"),Fixture.placed(4,11,"eye2"),Fixture.placed(5,109,"eyebrow1")]])
	for side in 2:
		var id:=8+3*side; var member:="eye%d"%(side+1)
		defs.append(Fixture.timeline(id,[[Fixture.placed(1,104+side),Fixture.placed(2,id+1,member)]])); defs.append(Fixture.timeline(id+1,[[Fixture.placed(1,id+2,"pupil")]])); defs.append(Fixture.timeline(id+2,[[Fixture.placed(1,106+side)]]))
	var doc:={"schemaVersion":2,"swfSha256":"a".repeat(64),"rootSymbolId":24343,"timelines":defs}; var path:=folder.path_join("actor.json")
	check(Store.write_text(path,JSON.stringify(doc)).is_empty() and native.load_timelines("actor",path).ok,"Load generated rig")
	var assets:={}
	for i in 9:
		var w:=8 if i in [5,6] else 30 if i in [3,4] else 40; var h:=6 if i in [5,6] else 14
		var id:=str(i+101); var img:=Image.create_empty(2*w,2*h,false,Image.FORMAT_RGBA8); img.fill([Color.RED,Color.GREEN,Color.BLUE,Color.WHITE,Color.SILVER,Color.MAGENTA,Color.CYAN,Color.YELLOW,Color.ORANGE][i]); check(img.save_png(folder.path_join(id+".png"))==OK,"Generate leaf")
		assets[id]={"type":"shape","png":id+".png","offset_x":0,"offset_y":-3,"width":w,"height":h}
	var file:="leaf-assets.json"; check(Store.write_text(folder.path_join(file),JSON.stringify({"schemaVersion":1,"scale":2,"swfSha256":doc.swfSha256,"assets":assets,"unsupported":{}})).is_empty(),"Write synthetic index")
	var b:=Bundle.new(); b.folder=folder; b.source_hash=doc.swfSha256; b.scale_factor=2; b.modules.character={"leaf_assets":file}; check(b.check_index(file),b.error)
	check(native.set_fields(0,{"showHead":1,"showFace":1,"eye1Id":1,"eye2Id":1,"pupil1Id":1,"pupil2Id":1,"showNearShoulder":1,"bodyTintStep":0,"editorFacing":1,"mouthId":1}).ok,"Synthetic slot"); return b


func shot(ed, name: String) -> void:
	await settle(); var bad:={}; Chrome.inspect_node(ed,ed,name,bad); check(bad.is_empty(),"Unexpected chrome: "+str(bad))
	if mode=="visual":
		var img:=root.get_texture().get_image(); check(img!=null and img.get_size()==root.size and img.save_png(base.path_join("cap/"+name+".png"))==OK,"Capture "+name)


func capture_actor(ed) -> Image:
	ed.plane.hide(); await settle(); var image:=root.get_texture().get_image(); var rect:Rect2=ed.get_global_transform_with_canvas()*ed.plane.VIEW
	ed.plane.show(); return image.get_region(Rect2i(rect))


func centroid(image: Image, color: Color) -> Vector2:
	var total:=Vector2.ZERO; var count:=0
	for y in image.get_height():
		for x in image.get_width():
			var c:=image.get_pixel(x,y)
			if Vector3(c.r-color.r,c.g-color.g,c.b-color.b).length()<0.04: count+=1; total+=Vector2(x,y)
	check(count>10,"Missing framebuffer ink "+str(color)); return total/maxi(count,1)


func gesture(ed, part: String, angle: float) -> void:
	ed.select(part); var pivot:Vector2=ed.actor.pivot(part); var start:=Vector2(-24,0)
	ed.plane.begin_gizmo(pivot+start)
	if check(ed.plane.drag=="rotate","Ring acquired at "+part): ed.plane.motion(pivot+start.rotated(deg_to_rad(angle)))
	ed.plane.drag=""; ed.end_drag()


func draw_cut(ed, polygon:Array) -> String:
	ed.select("front_hair"); ed.plane.command("lasso"); var xf:Transform2D=ed.plane.part_transform()
	for p:Vector2 in polygon: ed.plane.add_vertex(xf*p)
	ed.plane.finish_cut(); check(ed.part!="front_hair" and not ed.plane.tracing,"Create polygon region: "+ed.status); return ed.part


func details(ed) -> void:
	var clip_before:Dictionary=ed.clip; ed.open_document(Edit.fresh("Details"),""); ed.rec=true
	var at0:=await capture_actor(ed)
	for row:Array in [["pupil_left",Color.MAGENTA,Color.CYAN],["pupil_right",Color.CYAN,Color.MAGENTA],["eye_left",Color.WHITE,Color.SILVER],["eyebrow_left",Color.ORANGE,Color.CYAN]]:
		ed.select(row[0]); ed.set_values({"dy":6}); var img:=await capture_actor(ed)
		check(centroid(at0,row[1]).distance_to(centroid(img,row[1]))>2,"Independent "+str(row[0])); check(centroid(at0,row[2]).distance_to(centroid(img,row[2]))<1,"Sibling stays put: "+str(row[0])); ed.history(true)
	ed.select("head"); ed.set_values({"dx":4,"rot_deg":8}); var head_moved:=await capture_actor(ed)
	for color:Color in [Color.CYAN,Color.MAGENTA]: check(centroid(head_moved,color).distance_to(centroid(at0,color))>2,"Iris inherits head")
	ed.history(true)
	var id:=draw_cut(ed,[Vector2(3,-2),Vector2(16,-2),Vector2(16,9),Vector2(3,9)])
	var from:Vector2=ed.actor.pivot(id); var hair_xf:Transform2D=ed.actor.anchors.front_hair.local_to_plane; var shift:=hair_xf.x*52.0+hair_xf.y*5.0
	ed.seek(0.5); ed.set_values({"dx":shift.x,"dy":shift.y,"rot_deg":10}); var dest:Vector2=ed.actor.pivot(id)
	ed.plane.hide(); await settle(); var screen:=root.get_texture().get_image(); var xf:Transform2D=ed.get_global_transform_with_canvas(); var a:=screen.get_pixelv(Vector2i(xf*from)); var b:=screen.get_pixelv(Vector2i(xf*dest)); ed.plane.show()
	check(not a.is_equal_approx(Color.YELLOW) and b.is_equal_approx(Color.YELLOW),"Cutout moves with a real hole: %s -> %s"%[a,b]); ed.plane.command("base"); ed.plane.hide(); await settle(); screen=root.get_texture().get_image(); check(screen.get_pixelv(Vector2i(xf*from)).is_equal_approx(Color.YELLOW),"Keep base restores original pixels"); ed.plane.show()
	var s:Sprite2D=ed.actor.body.view.sprites[0]; var d=ed.actor.body.view.batch; var cmd:Dictionary=d.items[0]; var entry:Dictionary=d.assets[str(int(cmd.symbol_id))]
	check(d.raster_scale==2 and s.texture.get_size()==Vector2(entry.width,entry.height)*2 and s.texture.get_image().has_mipmaps(),"HD texels reach the leaf")
	ed.actor.magnify(1.5,ed.actor.size/2); await settle(); check(s.get_viewport()==root and root.get_texture().get_size()==Vector2(root.size) and ed.actor.body.view.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,"Zoom draws HD directly to physical framebuffer")
	ed.actor.magnify(1/1.5,ed.actor.size/2); ed.open_document(clip_before,"")


func synthetic() -> void:
	var temp:=DirAccess.create_temp("animator-"); var native:=session(); var b:=prepare_actor(temp.get_current_dir(),native)
	var ed=Editor.instantiate(); ed.bundle=b; ed.session=native; root.add_child(ed); current_scene=ed; refs.append(weakref(ed)); await settle()
	if not check(ed.operational and ed.actor.anchors.has_all(["head","arm_left"]),"Synthetic editor ready: "+ed.status): ed.free(); return
	if gl: await details(ed)
	ed.rec=true; gesture(ed,"arm_left",-12); gesture(ed,"head",10); ed.select("head","mouth_frame"); ed.set_values({"mouth_frame":1})
	ed.select("arm_left"); ed.curve="ease_in_out"; ed.key_action("curve"); ed.seek(0.5); gesture(ed,"arm_left",55); gesture(ed,"head",-40); ed.select("head","mouth_frame"); ed.set_values({"mouth_frame":2})
	check(Edit.track(ed.clip,"arm_left").rot_deg.size()==2 and Edit.track(ed.clip,"arm_left").rot_deg[0].curve=="ease_in_out","Two recorded poses with outgoing curve")
	if gl:
		ed.seek(0); var a:=await capture_actor(ed); var sprite=ed.actor.body.view.sprites.back(); var ink:Material=sprite.material
		ed.seek(0.25); var b_img:=await capture_actor(ed); check(sprite==ed.actor.body.view.sprites.back() and ink==sprite.material,"Stable sprite and shader")
		ed.seek(0.5); var c:=await capture_actor(ed); var a0:=centroid(a,Color.GREEN); var a1:=centroid(b_img,Color.GREEN); var a2:=centroid(c,Color.GREEN)
		check(a0.distance_to(a1)>3 and a1.distance_to(a2)>3 and a0.distance_to(a2)>a0.distance_to(a1),"Three distinct arm poses in framebuffer")
		check(centroid(a,Color.RED).distance_to(centroid(b_img,Color.RED))>2 and centroid(c,Color.BLUE)!=Vector2.ZERO,"Head interpolated; mouth switched")
		ed.onion=true; ed.show_pose(); var on:=await capture_actor(ed); check(c.get_data()!=on.get_data(),"Onion changes real actor framebuffer")
		var count:=0
		for y in on.get_height():
			for x in on.get_width():
				var p:=on.get_pixel(x,y); var q:=c.get_pixel(x,y)
				if p.g-q.g>0.06 and p.b-q.b>0.06 and absf(p.g-p.b)<0.02: count+=1
		check(count>10,"Neutral translucent ghost behind current pose")
	ed.seek(0.5); ed.select("arm_left"); ed.key_action("copy"); ed.seek(0.75); ed.key_action("paste"); var keys:Array=Edit.track(ed.clip,"arm_left").rot_deg
	check(keys.size()==3 and keys[2].v==keys[1].v,"Paste at cursor"); ed.key_action("delete"); ed.history(true); check(ed.clip.tracks.has({"part":"arm_left","rot_deg":keys}),"Undo restores keyed track"); ed.history(false); check(Edit.track(ed.clip,"arm_left").rot_deg.size()==2,"Redo delete")
	ed.rec=false; ed.set_values({"rot_deg":27}); check(Edit.track(ed.clip,"arm_left").rot_deg.size()==2 and not ed.draft.is_empty(),"Preview without REC"); ed.key_action("add"); check(Edit.track(ed.clip,"arm_left").rot_deg.size()==3,"Manual key")
	check(ed.save_now(),"Save clip"); var path:=Files.DIR.path_join(ed.clip.id+".json"); var text:=FileAccess.get_file_as_string(path)
	var read:=Files.new().read_clip(native,ed.clip.id)
	check(native.validate_animation_json(text).ok and read.get("revision")==ed.revision and read.clip.id==ed.clip.id and Edit.track(read.clip,"head").mouth_frame[1].v==2 and is_equal_approx(Edit.value(read.clip,"arm_left","rot_deg",0.25,{}),Edit.value(ed.clip,"arm_left","rot_deg",0.25,{})),"Atomic roundtrip of interpolation and discrete state"); check(Store.write_text(Files.DIR+"/bad.json","{").is_empty(),"Malformed neighbor")
	var rows:Array=ed.files.library(native).rows; check(rows.size()==2 and rows.any(func(r):return r.id=="bad" and not r.error.is_empty()),"Isolate invalid row")
	check(Store.write_text(path,"{broken").is_empty() and not ed.save_now() and FileAccess.get_file_as_string(path)=="{broken","Do not overwrite corrupted current clip"); check(ed.duplicate_clip(),"Recover to new ID")
	check(not Array(DirAccess.open(Files.DIR).get_files()).any(func(f):return f.ends_with(".tmp")),"No temp files after rename"); ed.free()


func fallback() -> void:
	var ed=Editor.instantiate(); root.add_child(ed); current_scene=ed; await settle(); check(not ed.operational and not ed.actor.visible and not ed.status.is_empty(),"Clean no-DLL notice"); refs.append(weakref(ed)); ed.close_editor(); await scene_changed; check(current_scene.scene_file_path==Nav.HOME,"Fallback returns home"); current_scene.free()


func child_args(kind: String) -> PackedStringArray:
	return PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--",kind,language,resolution,bundle_path])


func pause_cycle() -> void:
	var marker:=base.path_join("paused"); var pid:=Process.spawn(child_args("writer")); if not check(pid>0,"Spawn private writer"): return
	var deadline:=Time.get_ticks_msec()+180000
	while OS.is_process_running(pid) and not FileAccess.file_exists(marker) and Time.get_ticks_msec()<deadline: await create_timer(0.05).timeout
	var ready:=OS.is_process_running(pid) and FileAccess.file_exists(marker) and FileAccess.get_file_as_string(marker)==str(pid)
	if OS.is_process_running(pid): check(OS.kill(pid)==OK,"Terminate owned writer")
	if not check(ready,"Writer acknowledged pause before termination"): return
	var output:=[]; check(Process.execute(child_args("reader"),output,true)==0 and "ANIMATOR_REOPEN_OK" in str(output),"Fresh reader: "+str(output))


func reader() -> void:
	var files:=Files.new(); var r:=files.read_clip(session(),"pause-test")
	if not check(not r.has("error") and r.clip.name=="Paused inline" and Edit.track(r.clip,"head").rot_deg[0].v==23,"Paused clip reopened after abrupt exit"): return
	var reg:Dictionary=r.clip.custom_regions[0]
	if check(reg.parent_part=="front_hair" and reg.cut_parent and reg.polygon.size()==3 and Edit.track(r.clip,reg.region_id).dx[0].v==3,"Region and keys survive fresh process"): print("ANIMATOR_REOPEN_OK")


func perf(ed, workload:String) -> void:
	ed.onion=false; ed.clip.loop=true; check(ed.install(ed.clip),"Loop benchmark clip"); ed.play(true); var times:=[]; var draws:=0; var vram:=0
	for i in 40: await process_frame
	var begin:=Time.get_ticks_usec(); var last:=begin
	while last-begin<6000000 or times.size()<120:
		await process_frame; var now:=Time.get_ticks_usec(); times.append(now-last); last=now
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); vram=maxi(vram,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	times.sort(); var n:=ceili(times.size()*0.01); var slow:=0.0
	for i in n: slow+=times[-1-i]
	var sample:={"size":"%dx%d"%[root.size.x,root.size.y],"frames":times.size(),"fps":times.size()*1000000.0/(last-begin),"low":1000000.0*n/slow,"draws":float(draws)/times.size(),"resident":root.find_children("*","SubViewport",true,false).size(),"animator":ed.find_children("*","SubViewport",true,false).size(),"vram_bytes":vram}
	sample.workload=workload
	check(ed.playing and sample.size==resolution and draws>0,"Continuous ANGLE playback at requested size"); print("ANIMATOR_BENCH ",JSON.stringify(sample)); ed.play(false)


func real() -> void:
	var temp:=DirAccess.create_temp("animator-wallet-"); preload("res://tests/economy_fixture.gd").install(self,temp.get_current_dir()); set_meta(Nav.FROM_MENU,true)
	var home=Home.instantiate(); root.add_child(home); current_scene=home; home.select_folder(bundle_path,false)
	if not check(home.bundle.folder==bundle_path and home.bundle.scale_factor==2,"HD bundle accepted: "+home.get_node("%BundleStatus").text): home.free(); return
	var mods:=root.get_node("ViewerMods"); var dir:="user://mods/anim-test"; var img:=Image.create_empty(18,20,false,Image.FORMAT_RGBA8); img.fill(Color.LIME_GREEN)
	check(DirAccess.make_dir_recursive_absolute(dir)==OK and img.save_png(dir+"/hat.png")==OK,"Temporary mod art")
	var entry:={"entry_id":"hat","mode":"add","category":"hat","tintable":false,"image":"hat.png"}; check(Store.write_text(dir+"/mod.json",JSON.stringify({"schema_version":1,"id":"anim-test","name":"QA","author":"QA","version":"1","entries":[entry]})).is_empty() and mods.reload_mods().is_empty() and mods.set_active("anim-test",true).is_empty(),"Mount temporary mod")
	check(home.session.set_fields(1,{38:mods.effective_max("hat",0)}).ok,"Equip added hat on slot 2")
	var b:=weakref(home.bundle) as WeakRef; var s:=weakref(home.session) as WeakRef; refs.append_array([b,s,weakref(home)])
	home.get_node("%Scenery").pressed.emit(); await scene_changed; var studio=current_scene; refs.append(weakref(studio))
	if not check(studio.operational,"Studio bound: "+studio.status): studio.free(); return
	if gl:
		await settle(); var point:Vector2=studio.plane.get_global_transform_with_canvas()*studio.plane.hits.animator.get_center()
		for down:bool in [true,false]:
			var event:=InputEventMouseButton.new(); event.position=point; event.button_index=MOUSE_BUTTON_LEFT; event.pressed=down; root.push_input(event,true)
	else: studio.activate("animator")
	var ed=studio.animator
	if not check(ed!=null,"Reachable Studio animator tab"): studio.free(); return
	refs.append(weakref(ed)); await settle()
	if not check(ed.operational and ed.bundle==b.get_ref() and ed.session==s.get_ref() and ed.status.is_empty(),"Animator reused live Studio session: "+ed.status): studio.free(); return
	ed.rec=true; ed.select("head"); ed.set_values({"rot_deg":23})
	if mode=="writer":
		draw_cut(ed,[Vector2(-8,-8),Vector2(8,-8),Vector2(0,8)]); ed.set_values({"dx":3})
		ed.clip.id="pause-test"; ed.plane.Inline.begin(ed.plane,Rect2(68,7,154,29),ed.clip.name,false,15,ed.plane.submit.bind("name")).input.text="Paused inline"; studio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(not ed.dirty and ed.clip.name=="Paused inline" and Store.write_text(base.path_join("paused"),str(OS.get_process_id())).is_empty(),"Durable paused inline value"); return
	ed.plane.command("slot+"); check(ed.slot==1 and ed.actor.body.view.batch.items.any(func(c):return c.get("mod_resource")=="anim-test:hat/image"),"Animate modded OC without changing active slot"); ed.plane.command("slot-")
	ed.curve="ease_in_out"; ed.key_action("curve"); ed.select("arm_left"); ed.set_values({"rot_deg":-16}); ed.select("head","mouth_frame"); ed.set_values({"mouth_frame":1,"eyes_frame":1}); ed.seek(0.5); ed.set_values({"mouth_frame":2,"eyes_frame":2,"rot_deg":-12}); ed.select("arm_left"); ed.set_values({"rot_deg":44}); ed.seek(0.25)
	if mode=="bench": await perf(ed,"6.14b"); ed.seek(0.25)
	if not check(ed.actor.anchors.has_all(["pupil_left","pupil_right","eye_left","front_hair"]),"Visible facial rig and hair in real OC: "+str(ed.actor.anchors.keys())): studio.free(); return
	ed.seek(0); ed.select("eye_left"); ed.set_values({"scale_y":1}); ed.select("pupil_left"); ed.set_values({"dx":0}); ed.select("pupil_right"); ed.set_values({"dx":0}); ed.seek(0.5); ed.set_values({"dx":3}); ed.select("pupil_left"); ed.set_values({"dx":3}); ed.select("eye_left"); ed.set_values({"scale_y":0.8}); ed.select("pupil_left")
	ed.actor.magnify(2,ed.actor.pivot("pupil_left")-ed.actor.position); await shot(ed,"iris")
	ed.seek(0); ed.select("front_hair"); var anchor:Dictionary=ed.actor.anchors.front_hair; var bounds:Array=anchor.box
	var local:Transform2D=anchor.local_to_plane.affine_inverse(); var w:float=bounds[2]-bounds[0]; var h:float=bounds[3]-bounds[1]; var origin:=Vector2(bounds[0],bounds[1]); ed.plane.command("lasso")
	for q:Vector2 in [Vector2(0.045,0.40),Vector2(0.19,0.44),Vector2(0.145,0.69)]: ed.plane.add_vertex(ed.plane.part_transform()*(local*(origin+q*Vector2(w,h))))
	await shot(ed,"polygon"); ed.plane.finish_cut(); var region_id:String=ed.part; ed.set_values({"dx":0,"rot_deg":0}); ed.seek(0.5); ed.set_values({"dx":10,"rot_deg":18}); await shot(ed,"cutout")
	ed.actor.magnify(0.5,ed.actor.pivot("pupil_left")-ed.actor.position); ed.seek(0.25); ed.select(region_id); await shot(ed,"gizmo-timeline"); ed.plane.command("onion"); await shot(ed,"onion"); ed.save_now(); ed.plane.command("library"); await shot(ed,"library"); ed.plane.command("dismiss"); ed.play(true); await shot(ed,"play"); ed.play(false)
	if mode=="bench": await perf(ed,"face+cutout")
	ed.close_editor(); await settle(); check(studio.animator==null and studio.plane.visible and studio.bundle==b.get_ref() and studio.session==s.get_ref(),"Return to unchanged Studio")
	studio.leave(); await scene_changed; check(current_scene.scene_file_path==Nav.HOME and current_scene.bundle==b.get_ref(),"Return Home without reload"); current_scene.free()


func run() -> void:
	if not check(isolated(),"Requires a marked temporary APPDATA"): quit(1); return
	var args:=OS.get_cmdline_user_args(); if not check(args.size()==4,"Use animator runner"): quit(1); return
	mode=args[0]; language=args[1]; resolution=args[2]; bundle_path=args[3]; gl=DisplayServer.get_name()!="headless"
	root.get_node("I18n").apply(language); Nav.load_native_if_present(); var before:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if not check(root.get_node("I18n").choose_animator(true),"Opt isolated profile into Animator"): quit(1); return
	if check(Nav.can_use(&"CharaEditorSession")== (mode!="no-dll"),"DLL availability"):
		match mode:
			"no-dll": await fallback()
			"synthetic": await synthetic()
			"crash": await pause_cycle()
			"reader": reader()
			"writer","visual","ui","bench": await real()
			_: check(false,"Unknown mode")
	if mode=="writer" and failures==0: return
	await settle(); for ref:WeakRef in refs: check(ref.get_ref()==null,"Retained reference after exit")
	var after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(before==0 and after==0,"Orphan count")
	print("ANIMATOR failures=%d orphans=%d->%d"%[failures,before,after]); quit(int(failures!=0))
