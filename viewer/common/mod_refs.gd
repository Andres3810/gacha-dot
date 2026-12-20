extends RefCounted

# Negative keys identify inventory models, not fields in the 445-token actor.
const FIELDS := {22:"front_hair",23:"rear_hair",24:"back_hair",25:"ponytail",26:"ahoge",
	27:"eyes",28:"eyes",33:"mouth",34:"glasses",38:"hat",39:"head_acc",40:"head_acc",41:"head_acc",42:"head_acc",
	43:"shirt",44:"jacket",45:"sleeves",46:"sleeves",47:"pants",48:"pants",49:"socks",50:"socks",51:"shoes",52:"shoes",
	53:"skirt",54:"skirt",55:"gloves",56:"gloves",59:"cape",60:"scarf",61:"scarf",62:"wings",63:"wings",64:"tail",
	67:"prop_left",68:"prop_right",71:"shield",-1:"pet",-2:"object"}
const MAXIMUM := {"front_hair":323,"rear_hair":224,"back_hair":100,"ponytail":83,"ahoge":51,"eyes":125,
	"mouth":254,"glasses":52,"hat":120,"head_acc":215,"shirt":97,"jacket":57,"sleeves":93,"pants":38,"socks":127,
	"shoes":88,"skirt":117,"gloves":18,"cape":60,"scarf":117,"wings":60,"tail":93,"prop_right":288,"prop_left":288,
	"shield":41,"pet":238,"object":386}


static func manager() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("ViewerMods") if tree else null


static func slug(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 64: return false
	for i in value.length():
		var c: String = value[i]
		if c not in "abcdefghijklmnopqrstuvwxyz0123456789" and not (i > 0 and c in "-_"): return false
	return true


static func stable(value: Variant) -> bool:
	return value is String and value.count(":") == 1 and slug(value.get_slice(":",0)) and slug(value.get_slice(":",1))


static func fallback(category: String) -> int:
	return 1 if category in ["shirt","pants","pet","object"] else 0


static func stable_id(catalog: Dictionary, category: String, n: int) -> String:
	var item: Dictionary = catalog.get("items",{}).get(category,{}).get(n,{})
	return item.ref if item.get("mode") == "add" else ""


static func resolve(catalog: Dictionary, category: String, ref_id: String) -> int:
	var item: Dictionary = catalog.get("refs",{}).get(ref_id,{})
	return int(item.target_id) if item.get("category") == category and item.get("mode") == "add" else fallback(category)


# Disk payload contains only vanilla numbers. Sidecar keys use native record (1..100)
# and zero-based character field, or the inventory group and one-based slot.
static func pack(slots: String, inventory: Dictionary, catalog: Dictionary) -> Dictionary:
	var refs := {}; var data := {"slots":slots,"inventory":inventory,"mod_refs":refs}
	if catalog.get("refs",{}).is_empty(): return data
	var records := slots.split("¦")
	for r in range(1,records.size()):
		var prefix := 2 if r <= 10 else 1
		var parts := records[r].split("|")
		var changed := false
		for field: int in FIELDS:
			if field < 0: continue
			var category: String = FIELDS[field]
			var ref_id := stable_id(catalog,category,parts[prefix+field].to_int())
			if not ref_id.is_empty():
				refs["%d/%d" % [r,field]] = ref_id
				parts[prefix+field] = str(fallback(category)); changed = true
		if changed: records[r] = "|".join(parts)
	if not refs.is_empty(): data.slots = "¦".join(records)
	for group: String in inventory:
		var category := "pet" if group == "mascotas" else "object"
		for slot: Variant in inventory[group]:
			var ref_id := stable_id(catalog,category,inventory[group][slot].modelo)
			if not ref_id.is_empty():
				if is_same(data.inventory,inventory): data.inventory = inventory.duplicate(true)
				refs["%s/%s" % [group,slot]] = ref_id
				data.inventory[group][slot].modelo = fallback(category)
	return data


static func unpack(slots: String, inventory: Dictionary, refs: Variant, catalog: Dictionary) -> Dictionary:
	if not refs is Dictionary: return {"error":"Invalid mod reference map."}
	if refs.is_empty(): return {"slots":slots,"inventory":inventory}
	var records := slots.split("¦"); var touched := {}; var rows := inventory.duplicate(true)
	for key: Variant in refs:
		if not key is String or key.count("/") != 1 or not stable(refs[key]): return {"error":"Invalid mod reference."}
		var owner: String = key.get_slice("/",0); var index: String = key.get_slice("/",1); var n := index.to_int()
		if str(n) != index: return {"error":"Invalid mod reference index."}
		if owner in ["mascotas","objetos"]:
			var category := "pet" if owner == "mascotas" else "object"
			if not rows.get(owner,{}).has(n) or rows[owner][n].modelo != fallback(category): return {"error":"Invalid model reference."}
			rows[owner][n].modelo = resolve(catalog,category,refs[key]); continue
		var r := owner.to_int()
		if str(r) != owner or r < 1 or r > 100 or r >= records.size() or n < 0 or not FIELDS.has(n): return {"error":"Invalid slot reference."}
		if not touched.has(r): touched[r] = records[r].split("|")
		var prefix := 2 if r <= 10 else 1
		var category: String = FIELDS[n]
		if touched[r].size() != 445+prefix or touched[r][prefix+n] != str(fallback(category)): return {"error":"Invalid slot reference target."}
		touched[r][prefix+n] = str(resolve(catalog,category,refs[key]))
	for r: int in touched: records[r] = "|".join(touched[r])
	return {"slots":"¦".join(records),"inventory":rows}
