extends Control

const Entities = preload("res://common/editor_entities.gd")
const Clips = preload("res://common/ui_clips.gd")
const STEPS := [Vector2i(1,5),Vector2i(10,10),Vector2i(50,25)] # Position units, scale percent.

var font: Font
var plate: Texture2D
var captions := []


static func mount(panel) -> void:
	var view := new()
	view.name = "ObjectAdjust"
	view.mouse_filter = MOUSE_FILTER_IGNORE
	panel.layer.add_child(view)
	# Nominal plane: left of the tool strip and above Undo / Studio.
	var host: Transform2D = panel.host.get_transform().affine_inverse()
	view.position = host*Vector2(5,321); view.scale = host.get_scale(); view.size = Vector2(254,108)
	view.font = panel.editor.bundle.fonts.fonts.get("label") if panel.editor.bundle.fonts else null
	if not view.font: view.font = ThemeDB.fallback_font
	view.plate = panel.editor.bundle.scene_leaf("ui",panel.tree,27870)
	var es := TranslationServer.get_locale().begins_with("es")
	var row: Dictionary = panel.entity()
	var delta: Vector2i = STEPS[panel.object_step]
	view.dial(panel,"OffsetX","X",Entities.OBJECT_X,Vector2(4,4),delta.x,Entities.OFFSET_RANGE)
	# Y already has arrows and a live counter on 103. The same step applies to both axes.
	var step := ("Paso" if es else "Step")+" %d / %d%%" % [delta.x,delta.y]
	view.button("Step",step,step,Rect2(128,4,122,31),func():
		panel.object_step = (panel.object_step+1)%STEPS.size(); panel.refresh())
	view.dial(panel,"ScaleX",panel.tr("Scale X"),Entities.SCALE_X,Vector2(4,38),delta.y,Entities.SCALE_RANGE)
	view.dial(panel,"ScaleY",panel.tr("Scale Y"),Entities.SCALE_Y,Vector2(128,38),delta.y,Entities.SCALE_RANGE)
	for i in 2:
		var key: String = [Entities.FLIP_X,Entities.FLIP_Y][i]
		var axis := "X" if i == 0 else "Y"
		var on: bool = row.get(key,false)
		var caption: String = panel.tr("Flip X") if i == 0 else panel.tr("Flip Y")
		var receiver := view.button("Flip"+axis,caption,caption,Rect2(4+82*i,73,80,30),panel.set_entity.bind(key,not on),on)
		receiver.toggle_mode = true; receiver.set_pressed_no_signal(on)
		receiver.accessibility_description = panel.tr("Yes" if on else "No")
	view.button("Reset",panel.tr("Reset"),panel.tr("Reset"),Rect2(168,73,82,30),panel.reset_object_adjust)


func dial(panel, id: String, label: String, field: String, pos: Vector2, step: int, domain: Vector2i) -> void:
	var value: int = panel.entity().get(field,Entities.OBJECT_EXTRAS.get(field,0))
	var box := Rect2(pos,Vector2(122,31))
	var text := label+" %d"%value+("%" if field in [Entities.SCALE_X,Entities.SCALE_Y] else "")
	captions.append([box,text,false,null])
	for dir in [-1,1]:
		var next := clampi(value+dir*step,domain.x,domain.y)
		var sign_text := "−" if dir < 0 else "+"
		var hit := Rect2(pos+Vector2(0 if dir < 0 else 98,0),Vector2(24,31))
		var b := button(id+("Minus" if dir < 0 else "Plus"),sign_text,text+" "+sign_text,hit,panel.set_entity.bind(field,next))
		b.disabled = next == value


func button(id: String, text: String, description: String, rect: Rect2, action: Callable, on := false) -> Button:
	var b := Button.new(); b.name = id; Clips.hitbox(b)
	b.accessibility_name = description; b.position = rect.position; b.size = rect.size
	b.pressed.connect(action); b.focus_entered.connect(queue_redraw); b.focus_exited.connect(queue_redraw)
	add_child(b); captions.append([rect,text,on,b]); return b


func _draw() -> void:
	if not font: return
	draw_rect(Rect2(Vector2.ZERO,size),Color("171c35"))
	for item: Array in captions:
		var box: Rect2 = item[0]; var b = item[3]
		var color := Color("8aeddc") if item[2] else Color.WHITE
		if b and b.disabled: color = Color("8793a7")
		if plate: draw_texture_rect(plate,box,false,color)
		else: draw_rect(box,Color("36535a") if item[2] else Color("38445d"))
		if item[2] or (b and b.has_focus()): draw_rect(box.grow(-1),color,false,2)
		var px := 14 if not b else 17
		var baseline := box.position+Vector2(0,(box.size.y-font.get_height(px))*0.5+font.get_ascent(px))
		draw_string_outline(font,baseline,item[1],HORIZONTAL_ALIGNMENT_CENTER,box.size.x,px,3,Color("151529"))
		draw_string(font,baseline,item[1],HORIZONTAL_ALIGNMENT_CENTER,box.size.x,px,color)
