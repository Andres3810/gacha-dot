extends Control

const UnitsPlane = preload("res://units/units_plane.gd")
const Readout = preload("res://units/readout.gd")
const Text = UnitsPlane.Text
const Bundle = UnitsPlane.Bundle
const Nav = preload("res://hub/navigation.gd")
const Economy = preload("res://common/profile_economy.gd")
const PlayerMessage = preload("res://common/player_message.gd")
const STEP := 1.0/24.0
var bundle := Bundle.new()
var economy: Economy
var model := Readout.new()
var identity := {}
var scene_frame := 0
var modal := ""
var page := 1
var slot := 1
var marked := false
var inspected := 0
var pick := 0
var pet_slot := 0
var explained := false
var reserved := [0,0,0]
var skill_kind := "active"
var secret_frame := 0
var offline_notice := false
var feedback := ""
var feedback_frame := 0
var level_gained := false
var elapsed := 0.0
var busy := false
var passing_audio := false
var error := ""
@onready var plane: UnitsPlane = $Plane
@onready var audio = get_node("/root/ViewerAudio")


const SafeArea = preload("res://common/safe_area.gd")


func _ready() -> void:
	SafeArea.mount(self)
	set_process(false); plane.action.connect(act); Nav.load_native_if_present(); plane.skin.bind(bundle)
	if not Nav.can_use(&"UnitsSession") or not Nav.can_use(&"CharaEngine"): unavailable(Text.text("Units is unavailable.")); return
	if not bundle.modules.has_all(["units","units_data","combat_data","combat_secret","arcade_menu","ui","screens"]) or bundle.texts == null or bundle.fonts == null or bundle.audio == null:
		unavailable(Text.text("Select game data that includes Units.")); return
	economy = Economy.for_tree(get_tree()); var reply := economy.units_open(bundle)
	if not reply.ok: unavailable(PlayerMessage.problem(str(reply.error),"Units is unavailable.")); return
	if not bundle.units_session.has_method(&"member"): unavailable(Text.text("Units is unavailable.")); return
	model.bundle = bundle; model.refresh(economy)
	if has_meta(Nav.RETURN_HOME):
		var editor: RefCounted = get_meta(Nav.RETURN_HOME).session
		if editor != null: identity = editor.call(&"get_slot_summary",editor.call(&"get_active_slot"))
	audio.bind(bundle.audio); get_node("/root/ViewerFonts").bind(bundle.fonts)
	audio.play_context("home","title")
	enter_party(); paint()


func unavailable(message: String) -> void:
	scene_frame = 0; error = message; set_process(false); plane.reset()
	if Nav.can_use(&"CharaEngine") and not bundle.ui_tree("navigation").is_empty():
		if not plane.tree("backdrop").is_empty(): plane.layer("backdrop")
		plane.layer("navigation",1,{"selectx":3},Nav.tab_fields()); navigation_hits()
	plane.show_error(error)
	if SafeArea.IOS.enabled:
		modal = ""
		ensure_exit("home", "Back to Home")


func ensure_exit(key: String, caption: String) -> void:
	var button: Button = plane.hits.get(key)
	if button and button.is_visible_in_tree(): return
	if not button:
		var registration := Node2D.new()
		plane.targets.add_child(registration)
		button = SafeArea.action(registration, caption, act.bind(key), Rect2(16, 436, 190, 48))
		plane.hits[key] = button
	button.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and scene_frame != 0: paint.call_deferred()


func receiver(key: String, role: String, address: String, title: String) -> void: plane.hit(key,role,address,Text.text(title))


func navigation_hits() -> void:
	for p: Dictionary in Bundle.placements(plane.tree("navigation"),25905):
		if int(p.symbolId) != 24589 or not p.instanceName is String: continue
		var key: String = p.instanceName.trim_suffix("bt")
		if key != "units" and Nav.tab_available(bundle,key): receiver(key,"navigation",p.instanceName,Nav.TABS[key])


