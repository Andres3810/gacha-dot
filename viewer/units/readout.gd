extends RefCounted

const Text = preload("res://units/spanish.gd")
const Bundle = preload("res://common/bundle.gd")
const Numbers = preload("res://common/number_format.gd")
var bundle: Bundle
var state := {}
var account := {}
var materials: Array
var members := {}


func refresh(economy) -> void:
	state = economy.units_state(bundle); account = economy.progress(); materials = economy.data.materials.duplicate()
	members.clear()


func team(pets := false) -> Array:
	return state.pet_parties[state.pet_party-1] if pets else state.parties[state.party-1]


static func number(n: int) -> String:
	return Numbers.grouped(maxi(n, 0))


func level(id: int) -> int:
	return int(members[id].level)


func load_members(ids: Array) -> String:
	for id: int in ids:
		if id<=0 or state.copies[id-1]<0 or members.has(id): continue
		var row := unit(id).duplicate()
		for k: String in ["id","element","active","passive","hp","atk","def"]: row[k]=int(row[k])
		var reply: Dictionary = bundle.units_session.call(&"member",id,row,state.xp[id-1],state.copies[id-1],state.active[id-1],state.passive[id-1])
		if not reply.ok: return str(reply.error)
		members[id] = reply
	return ""


func band(lv: int) -> int:
	var bands: Array = bundle.units_data.awaken
	for i in bands.size():
		if lv <= int(bands[i].level): return i
	return bands.size()-1


func unit(id: int) -> Dictionary: return bundle.combat_data.units[id-1]


func stats(id: int) -> Array:
	var m: Dictionary = members[id]; return [m.hp,m.atk,m.def]


static func stat_fields(fields: Dictionary, prefix: String, values: Array) -> void:
	for i in 3:
		var key: String = prefix+["hpx","atkx","defx"][i]
		fields[key] = str(values[i])+("%" if i==2 else ""); fields[key+"x"] = fields[key]


static func channel(id: int) -> int:
	return floori((id-1)/24.0) if id <= 120 else floori((id-121)/6.0)


func bonus(id: int) -> int:
	var n := mini(int(state.stock[id-1]),100); var k := channel(id)
	return (2 if id>120 else 1)*int([3+floori(n/20.0),2+floori(n/20.0),1+floori(n/25.0),1+floori(n/50.0),2+2*floori(n/25.0)][k])


func pet_totals() -> Array:
	var out := [0,0,0,0,0]
	for pet: int in team(true):
		if pet>0 and state.stock[pet-1]>0: out[channel(pet)] += bonus(pet)
	return out


func total_bonuses() -> Array:
	var out := pet_totals(); out[3] += 5; out[4] += 150; out.append(0); out.append(0)
	for id: int in team():
		if id == 0: continue
		var rank := int(state.passive[id-1])
		match int(unit(id).passive):
			1: out[1] += 2*rank
			2: out[2] += 2*rank
			3: out[3] += 2*rank
			4: out[4] += 10*rank
			5: out[0] += 3*rank
			6: out[5] += 5*rank; out[6] += 1
	return out


static func bonus_fields(fields: Dictionary, prefix: String, totals: Array) -> void:
	for i in 5:
		var key: String = prefix+["hpx","atkx","defx","critx","critdmgx"][i]
		fields[key] = "+%d%%"%int(totals[i]) if i<4 else "×"+String.num(totals[i]/100.0,2)


func pet_card(key: String, id: int, states: Dictionary, fields: Dictionary) -> void:
	if id==0 or state.stock[id-1]==0: states[key] = 2; return
	states[key] = 1; states[key+".char"] = id; states[key+".bonusx"] = channel(id)+1
	fields[key+".lvlx"] = Text.text("Lv.%d")%int(state.stock[id-1]); fields[key+".bonusx.bonusx"] = pet_bonus_text(id)


func pet_bonus_text(id: int) -> String:
	return "+"+String.num(bonus(id)/100.0,2) if channel(id)==4 else "+%d%%"%bonus(id)


func progress_fields(id: int, fields: Dictionary, styles: Dictionary) -> void:
	var lv := level(id); var step: Dictionary = bundle.units_data.levels[lv-1]; var gained := int(state.xp[id-1])-int(step.start)
	fields.lvlx = "%d/%d"%[lv,int(bundle.units_data.awaken[band(lv)].level)]; fields.namex = unit(id).label
	var last: bool = lv==bundle.units_data.levels.size()
	fields.xpx = Text.text("XP: MAX") if last else "XP: "+number(int(step.width)-gained)
	styles["xpbar.barx"] = {"scale_x":1.0 if last else gained/float(step.width)}
	stat_fields(fields,"pstats.",stats(id))


func skill(id: int, active: bool) -> Dictionary:
	var info := unit(id); var n := int(info.active if active else info.passive); var rank := int(state.active[id-1] if active else state.passive[id-1])
	var name_text := Text.text("Active %d" if active else "Passive %d")%n
	if not active:
		var channel_name: String = ["Attack","Defense","Critical rate","Critical multiplier","HP","MP capacity"][n-1]
		var amount: String = ["+%d%%"%(2*rank),"+%d%%"%(2*rank),"+%d%%"%(2*rank),"+"+String.num(rank*.1,1),"+%d%%"%(3*rank),"+%d"%(5*rank)][n-1]
		return {"title":name_text,"description":Text.text(channel_name)+" "+amount,"rank":rank}
	var kind := (n-1)%10; var cost := int(members[id].mp)
	var effect: String = ["Damage","Team attack","Team defense","Team critical","Restore MP","Healing","Stun chance","Reduce attack","Reduce defense","Reduce critical"][kind]
	if n>=21: effect = ["Healing","Team bonuses","Reduce enemy bonuses","Restore MP"][n-21]
	var scope := "One target" if n<=10 else ("All targets" if n<=20 else "Support")
	return {"title":name_text,"description":"%s · %s · %d MP"%[Text.text(scope),Text.text(effect),cost],"mp":cost,"rank":rank}


func icons(prefix: String, id: int, states: Dictionary, fields: Dictionary) -> void:
	var info := unit(id); states[prefix+"skillx"] = int(info.element); states[prefix+"skillx.skillx"] = int(info.active)
	states[prefix+"passivex.skillx"] = int(info.passive); fields[prefix+"skillx.mpx"] = str(skill(id,true).mp)
	fields[prefix+"skillx.sklevelx"] = str(state.active[id-1]); fields[prefix+"passivex.sklevelx"] = str(state.passive[id-1])


func affordable(price: Dictionary, offset: int) -> bool:
	for i in 3:
		if materials[offset+i] < int(price.materials[i]): return false
	return account.gold >= int(price.gold)
