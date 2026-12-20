extends "res://tests/studio_anim_export_gdext.gd"

const ID := "long-clip-qa"
const LATE := 36.0


func click_plane(plane: Control, point: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new(); event.position=plane.get_global_transform_with_canvas()*point
		event.button_index=MOUSE_BUTTON_LEFT; event.pressed=down; root.push_input(event,true)


func author(ed) -> void:
	var doc := Edit.fresh("Three seconds"); doc.id=ID; doc.fps_hint=24
	ed.open_document(doc,""); ed.select("root","dx"); ed.rec=true; var plane=ed.plane
	await settle()
	if gl:
		click_plane(plane,plane.hits.duration.get_center()); var field=plane.get_node_or_null("InlineField")
		if not check(field!=null,"Click the labeled duration editor"): return
		field.input.text="3.0"; check(field.finish(true),"Commit seconds inline")
	else: check(plane.submit(true,"3.0","duration"),"Edit duration")
	check(ed.clip.duration_sec==3 and not ed.set_duration(0.09) and not ed.set_duration(301),"Clip duration range")
	ed.seek(0); check(ed.set_values({"dx":0}),"Record first pose")
	if gl: click_plane(plane,Vector2((plane.X0+plane.X1)/2,359))
	else: plane.scrub((plane.X0+plane.X1)/2)
	check(is_equal_approx(ed.t,1.5) and ed.set_values({"dx":0}),"Record key at 1.5 s from ruler")
	plane.command("time+"); check(is_equal_approx(plane.span(),1.5),"Horizontal zoom")
	plane.command("time-right"); check(is_equal_approx(plane.time_start,1.5),"Pan without moving the playhead")
	var x:float=lerpf(plane.X0,plane.X1,(2.8-1.5)/1.5)
	if gl: click_plane(plane,Vector2(x,359))
	else: plane.scrub(x)
	check(absf(ed.t-2.8)<0.00001 and ed.set_values({"dx":12}),"Record a late key in the zoomed window")
	check(ed.set_values({"dx":LATE}),"Edit late key"); ed.key_action("delete")
	check(Edit.track(ed.clip,"root").dx.size()==2,"Delete the late key"); ed.history(true)
	var keys: Array=Edit.track(ed.clip,"root").dx
	check(keys.size()==3 and keys.back().v==LATE and not ed.set_duration(2) and ed.clip.duration_sec==3,"Undo deletion; shortening must not lose keys")
	ed.status=""; plane.queue_redraw(); await settle()
	if gl:
		ed.seek(1.5); await settle(); var picked:=false
		for marker: Array in plane.markers:
			if marker[1]=="dx" and absf(marker[2]-2.8)<0.00001:
				click_plane(plane,marker[0]); picked=true; break
		check(picked and absf(ed.t-2.8)<0.00001,"Late marker hit matches the zoomed ruler")
		await shot(ed,"timeline-late")
	check(ed.save_now(),"Save full clip"); ed.play(true); ed.clock_start-=400000; ed._process(0)
	check(not ed.playing and ed.t==3.0,"Non-loop Animator holds actual endpoint")
	plane.command("loop"); ed.seek(2.8); ed.play(true); ed.clock_start-=400000; ed._process(0)
	check(ed.playing and ed.t>=0.19 and ed.t<0.5,"Animator loops at three seconds"); ed.play(false); plane.command("loop")
	check(ed.flush(),"Persist non-loop assignment source")


func reader() -> void:
	var read:=Files.new().read_clip(session(),ID)
	if not check(not read.has("error") and read.clip.duration_sec==3,"Second process reopened three-second document"): return
	var keys:Array=Edit.track(read.clip,"root").dx
	if check(keys.size()==3 and keys[0].t==0 and keys[1].t==1.5 and absf(keys[2].t-2.8)<0.00001 and keys[2].v==LATE,"Second process recovered all three keys"):
		print("LONG_CLIP_REOPEN ",OS.get_process_id())


func verify_export(panel: ExportPanel, extent: Vector2i, shot_name: String) -> void:
	check(panel.duration==3,"Export defaults to full authored duration")
	check(panel.set_duration(true,"1.25") and panel.duration==1.25 and panel.set_duration(true,"3"),"Configurable duration on both panels")
	panel.fps=24; panel.start_export()
	if not check(panel.job!=null,"Begin full sequence: "+panel.status): return
	refs.append(weakref(panel.job)); refs.append(weakref(panel.job.viewport)); refs.append(weakref(panel.stage if panel.studio else panel.actor))
	while panel.job: await process_frame
	if not check(not panel.result.is_empty() and panel.status.is_empty(),"Finish full sequence: "+panel.status): return
	var folder:=panel.result; var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("export_manifest.json")))
	check(manifest is Dictionary and manifest.size()==6 and manifest.get("width")==extent.x and manifest.get("height")==extent.y and manifest.get("duration_sec")==3 and manifest.get("frame_count")==72 and manifest.get("fps")==24 and manifest.get("transparent_bg")==true and panel.progress_count==72,"Manifest and readbacks match actual duration: "+str(manifest))
	var names:=DirAccess.open(folder).get_files(); check(names.size()==73,"No missing or extra export files")
	for i in 72: check(names.has("frame_%04d.png"%(i+1)),"Consecutive PNG %d"%(i+1))
	var left:=[]
	for n: int in [1,37,55,69,72]:
		var img:=Image.load_from_file(folder.path_join("frame_%04d.png"%n))
		if not check(img!=null and img.get_size()==extent and img.get_pixel(0,0).a8==0,"Decode transparent PNG %d"%n): return
		var ink:=img.get_used_rect(); check(ink.has_area(),"PNG contains actor ink"); left.append(ink.position.x)
		if n==72: check(img.save_png(base.path_join("cap/"+shot_name+".png"))==OK,"Capture final exported pose")
	# 0 and 1.5 s match; motion starts only after the second key. The last two
	# samples (2.833 and 2.958 s) hold the third key, unlike a one-second loop.
	check(left[0]==left[1] and left[2]>left[1]+2 and left[3]>left[2]+2 and left[4]==left[3],"Late PNG ink follows actual root motion: "+str(left))
	print("LONG_CLIP_PNG ",shot_name," ",manifest," ink_left=",left)