func chrome() -> void:
	plane.layer("options_header_plate")
	plane.layer("pet_heading" if scene_frame==29 else "heading",1,{}, {"textx":Text.text("Pets" if scene_frame==29 else "Units")})
	plane.layer("navigation",1,{"selectx":3},Nav.tab_fields())
	var a := model.account; var fields := {"xpx":tr("XP: %s")%Readout.number(a.xp_remaining)}
	for suffix in ["x","xx"]:
		fields["name"+suffix] = str(identity.get("displayName","")).get_slice("\n",0); fields["level"+suffix] = Text.text("Lv.%d")%int(a.level)
		for key in ["gold","gems"]: fields[key+suffix] = Readout.number(a[key])
	plane.layer("top_bar",1,{"avatars":int(identity.get("avatarId",1)),"titlex":int(identity.get("titleId",1))},fields,{"xpbar":{"scale_x":a.xp_ratio}})
	if modal.is_empty(): navigation_hits()


func enter_party() -> void:
	scene_frame = 21; page = 1; marked = false; pick = 0; explained = false; inspected = model.team()[slot-1]


func unit_pages() -> int:
	return ceili(Economy.UNIT_COUNT/12.0) if economy.sandbox_mode else 23


func grid_ids() -> Array:
	var ids := range((page-1)*12+1,mini(page*12,Economy.UNIT_COUNT)+1)
	while ids.size()<12: ids.append(0)
	return ids


func paint() -> void:
	if not is_inside_tree() or scene_frame==0: return
	var ids := model.team()+[inspected]
	if scene_frame==26: ids.append_array(grid_ids())
	var message := model.load_members(ids)
	if not message.is_empty(): unavailable(PlayerMessage.problem(message,"Units is unavailable.")); return
	plane.reset(); plane.layer("backdrop")
	if scene_frame==29: plane.pet_plate()
	else: plane.layer("plate")
	if modal.is_empty():
		match scene_frame:
			21: party(); detail(); plane.layer("hint")
			26: grid(); detail()
			29: pets()
	chrome()
	if modal=="enhance": enhance()
	elif modal=="illustration": illustration()
	if not plane.issue.is_empty(): unavailable(PlayerMessage.problem(plane.issue,"Some artwork is unavailable."))
	elif SafeArea.IOS.enabled:
		if modal == "illustration":
			if secret_frame < 184: ensure_exit("close_art", "Close")
			elif secret_frame == 291: ensure_exit("run", "Close")
		elif modal == "enhance": ensure_exit("close", "Close")
		elif scene_frame in [26,29]: ensure_exit("back", "Close")
		else: ensure_exit("home", "Back to Home")


func split_cards(ids: Array, prefix: String, states: Dictionary) -> void:
	for i in ids.size(): states[prefix+str(i+1)] = 5


func show_cards(role: String, ids: Array, prefix: String) -> void:
	for i in ids.size():
		var id := int(ids[i]); var owned: bool = id>0 and model.state.copies[id-1]>=0
		var el := int(model.unit(id).element) if id>0 else 1
		if role=="grid": el = ceili(page/3.0)
		plane.card(role,prefix+str(i+1),id,owned,el,model.level(id) if owned else 0)


func party() -> void:
	var ids := model.team(); var p := model.team(true); var totals := model.total_bonuses()
	var states := {"selectx":slot,"256.char":int(ids[0]),"petinfo.petx.petx":int(p[0])}
	var fields := {"256.partyx":str(model.state.party),"petinfo.partyx":Text.text("Pet team %d")%int(model.state.pet_party),
		"maxmpx":Text.text("Max MP: %d")%(49+model.account.level+totals[5]),"mpspdx":Text.text("MP speed: %d")%int(totals[6])}
	var styles := {"selectx":{"visible":marked},"petinfo.petx":{"visible":p[0]>0}}
	Readout.bonus_fields(fields,"",totals); Readout.bonus_fields(fields,"petinfo.",model.pet_totals())
	for i in ids.size():
		var prefix := "pstats%d"%(i+1)
		if ids[i]==0: styles[prefix] = {"visible":false}; continue
		var values := model.stats(ids[i]); values[0] = floori(values[0]*(1+totals[0]*.01)); values[1] = floori(values[1]*(1+totals[1]*.01)); values[2] += totals[2]
		Readout.stat_fields(fields,prefix+".",values)
	split_cards(ids,"unitx",states); plane.layer("party",1,states,fields,styles,true); show_cards("party",ids,"unitx")
	for i in ids.size(): receiver("slot%d"%(i+1),"party","partyunitbt%d"%(i+1),Text.text("Unit slot %d")%(i+1))
	if marked: receiver("switch","party","selectx.switchbt","Switch unit")
	receiver("team_next","party","256.partyrightbt","Next team"); receiver("team_prev","party","256.partyleftbt","Previous team")
	receiver("pet_next","party","petinfo.rightbt","Next team"); receiver("pet_prev","party","petinfo.leftbt","Previous team")
	receiver("pets","party","petinfo.petbt","Pets")


