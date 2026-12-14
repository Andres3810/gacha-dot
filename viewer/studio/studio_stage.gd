extends Node2D

const Art = preload("res://studio/stage_art.gd")
const Media = preload("res://common/custom_media.gd")
const Layer = Art.Layer
const Actor = preload("res://studio/stage_actor.gd")
const Speech = Actor.Speech
const COUNTS := {"actor":10,"pet":20,"object":30}
const PLANE := Rect2(0,0,900,500)

class Entity extends Node2D:
	var kind: String
	var slot: int
	var order: int
	var body := Layer.new()
	var chat: Layer
	var actor: Actor

	func _init(k: String, n: int, ordinal: int) -> void:
		kind = k; slot = n; order = ordinal
		name = "%s%d" % [k.capitalize(),n]
		body.name = "Body"; add_child(body)
		if k != "object":
			chat = Layer.new(); chat.name = "Balloon"; add_child(chat)
		visible = false

	func contains_point(point: Vector2) -> bool:
		var p := transform.affine_inverse()*point
		for layer: Layer in get_children():
			if layer.hit(layer.transform.affine_inverse()*p): return true
		return false

var session: RefCounted
var state: RefCounted
var art: Art
var clean := false
var base: Layer
var back: Layer
var photo: Sprite2D
var photo_id := ""
var entities: Node2D
var front: Layer
var narrator: Layer
var rows: Array[Entity] = []
var ordered: Array[Entity] = []
var scene_seconds := 0.0
var clips_enabled := true
var export_pass := false


func setup(bundle: Art.Bundle, source: RefCounted, scene_state: RefCounted) -> String:
	if not is_inside_tree(): return "Add the Studio stage to its plane before setup"
	if bundle == null or source == null or scene_state == null: return "Missing Studio bundle, session or state"
	if art != null and bundle == art.bundle and session == source and state == scene_state: return refresh()
	var next := Art.new()
	var issue := next.bind(bundle)
	if not issue.is_empty(): return issue
	for child in get_children(): child.free()
	rows.clear(); ordered.clear(); clean = false
	art = next; session = source; state = scene_state
	base = Layer.new(); base.name = "Base"; add_child(base)
	back = Layer.new(); back.name = "Background"; add_child(back)
	photo_id = ""; photo = Sprite2D.new(); photo.position = PLANE.get_center(); photo.hide()
	photo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR; add_child(photo)
	entities = Node2D.new(); entities.name = "Entities"; add_child(entities)
	front = Layer.new(); front.name = "Foreground"; add_child(front)
	narrator = Layer.new(); narrator.name = "Narrator"; add_child(narrator)
	for kind: String in COUNTS:
		for i in COUNTS[kind]:
			var item := Entity.new(kind,i+1,rows.size())
			if export_pass:
				item.body.cache_runs = false
				if item.chat: item.chat.cache_runs = false
			entities.add_child(item); rows.append(item)
	if export_pass:
		for layer: Layer in [base,back,front,narrator]: layer.cache_runs = false
	return refresh()