func studio_playback(studio) -> void:
	var actor=studio.stage.rows[0].actor; var initial:Transform2D=actor.clip_layer.last_warps.root
	studio.transport("playing",false)
	var deadline:=Time.get_ticks_msec()+30000
	while studio.stage.scene_seconds<2.84 and Time.get_ticks_msec()<deadline: await process_frame
	var end:Transform2D=actor.clip_layer.last_warps.root
	check(studio.scene_playing and studio.stage.scene_seconds>=2.8 and is_equal_approx(end.origin.x-initial.origin.x,LATE),"Live Studio renders the third key past one second")
	await screenshot("studio-late"); studio.transport("paused",false)
	check(studio.stage.sample_scene(3.25)=="" and end.is_equal_approx(actor.clip_layer.last_warps.root),"Non-loop holds the last keyed pose")
	check(studio.state.assign(1,{"loop_mode":"on"})=="","Enable Studio loop"); studio.paint()
	check(studio.stage.sample_scene(3.25)=="" and initial.is_equal_approx(actor.clip_layer.last_warps.root),"Loop returns to first pose only after full duration")
	check(studio.stage.sample_scene(5.84)=="" and end.is_equal_approx(actor.clip_layer.last_warps.root),"Second cycle reaches late pose")
	studio.transport("stopped",false)


func real() -> void:
	if not check(gl==(mode=="visual"),"Use ui headless or visual ANGLE"): return
	var temp:=DirAccess.create_temp("long-clip-"); preload("res://tests/economy_fixture.gd").install(self,temp.get_current_dir()); set_meta(Nav.FROM_MENU,true)
	var home=Home.instantiate(); root.add_child(home); current_scene=home; home.select_folder(bundle_path,false)
	if not check(home.bundle.folder==bundle_path and home.bundle.scale_factor==2,"Load accredited 2× art"): home.free(); return
	home.get_node("%Scenery").pressed.emit(); await scene_changed; var studio=current_scene; refs.append(weakref(studio))
	if not check(studio.operational,"Studio available"): studio.free(); return
	studio.kind="actor"; studio.slot=1
	check(studio.state.set_entity("actor",1,{"on":true,"x":410,"y":402})=="","Place OC"); studio.paint(); studio.open_animator()
	var ed=studio.animator; refs.append(weakref(ed)); await author(ed)
	if gl and failures==0:
		ed.open_export(); await verify_export(ed.export_panel,Vector2i(1000,1000),"oc-late"); ed.export_panel.dismiss(); await settle()
	ed.close_editor(); await settle()
	if failures: studio.free(); return
	if not gl:
		var output:=[]; var code:=Process.execute(child_args("reader"),output,true); var other_pid:=0
		for line: String in "\n".join(output).split("\n"):
			if line.begins_with("LONG_CLIP_REOPEN "): other_pid=line.get_slice(" ",1).to_int()
		check(code==0 and other_pid>0 and other_pid!=OS.get_process_id(),"Isolated second process: "+str(output))
		if other_pid>0: print("LONG_CLIP_REOPEN_OK ",OS.get_process_id()," -> ",other_pid)
	check(studio.state.assign(1,{"animation_id":ID})=="","Assign saved clip"); studio.paint()
	if not check(studio.operational and studio.stage.clip_duration()==3,"Scene export inherits the complete clip"): studio.free(); return
	await studio_playback(studio)
	if gl:
		studio.clip_action("export"); await verify_export(studio.export_panel,Vector2i(900,500),"stage-late"); studio.export_panel.dismiss(); await settle()
	studio.free()