func detail() -> void:
	if inspected<1 or model.state.copies[inspected-1]<0: return
	var row := model.unit(inspected); var states := {"char":inspected,"bgx":int(row.element),"elementx":int(row.element),"awa":model.band(model.level(inspected))+1,"skillopen":2 if explained else 1}
	var active := model.skill(inspected,true); var passive := model.skill(inspected,false)
	var fields := {"skillopen.sktitlex":active.title,"skillopen.skdescx":active.description,"skillopen.patitlex":passive.title,"skillopen.padescx":passive.description,"awa.2":Text.text("Awakening")}; var styles := {}
	model.progress_fields(inspected,fields,styles); model.icons("skillx.",inspected,states,fields); model.icons("skillopen.",inspected,states,fields)
	plane.layer("detail",1,states,fields,styles)
	receiver("open_enhance","detail","enhancebt","Enhance"); receiver("explain","detail","skillopen.skillbt","Skill details")


func grid() -> void:
	var ids := grid_ids(); var team := model.team()
	var states := {"unitnav.selectx":page,"selectx":pick if pick in range(1,13) else 13}; var fields := {}
	var styles := {"unitnav.removebt":{"visible":slot>=2},"selectx":{"visible":pick in range(1,13)}}
	for i in 12:
		var index := team.find(ids[i]) if ids[i]>0 else -1; var key := "partyshowx%d"%(i+1); styles[key] = {"visible":index>=0}; fields[key+".numx"] = str(index+1)
	split_cards(ids,"cunit",states); plane.layer("grid",1,states,fields,styles,true); show_cards("grid",ids,"cunit")
	for i in 12:
		if ids[i]>0 and model.state.copies[ids[i]-1]>=0: receiver("unit%d"%(i+1),"grid","unitbt%d"%(i+1),model.unit(ids[i]).label)
	if pick in range(1,13): receiver("equip","grid","selectx.addbt","Equip unit")
	receiver("prev","grid","leftbt","Previous page"); receiver("next","grid","rightbt","Next page")
	for i in 8: receiver("family%d"%(i+1),"grid","unitnav.pagebt%d"%(i+1),Text.text("Page %d")%(1+3*i))
	if slot>=2: receiver("remove","grid","unitnav.removebt","Remove")
	receiver("back","grid","backbt","Back")


func pets() -> void:
	var team := model.team(true); var id := int(team[pet_slot-1]) if pet_slot>0 else 0
	var states := {"selectx":pet_slot if pet_slot else 11,"selectpetx":id if id>(page-1)*20 and id<=page*20 else 151,"rareselect":2 if page>=7 else 1}
	var fields := {"pagex":"%d/8"%page,"partyx":Text.text("Pet team %d")%int(model.state.pet_party),"aaa":Text.text("Pet bonuses")}; var styles := {"removebt":{"visible":pet_slot>0}}
	Readout.bonus_fields(fields,"",model.pet_totals())
	if id<=0:
		for key in ["petx","bonusx","lvlx","beats2"]: styles[key] = {"visible":false}
	if id>0:
		states.petx = id; states.bonusx = Readout.channel(id)+1
		fields["bonusx.bonusx"] = model.pet_bonus_text(id); fields.lvlx = Text.text("Lv.%d")%int(model.state.stock[id-1])
		# A style on petx would match first and override this child's visibility.
		styles["petx.chatpos"] = {"visible":false}
	for i in 10: model.pet_card("petpartyx%d"%(i+1),team[i],states,fields)
	for i in 20:
		var n := (page-1)*20+i+1; var key := "petx%d"%(i+1)
		if n>model.state.stock.size(): styles[key] = {"visible":false}; states[key] = 2
		else: model.pet_card(key,n,states,fields)
	plane.layer("pets",1,states,fields,styles)
	if pet_slot==0: plane.layer("pet_notice",2)
	for i in 10: receiver("pslot%d"%(i+1),"pets","petpartyx%d.petbt"%(i+1),Text.text("Pet slot %d")%(i+1))
	for i in mini(20,model.state.stock.size()-(page-1)*20):
		var n := (page-1)*20+i+1
		if pet_slot and model.state.stock[n-1]>0: receiver("animal%d"%(i+1),"pets","petx%d.petbt"%(i+1),Text.text("Pet %d")%n)
	receiver("prev","pets","leftbt","Previous page"); receiver("next","pets","rightbt","Next page")
	receiver("common","pets","commonbt","Common"); receiver("legendary","pets","legendarybt","Legendary")
	receiver("pet_next","pets","petpartyrightbt","Next team"); receiver("pet_prev","pets","petpartyleftbt","Previous team")
	if pet_slot>=2: receiver("remove_pet","pets","removebt","Remove")
	receiver("back","pets","backbt","Back")


