extends RefCounted
# Rótulos del panel 28001. Las tablas dan la clave en inglés de cada pieza y el
# catálogo de idioma traduce pieza por pieza, porque los rótulos se componen.

const PROFILE := ["Name", "Birthday", "Age", "Bio", "Creator", "Favorite color",
	"Favorite food", "Favorite place", "Personality", "Occupation", "Avatar", "Club", "Title"]
const POSES := ["Standing","Walk","Run","Crouching","Seated on floor","Seated on chair","Sleep","Airborne","Fall","Battle","Dancing","Playing music","Distortion","Other"]
const PARTS := {
	"rearHair":"Back hair", "frontHair":"Bangs", "looseHair":"Loose hair", "ponytail":"Ponytail", "tuft":"Ahoge",
	"hairTips":"Hair highlight", "hairAccessory":"Hair accessory", "eye1":"Eyes", "eye2":"Second eye",
	"pupil1":"Pupils", "pupil2":"Second pupil", "brow1":"Eyebrows", "brow2":"Second eyebrow", "nose":"Nose", "blush":"Blush",
	"faceShadow":"Face shadow", "mouth":"Mouth", "skin":"Skin", "glasses":"Glasses", "hat":"Hat", "shirt":"Shirt",
	"jacket":"Jacket", "sleeve":"Sleeve", "pants":"Pants", "sock":"Sock", "shoe":"Shoes", "glove":"Glove",
	"wristwear":"Wristband", "knee":"Knee pad", "shoulder":"Shoulder pad", "prop":"Hand prop", "shield":"Shield",
	"logo":"Emblem", "cape":"Cape", "tail":"Tail", "effect1":"Front effect", "effect2":"Back effect", "body":"Body",
	"equippedPet":"Pet", "name":"Name", "chat":"Message", "bubble":"Speech bubble", "bubbleSecondary":"Speech bubble border",
	"headExtra":"Head accessory", "faceExtra":"Face accessory", "belt":"Belt", "scarf":"Scarf", "wing":"Wing", "hand":"Hand",
}
const FIELDS := {
	"nearPropId":"Near prop", "farPropId":"Far prop",
	"iconId":"Character icon", "figureHeightStep":"Body height", "figureWidthStep":"Body width",
	"figureRotation":"Body rotation", "editorFacing":"Mirror the character", "shadowId":"Shadow", "headHeightStep":"Head height",
	"headWidthStep":"Head width", "headOrientationFrame":"Head facing", "headOrderFrame":"Head order",
	"headShapeId":"Head shape", "blushPositionStep":"Blush position", "eyeCameraMode":"Gaze direction",
	"eyeHighlightMode":"Eye shine", "hairHighlightFrame":"Hair highlight", "logoPositionStep":"Emblem position",
	"blinkSpeedStep":"Blink speed", "frontHairAnimation":"Bangs animation", "backHairAnimation":"Back hair animation",
	"wingAnimation":"Wing animation", "capeAnimation":"Cape animation", "tailAnimation":"Tail animation",
	"nameFontId":"Name font", "chatFontId":"Message font", "chatStyleId":"Chat style", "emoteId":"Emote",
	"equippedPetDepthMode":"Pet order", "equippedPetShadowId":"Pet shadow",
	"showOutlines":"Outlines", "showHead":"Head", "showFace":"Face", "showHair":"Hair", "showBody":"Body",
	"showNearShoulder":"Near shoulder", "showNearHand":"Near hand", "showFarShoulder":"Far shoulder", "showFarHand":"Far hand",
	"showNearThigh":"Near thigh", "showNearFoot":"Near foot", "showFarThigh":"Far thigh", "showFarFoot":"Far foot",
}
const SUFFIX := {"TintRgb":"Tint color", "TintStep":"Tint strength", "OffsetX":"Horizontal position",
	"OffsetY":"Vertical position", "ScaleStepX":"Horizontal scale", "ScaleStepY":"Vertical scale", "ScaleStep":"Scale",
	"Rotation":"Rotation", "Rgb1":"Main color", "Rgb2":"Second color", "Rgb3":"Third color", "Rgb":"Color", "Id":""}
