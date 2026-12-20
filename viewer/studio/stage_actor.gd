extends RefCounted

const Art = preload("res://studio/stage_art.gd")
const Layer = Art.Layer
const Speech = preload("res://studio/stage_speech.gd")
const Entities = preload("res://common/editor_entities.gd")
const ClipLayer = preload("res://animator/region_layer.gd")
const Files = preload("res://common/animation_store.gd")
const CLOCK_FIELDS := ["wingAnimation","capeAnimation","tailAnimation","frontHairAnimation","backHairAnimation","blinkSpeedStep"]
const PERIODS := [1,48,38,29,19,12,48,38,29,19,12,4]
const BLINK_MIN := [50,40,30,20,10,5]
const MAX_PERIOD := 96

var fields := {}
var adjustments := {}
var equipped := {}
var playback: RefCounted
var animated := false
var accessory: Layer
var emote: Layer
var emote_origin := Vector2.ZERO
var pet_slot := 0
var phases := {}
var tick := 0
var period := 1
var blink := 0
var random_state := 0
var closed := false
var clip_layer: ClipLayer
var clip := {}
var clip_key := []
var clip_error := ""
var geometry := {}
var speed := 1.0
var offset_sec := 0.0


func update(art: Art, body: Layer, chat: Layer, session: RefCounted, state: RefCounted, slot: int, entity: Dictionary, clips_enabled: bool) -> String:
	var read: Dictionary = session.get_all_fields(slot-1)
	if not read.ok: return str(read.error)
	var next: Dictionary = read.fields
	var anchor_error := art.load_anchors()
	if not anchor_error.is_empty(): return anchor_error
	next.editorFacing = 1; next.figureRotation = 0
	var pet: Dictionary = state.get_record("pet",next.equippedPetSlot) if next.equippedPetSlot in range(1,21) else {}
	var next_slot := int(next.equippedPetSlot)
	next.equippedPetSlot = 0
	var next_adjust: Dictionary = read.get("adjust",{})
	var changed := next != fields or next_adjust != adjustments
	var appearance := {}
	if not pet.is_empty():
		for key: String in ["modelo","intensidad del tinte","RGB del tinte","contorno","color 1","color 2","color 3","color 4"]:
			appearance[key] = pet[key]
	if changed or playback == null:
		var issue := sync_fields(art,session,slot,next,next_adjust)
		if not issue.is_empty(): return issue
		animated = CLOCK_FIELDS.any(func(k): return int(next[k]) > 0)
		fields = next
		adjustments = next_adjust
	if changed or equipped != appearance or pet_slot != next_slot:
		var issue := equipped_pet(art,body,next_slot,appearance)
		if not issue.is_empty(): return issue
		equipped = appearance
		pet_slot = next_slot
		var reset := reset_clock(art,slot)
		if not reset.is_empty(): return reset
		if clip_layer: clip_layer.version = 0
		if clip.is_empty():
			issue = redraw(art,body)
			if not issue.is_empty(): return issue
	var facing := -1.0 if entity.flip else 1.0
	var rotation_xf := Transform2D(0,art.figure_origin)*Transform2D(deg_to_rad(entity.rotation),Vector2.ZERO)*Transform2D(0,-art.figure_origin)
	var undo_editor := Transform2D(0,Vector2.ONE/1.1,0,Vector2(0,-425.0/1.1))
	body.transform = rotation_xf*undo_editor
	var clip_issue := bind_clip(art,body,entity,clips_enabled)
	if not clip_issue.is_empty(): return clip_issue
	if accessory and accessory.visible:
		var parent := body.get_parent()
		if chat.get_index() != parent.get_child_count()-1: parent.move_child(chat,-1)
		var at := parent.get_child_count()-2 if art.pet_in_front[int(fields.equippedPetDepthMode)] else 0
		if accessory.get_index() != at: parent.move_child(accessory,at)
	if emote:
		var mirror := -1.0 if entity.flip and next.emoteId != 10 else 1.0
		emote.transform = body.transform*Transform2D(0,emote_origin)*Transform2D(0,Vector2(mirror,1),0,-emote_origin*Vector2(mirror,1))
	var format := Speech.actor_format(next,entity.chat)
	var issue := Speech.balloon(art,chat,format,false)
	if not issue.is_empty() or not chat.visible: return issue
	var head: Vector2 = art.anchors.get(int(next.poseId),art.anchors.get(1,Vector2.ZERO))
	var size_x: float = Speech.FIGURE[clampi(int(next.figureWidthStep)-1,0,29)]
	var size_y: float = Speech.FIGURE[clampi(int(next.figureHeightStep)-1,0,19)]
	var figure := Transform2D(deg_to_rad(entity.rotation),Vector2(size_x,size_y),0,art.figure_origin)
	chat.transform = figure*Transform2D(0,Vector2(facing,1),0,head+Vector2(0,-160))
	return ""


