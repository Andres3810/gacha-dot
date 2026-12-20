extends RefCounted

const Clips = preload("res://common/ui_clips.gd")
const Text = preload("res://units/spanish.gd")
const LIMIT := 40
var entries := {}
var misses := 0


# Cards have small, registered mask targets, not a grid-sized stencil per portrait.
# Only slot hosts own live views; the LRU owns data, not nodes.
func paint(skin: Clips, host: Control, doc: Dictionary, id: int, owned: bool, element: int, level: int) -> bool:
	var key := [id,owned,element,level,TranslationServer.get_locale()]
	if skin.requests.get(host) == key: return true
	var data: Clips.Bundle.DrawData = entries.get(key)
	if data == null:
		var card := doc.duplicate(false); card.root = 28728
		var frame := 4 if id == 0 else (1 if owned else 2)
		var overrides := []; var labels := {}
		for placement: Dictionary in Clips.Bundle.placements(card,28728,frame):
			var address: String = str(placement.instanceName)
			if address in ["char","elementx","elementxx","elementxxx"]:
				var count := int(card.frames[int(placement.symbolId)])
				overrides.append({"path":[int(placement.depth)],"frame":mini(id if address == "char" else element,count)})
			elif address in ["lvlx","lvlxx"]: labels[address] = Text.text("Lv.%d") % level
		data = skin.compose("units",card,frame,overrides)
		if not data.error.is_empty(): return skin.fail(host,"cards",data.error)
		var error := skin.place_text(labels,card,frame,data)
		if not error.is_empty(): return skin.fail(host,"cards",error)
		data.text_role = "units"; misses += 1
		if entries.size() >= LIMIT: entries.erase(entries.keys().front())
	else: entries.erase(key)
	if Clips.Bundle.DrawData.IOS.enabled: Clips.Bundle.DrawData.IOS.cache(self,"entries",key,data,"units",20)
	else: entries[key] = data
	var view := skin.view_for(host,true); view.home_masks = true; view.display_combat(data)
	if not view.has_bounds: return skin.fail(host,"cards","Empty unit card")
	# Hosts are local to the panel, not in stage coordinates; fit to local card bounds.
	view.position = view.bounds.position.floor(); view.size = view.bounds.end.ceil()-view.position
	view.shared_bounds = Rect2(view.position,view.size); view.fit(); skin.requests[host] = key
	return true