# Términos del contrato de controles (spec/ui-customizer.tsv) -> clave en inglés.
const TERMS := {
	"RGB de bocadillo":"Speech bubble color", "RGB del mensaje":"Message color", "RGB del nombre":"Name color",
	"RGB del tinte":"Tint color", "adorno de cabeza":"Head accessory", "adorno facial":"Face accessory",
	"ajustes":"Adjust", "alas":"Wings", "articulaciones":"Joints", "banco":"group", "base conjunta":"Shared base color",
	"boca":"Mouth", "bocadillo":"Speech bubble", "cabello":"Hair", "cabeza":"Head", "capa":"Cape",
	"capa frontal":"Front layer", "capa posterior":"Back layer", "casilla":"Slot", "ceja":"Eyebrow",
	"cierre y guardado":"Close and save", "cola":"Tail", "coleta":"Ponytail", "color":"Color", "contorno":"Outline",
	"contorno conjunto":"Shared outline color", "cuerpo":"Body", "degradado conjunto":"Shared gradient color",
	"desplazamiento Y":"Vertical offset", "detalles":"Details", "diálogo":"Chat", "efectos":"Effects",
	"espalda y manos":"Back and hands", "estilo de diálogo":"Chat style", "exportar":"Export",
	"expresiones":"Expressions", "expresión":"Expression", "familia de plantillas":"Preset family",
	"favorita":"Favorite", "ficha completa":"All", "ficha de consulta":"View profile",
	"flequillo":"Bangs", "fuente del mensaje":"Message font", "fuente del nombre":"Name font", "gafas":"Glasses",
	"importar":"Import", "inclusión de color":"Color mode", "intensidad del tinte":"Tint strength",
	"mascotas":"Pets", "mechón":"Ahoge", "modelo":"Model", "modo copia":"Copy mode", "nariz":"Nose", "nombre":"Name",
	"objetos":"Objects", "ojo":"Eye", "ojos":"Eyes", "opciones de diálogo":"Chat options", "pelo suelto":"Loose hair",
	"perfil":"Profile", "piernas":"Legs", "plantillas":"Presets", "pupila":"Pupil", "página anterior":"Previous page",
	"página siguiente":"Next page", "ropa":"Clothes", "rostro":"Face", "rostro y cuello":"Face and neck",
	"salir de copia":"Leave copy mode", "sombra":"Shadow", "sombrero":"Hat", "subconjunto de cabello":"Hair only",
	"subconjunto de ropa":"Clothes only", "torso":"Torso", "utilería":"Props", "visibilidad":"Visibility",
	"vista temporal":"Temporary view", "X":"X", "Y":"Y", "escala X":"Scale X", "escala Y":"Scale Y", "giro":"Rotation",
}


static func T(message: String) -> String:
	return TranslationServer.translate(message)


static func title(source: String, indices: Array) -> String:
	var key := source.get_slice(" → ", 0).split(" · sentido")[0]
	if not indices.is_empty() and indices[0] in range(13): return T(PROFILE[indices[0]])
	if FIELDS.has(key): return T(FIELDS[key])
	for suffix: String in SUFFIX:
		if not key.ends_with(suffix): continue
		var base := key.trim_suffix(suffix)
		var side := ""
		for prefix in ["near", "far"]:
			if base.begins_with(prefix):
				base = base.trim_prefix(prefix).to_lower()
				side = T(" · near side") if prefix == "near" else T(" · far side")
		var number := ""
		if not PARTS.has(base) and base.right(1).is_valid_int():
			number = " " + base.right(1)
			base = base.left(-1)
		if PARTS.has(base):
			var part: String = T(PARTS[base]) + number + side
			return part if SUFFIX[suffix] == "" else "%s · %s" % [part, T(SUFFIX[suffix])]
	var pieces := PackedStringArray()
	for piece in key.split(" · "): pieces.append(term(piece))
	return " · ".join(pieces)


# «parte N», «restablecer parte N» y los términos sueltos del contrato.
static func term(piece: String) -> String:
	if piece.begins_with("restablecer "):
		return T("Reset %s") % term(piece.trim_prefix("restablecer ")).to_lower()
	var number := piece.get_slice(" ", piece.get_slice_count(" ") - 1)
	var base := piece.trim_suffix(" " + number) if number.is_valid_int() and piece.contains(" ") else piece
	if not TERMS.has(base):
		return piece.left(1).to_upper() + piece.substr(1)
	return T(TERMS[base]) + piece.trim_prefix(base)
