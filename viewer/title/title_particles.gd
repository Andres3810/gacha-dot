extends Node2D

var picture: Texture2D
var box: Rect2
var rng := RandomNumberGenerator.new()
var motes: Array[Mote] = []

class Mote:
	var point: Vector2
	var velocity: Vector2
	var fade: float
	var alpha: float
	var size: float
	var rising := false


func speed() -> Vector2:
	return Vector2(rng.randf(),rng.randf()) * 5.0 - Vector2(6,6)


func populate(texture: Texture2D, rect: Rect2) -> void:
	picture = texture; box = rect
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = 69 # Repeatable viewer seed, not the original RNG.
	var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = mat
	for i in 120:
		var mote := Mote.new()
		mote.velocity = speed(); mote.fade = rng.randf()/100
		mote.point = Vector2(rng.randf()*900,rng.randf()*500)
		mote.alpha = rng.randf(); mote.size = rng.randf()
		motes.append(mote)
	queue_redraw()


func advance(steps: int) -> void:
	for i in steps:
		for m in motes:
			m.point += m.velocity; m.alpha -= m.fade
			if m.alpha <= 0:
				m.point = Vector2(rng.randi_range(350,1099),rng.randi_range(520,719))
				m.velocity = speed(); m.rising = true
			if m.rising:
				m.alpha += 0.15
				if m.alpha >= 1: m.rising = false
	queue_redraw()


func _draw() -> void:
	for i in range(motes.size()-1,-1,-1):
		var m := motes[i]; var a := clampf(m.alpha,0,1)
		draw_texture_rect(picture,Rect2(m.point + box.position * m.size, box.size * m.size),false,Color(a,a,a,a))
