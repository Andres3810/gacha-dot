extends RefCounted

const PARTS := ["root","torso","head","eye_left","pupil_left","eye_right","pupil_right","eyebrow_left","eyebrow_right","mouth","blush","front_hair","rear_hair","back_hair","ponytail","ahoge","hat","glasses","arm_left","hand_left","prop_left","shield","arm_right","hand_right","prop_right","shirt","skirt","wings","cape","tail","leg_left","foot_left","leg_right","foot_right"]
const DEPTH := [0,1,2,3,4,3,4,3,3,3,3,3,3,3,3,3,3,3,2,3,4,4,2,3,4,2,2,2,2,2,1,2,1,2]
const CHANNELS := ["dx","dy","rot_deg","scale_x","scale_y","alpha","visible","eyes_frame","mouth_frame","hand_left_frame","hand_right_frame"]
const DISCRETE := {"visible":true,"eyes_frame":"head","mouth_frame":"head","hand_left_frame":"hand_left","hand_right_frame":"hand_right"}
const CURVES := ["step","linear","ease_in","ease_out","ease_in_out"]


static func fresh(title: String) -> Dictionary:
	return {"schema_version":1,"id":"clip-"+Crypto.new().generate_random_bytes(10).hex_encode(),"name":title,"duration_sec":1.0,"fps_hint":30,"loop":false,"tracks":[]}


static func track(doc: Dictionary, part: String) -> Dictionary:
	for row: Dictionary in doc.tracks:
		if row.part == part: return row
	return {}


static func region(doc: Dictionary, id: String) -> Dictionary:
	for r:Dictionary in doc.get("custom_regions",[]):
		if r.region_id==id: return r
	return {}


static func parts(doc:Dictionary) -> Array:
	var rows:=[]
	for i in PARTS.size():
		rows.append([PARTS[i],DEPTH[i],TranslationServer.translate(PARTS[i].capitalize())])
		for r:Dictionary in doc.get("custom_regions",[]):
			if r.parent_part==PARTS[i]: rows.append([r.region_id,DEPTH[i]+1,r.name])
	return rows


static func index_at(keys: Array, t: float) -> int:
	for i in keys.size():
		if absf(keys[i].t-t)<0.0000001: return i
	return -1


static func put(doc: Dictionary, part: String, channel: String, t: float, v: Variant, curve: String) -> void:
	var row := track(doc,part)
	if row.is_empty():
		row = {"part":part}; doc.tracks.append(row)
	var keys: Array = row.get_or_add(channel,[])
	var i := index_at(keys,t)
	var k := {"t":t,"v":v,"curve":"step" if channel in DISCRETE else curve}
	if i >= 0: k.t = keys[i].t; keys[i] = k
	else:
		var at := keys.size()
		while at>0 and keys[at-1].t>t: at-=1
		keys.insert(at,k)


static func erase(doc: Dictionary, part: String, channel: String, t: float) -> void:
	var row := track(doc,part); var keys: Array = row.get(channel,[])
	var i := index_at(keys,t)
	if i<0: return
	keys.remove_at(i)
	if keys.is_empty(): row.erase(channel)
	if not CHANNELS.any(func(c): return row.has(c)): doc.tracks.erase(row)


static func value(doc: Dictionary, part: String, channel: String, t: float, fields: Dictionary) -> Variant:
	var keys: Array = track(doc,part).get(channel,[])
	var v: Variant = {"scale_x":1.0,"scale_y":1.0,"alpha":1.0,"visible":true,"eyes_frame":fields.get("eye1Id",1),"mouth_frame":fields.get("mouthId",1),"hand_left_frame":fields.get("nearHandId",1),"hand_right_frame":fields.get("farHandId",1)}.get(channel,0.0)
	for i in keys.size():
		var k: Dictionary = keys[i]
		if t < k.t: break
		v = k.v
		if i+1<keys.size() and t<keys[i+1].t and k.curve!="step":
			var u: float = (t-k.t)/(keys[i+1].t-k.t)
			match k.curve:
				"ease_in": u *= u
				"ease_out": u *= 2.0-u
				"ease_in_out": u = 2*u*u if u<0.5 else 1-2*(1-u)*(1-u)
			return lerpf(v,keys[i+1].v,u)
	return v


static func previous(doc: Dictionary, t: float) -> float:
	var result := -1.0
	for row: Dictionary in doc.tracks:
		for c: String in CHANNELS:
			for k: Dictionary in row.get(c,[]):
				if k.t >= t: break
				result = maxf(result,k.t)
	return result
