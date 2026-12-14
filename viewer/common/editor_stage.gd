extends AspectRatioContainer

const Bundle = preload("res://common/bundle.gd")
const DrawView = preload("res://scripts/stage.gd")
const Entities = preload("res://common/editor_entities.gd")
@export var bottom_bar: Control
var fill_aperture := false
const HOME_SIZE := Vector2(900, 500)
const ZOOM := [1.1, 1.5, 2.0, 2.5, 3.0]
const FEET := [425, 480, 555, 630, 710]
var nominal := false
var zoom_step := 0
var actor_x := 311.7
var background_register := Vector2(450, 250)
var background_scale := Vector2.ONE
@onready var views: Array[DrawView] = [$Frame/Background, $Frame/Character, $Frame/Foreground]


func _ready() -> void:
	resized.connect(frame_layers)
	if bottom_bar != null:
		bottom_bar.resized.connect(frame_layers)
		frame_layers()


func clear() -> void:
	for view in views:
		view.clear_batch()
		view.shared_bounds = Rect2()


func display(bundle: Bundle, session: RefCounted, incoming := []) -> String:
	var roles := ["backdrop", "actor", "foreground"]
	for i in views.size():
		var data: Bundle.DrawData = incoming[i] if incoming.size() == views.size() else null
		if data == null:
			var reply: Dictionary
			match i:
				0: reply = session.call(&"compose_background")
				1: reply = Entities.compose(session)
				2: reply = session.call(&"compose_foreground")
			if reply.ok: data = bundle.prepare(roles[i], reply.draw_list)
			if not reply.ok or not data.error.is_empty():
				clear()
				return "%s: %s" % [roles[i], data.error if reply.ok else reply.error]
		views[i].display(data)
	if not views[0].has_bounds:
		clear()
		return tr("The selected background has nothing to draw.")
	frame_layers()
	return ""


func display_actor(bundle: Bundle, session: RefCounted, standing := false) -> String:
	var reply: Dictionary = Entities.compose(session,standing)
	if not reply.ok: return str(reply.error)
	var data := bundle.prepare("actor", reply.draw_list)
	if not data.error.is_empty(): return data.error
	views[1].display_animation(data)
	frame_layers()
	return ""


func frame_layers() -> void:
	if bottom_bar != null or fill_aperture:
		if size.x <= 0 or size.y <= 0: return
		ratio = size.aspect()
	if not views[0].has_bounds: return
	if nominal:
		frame_nominal()
		return
	var bg := views[0].bounds
	var floor_y := bg.end.y
	if bottom_bar == null and not fill_aperture:
		ratio = bg.size.aspect()
	else:
		# Recortar el fondo, no estirarlo ni agrandar los SubViewport fuera de pantalla.
		var zoom := maxf(size.x / bg.size.x, size.y / bg.size.y)
		var visible_size := size / zoom
		bg = Rect2(bg.get_center() - visible_size / 2, visible_size)
		floor_y = bg.end.y
		if bottom_bar != null:
			floor_y = bg.position.y + clampf(bottom_bar.global_position.y - global_position.y - 4, 1, size.y) / zoom
	for view in views:
		view.shared_bounds = bg
	if views[1].has_bounds:
		var actor := views[1].bounds
		# El DrawList ya contiene el zoom de editor (registro en 0,425).
		# Conservar escala y desplazamientos, salvo lo necesario para que entren los extremos.
		var safe := Rect2(bg.position, Vector2(bg.size.x, floor_y - bg.position.y))
		var k := minf(1.0, minf(safe.size.x / actor.size.x, safe.size.y / actor.size.y))
		var foot := Vector2(bg.get_center().x, floor_y if bottom_bar != null else bg.position.y + bg.size.y * 0.9)
		var shift := foot - Vector2(0, 425) * k
		shift = shift.clamp(safe.position - actor.position * k, safe.end - actor.end * k)
		views[1].shared_bounds = Rect2((bg.position - shift) / k, bg.size / k)
	for view in views:
		view.fit()


func frame_nominal() -> void:
	var factor := minf(size.x / HOME_SIZE.x, size.y / HOME_SIZE.y)
	if factor <= 0: return
	var extent := size / factor
	var world := Rect2((HOME_SIZE - extent) / 2.0, extent)
	var bg := views[0].bounds
	var k := background_scale
	# Cover the extra window area without distorting the published stage or actor.
	var fill := maxf(1.0, maxf(extent.x / (bg.size.x * k.x), extent.y / (bg.size.y * k.y)))
	k *= fill
	var source := Rect2((world.position - background_register) / k, extent / k)
	source.position = source.position.clamp(bg.position, (bg.end - source.size).max(bg.position))
	views[0].shared_bounds = source
	views[0].stretch_to_bounds = true
	# The editor DrawList already contains zoom 1, facing, and the Y=425 anchor.
	var z: float = ZOOM[zoom_step] / ZOOM[0]
	views[1].shared_bounds = Rect2((world.position - Vector2(actor_x, FEET[zoom_step])) / z + Vector2(0, FEET[0]), extent / z)
	views[2].shared_bounds = Rect2(world.position - Vector2(450, 250), extent)
	for view in views: view.fit()


func _exit_tree() -> void:
	clear()
	views.clear()
