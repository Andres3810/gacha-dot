extends RefCounted

const Refs = preload("res://common/mod_refs.gd")

const META := &"customizer_entities"
const PET := "mascotas"
const OBJECT := "objetos"
const OBJECT_X := "desplazamiento X"
const OBJECT_Y := "desplazamiento Y"
const SCALE_X := "escala X"
const SCALE_Y := "escala Y"
const FLIP_X := "invertir X"
const FLIP_Y := "invertir Y"
const OBJECT_EXTRAS := {OBJECT_X:0, SCALE_X:100, SCALE_Y:100, FLIP_X:false, FLIP_Y:false}
const SCALE_RANGE := Vector2i(15,300)
const OFFSET_RANGE := Vector2i(-900,900)
# Initial inventory colors by record, not by species or character slot.
const PET_RGB := ["FFFFFF BDE3FF FFBBDC 3D3E62","FFDBEF B1FFDA C2FDFF 643F61","FFE2D4 BDE3FF 003274 54473C","FFE2D4 FFBBDC B1FFDA 643C4A","989898 FFF087 F3DABC 252C3C","FFE4BB 191919 FFFFFF 582E2E","FFBBDC FFFFFF FFFFFF 582E2E","FFBBDC FFFFFF FFDBEF 582E2E","FFFAB6 FFDEDE FFDBEF 643C4A","D4D4D4 FFDBEF FF93BC 333333","C6B4A3 E9DBC0 F5EAE2 413626","D7FFEA CBFFD0 F5D9FF 3B5D51","D7FFEA F5D9FF FFF087 3B595B","F5D9FF F7CCB7 B8B8B8 483B62","F5D9FF C2FDFF FFFFFF 3D3E62","FFE2D4 D4AE91 FFFFFF 54473C","BDE3FF E0F4FF FFFFFF 394E5D","FFFAB6 BDE3FF FFBBDC 3D3E62","BDE3FF E0F4FF FFDBEF 414D69","FFFFFF BDE3FF E0F4FF 414D69"]


static func initial(pet: bool, slot: int) -> Dictionary:
	var record := {"modelo":slot,"intensidad del tinte":0,"RGB del tinte":"0x020202","contorno":1}
	# Older bundles have no object palette. Use neutral editing colors, never bundled game presets.
	var colors: PackedStringArray = PET_RGB[slot-1].split(" ") if pet else PackedStringArray(["FFFFFF","CCCCCC","999999","333333"])
	for i in 4: record["color %d" % (i+1)] = "0x" + colors[i]
	if pet: record.merge({"fuente del nombre":1,"fuente del mensaje":1,"bocadillo":1,"estilo de diálogo":1})
	else: record.merge({"desplazamiento Y":0,"sombra":1})
	return record


static func inherit(previous: RefCounted, next: RefCounted) -> void:
	if previous.has_meta(META): next.set_meta(META, previous.get_meta(META))


# Resolve sparse user inventory without materializing defaults in the save just to draw a grid.
static func object_record(slot: int, saved: Dictionary, presets: Dictionary) -> Dictionary:
	if saved.has(slot): return saved[slot]
	return presets[slot] if presets.has(slot) else initial(false,slot)


static func object_scale(row: Dictionary) -> Vector2:
	return Vector2((-1 if row.get(FLIP_X,false) else 1)*int(row.get(SCALE_X,100)),
		(-1 if row.get(FLIP_Y,false) else 1)*int(row.get(SCALE_Y,100)))/100.0


static func object_offset(row: Dictionary) -> Vector2:
	return Vector2(row.get(OBJECT_X,0),row.get(OBJECT_Y,0))


# Scale/reflect about the neutral figure centre, then translate in display axes.
static func adjusted(neutral: Transform2D, center: Vector2, axes: Vector2, offset: Vector2) -> Transform2D:
	var transform := neutral*Transform2D(0,axes,0,center-center*axes)
	transform.origin += offset
	return transform


