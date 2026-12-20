extends "res://tests/animator_gdext.gd"

const State = preload("res://studio/studio_state.gd")
const ExportPanel = preload("res://common/png_export_panel.gd")


func motion(id: String, face := false) -> Dictionary:
	var doc := Edit.fresh(id); doc.id=id; doc.loop=true; doc.duration_sec=0.25
	for t: float in [0.0,0.25]:
		Edit.put(doc,"arm_left","rot_deg",t,180*t,"linear"); Edit.put(doc,"root","dx",t,160*t,"linear")
		if face:
			Edit.put(doc,"pupil_left","dx",t,12*t,"linear"); Edit.put(doc,"eye_right","scale_y",t,1-1.5*t,"linear")
			Edit.put(doc,"strand","dx",t,80*t,"linear")
	if face: doc.custom_regions=[{"region_id":"strand","name":"QA","parent_part":"front_hair","polygon":[[-5,-5],[12,-5],[1,14]],"pivot":[0,0],"cut_parent":true}]
	return doc


func chrome(control: Control) -> void:
	var bad := {}; Chrome.inspect_node(control,control,mode,bad); check(bad.is_empty(),"Visible chrome: "+str(bad))
	var rect := Rect2(Vector2.ZERO,root.size)
	check(rect.grow(1).encloses(control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)),"Plane exceeds physical viewport")


func fallback() -> void:
	var studio=preload("res://studio/studio.tscn").instantiate(); root.add_child(studio); current_scene=studio; await settle()
	check(not studio.operational and studio.stage==null and not studio.status.is_empty(),"Studio requires the debug extension")
	refs.append(weakref(studio)); studio.free(); await super()


func screenshot(name: String) -> void:
	if mode!="visual": return
	await settle(); check(root.get_texture().get_image().save_png(base.path_join("cap/"+name+".png"))==OK,"Write QA screenshot")


func sequence(panel: ExportPanel, extent: Vector2i, name: String, cancel_mid := false) -> void:
	panel.duration=0.25; panel.fps=24; panel.start_export()
	if not check(panel.job!=null,"Start export: "+panel.status): return
	var job := panel.job; refs.append(weakref(job)); refs.append(weakref(job.viewport)); var folder := job.folder
	if cancel_mid: job.progress.connect(func(n: int,_count: int):
		if n==3: job.cancel())
	await process_frame; chrome(panel)
	if name=="stage-alpha": await screenshot("progress")
	while panel.job: await process_frame
	if cancel_mid:
		check(not DirAccess.dir_exists_absolute(folder) and panel.result=="" and panel.progress_count==3,"Cancel cleans all partial frames"); return
	if not check(panel.result==folder and panel.status=="","Finish export: "+panel.status): return
	var dir := DirAccess.open(folder); var files := dir.get_files(); var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("export_manifest.json")))
	check(files.size()==7 and manifest is Dictionary and manifest.size()==6 and manifest.width==extent.x and manifest.height==extent.y and manifest.fps==24 and manifest.duration_sec==0.25 and manifest.frame_count==6 and manifest.transparent_bg==panel.transparent,"Exact files and manifest: "+str(manifest))
	var first: Image
	for i in 6:
		var path := folder.path_join("frame_%04d.png"%(i+1)); var img := Image.load_from_file(path)
		if not check(img!=null and img.get_size()==extent,"Decode "+path): return
		if panel.transparent:
			for p: Vector2i in [Vector2i.ZERO,Vector2i(extent.x-1,0),Vector2i(0,extent.y-1),extent-Vector2i.ONE]: check(img.get_pixelv(p).a8==0,"Transparent corner")
			check(img.get_region(Rect2i(extent/4,extent/2)).get_used_rect().has_area(),"Nonempty center")
		else: check(img.get_pixel(0,0).is_equal_approx(Color.CORNFLOWER_BLUE),"Included custom backdrop")
		if i==0: first=img
		if i==5:
			check(first.get_data()!=img.get_data(),"Exported motion between frames 1 and 6")
			if mode=="visual": check(img.save_png(base.path_join("cap/"+name+".png"))==OK,"QA export frame")


