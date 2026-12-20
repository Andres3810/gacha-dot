extends Node2D

const Clips = preload("res://common/ui_clips.gd")
const DrawData = preload("res://scripts/draw_data.gd")
const Direct = preload("res://studio/direct_view.gd")

var view: Clips.DrawView
var key: Array
var hit_images := {}
var cache_runs := true


# The stage owns placement; the aperture preserves the SWF registration rather
# than centering/scaling the art to fit a card. Empty frames need no framebuffer.
func paint(data: DrawData, prepared := false) -> String:
	if not data.error.is_empty(): return data.error
	if not prepared:
		data.items = data.items.filter(func(c: Dictionary):
			return (c.color_transform.multipliers[3] != 0 or c.color_transform.offsets[3] != 0) and c.get("text_value",null) != "")
		for i in data.items.size(): data.items[i].z = i
	var offscreen := data.items.any(func(cmd): return not cmd.masks.is_empty())
	if view != null and (view is Direct) == offscreen:
		view.free(); view = null
	if view == null and data.items.is_empty(): return ""
	if view == null:
		view = Clips.VIEW.instantiate() if offscreen else Direct.new()
		if view is Direct: view.cache_runs = cache_runs
		view.home_masks = true
		add_child(view)
	var last := view.batch
	if last == data or (not prepared and last != null and last.items == data.items and last.masks == data.masks and last.mod_textures == data.mod_textures): return ""
	# The shared sprite pool detects text changes, but a font-only edit also
	# changes Label layout. Drop just those text leaves before reconciling.
	if last != null and last.text_bank != null:
		var texts := {}
		for cmd: Dictionary in data.items:
			if data.text_bank.entries.has(int(cmd.symbol_id)): texts.get_or_add(cmd.symbol_id,[]).append(cmd)
		for i in last.items.size():
			if not view.sprites[i] is Clips.DrawView.TextLeaf: continue
			var old: Dictionary = last.items[i]
			var pool: Array = texts.get(old.symbol_id,[])
			var next: Dictionary = pool.pop_front() if not pool.is_empty() else {}
			if next.get("font_id") != old.get("font_id") or next.get("font_height") != old.get("font_height"):
				view.sprites[i].free(); view.sprites[i] = null
	view.display_combat(data)
	view.visible = view.has_bounds
	if view.visible and not view is Direct:
		var box := view.bounds.grow(1)
		view.position = box.position.floor()
		view.size = box.end.ceil() - view.position
		view.shared_bounds = Rect2(view.position,view.size)
		view.fit()
	hit_images.clear()
	return ""


func hit(local_point: Vector2) -> bool:
	if not visible or view == null or not view.visible or not view.bounds.has_point(local_point): return false
	for i in range(view.sprites.size()-1,-1,-1):
		var sprite := view.sprites[i]
		if sprite == null or (not sprite.visible and not view is Direct) or not covers(sprite,view.batch.items[i],local_point): continue
		var clipped := false
		for group: int in view.batch.items[i].masks:
			var mask: SubViewport = view.mask_views.get(group)
			var inside := false
			if mask:
				for j in mask.get_child_count():
					if covers(mask.get_child(j),view.batch.masks[group][j],local_point): inside = true; break
			if not inside: clipped = true; break
		if not clipped: return true
	return false


func ios_trim() -> void:
	hit_images.clear()


func hit_image(texture: Texture2D) -> Image:
	if hit_images.has(texture): return hit_images[texture]
	var image := texture.get_image()
	if DrawData.IOS.enabled:
		if not image or not DrawData.IOS.hits.charge(image,image.get_data_size(),16 * DrawData.IOS.MIB): return image
		DrawData.IOS.watch(self)
	hit_images[texture] = image
	return image


func covers(sprite: Sprite2D, cmd: Dictionary, point: Vector2) -> bool:
	if is_zero_approx(sprite.transform.determinant()): return false
	var p := sprite.transform.affine_inverse()*point
	if sprite is Clips.DrawView.TextLeaf: return Rect2(Vector2.ZERO,sprite.box.size).has_point(p)
	if not sprite.get_rect().has_point(p): return false
	# ImageTexture.is_pixel_opaque can return true for the entire quad. Sample
	# unscaled leaf alpha, caching readback only for leaves actually tested.
	var tex := sprite.texture
	var img := hit_image(tex)
	var alpha := img.get_pixelv(Vector2i(p)).a if img != null and not img.is_empty() else float(sprite.is_pixel_opaque(p))
	return alpha*cmd.color_transform.multipliers[3] + cmd.color_transform.offsets[3]/255.0 > 0.0