static func compose(session: RefCounted, standing := false) -> Dictionary:
	var slot: int = session.get_active_slot()
	var selected: Dictionary = session.get_field(slot,102)
	if not selected.ok: return selected
	if selected.value not in range(1,21):
		return session.compose_preview(slot,null,true) if standing else session.compose_character(slot)
	var record: Dictionary = session.get_meta(META,{}).get(PET,{}).get(selected.value,{})
	if record.is_empty(): record = initial(true,selected.value)
	var pet := {"model":record.modelo,"outline":record.contorno == 1,"tint_step":record["intensidad del tinte"],"tint_rgb":record["RGB del tinte"]}
	for i in range(1,5): pet["color%d" % i] = record["color %d" % i]
	return session.compose_preview(slot,pet,standing)


const PET_EXTRAS := {"nombre":"", "mensaje":"", "sombra":1, "visibilidad":1,
	"RGB del nombre":"0xFFFFFF", "RGB del mensaje":"0x020202",
	"RGB de bocadillo 1":"0xFFFFFF", "RGB de bocadillo 2":"0x020202"}
const LIMITS := {"intensidad del tinte":Vector2i(0,20), "contorno":Vector2i(1,2),
	"sombra":Vector2i(0,10), "bocadillo":Vector2i(1,3), "estilo de diálogo":Vector2i(1,15),
	"visibilidad":Vector2i(1,2), "fuente del nombre":Vector2i(1,20), "fuente del mensaje":Vector2i(1,20)}


static func rgb(value: Variant) -> bool:
	if not value is String or value.length() != 8 or not value.begins_with("0x"): return false
	for i in range(2,8):
		if not value[i] in "0123456789abcdefABCDEF": return false
	return true


static func validate_record(pet: bool, slot: int, data: Variant, live: bool, allow_mods := true) -> Dictionary:
	var base := initial(pet,slot)
	if not data is Dictionary or not data.has_all(base.keys()): return {}
	for field: Variant in data:
		var extra: bool = not pet and live and OBJECT_EXTRAS.has(field)
		if not (field is String or field is StringName) or not (base.has(field) or (pet and PET_EXTRAS.has(field)) or extra): return {}
		var value: Variant = data[field]
		var prototype: Variant = OBJECT_EXTRAS[field] if extra else base.get(field,PET_EXTRAS.get(field))
		if prototype is bool:
			if not value is bool: return {}
			if value != prototype: base[field] = value
		elif prototype is int:
			var bounds: Vector2i
			match field:
				"modelo":
					var category := "pet" if pet else "object"
					bounds = Vector2i(1,Refs.MAXIMUM[category])
					var mods := Refs.manager() if allow_mods else null
					if mods: bounds.y = mods.effective_max(category,bounds.y)
				OBJECT_Y: bounds = OFFSET_RANGE if live else Vector2i(-200,200)
				OBJECT_X: bounds = OFFSET_RANGE
				SCALE_X,SCALE_Y: bounds = SCALE_RANGE
				_: bounds = LIMITS[field]
			if not (value is int or value is float) or not (value >= bounds.x and value <= bounds.y and value == int(value)): return {}
			if not extra or value != prototype: base[field] = int(value)
		elif field in ["nombre", "mensaje"]:
			if not value is String: return {}
			base[field] = value
		else:
			if not rgb(value): return {}
			base[field] = value
	return base


# JSON object keys and numbers do not retain their original integer types.
static func decode(raw: Variant, out: Dictionary, live := false) -> bool:
	if not raw is Dictionary: return false
	var staged := {}
	# Studio writes both live inventory groups. The object-only bundle index must
	# retain its narrower preset domain, including when all thirty rows are present.
	for group: Variant in raw:
		if group not in [PET,OBJECT] or not raw[group] is Dictionary: return false
		var pet: bool = group == PET
		var records := {}
		for key: Variant in raw[group]:
			if not key is String: return false
			var slot: int = key.to_int()
			if key != str(slot) or slot < 1 or slot > (20 if pet else 30): return false
			var record := validate_record(pet,slot,raw[group][key],live or raw.has(PET),false)
			if record.is_empty(): return false
			records[slot] = record
		staged[group] = records
	out.merge(staged,true)
	return true