func quantity() -> int: return int(reserved[0]+reserved[1]+reserved[2])


func enhance() -> void:
	var rules := bundle.units_data; var lv := model.level(inspected); var step := model.band(lv); var awakening: Dictionary = rules.awaken[step]
	var cap := lv==int(awakening.level); var terminal := awakening.next_xp==null; var can_awaken := cap and not terminal
	var selected := model.skill(inspected,skill_kind=="active"); var rank := int(selected.rank); var price: Dictionary = rules.skills[skill_kind][rank-1]
	var cost := quantity()*int(rules.enhance.gold_each); var lb := int(model.state.copies[inspected-1]); var gain := 0; var max_rank: bool = rank==rules.skills[skill_kind].size()
	var states := {"char":inspected,"elementx":int(model.unit(inspected).element),"awastars":step+1,"enhancelock":3 if cap and terminal else (2 if cap else 1),
		"awakenlock":3 if terminal and cap else (1 if can_awaken else 2),"awakenbt":1 if model.affordable(awakening,6) else 2,
		"enhancebt":2 if quantity()==0 else (3 if cost>model.account.gold else 1),"skilllock":2 if max_rank else 1}
	var fields := {"goldx":Readout.number(model.account.gold),"goldreqx":Readout.number(cost),"enhtotalx":"%d/%d"%[quantity(),int(rules.enhance.max_items)],
		"sknamex":selected.title,"skinfo1.namex":selected.title+" · "+Text.text("Lv.%d")%rank,"skinfo1.descx":selected.description,
		"skilllevelx":Text.text("Maximum rank") if max_rank else (Text.text("Lv.%d")%rank+" → "+Text.text("Lv.%d")%(rank+1)),
		"maxlevelx":Text.text("Maximum level") if terminal else Text.text("Max level: %d → %d")%[int(awakening.level),int(rules.awaken[step+1].level)],
		"skigold":Readout.number(price.gold),"awagold":Readout.number(awakening.gold),"lbx":"LB.%d/20"%lb,"lbstatsx":Text.text("+%d%% stats")%(5*lb)}
	fields.lbxx = fields.lbx; fields.lbstatsxx = fields.lbstatsx
	var styles := {"resetbt":{"visible":quantity()>0},"skillbt":{"visible":not max_rank}}
	model.progress_fields(inspected,fields,styles); model.icons("",inspected,states,fields)
	for i in 3:
		var suffix := str(i+1); var available := int(model.materials[i])-int(reserved[i]); gain += int(reserved[i])*int(rules.enhance.xp[i])
		fields["have"+suffix] = "×"+Readout.number(available); fields["have"+suffix+"x"] = fields["have"+suffix]; fields["enhuse"+suffix+"x"] = "×%d"%int(reserved[i])
		for family in [0,1]:
			var req: int = int((price if family==0 else awakening).materials[i]); var stock := int(model.materials[3+3*family+i])
			fields[("ski" if family==0 else "awa")+suffix] = "%s/%s"%[Readout.number(stock),Readout.number(req)]; states["req%d"%(1+family*4+i)] = 1 if stock>=req else 2
	fields.xpgainx = Text.text("XP gain: %s")%Readout.number(gain); states.req4 = 1 if model.account.gold>=price.gold else 2; states.req8 = 1 if model.account.gold>=awakening.gold else 2
	for i in 3:
		var key := "whitex%d"%(i+1); var message: String = ["Enhanced","Awakened","Skill improved"][i]
		states[key] = feedback_frame if feedback==message and feedback_frame else 2
		if feedback==message and feedback_frame: fields[key+".whitex.textx"] = Text.text(message)
	states.levelupx = feedback_frame if level_gained and feedback_frame else 2
	plane.layer("enhance",2,states,fields,styles)
	if not cap:
		for i in 3: receiver("material%d"%(i+1),"enhance","enhbt%d"%(i+1),Text.text("Material %d")%(i+1))
		if quantity()>0: receiver("reset","enhance","resetbt","Reset")
		receiver("enhance","enhance","enhancebt","Enhance")
	if can_awaken: receiver("awaken","enhance","awakenbt","Awaken")
	receiver("active","enhance","skillbt1","Active"); receiver("passive","enhance","skillbt2","Passive")
	if not max_rank: receiver("upgrade","enhance","skillbt","Upgrade skill")
	receiver("illustration","enhance","viewbt","Illustration"); receiver("close","enhance","closebt","Close")