func bind_clip(art: Art, body: Layer, entity: Dictionary, enabled: bool) -> String:
	speed = entity.speed; offset_sec = entity.offset_sec
	var id: String = entity.animation_id if enabled else ""
	var key := [id,entity.loop_mode]
	if clip_key != key:
		var had_clip := not clip.is_empty()
		clip_key = key; clip = {}; clip_error = ""
		if id != "":
			var loaded := Files.new().read_clip(playback,id)
			if loaded.has("error"): clip_error = loaded.error
			else:
				clip = loaded.clip
				if entity.loop_mode != "inherit": clip.loop = entity.loop_mode == "on"
				var r: Dictionary = playback.load_animation_json(JSON.stringify(clip,"",true,true))
				if not r.ok: return str(r.error)
		if not clip.is_empty():
			if not clip_layer:
				clip_layer = ClipLayer.new(); clip_layer.cache_runs = false; body.add_sibling(clip_layer)
			if geometry.is_empty():
				geometry = ClipLayer.leaf_geometry(art.bundle)
				var r: Dictionary = playback.set_anim_geometry(geometry)
				if not r.ok: return str(r.error)
			clip_layer.version = 0
			if body.view: body.view.free(); body.view = null
			phases.clear()
		elif had_clip:
			clip_layer.free(); clip_layer = null
			var r: Dictionary = playback.clear_animation()
			if not r.ok: return str(r.error)
			var issue := redraw(art,body)
			if not issue.is_empty(): return issue
	body.visible = clip.is_empty()
	if clip_layer:
		clip_layer.transform = body.transform
		var parent := body.get_parent()
		if clip_layer.get_index()!=body.get_index()+1: parent.move_child(clip_layer,body.get_index()+1)
		if emote: emote.hide() # Included in the native sampled draw list.
	return ""


func sample(art: Art, seconds: float) -> String:
	if clip.is_empty(): return ""
	return clip_layer.sample(art.bundle,playback,geometry,0,seconds*speed+offset_sec,clip.get("custom_regions",[]))


# One transient native playback context per present slot: the native clock is
# active-slot-only. Never switch, advance or write fields on the editor session.
func sync_fields(art: Art, session: RefCounted, slot: int, next: Dictionary, next_adjust: Dictionary) -> String:
	if playback == null:
		playback = ClassDB.instantiate(&"CharaEditorSession")
		if playback == null: return "Studio playback needs the character extension"
		var binding := Art.Bundle.bind_native(playback)
		if not binding.is_empty(): playback = null; return binding
		var loaded: Dictionary = playback.load_timelines("actor",art.trees.actor.path)
		if not loaded.ok: playback = null; return str(loaded.error)
	var delta := {}
	for k: String in next:
		if fields.get(k) != next[k]: delta[k] = next[k]
	for idx: int in adjustments:
		if not next_adjust.has(idx):
			var key: String = session.get_field_catalog()[idx].name
			delta[key] = next[key]
	var applied: Dictionary = playback.set_fields(0,delta)
	if not applied.ok:
		# Imported poses/adjustments can legitimately exceed editor *button* limits.
		# Restore through the lossless local codec, never the restricted paste codec.
		var saved: Dictionary = session.export_save_payload()
		if not saved.ok: return str(saved.error)
		applied = playback.import_save_payload(saved.payload)
		if applied.ok and slot != 1: applied = playback.copy_slot(slot-1,0)
		if applied.ok: applied = playback.set_active_slot(0)
		if applied.ok: applied = playback.set_fields(0,{"editorFacing":1,"figureRotation":0,"equippedPetSlot":0})
		if not applied.ok: return str(applied.error)
	if not next_adjust.is_empty():
		applied = playback.set_adjustments(0,next_adjust)
		if not applied.ok: return str(applied.error)
	return ""


func redraw(art: Art, body: Layer) -> String:
	var reply: Dictionary = playback.compose_character(0)
	if not reply.ok: return str(reply.error)
	return present(art,body,reply)


func present(art: Art, body: Layer, reply: Dictionary) -> String:
	var data := art.bundle.prepare("actor",reply.draw_list)
	if not data.error.is_empty(): return data.error
	# Share immutable unchanged commands across cached phases, not just textures.
	if body.view and fields.emoteId < 2 and body.view.batch.items.size() == data.items.size():
		var last: Array = body.view.batch.items
		for i in last.size():
			if last[i] == data.items[i]: data.items[i] = last[i]
	return paint_pose(art,body,data)