func refresh() -> String:
	if art == null: return "Studio stage is not bound"
	var bg: Dictionary = state.background
	var id: String = state.custom_bg
	if id != "" and not FileAccess.file_exists(Media.BG_DIR+id): id = ""; bg.id = 1
	if id != photo_id:
		photo.texture = null; photo_id = id
		if id != "":
			var image := Media.bg_image(id)
			if image == null: return tr("Invalid or oversized image.")
			photo.texture = ImageTexture.create_from_image(image)
			var s := photo.texture.get_size(); var k := maxf(900/s.x,500/s.y)
			photo.region_enabled = true; photo.region_rect = Rect2((s-PLANE.size/k)/2,PLANE.size/k); photo.scale = Vector2.ONE*k
	photo.visible = photo.texture != null; back.visible = not photo.visible
	base.visible = not photo.visible or photo.texture.has_alpha()
	var issue := art.scenery(base,back,front,bg)
	if not issue.is_empty(): return issue
	var reorder := false
	for item in rows:
		var data: Dictionary = state.get_entity(item.kind,item.slot)
		if data.is_empty(): return "Missing Studio placement: " + str(item.name)
		if item.visible != data.on: reorder = true
		item.visible = data.on
		if not item.visible: continue
		var pos := Vector2(data.x,data.y)
		if item.position.y != pos.y: reorder = true
		var step := int(data.step)
		var zoom := 1+(step-1)*0.2 if step <= 16 else (step-13)*0.1
		var facing := -1.0 if data.flip else 1.0
		var xf := Transform2D(0,Vector2(facing,1)*zoom,0,pos)
		if item.transform != xf: item.transform = xf
		if item.kind == "actor":
			if item.actor == null: item.actor = Actor.new()
			issue = item.actor.update(art,item.body,item.chat,session,state,item.slot,data,clips_enabled)
			if issue.is_empty(): issue = item.actor.sample(art,scene_seconds)
			if item.actor.clip_layer and item.chat.get_index()!=item.get_child_count()-1: item.move_child(item.chat,-1)
		else:
			var record: Dictionary = state.get_record(item.kind,item.slot)
			if record.is_empty(): return "Missing Studio inventory: " + str(item.name)
			issue = art.inventory(item.body,item.kind,record,data.rotation)
			if issue.is_empty() and item.kind == "pet":
				issue = Speech.balloon(art,item.chat,Speech.pet_format(record),true)
				if issue.is_empty() and item.chat.visible:
					var tree: Dictionary = art.trees.pet_entity
					var bank := Art.Visuals.locate(tree,1,"pet")
					var anchor := Art.Visuals.Geometry.named(tree,bank.id,record.modelo,"chatpos")
					if anchor.is_empty() and not Art.Bundle.mod_entry(-1,record.modelo).is_empty():
						anchor = Art.Visuals.Geometry.named(tree,bank.id,1,"chatpos")
					var chat := Art.Visuals.locate(tree,1,"chatx")
					if anchor.is_empty() or chat.is_empty(): return "Missing pet balloon anchor"
					item.chat.transform = Transform2D(0,Vector2(facing,chat.xf.y.length()),0,Art.Bundle.placement_matrix(anchor).origin)
		if not issue.is_empty(): return "%s: %s" % [item.name,issue]
	if reorder: sort_entities()
	return Speech.narrator(art,narrator,state.narrator,clean)


func sample_scene(seconds: float) -> String:
	scene_seconds = seconds
	for item in ordered:
		if item.actor:
			var issue := item.actor.sample(art,seconds)
			if not issue.is_empty(): return issue
	return ""


func clip_duration() -> float:
	var duration := 0.0
	for item in ordered:
		if item.actor and not item.actor.clip.is_empty():
			var length: float = item.actor.clip.duration_sec
			var remaining: float = length if item.actor.clip.loop else maxf(0,length-item.actor.offset_sec)
			duration = maxf(duration,remaining/item.actor.speed)
	return duration if duration>0 else 1.0


func reload_clips() -> void:
	for item in rows:
		if item.actor: item.actor.clip_key.clear()


func invalidate_mods() -> void:
	# Geometry, textures and numeric assignments can all change under the same ID.
	for item in rows:
		item.body.key.clear()
		if item.actor:
			item.actor.fields.clear(); item.actor.phases.clear()
			if item.actor.clip_layer: item.actor.clip_layer.reset_surface()
			item.actor.clip_key.clear(); item.actor.geometry.clear()
		for layer: Layer in item.get_children():
			if layer.view:
				layer.view.free(); layer.view = null
			layer.key.clear(); layer.hit_images.clear()


func sort_entities() -> void:
	ordered.clear()
	for item in rows:
		if item.visible: ordered.append(item)
	ordered.sort_custom(func(a: Entity,b: Entity): return a.order < b.order if a.position.y == b.position.y else a.position.y < b.position.y)
	for i in ordered.size():
		if ordered[i].get_index() != i: entities.move_child(ordered[i],i)


func reposition(kind: String, slot: int, point: Vector2) -> void:
	var index := slot-1 + int({"actor":0,"pet":10,"object":30}[kind])
	var item := rows[index]
	var old_y := item.position.y
	item.position = point
	if point.y != old_y: sort_entities()


func pick(point: Vector2) -> Dictionary:
	if not PLANE.has_point(point): return {}
	for i in range(ordered.size()-1,-1,-1):
		var item := ordered[i]
		if item.visible and item.contains_point(point): return {"kind":item.kind,"slot":item.slot}
	return {}


func advance(ticks: int) -> String:
	if art == null: return "Studio stage is not bound"
	if ticks < 0 or ticks > 65535: return "Studio ticks must be in 0..65535"
	if ticks == 0 or session.is_animation_paused(): return ""
	for item in ordered:
		if item.actor == null: continue
		var issue := item.actor.advance(art,item.body,ticks)
		if not issue.is_empty(): return issue
	return ""


func set_clean(on: bool) -> String:
	clean = on
	return Speech.narrator(art,narrator,state.narrator,clean) if art else ""