func secret_available() -> bool: return inspected==147 and int(model.account.level)>=100


func illustration() -> void:
	var closable := secret_frame<184
	plane.layer("illustration",2,{"char":inspected,"secretx":maxi(1,secret_frame)},
		{"namex":model.unit(inspected).label,"artistnamex":Text.text("Full illustration unavailable offline") if offline_notice else ""}, {"closebt":{"visible":closable}})
	if closable:
		receiver("close_art","illustration","closebt","Close"); receiver("full","illustration","fullbt","Full illustration unavailable offline")
	if secret_frame==291 and secret_available():
		receiver("run","illustration","secretx.runbt","Return"); receiver("fight","illustration","secretx.fightbt","Enter encounter")


func write(action: Dictionary) -> bool:
	var reply := economy.units_apply(bundle,action)
	if not reply.ok: unavailable(PlayerMessage.problem(str(reply.get("error","Units")),"Could not save changes.")); return false
	model.refresh(economy)
	var message := model.load_members([inspected]); if not message.is_empty(): unavailable(PlayerMessage.problem(message,"Units is unavailable.")); return false
	return true


func act(key: String) -> void:
	if busy or not is_inside_tree() or get_tree().has_meta(Nav.TRANSITION): return
	var button: Button = plane.hits.get(key)
	if button==null or not button.is_visible_in_tree(): return
	if Nav.TABS.has(key) or key == "fight":
		if key!="fight" or (secret_frame==291 and secret_available()): leave(key)
		return
	busy = true
	if modal=="enhance": modal_action(key)
	elif modal=="illustration":
		if key=="close_art": audio.effect("ui_close"); modal="enhance"; secret_frame=0; set_process(false)
		elif key=="run": secret_frame=293; elapsed=0; set_process(true)
		elif key=="full":
			# The local bundle has no full-image URL or credits catalog. Never invent either.
			offline_notice=true
	else: plane_action(key)
	busy=false; paint()


func plane_action(key: String) -> void:
	if not key.begins_with("unit") and not key.begins_with("animal"): audio.effect("ui_click")
	if key.begins_with("slot"):
		slot=key.substr(4).to_int(); marked=true; inspected=model.team()[slot-1]
	elif key=="switch":
		scene_frame=26; page=clampi(ceili(inspected/12.0),1,unit_pages()); pick=inspected-12*(page-1); explained=false
	elif key=="back": enter_party()
	elif key=="pets": scene_frame=29; page=1; pet_slot=0
	elif key in ["next","prev"]: page=1+posmod(page-1+(1 if key=="next" else -1),8 if scene_frame==29 else unit_pages()); pick=0
	elif key.begins_with("family"): page=1+3*(key.substr(6).to_int()-1); pick=0
	elif key.begins_with("unit"): pick=key.substr(4).to_int(); inspected=(page-1)*12+pick
	elif key=="explain": explained=not explained
	elif key=="open_enhance": modal="enhance"; reserved=[0,0,0]; skill_kind="active"; feedback_frame=0; level_gained=false
	elif key in ["team_next","team_prev","pet_next","pet_prev"]:
		var pet := key.begins_with("pet"); var k := "pet_party" if pet else "party"; var count: int = model.state.pet_parties.size() if pet else model.state.parties.size()
		if not write({"kind":k,"team":1+posmod(int(model.state[k])-1+(1 if key.ends_with("next") else -1),count)}): return
		if pet: pet_slot=0
		else: slot=1; marked=false; inspected=model.team()[0]
	elif key in ["equip","remove"]:
		var id := inspected if key=="equip" else 0
		if key=="equip" and id in [model.team()[0],model.team()[slot-1]]: return
		if key=="remove" and model.team()[slot-1]==0: enter_party(); return
		if write({"kind":"equip","slot":slot,"id":id}): enter_party()
	elif key in ["common","legendary"]: page=1 if key=="common" else 7
	elif key.begins_with("pslot"): pet_slot=key.substr(5).to_int()
	elif key=="remove_pet" or key.begins_with("animal"):
		var id := 0 if key=="remove_pet" else (page-1)*20+key.substr(6).to_int()
		if id==model.team(true)[pet_slot-1] or (id>0 and id==model.team(true)[0]): return
		write({"kind":"equip_pet","slot":pet_slot,"id":id})


