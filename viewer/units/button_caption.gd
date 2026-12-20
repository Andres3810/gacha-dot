extends Node2D

# These seven button faces have their lettering in the shape itself, not in texts.
# Repaint only the glyph band from a clear column of the same face, preserving its
# row gradient, border and disabled state. Everything stays local and in original Z.
const FACES := {29107:"Awaken",29108:"Awaken",29116:"Enhance",29117:"Enhance",29118:"Enhance",29125:"Upgrade skill",29126:"Upgrade skill"}
const Text = preload("res://units/spanish.gd")
var font: Font
var caption := ""
var tint := Color.WHITE
var font_size := 1
var box := Rect2()
var tile: Texture2D
var sample := Rect2()


func configure(id: int, bitmap: Sprite2D, font_bank, density: float) -> void:
	tile=bitmap.texture; scale=Vector2.ONE*density
	var logical := tile.get_size()/density; var middle := logical.y*(0.33 if id==29118 else 0.5)
	box=Rect2(Vector2(logical.x*.145,middle-logical.y*.19),Vector2(logical.x*.71,logical.y*.38))
	sample=Rect2(Vector2(tile.get_width()*.10,box.position.y*density),Vector2(1.0,box.size.y*density))
	caption=Text.text(FACES[id]); font=font_bank.font_for_id(20,"enhance")
	font_size=roundi(box.size.y*.9)
	while font_size>1 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>box.size.x-4: font_size-=1
	if id in [29108,29117,29118,29126]: tint=Color("aaa7b5")
	elif id==29125: tint=Color("d5f4f2")
	else: tint=Color("ead9fa")


func _draw() -> void:
	draw_texture_rect_region(tile,box,sample)
	var baseline:=box.get_center().y+(font.get_ascent(font_size)-font.get_descent(font_size))/2
	draw_string(font,Vector2(box.position.x,baseline),caption,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,font_size,tint)