func paint_pose(art: Art, body: Layer, data: Art.Bundle.DrawData) -> String:
	if emote: emote.visible = fields.emoteId >= 2
	if fields.emoteId >= 2:
		var leaves: Dictionary = art.emote_frames.get(int(fields.emoteId),{})
		var part := Art.Bundle.DrawData.new(); part.use_index(data); part.masks = data.masks
		var figure := []
		for cmd: Dictionary in data.items:
			if leaves.has(int(cmd.symbol_id)):
				if part.items.is_empty(): emote_origin = (Art.Bundle.placement_matrix(cmd)*leaves[int(cmd.symbol_id)].affine_inverse()).origin
				part.items.append(cmd)
			else: figure.append(cmd)
		if emote == null:
			emote = Layer.new(); body.add_sibling(emote)
		var issue := emote.paint(part)
		if not issue.is_empty(): return issue
		data.items = figure
	return body.paint(data)


func equipped_pet(art: Art, body: Layer, slot: int, appearance: Dictionary) -> String:
	if accessory: accessory.visible = slot > 0
	if slot == 0: return ""
	# Use the native pet inks and registration; the depth and visible figure
	# count disambiguate shadow symbols shared by the two branches.
	var set_slot: Dictionary = playback.set_fields(0,{"equippedPetSlot":slot})
	if not set_slot.ok: return str(set_slot.error)
	playback.set_meta(Entities.META,{Entities.PET:{slot:appearance}})
	var full := Entities.compose(playback)
	var reset: Dictionary = playback.set_fields(0,{"equippedPetSlot":0})
	if not reset.ok: return str(reset.error)
	if not full.ok: return str(full.error)
	var bare: Dictionary = playback.compose_character(0)
	if not bare.ok: return str(bare.error)
	var data := art.bundle.prepare("actor",full.draw_list)
	if not data.error.is_empty(): return data.error
	var visible_cmd := func(c: Dictionary): return c.color_transform.multipliers[3] != 0 or c.color_transform.offsets[3] != 0
	data.items = data.items.filter(visible_cmd)
	var n: int = data.items.size()-bare.draw_list.items.filter(visible_cmd).size()
	if n < 0 or not art.pet_in_front.has(int(fields.equippedPetDepthMode)): return "Invalid equipped pet branch"
	var front: bool = art.pet_in_front[int(fields.equippedPetDepthMode)]
	data.items = data.items.slice(data.items.size()-n) if front else data.items.slice(0,n)
	if accessory == null: accessory = Layer.new(); accessory.name = "EquippedPet"; body.add_sibling(accessory)
	accessory.transform = Transform2D(0,Vector2.ONE/1.1,0,Vector2(0,-425.0/1.1))
	return accessory.paint(data)


func advance(art: Art, body: Layer, ticks: int) -> String:
	if not animated or ticks == 0 or not clip.is_empty() or clip_error != "": return ""
	var reply: Dictionary = playback.advance_animation_ticks(ticks)
	if not reply.ok: return str(reply.error)
	if period > MAX_PERIOD: return redraw(art,body) if reply.changed else ""
	tick += ticks
	var speed := int(fields.blinkSpeedStep)
	# Mirror the native seeded countdown only to distinguish cached open/closed
	# poses; advance_animation_ticks above remains authoritative for playback.
	if speed > 0:
		var left := ticks
		while left >= blink:
			left -= blink
			random_state = (random_state*1664525+1013904223) & 0xffffffff
			var minimum: int = BLINK_MIN[speed-1]
			blink = minimum+((random_state*(5*minimum)) >> 32)
			closed = false
		blink -= left
		if blink <= 2: closed = true
	if not reply.changed: return ""
	var key := 2*((tick-1)%period)+int(closed)
	if phases.has(key): return body.paint(phases[key],true)
	var issue := redraw(art,body)
	if issue.is_empty() and body.view != null:
		if Art.Bundle.DrawData.IOS.enabled: Art.Bundle.DrawData.IOS.cache(self,"phases",key,body.view.batch,"actor:%d" % get_instance_id(),8)
		else: phases[key] = body.view.batch
	return issue


func reset_clock(art: Art, slot: int) -> String:
	var seed := 20+(5+slot-1)%30
	var reply: Dictionary = playback.reset_animation(seed)
	if not reply.ok: return str(reply.error)
	phases.clear(); tick = 0; blink = seed; random_state = seed; closed = false; period = 1
	# With a truncated timeline a receiver can stop rather than loop. Only
	# memoize complete cycles; the native clock still decides if anything moved.
	if not art.complete_loops: period = MAX_PERIOD+1; return ""
	for k: String in CLOCK_FIELDS.slice(0,5):
		var length: int = PERIODS[int(fields[k])]; var d := period; var n := length
		while n != 0:
			var r := d%n; d = n; n = r
		period = period/d*length
		if period > MAX_PERIOD: break
	return ""
