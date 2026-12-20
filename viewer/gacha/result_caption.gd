extends Control

var value: String
var font: Font
var font_size: int
var color: Color
var alignment: HorizontalAlignment
var baseline: Vector2
var width: float


func setup(field: Dictionary, text: String, bank: RefCounted) -> void:
	value = text
	font = bank.font_for_id(int(field.font_id),"results") if bank else ThemeDB.fallback_font
	color = Color8(field.color[0],field.color[1],field.color[2],field.color[3])
	var bounds: Array = field.bounds
	position = Vector2(bounds[0],bounds[1]); size = Vector2(bounds[2]-bounds[0],bounds[3]-bounds[1])
	clip_contents = true; mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var left := 2.0 + float(field.left_margin) + float(field.indent)
	width = maxf(1,size.x-left-2-float(field.right_margin))
	alignment = HORIZONTAL_ALIGNMENT_LEFT if field.align == "left" else HORIZONTAL_ALIGNMENT_CENTER
	font_size = maxi(1,roundi(field.font_height))
	while font_size > 1 and (font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > width or font.get_height(font_size) > size.y-4): font_size -= 1
	baseline = Vector2(left,2+font.get_ascent(font_size))
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED: queue_redraw()


func _draw() -> void:
	var xf := get_screen_transform()
	var density := maxf(xf.x.length(),xf.y.length())
	# The card and field each have a registration scale in addition to the plane fit.
	draw_string_outline(font,baseline,value,alignment,width,font_size,1,Color("151822"),3,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density)
	draw_string(font,baseline,value,alignment,width,font_size,color,3,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,density)
