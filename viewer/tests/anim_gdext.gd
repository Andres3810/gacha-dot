extends SceneTree

const Fixture = preload("res://tests/gdext_parity.gd")
const Data = preload("res://scripts/draw_data.gd")
const Stage = preload("res://scenes/draw_list_view.tscn")
const Nav = preload("res://hub/navigation.gd")
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok

func placed(depth: int, id: int, member: String, x: int, y: int) -> Dictionary:
	var p := Fixture.placed(depth,id,member)
	p.matrix.tx=x; p.matrix.ty=y
	return p

func write(path: String, document: Dictionary) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	return check(file != null and file.store_string(JSON.stringify(document)),"write private synthetic fixture")

func prepare(folder: String) -> bool:
	var defs := [Fixture.timeline(24343,[[Fixture.placed(1,2,"char")]]),Fixture.timeline(2,[[Fixture.placed(1,3,"char")]]),
		Fixture.timeline(3,[[placed(1,4,"head",24,-60),placed(2,5,"shoulder",-25,-20)]]),
		Fixture.timeline(4,[[Fixture.placed(1,101)]]),Fixture.timeline(5,[[Fixture.placed(1,102)]])]
	if not write(folder.path_join("actor.json"),{"schemaVersion":2,"swfSha256":"a".repeat(64),"rootSymbolId":24343,"timelines":defs}): return false
	var assets := {}
	for id in [101,102]:
		var image := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
		image.fill(Color.RED if id==101 else Color.GREEN)
		if not check(image.save_png(folder.path_join(str(id)+".png"))==OK,"write coloured square"): return false
		assets[str(id)]={"type":"shape","png":str(id)+".png","offset_x":-4,"offset_y":-4,"width":8,"height":8}
	return write(folder.path_join("leaf-assets.json"),{"schemaVersion":1,"swfSha256":"a".repeat(64),"assets":assets,"unsupported":{}})

func keys(dist: int) -> Array:
	return [{"t":0,"v":0,"curve":"linear"},{"t":1,"v":dist,"curve":"step"}]

func render(stage,folder: String,draw: Dictionary) -> Image:
	var data := Data.new()
	if not check(data.load_draw_list(folder,draw),data.error): return null
	stage.display_animation(data)
	for i in 3: await RenderingServer.frame_post_draw
	return stage.view.get_texture().get_image()

func center(stage, box: Array) -> Vector2i:
	var world := Vector2((box[0]+box[2])/2,(box[1]+box[3])/2)
	return Vector2i((stage.view.canvas_transform * world * Vector2(stage.view.size)/stage.size).floor())

func exercise(s,folder: String) -> void:
	var path := folder.path_join("actor.json")
	if not check(s.load_timelines("actor",path).ok,"load actor"):return
	check(s.set_fields(0,{"showHead":1,"showNearShoulder":1,"bodyTintStep":0,"editorFacing":1}).ok,"fixture fields")
	var saved: String=s.export_save_payload().payload
	var static_draw: Dictionary=s.compose_character(0).draw_list
	if not check(static_draw.draw_calls==2,"two coloured leaves"):return
	var clip := {"schema_version":1,"id":"test","name":"Synthetic","duration_sec":1,"fps_hint":24,"loop":false,"tracks":[]}
	check(s.load_animation_json(JSON.stringify(clip)).ok and s.compose_animated_actor(0,17).draw_list==static_draw,"empty clip parity")
	clip.tracks=[{"part":"head","dx":keys(30)},{"part":"arm_left","dy":keys(28)}]
	var text := JSON.stringify(clip)
	check(s.validate_animation_json(text).ok and s.load_animation_json(text).ok,"load seconds clip")
	for bad in [null,{},true,1,"{","{".repeat(1048577)]:
		for result in [s.validate_animation_json(bad),s.load_animation_json(bad)]:
			check(not result.ok and result.error is String and not result.error.is_empty(),"clip error")
	for args in [[0,NAN],[0,INF],[0,-INF],[0,null],[0,"1"],[0,true],[-1,0],[10,0],[0.0,0]]:
		for method in ["compose_animated_actor","get_anim_part_anchors"]:
			check(not s.callv(method,args).ok,"reject "+method)
	check(not s.get_anim_part_anchors(0,0).ok,"no guessed leaf sizes")
	check(s.set_anim_geometry({101:Rect2(-4,-4,8,8),102:Rect2(-4,-4,8,8)}).ok,"leaf geometry")
	check(not s.set_anim_geometry({101:Rect2(0,0,-1,1)}).ok,"atomic geometry validation")
	var a: Dictionary=s.get_anim_part_anchors(0,0).anchors
	var b: Dictionary=s.get_anim_part_anchors(0,1).anchors
	if not check(a.has_all(["root","arm_left","head"]) and b.has_all(a.keys()),"visible anchors"):return
	for row in [["head",30,0],["arm_left",0,28]]:
		var part: String=row[0]
		for i in 2:
			check(is_equal_approx(b[part].pivot[i]-a[part].pivot[i],float(row[i+1])),"pivot: "+part)
			for j in [i,i+2]:check(is_equal_approx(b[part].box[j]-a[part].box[j],float(row[i+1])),"bounds: "+part)
	var end: Dictionary=s.compose_animated_actor(0,1).draw_list
	check(s.compose_animated_actor(0,0).draw_list==static_draw and end!=static_draw,"seek without state mutation")
	check(s.export_save_payload().payload==saved,"slot payload invariance")
	if DisplayServer.get_name()!="headless":
		var stage=Stage.instantiate(); root.add_child(stage); stage.size=Vector2(256,256)
		var r: Array=a.root.box; var q: Array=b.root.box
		stage.shared_bounds=Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1]).merge(Rect2(q[0],q[1],q[2]-q[0],q[3]-q[1])).grow(8)
		var first := await render(stage,folder,static_draw); var last := await render(stage,folder,end)
		if first!=null and last!=null:
			for part in ["head","arm_left"]:
				var p:=center(stage,a[part].box);var z:=center(stage,b[part].box)
				var color:=Color.RED if part=="head" else Color.GREEN
				check(first.get_pixelv(p).is_equal_approx(color) and last.get_pixelv(z).is_equal_approx(color) and first.get_pixelv(z)!=color and last.get_pixelv(p)!=color,"pixels at old and new "+part+" anchors")
		stage.free()
	check(s.clear_animation().ok and s.compose_animated_actor(0,1).draw_list==static_draw,"cleared clip parity")

func run() -> void:
	var baseline:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var no_dll:="--without-dll" in OS.get_cmdline_user_args()
	Nav.load_native_if_present()
	if check(Nav.can_use(&"CharaEditorSession")!=no_dll,"expected DLL availability") and not no_dll:
		var tmp:=DirAccess.create_temp("anim-gdext-")
		if check(tmp!=null,"private fixture folder") and prepare(tmp.get_current_dir()):
			var session: Variant=ClassDB.instantiate(&"CharaEditorSession");var ref:=weakref(session) as WeakRef
			await exercise(session,tmp.get_current_dir()); session=null
			await process_frame
			check(ref.get_ref()==null,"session not released")
	await process_frame
	var after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(baseline==0 and after==0,"orphan nodes")
	print("ANIM failures=%d orphans=%d->%d" % [failures,baseline,after]);quit(int(failures>0))
