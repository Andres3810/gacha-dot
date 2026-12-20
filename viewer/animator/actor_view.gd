extends Control

const Layer = preload("res://studio/stage_layer.gd")
const Bundle = preload("res://common/bundle.gd")
const ActorLayer = preload("res://animator/region_layer.gd")
const GRID := Color("282828")
var bundle: Bundle
var session: RefCounted
var scenery := Node2D.new()
var camera := Node2D.new()
var ghost := ActorLayer.new()
var body := ActorLayer.new()
var geometry := {}
var anchors := {}
var ghost_key := []
var center := Vector2.ZERO
var pan := Vector2.ZERO
var zoom := 1.0
var fit_scale := 1.0
var background := 0
var has_scenery := false
var need_fit := true
var body_key := []
var anchor_key := []
var region_shapes := []


func _ready() -> void:
	clip_contents = true; mouse_filter = MOUSE_FILTER_IGNORE
	add_child(scenery); scenery.hide(); add_child(camera)
	for layer: Layer in [ghost,body]:
		layer.cache_runs = false; camera.add_child(layer)
	ghost.hide()


func bind(source: Bundle, native: RefCounted, stage: Node) -> String:
	bundle = source; session = native
	geometry = ActorLayer.leaf_geometry(bundle)
	var r: Dictionary = session.set_anim_geometry(geometry)
	if not r.ok: return str(r.error)
	if stage != null:
		var base := Layer.new(); var back := Layer.new(); var front := Layer.new()
		for layer: Layer in [base,back,front]:
			layer.cache_runs = false; scenery.add_child(layer)
		var issue: String = stage.art.scenery(base,back,front,stage.state.background)
		if not issue.is_empty(): return issue
		if stage.photo.visible:
			var photo := Sprite2D.new(); photo.texture = stage.photo.texture; photo.transform = stage.photo.transform
			photo.region_enabled = true; photo.region_rect = stage.photo.region_rect
			scenery.add_child(photo); scenery.move_child(photo,2); back.hide()
		scenery.scale = Vector2.ONE*maxf(size.x/900,size.y/500)
		scenery.position = (size-Vector2(900,500)*scenery.scale)/2
		has_scenery = true
	return ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("222222") if background==0 else Color("1b1b1b"))
	if background==0:
		for y in range(0,ceili(size.y/14)):
			for x in range(y%2,ceili(size.x/14),2): draw_rect(Rect2(x*14,y*14,14,14),GRID)


func place_camera() -> void:
	camera.scale = Vector2.ONE*fit_scale*zoom
	camera.position = size/2+pan-center*camera.scale


func magnify(factor: float, point: Vector2) -> void:
	var at := camera.transform.affine_inverse()*point
	zoom = clampf(zoom*factor,0.15,8.0); place_camera()
	pan += point-camera.transform*at; place_camera()


func render_actor(slot: int, t: float, layer: ActorLayer, onion: bool, regions:Array) -> String:
	return layer.sample(bundle,session,geometry,slot,t,regions,onion)


func pose(slot: int, t: float, prior: float, generation: int, paused:bool, regions:Array) -> String:
	var key:=[slot,t,generation]; var issue:=""
	if region_shapes!=regions:
		region_shapes=regions.duplicate(true); body.version=0; ghost.version=0
	if body_key!=key or need_fit:
		issue=render_actor(slot,t,body,false,regions)
		if not issue.is_empty(): return issue
		body_key=key
	if (paused or need_fit) and (anchor_key!=key or need_fit):
		var r: Dictionary = session.get_anim_part_anchors(slot,t)
		if not r.ok: return str(r.error)
		anchors = r.anchors; anchor_key=key
	if need_fit and anchors.has("root"):
		var b: Array = anchors.root.box; var rect := Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
		center = rect.get_center(); pan = Vector2.ZERO; zoom = 1.0
		fit_scale = minf((size.x-48)/maxf(1,rect.size.x),(size.y-28)/maxf(1,rect.size.y)); need_fit = false
	place_camera()
	ghost.visible = prior>=0
	if ghost.visible and ghost_key != [slot,prior,generation]:
		issue = render_actor(slot,prior,ghost,true,regions)
		if issue.is_empty(): ghost_key = [slot,prior,generation]
	return issue


func pivot(part: String) -> Vector2:
	var p: Array = anchors[part].pivot
	return position+camera.transform*Vector2(p[0],p[1])


func pick(point: Vector2) -> String:
	var p := camera.transform.affine_inverse()*(point-position)
	var best := ""; var area := INF
	for part: String in anchors:
		var b: Array = anchors[part].box; var rect := Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])
		if rect.has_point(p) and rect.get_area()<=area: best = part; area = rect.get_area()
	return best
