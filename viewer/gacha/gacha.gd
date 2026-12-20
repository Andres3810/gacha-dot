extends Control

const CapsulePlane = preload("res://gacha/gacha_plane.gd")
const Bundle = CapsulePlane.Bundle
const Navigation = preload("res://hub/navigation.gd")
const Economy = preload("res://common/profile_economy.gd")
const HomePlane = preload("res://home/home_plane.gd")
const STEP := 1.0/24.0
var bundle := Bundle.new()
var economy: Economy
var session: RefCounted
var phase := "unavailable"
var page := 1
var group := 1
var preview := 0
var preview_frame := 1
var notice_frame := 0
var rates := false
var receipt := {}
var pulls := 0
var cinematic := 2
var unit_frame := 0
var revealed := 0
var waiting := 0
var fast := false
var clock := 0.0
var companion := 0
var grid_ready := false
var busy := false
var passing_audio := false
var selector_identity := {}
@onready var plane: CapsulePlane = $Plane
@onready var audio = get_node("/root/ViewerAudio")


const SafeArea = preload("res://common/safe_area.gd")


func _ready() -> void:
	SafeArea.mount(self)
	plane.action.connect(act)
	Navigation.load_native_if_present()
	economy = Economy.for_tree(get_tree()); plane.skin.bind(bundle)
	if not Navigation.can_use(&"GachaSession"): unavailable(tr("Gacha is unavailable.")); return
	if bundle.gacha_data.is_empty() or bundle.gacha_tree("results").is_empty(): unavailable(tr("Select game data that includes Gacha.")); return
	session = ClassDB.instantiate(&"GachaSession")
	var entropy := RandomNumberGenerator.new(); entropy.randomize()
	var config: Dictionary = session.call(&"configure",bundle.gacha_data,entropy.randi())
	if not config.ok: unavailable(plane.PlayerMessage.problem(str(config.error),"Gacha is unavailable.")); return
	if not economy.issue.is_empty(): unavailable(plane.PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.")); return
	if has_meta(Navigation.RETURN_HOME):
		var editor: RefCounted = get_meta(Navigation.RETURN_HOME).session
		if editor != null: selector_identity = editor.call(&"get_slot_summary",editor.call(&"get_active_slot"))
	audio.bind(bundle.audio); get_node("/root/ViewerFonts").bind(bundle.fonts)
	audio.play_context("home","title")
	selector()


func unavailable(message: String) -> void:
	phase = "unavailable"; plane.reset(); set_process(false)
	if not bundle.gacha_tree("heading").is_empty() and not bundle.ui_tree("navigation").is_empty() and bundle.texts != null:
		plane.layer("backdrop"); plane.layer("navigation",1,{"selectx":4},Navigation.tab_fields())
		plane.transaction_error(message); navigation_hits()
	else:
		plane.problem(message); plane.button("home",Rect2(20,427,146,56),tr("Back to Home"),true)


func banner() -> Dictionary:
	return bundle.gacha_data.banners[page-1]


func currency() -> int:
	return 2 if page == 7 else (3 if page == 8 else 1)


func unit(id: int) -> Dictionary:
	var rows: Array = bundle.combat_data.get("units",[])
	if id > 0 and id <= rows.size(): return rows[id-1]
	return {"label":tr("Unit %d")%id,"element":clampi(1+floori((id-1)/36.0),1,7)}


func selector() -> void:
	phase = "selector"; rates = false; notice_frame = 0; clock = 0.0
	plane.reset(); plane.grid.clear(); grid_ready = false; receipt = {}; revealed = 0
	for role in ["invocation","unit_reveal","result_actions","result_heading","speed","skip"]: plane.dispose(role)
	plane.layer("backdrop"); plane.layer("options_header_plate"); plane.layer("heading",1,{}, {"textx":tr("Capsule draws")})
	plane.layer("navigation",1,{"selectx":4},Navigation.tab_fields()); top_bar(); paint_selector()


func top_bar() -> void:
	var fields := {}; var account := economy.progress()
	for key: String in ["gems","gold","level","name"]:
		var value := str(selector_identity.get("displayName","")).get_slice("\n",0) if key == "name" else tr("Lv.%d") % int(account.level)
		if key in ["gems","gold"]: value = HomePlane.grouped(account[key])
		fields[key+"x"] = value; fields[key+"xx"] = value
	fields.xpx = tr("XP: %s") % HomePlane.grouped(account.xp_remaining)
	plane.layer("top_bar",1,{"avatars":selector_identity.get("avatarId",1),"titlex":selector_identity.get("titleId",1)},fields,{"xpbar":{"scale_x":account.xp_ratio}})


func paint_selector() -> void:
	plane.layer("banner",1,{"gachabanner":page,"gachabts":currency()},{"gachabts.ticketsx":"×"+HomePlane.grouped(economy.data.tickets)})
	plane.layer("pages",group,{}, {"pagex":"%d/5"%group},{4:{"visible":false},5:{"visible":false}} if group == 5 else {})
	plane.hosts.preview.visible = page != 8; plane.hosts.materials.visible = page == 8
	if page == 8:
		var fields := {}; var keys := ["enh","ski","awa"]
		for i in 9: fields[keys[floori(i/3.0)]+str(1+i%3)] = "×"+HomePlane.grouped(economy.data.materials[i])
		plane.layer("materials",2,{},fields)
	else: paint_preview()
	selector_hits()


func paint_preview() -> void:
	var ids: Array = banner().preview
	if ids.is_empty(): plane.hosts.preview.hide(); return
	var id := int(ids[preview%ids.size()]); var info := unit(id); var e := int(info.element)
	var states := {"char":id,"bgx":e,"infox.elex":e,"infox.skillx":e,"beats2.beats":1+preview_frame%32}
	if info.has("active"): states["infox.skillx.skillx"] = info.active
	if info.has("passive"): states["infox.passivex.skillx"] = info.passive
	plane.layer("preview",preview_frame,states,{"infox.namex":str(info.label),"infox.skillx.sklevelx":"1","infox.passivex.sklevelx":"1","infox.skillx.mpx":""})


func selector_hits() -> void:
	plane.clear_hits()
	if rates:
		plane.hit("close_rates","rates","closebt",tr("Close"))
		ensure_exit("close_rates", "Close")
		return
	if notice_frame: return
	navigation_hits()
	plane.hit("info","banner","gachainfobt",tr("Draw rates"))
	plane.hit("next","pages","moregachabt",tr("Next group")); plane.hit("prev","pages","moregachabt2",tr("Previous group"))
	for i in mini(4,18-(group-1)*4): plane.hit("page%d"%(i+1),"pages","gachapagebt%d"%(i+1),tr("Banner %d")%((group-1)*4+i+1))
	for i in banner().offers.size():
		var n := int(banner().offers[i].pulls); plane.hit("draw%d"%n,"banner","gachabts.gachabt%d"%(i+1),tr("Draw ×%d")%n)
	if page != 8: plane.hit("preview","preview","changebt",tr("Next preview"))


func navigation_hits() -> void:
	if plane.tree("navigation").is_empty(): plane.button("home",Rect2(4,440,120,55),tr("Back to Home"),true); return
	for key: String in Navigation.TABS:
		if key != "gacha" and Navigation.tab_available(bundle,key): plane.hit(key,"navigation",key+"bt",tr(Navigation.TABS[key]))
	ensure_exit("home", "Back to Home")


func ensure_exit(key: String, caption: String) -> void:
	if SafeArea.IOS.enabled and (not plane.hits.has(key) or not plane.hits[key].visible):
		plane.button(key, Rect2(16, 436, 210, 48), tr(caption), true)


func act(key: String) -> void:
	if busy or not is_inside_tree(): return
	if Navigation.TABS.has(key):
		var b: Button = plane.hits.get(key)
		if phase in ["selector","unavailable"] and not rates and not notice_frame and b != null and b.is_visible_in_tree():
			audio.effect("ui_click"); Navigation.open_tab(self,key)
		return
	if phase == "selector":
		if notice_frame: return
		if rates:
			if key == "close_rates": audio.effect("ui_click"); rates = false; plane.hosts.rates.hide(); selector_hits()
			return
		if key.begins_with("draw"): purchase(key.trim_prefix("draw").to_int()); return
		audio.effect("ui_click")
		if key == "info":
			rates = true
			# Reuse the one physical featured panel for the shared family; there are no frames 11–19.
			plane.layer("rates",mini(page+1,10)); selector_hits()
		elif key == "preview": next_preview()
		elif key in ["prev","next"]: group = posmod(group-1+(1 if key == "next" else -1),5)+1; paint_selector()
		elif key.begins_with("page"):
			var selected := (group-1)*4+key.trim_prefix("page").to_int()
			if selected >= 1 and selected <= 18: page = selected; preview = 0; preview_frame = 2; paint_selector()
	elif key == "start" and phase == "disc": phase = "animation"; cinematic = 3; show_invocation()
	elif key == "disc_skip" and phase == "animation" and cinematic in range(11,149): cinematic = 149; show_invocation()
	elif key == "skip" and phase in ["animation","grid","unit"]: finish_results()
	elif key == "speed" and phase == "grid" and not fast: fast = true; grid_hits()
	elif key == "dismiss_unit" and phase == "unit" and unit_frame < 61: unit_frame = 61; show_unit()
	elif key == "again" and phase == "results": purchase(pulls)
	elif key == "back" and phase == "results": audio.effect("ui_click"); audio.play_music("title"); selector()


func next_preview() -> void:
	if banner().preview.is_empty(): return
	preview = (preview+1)%banner().preview.size(); preview_frame = 2; paint_preview()


func purchase(n: int) -> void:
	if busy or phase not in ["selector","results"] or rates or notice_frame: return
	if phase == "results" and n != pulls: return
	if not banner().offers.any(func(o): return int(o.pulls) == n): return
	busy = true; audio.effect("ui_click")
	var reply := economy.gacha_purchase(session,page,n)
	busy = false
	if not reply.ok:
		if reply.get("code") == "insufficient":
			if phase == "selector": notice_frame = 2; paint_notice(); selector_hits()
		else: plane.transaction_error(plane.PlayerMessage.problem(str(reply.error),"Could not complete this draw."))
		return
	var retry := phase == "results"
	receipt = reply; pulls = n; plane.reset(); plane.grid.clear(); grid_ready = false; clock = 0.0; revealed = 0; fast = false; unit_frame = 0; cinematic = 2
	companion = 0
	for item: Dictionary in receipt.items:
		if item.kind == "unit": companion = maxi(companion,2 if int(unit(item.id).element) >= 6 else 1)
	if retry: phase = "retry"; plane.plate("retry_plate")
	else: audio.play_music("gacha_pull"); enter_disc()


func paint_notice() -> void:
	plane.layer("insufficient",notice_frame,{"notenoughx":currency()})


func enter_disc() -> void:
	phase = "disc"; plane.reset(); plane.plate("pull_plate"); show_invocation()


func show_invocation() -> void:
	var states := {"disc":3 if cinematic>=84 and companion==2 else (2 if cinematic>=31 and companion>0 else 1),
		"tapx":1 if phase == "disc" else mini(36,28+cinematic-3),"beats2.beats":1+cinematic%32}
	var styles := {}
	if companion == 0 or cinematic < 32: styles.fairy = {"visible":false}
	if companion == 0 or cinematic < 37 or cinematic >= 96: styles.chatfairy = {"visible":false}
	if companion < 2 or cinematic < 68: styles.usa = {"visible":false}
	if companion < 2 or cinematic < 72 or cinematic >= 96: styles.chatusa = {"visible":false}
	plane.layer("invocation",cinematic,states,{},styles); plane.clear_hits()
	if phase == "disc":
		plane.hit("start","invocation","startbt",tr("Open capsule"))
		ensure_exit("start", "Open capsule")
		return
	if cinematic >= 11 and cinematic < 149: plane.hit("disc_skip","invocation","startbt2",tr("Skip animation"))
	global_skip()


func global_skip() -> void:
	plane.layer("skip"); plane.hit("skip","skip","3",tr("Show all rewards"))
	ensure_exit("skip", "Show all rewards")


func build_grid() -> bool:
	if grid_ready: return true
	var elements := []
	for item: Dictionary in receipt.items: elements.append(int(unit(item.id).element) if item.kind == "unit" else 0)
	var error := plane.grid.build(plane.skin,receipt.items,elements)
	if not error.is_empty(): unavailable(plane.PlayerMessage.problem(error,"Some artwork is unavailable.")); return false
	grid_ready = true; return true


func grid_heading() -> void:
	plane.hosts.results.show(); plane.layer("result_heading",1,{}, {"pullstitle":tr("Capsule draw ×%d")%pulls})


func begin_grid() -> void:
	if not build_grid(): return
	phase = "grid"; waiting = 16; plane.hosts.invocation.hide(); grid_heading(); grid_hits()


func grid_hits() -> void:
	plane.clear_hits(); plane.hosts.speed.visible = not fast
	if not fast: plane.layer("speed",2); plane.hit("speed","speed","speedbt",tr("Reveal faster"))
	global_skip()


func show_unit() -> void:
	var item: Dictionary = receipt.items[revealed-1]; var info := unit(item.id); var e := int(info.element)
	var live: int = economy.data.combat_units.get(str(item.id),economy.data.exchange_units.get(str(item.id),item.after))
	plane.layer("unit_reveal",unit_frame,{"char":item.id,"lbx.elex":e,"bga":e,"bgx2":e,"bgx":e,"glowx":e},
		{"namex.namex":info.label,"lbx.lbx":tr("New") if live == 0 else "LB.%d"%live})
	plane.hosts.results.visible = unit_frame == 2; plane.hosts.result_heading.visible = unit_frame == 2
	plane.hosts.speed.hide(); plane.clear_hits()
	if unit_frame < 61: plane.hit("dismiss_unit","unit_reveal","startbt2",tr("Continue"))
	global_skip()


func finish_results() -> void:
	if not build_grid(): return
	phase = "results"; revealed = pulls; plane.reset(); plane.plate("pull_plate"); grid_heading()
	for i in pulls: plane.grid.set_cover(i,9)
	var wallet := currency(); var batch := [1,10,40].find(pulls)+1
	var action_frame := batch+(3 if wallet == 2 else (5 if wallet == 3 else 0))
	var gold := int(receipt.gold); var balance := int(economy.data[["gems","tickets","gold"][wallet-1]])
	plane.layer("result_actions",12,{"gemsx":wallet,"pullx":action_frame},{"gemsx.gemsx":"×"+HomePlane.grouped(balance),"bonusgoldx.goldx":"+"+HomePlane.grouped(gold)},{"bonusgoldx":{"visible":gold>0}})
	plane.hit("back","result_actions","exitbt",tr("Back to banners")); plane.hit("again","result_actions","pullagainbt",tr("Draw again"))
	ensure_exit("back", "Back to banners")


func tick() -> void:
	match phase:
		"selector":
			if notice_frame:
				notice_frame += 1
				if notice_frame >= 36: notice_frame = 0; plane.hosts.insufficient.hide(); selector_hits()
				else: paint_notice()
			if not rates and page != 8:
				if preview_frame >= 84: next_preview()
				else: preview_frame += 1; paint_preview()
		"retry": enter_disc()
		"animation":
			cinematic += 1
			if cinematic == 47 and companion == 0: cinematic = 96
			if cinematic in [141,162]: begin_grid()
			else: show_invocation()
		"grid":
			plane.grid.advance(); waiting -= 1
			if waiting > 0: return
			if revealed == pulls: finish_results(); return
			plane.grid.set_cover(revealed,2); revealed += 1; waiting = 1 if fast else 3
			if receipt.items[revealed-1].kind == "unit": phase = "unit"; unit_frame = 2; show_unit()
		"unit":
			plane.grid.advance(); unit_frame += 1
			if unit_frame >= 72: phase = "grid"; plane.hosts.unit_reveal.hide(); grid_heading(); grid_hits()
			else: show_unit()


func _process(delta: float) -> void:
	if phase not in ["selector","animation","retry","unit","grid"]: clock = 0; return
	clock += delta
	for i in mini(3,floori(clock/STEP)):
		clock -= STEP; tick()


func leave() -> void:
	act("home")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and phase == "selector" and not rates and not notice_frame:
		refresh_navigation_text.call_deferred()


func refresh_navigation_text() -> void:
	if is_inside_tree() and phase == "selector" and not rates and not notice_frame:
		plane.layer("navigation",1,{"selectx":4},Navigation.tab_fields()); navigation_hits()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"): return
	get_viewport().set_input_as_handled()
	if rates: act("close_rates")
	elif phase == "results": act("back")
	elif not notice_frame and phase in ["selector","unavailable"]: leave()


func _exit_tree() -> void:
	if not passing_audio:
		audio.clear(); get_node("/root/ViewerFonts").clear()