func modal_action(key: String) -> void:
	var rules := bundle.units_data; var lv := model.level(inspected)
	if key.begins_with("material"):
		var i := key.substr(8).to_int()-1
		if reserved[i]<model.materials[i]:
			audio.effect("ui_click")
			if quantity()<int(rules.enhance.max_items): reserved[i]+=1
	elif key=="reset": audio.effect("ui_click"); reserved=[0,0,0]
	elif key in ["active","passive"]: audio.effect("ui_click"); skill_kind=key
	elif key=="close": audio.effect("ui_close"); modal=""; reserved=[0,0,0]; feedback_frame=0; level_gained=false; set_process(false)
	elif key=="illustration":
		audio.effect("ui_click"); modal="illustration"; offline_notice=false; secret_frame=2 if secret_available() else 0; elapsed=0; feedback_frame=0; set_process(secret_frame>0)
	elif key in ["enhance","awaken","upgrade"]:
		var kind := skill_kind if key=="upgrade" else key; var request := {"kind":kind,"id":inspected}
		if key=="enhance":
			audio.effect("ui_click")
			if quantity()==0 or model.account.gold<quantity()*int(rules.enhance.gold_each): return
			request.items=reserved.duplicate()
		elif key=="awaken":
			if not model.affordable(rules.awaken[model.band(lv)],6): return
		elif not model.affordable(rules.skills[skill_kind][model.state[skill_kind][inspected-1]-1],3): return
		if not write(request): return
		level_gained=key=="enhance" and model.level(inspected)>lv
		if key!="enhance" or level_gained: audio.effect("enhance")
		if key=="enhance": reserved=[0,0,0]
		feedback={"enhance":"Enhanced","awaken":"Awakened","upgrade":"Skill improved"}[key]; feedback_frame=3; elapsed=0; set_process(true)


func _process(delta: float) -> void:
	elapsed+=delta; var ticks := mini(4,floori(elapsed/STEP))
	if ticks<1: return
	elapsed=fmod(elapsed,STEP)
	if modal=="illustration":
		secret_frame=mini(291,secret_frame+ticks) if secret_frame<291 else mini(425,secret_frame+ticks)
		if secret_frame==425: secret_frame=0
		if secret_frame in [0,291]: set_process(false)
	elif feedback_frame:
		feedback_frame+=ticks
		if feedback_frame>30: feedback_frame=0; level_gained=false; set_process(false)
	# Only the animated surface changes; do not rebuild the underlying stage or its targets.
	for b: Button in plane.hits.values(): b.hide()
	if modal=="illustration": illustration()
	elif modal=="enhance": enhance()


func leave(key: String) -> void:
	if key == "fight": Nav.open_destination(get_tree(),Nav.GAMES.Battle[0],true,bundle,true)
	else: audio.effect("ui_click"); Nav.open_tab(self,key)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"): return
	get_viewport().set_input_as_handled()
	if modal=="illustration": act("close_art")
	elif modal=="enhance": act("close")
	elif scene_frame in [26,29]: act("back")
	else: leave("home")


func _exit_tree() -> void:
	if not passing_audio and is_instance_valid(audio): audio.clear(); get_node("/root/ViewerFonts").clear()
