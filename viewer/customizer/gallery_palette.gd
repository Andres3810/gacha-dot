extends "res://customizer/gallery_surface.gd"

const TABS := ["mainbt","subbt","outlinebt","extrabt"]
var keys := []
var base: int
var tab: int
var swatches: PackedStringArray
var entity: Dictionary
var change: Callable


func open(host: Control, bundle: Bundle, channel: int, rgb: PackedStringArray, record: Dictionary, callback: Callable) -> bool:
	source = bundle; tree = source.ui_tree("palette"); frame = 2; symbol = 28343
	if tree.get("root") != symbol or rgb.size() != 336: return false
	swatches = rgb; entity = record; change = callback
	if channel in range(161,169):
		base = 161 if channel < 165 else 165
		keys = ["color 1","color 2","color 3","color 4"]
	elif channel in range(187,191):
		base = 187; keys = ["RGB del nombre","RGB del mensaje","RGB de bocadillo 1","RGB de bocadillo 2"]
	elif channel in [175,176]:
		base = channel; keys = ["RGB del tinte"]
	else: return false
	# 28343 is registered at the stage origin, unlike children of 28001.
	set_transform_from(host.get_transform().affine_inverse())
	if not load_members(host) or not members.has_all(["closebta","colorbt1"]): return false
	for i in range(1,swatches.size()+1): direct_target("colorbt%d"%i,"#"+swatches[i-1],select_rgb.bind(i))
	for i in keys.size(): direct_target(TABS[i],tr("Channel %d")%(i+1),select_channel.bind(i))
	direct_target("closebta",tr("Close"),dismissed.emit)
	return select_channel(channel-base)


func select_rgb(n: int) -> void:
	change.call(keys[tab],"0x"+swatches[n-1])
	get_parent().move_child(self,-1)
	select_channel(tab)


func select_channel(i: int) -> bool:
	tab = i
	var edits := []; var inks := {}
	var selected := swatches.find(str(entity.get(keys[i],"")).trim_prefix("0x").to_upper())
	state(edits,"coloron",selected+1 if selected >= 0 else 337)
	state(edits,"selectx",base+i)
	state(edits,"colorsx",3 if keys.size() == 1 else (6 if base == 187 else 5))
	state(edits,"blockcolor",3)
	hide_member(inks,"removebt")
	if not paint(edits,inks,{}): return false
	for j in keys.size():
		var b: Button = buttons.get(TABS[j])
		if not b: continue
		var color: Variant = Visuals.rgb(entity.get(keys[j],""))
		if color == null: continue
		b.accessibility_description = "#"+color.to_html(false)
		for k in picture.batch.items.size():
			var cmd: Dictionary = picture.batch.items[k]
			if cmd.symbol_id != 28316 or not b.get_rect().has_point(Bundle.placement_matrix(cmd).origin): continue
			picture.set_ink(picture.sprites[k],"color_mul",Vector4(0,0,0,cmd.color_transform.multipliers[3]))
			picture.set_ink(picture.sprites[k],"color_add",Vector4(color.r8,color.g8,color.b8,cmd.color_transform.offsets[3]))
	return true