func place_actors(studio) -> void:
	for i in 3:
		var doc:=motion("qa-clip-%d"%i,i==0)
		check(not Files.new().write_clip(studio.session,doc,"").has("error"),"Generate synthetic clip")
		check(studio.state.set_entity("actor",i+1,{"on":true,"x":245+i*185,"y":410,"step":1}).is_empty(),"Place OC")
		check(studio.state.assign(i+1,{"animation_id":doc.id,"speed":[1.0,0.5,2.0][i],"offset_sec":0.025*i,"loop_mode":["inherit","on","off"][i]}).is_empty(),"Assign independent clip")
	check(studio.state.set_background({"id":2}).is_empty() and studio.state.set_entity("object",1,{"on":true,"x":315,"y":380}).is_empty(),"Place object and background")
	studio.kind="actor"; studio.slot=1; studio.paint()
	check(studio.operational and studio.stage.ordered.size()>=4,"Three actors plus scenery: "+studio.status)


func bench(studio) -> void:
	studio.transport("playing",false); var times:=[]; var draws:=0; var vram:=0
	for i in 40: await process_frame
	var begin:=Time.get_ticks_usec(); var last:=begin
	while last-begin<6000000 or times.size()<120:
		await process_frame; var now:=Time.get_ticks_usec(); times.append(now-last); last=now
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); vram=maxi(vram,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var n:=ceili(times.size()*0.01); times.sort(); var slow:=0.0
	for i in n: slow+=times[-1-i]
	var resident:=root.find_children("*","SubViewport",true,false).size(); var actors:=0
	for i in 3: actors+=studio.stage.rows[i].actor.clip_layer.find_children("*","SubViewport",true,false).size()
	check(actors==0 and vram>0 and draws>0 and "%dx%d"%[root.size.x,root.size.y]==resolution,"ANGLE workload and resident viewports")
	print("STUDIO_BENCH ",JSON.stringify({"size":resolution,"frames":times.size(),"fps":times.size()*1e6/(last-begin),"low":1e6*n/slow,"resident":resident,"actors":actors,"draws":float(draws)/times.size(),"vram_bytes":vram}))


func reader() -> void:
	var state:=State.new(); var native:=session(); var b:=Bundle.new()
	if not check(state.bind(native,b)=="" and state.transport.mode=="paused" and state.get_entity("actor",3).animation_id=="qa-clip-2","Paused live state in fresh process"): return
	for i in 15:
		if not check(state.load_memory(i+1)=="" and state.get_entity("actor",2).speed==0.5 and state.get_entity("actor",3).offset_sec==0.05 and state.get_entity("actor",1).animation_id=="qa-clip-0" and state.get_entity("actor",10).animation_id=="qa-clip-1","Memory %d"%(i+1)): return
	print("ANIMATOR_REOPEN_OK")


func custom_media(studio, folder: String) -> void:
	var music:=folder.path_join("silence.mp3"); var out:=FileAccess.open(music,FileAccess.WRITE)
	var packet:=PackedByteArray([255,251,144,0]); packet.resize(417)
	for i in 96: check(out.store_buffer(packet),"Write synthetic MPEG frame")
	out.close(); var r:Dictionary=studio.audio.media.import_file(music,"studio")
	check(not r.has("error") and studio.audio.music.stream is AudioStreamMP3 and studio.audio.custom_id==r.id,"Use custom BGM")
	var image:=Image.create_empty(90,50,false,Image.FORMAT_RGB8); image.fill(Color.CORNFLOWER_BLUE)
	var bg:=folder.path_join("back.png"); check(image.save_png(bg)==OK,"Write synthetic backdrop"); r=studio.audio.media.import_file(bg)
	check(not r.has("error") and studio.state.set_custom_bg(r.id)=="","Select custom backdrop"); studio.paint()


func real() -> void:
	var temp:=DirAccess.create_temp("studio-export-"); preload("res://tests/economy_fixture.gd").install(self,temp.get_current_dir()); set_meta(Nav.FROM_MENU,true)
	var home=Home.instantiate(); root.add_child(home); current_scene=home; home.select_folder(bundle_path,false)
	if not check(home.bundle.folder==bundle_path and home.bundle.scale_factor==2,"Real HD bundle"): home.free(); return
	home.get_node("%Scenery").pressed.emit(); await scene_changed; var studio=current_scene; refs.append(weakref(studio))
	if not check(studio.operational,"Studio available: "+studio.status): studio.free(); return
	check(studio.state.save_memory(15)=="" and not studio.state.scene_snippet(15).contains("anim1:"),"Legacy empty animation snapshot"); place_actors(studio)
	if not studio.operational: studio.free(); return
	if mode=="writer":
		for slot in range(4,11):
			check(studio.state.set_entity("actor",slot,{"on":true})=="" and studio.state.assign(slot,{"animation_id":"qa-clip-1"})=="","Assign remaining slots")
		studio.paint(); check(studio.operational and studio.stage.sample_scene(0.125)=="" and studio.stage.rows[9].actor.clip_layer!=null,"Ten simultaneous native contexts")
		for i in 15: check(studio.state.save_memory(i+1)=="","Write memory")
		studio.transport("paused",true); studio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(Store.write_text(base.path_join("paused"),str(OS.get_process_id()))=="","Pause acknowledgement"); return
	if mode=="bench": await bench(studio); studio.free(); return
	custom_media(studio,temp.get_current_dir())
	studio.clip_action("assign"); await settle(); chrome(studio.plane); await screenshot("assignment"); studio.clip_action("close")
	studio.transport("playing",true); check(studio.audio.music.playing,"Play starts selected BGM"); studio.transport("paused",true); check(not studio.audio.music.playing,"Pause silences BGM"); studio.transport("playing",true); studio.set_clean(true); await settle()
	var first:=root.get_texture().get_image(); var at:float=studio.stage.scene_seconds
	await create_timer(0.09).timeout; await RenderingServer.frame_post_draw; var last:=root.get_texture().get_image()
	check(studio.clean and studio.scene_playing and studio.stage.scene_seconds>at and not studio.plane.animator_tab.visible,"Hide UI keeps scene playing")
	for i in 2:
		var area:=Rect2i(studio.plane.get_global_transform_with_canvas()*Rect2(185+185*i,160,125,239))
		check(first.get_region(area).get_data()!=last.get_region(area).get_data(),"Framebuffer OC %d moves with UI hidden"%(i+1))
	await screenshot("clean"); studio.set_clean(false); studio.transport("stopped",true)
	check(studio.stage.scene_seconds==0 and not studio.audio.music.playing,"Synchronized stop resets the scene")
	studio.open_animator(); var ed=studio.animator; ed.open_document(motion("export-face",true),""); ed.onion=true; ed.show_pose(); ed.open_export()
	var panel:ExportPanel=ed.export_panel; panel.factor=2 if language=="es" else 1
	await sequence(panel,Vector2i(1000,1000)*panel.factor,"oc-alpha"); panel.dismiss(); ed.close_editor(); await settle()
	for alpha: bool in [true,false]:
		studio.clip_action("export"); panel=studio.export_panel; panel.transparent=alpha; panel.factor=2 if language=="es" else 1
		await settle(); chrome(panel); await sequence(panel,Vector2i(900,500)*panel.factor,"stage-alpha" if alpha else "stage-bg"); panel.dismiss(); await settle()
	studio.clip_action("export"); panel=studio.export_panel; await sequence(panel,Vector2i(900,500),"cancel",true); panel.dismiss(); await settle()
	check(studio.state.save_memory(1)=="","Save clip references"); var saved:String=studio.state.scene_snippet(1)
	check(DirAccess.remove_absolute(Files.DIR+"/qa-clip-0.json")==OK and Store.write_text(Files.DIR+"/qa-clip-1.json","{")=="","Remove and corrupt referenced clips")
	check(studio.state.load_memory(1)=="","Load missing references"); studio.paint()
	check(studio.operational and studio.stage.rows[0].body.visible and studio.stage.rows[1].body.visible and studio.stage.rows[2].actor.clip_layer!=null and studio.state.scene_snippet(1)==saved,"Static fallback without mutating memory or neighboring actor")
	check(studio.state.load_memory(15)=="" and studio.state.get_entity("actor",1).animation_id=="","Legacy scene restores without assignment"); studio.free()
