extends Control

signal closed
signal tab_selected(key: String)

const Clips = preload("res://common/ui_clips.gd")
const Bundle = Clips.Bundle
const Profile = preload("res://common/profile_economy.gd")
const Numbers = preload("res://common/number_format.gd")
const ThemeColors = Clips.GachaTheme
const PLANE := Vector2(900,500)
const CENTERS := [Vector2(133.35,164.65), Vector2(348.55,164.65), Vector2(560.25,164.55), Vector2(137.95,343.65)]
const IDS := {"Lemo & Yuni Dance!":0, "Mascot Whack!":1, "Usagi vs. Neko":2, "Memory Match":3}
const STORE_ORIGIN := Vector2(1099.65,292.55)

var skin := Clips.new()
var profile: Profile
var hosts := {}
var items: Array[Control] = []
var offers: Array[Button] = []
var records: Array[Label] = []
var notice: Label
var balance: Label
var heading: Label
var shop_balance: Label
var page_label: Label
var shop_button: Button
var menu_back: Button
const BottomBar = preload("res://hub/bottom_bar.gd")
var navigation: BottomBar
var page := 0
var built := false
var shop_fallback: Control
var shop_actions := {}
var shop_fields := {}
var registered_shop := false


func _ready() -> void:
	var backdrop := preload("res://common/game_backdrop.tscn").instantiate()
	add_child(backdrop); move_child(backdrop, 0)
	resized.connect(fit)


func place(parent: Control, node: Control, box: Rect2) -> void:
	parent.add_child(node)
	node.position = box.position
	node.size = box.size


func label(parent: Control, box: Rect2, role := "CounterLabel", points := 18) -> Label:
	var node := Label.new()
	node.theme_type_variation = role
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size",points)
	Clips.caption(node,true)
	place(parent,node,box)
	return node


func action(parent: Control, box: Rect2, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.accessibility_name = title
	button.pressed.connect(callback)
	place(parent,button,box)
	return button


func art_host(parent: Control, at: Vector2) -> Control:
	var host := Control.new()
	host.mouse_filter = MOUSE_FILTER_IGNORE
	place(parent, host, Rect2(at,Vector2.ZERO))
	parent.move_child(host,0)
	return host


func build() -> void:
	built = true
	var menu: Control = $Plane/Menu
	var shop: Control = $Plane/Shop
	hosts.shop_bg = art_host(shop,STORE_ORIGIN)
	hosts.cards = art_host(menu,Vector2(449.3,251.05))
	hosts.backdrop = art_host(menu,Vector2(449.05,298.95))
	hosts.bits = art_host(menu,Vector2(756.2,407.65))
	hosts.heading = art_host(menu,Vector2(711.1,34.6))
	menu.move_child(hosts.backdrop,0)
	menu.move_child(hosts.cards,1)
	for button: Button in %Games.get_children():
		var id: int = IDS[button.text]
		button.position = CENTERS[id] - Vector2(99,81)
		button.size = Vector2(198,162)
		button.accessibility_name = button.text
	heading = label(menu,Rect2(550,10,322,49),"TitleLabel",32)
	heading.text = "Mini Games"
	balance = label(menu,Rect2(28,12,356,47),"CounterLabel",23)
	var ledger := Panel.new()
	place(menu,ledger,Rect2(242,258,426,170))
	ledger.mouse_filter = MOUSE_FILTER_IGNORE
	for i in 4:
		var name_label := label(ledger,Rect2(4,5+40*i,177,36),"BodyLabel",17)
		name_label.text = IDS.keys()[i]
		records.append(label(ledger,Rect2(184,5+40*i,237,36)))
	shop_button = action(menu,Rect2(682,80,188,345),"Exchange Shop",open_shop)
	notice = label(menu,Rect2(225,403,445,28),"BodyLabel",17)
	navigation = BottomBar.new()
	menu.add_child(navigation); navigation.selected.connect(tab_selected.emit)
	hosts.navigation = navigation.artwork; menu_back = navigation.buttons.home
	shop_fallback = Control.new(); shop_fallback.mouse_filter = MOUSE_FILTER_IGNORE; shop.add_child(shop_fallback)
	label(shop_fallback,Rect2(230,10,440,50),"TitleLabel",32).text = "Exchange Shop"
	shop_actions.closebt = action(shop,Rect2(730,15,148,39),"Close",close_shop)
	shop_balance = label(shop_fallback,Rect2(12,425,243,49))
	page_label = label(shop_fallback,Rect2(656,425,221,49))
	shop_actions.leftbt = action(shop,Rect2(264,425,165,48),"Previous page",turn_page.bind(-1))
	shop_actions.rightbt = action(shop,Rect2(459,425,165,48),"Next page",turn_page.bind(1))
	for i in 8:
		var host := art_host(shop,Vector2.ZERO)
		items.append(host)
		var button := action(shop,Rect2(),"",buy.bind(i))
		offers.append(button)
	hosts.reserves = art_host(shop,Vector2.ZERO)
	shop.move_child(hosts.reserves,offers[0].get_index()-1)
	shop.move_child(hosts.shop_bg,0)
	fit()


func fit() -> void:
	var zoom := minf(size.x/PLANE.x,size.y/PLANE.y)
	$Plane.scale = Vector2.ONE * zoom
	$Plane.position = (size-PLANE*zoom)/2


func open(bundle: Bundle, economy: Profile) -> void:
	if not built: build()
	skin.bind(bundle)
	profile = economy
	notice.text = "" if profile.issue.is_empty() else preload("res://common/player_message.gd").problem(profile.issue,"Account progress and records are unavailable.")
	$Plane/Shop.hide()
	$Plane/Menu.show()
	show()
	refresh_menu()
	%Games.get_child(0).grab_focus()


func refresh_menu() -> void:
	var illustrated := false
	if skin.bundle.modules.has("arcade_menu"):
		skin.screen_layer(hosts.backdrop,"backdrop",1,[],{},"arcade_menu")
		illustrated = skin.screen_layer(hosts.cards,"cards",1,[],{},"arcade_menu")
		if skin.bundle.texts != null:
			var bits := Numbers.grouped(profile.data.bits)
			skin.screen_layer(hosts.bits,"bits",1,[],{"bitsx":bits,"bitsxx":bits},"arcade_menu")
			heading.visible = not skin.screen_layer(hosts.heading,"heading",1,[],{"textx":tr("Mini Games")},"arcade_menu")
		if not skin.issues.is_empty(): notice.text = preload("res://common/player_message.gd").problem(", ".join(skin.issues.values()),"Some artwork is unavailable.")
	var registered := illustrated and skin.bundle.source_hash == Bundle.FontBank.SOURCE
	navigation.paint(skin,"minigames")
	balance.visible = not registered
	records[0].get_parent().visible = not registered
	for b: Button in [shop_button]+Array(%Games.get_children()):
		if registered: Clips.hitbox(b)
		else:
			for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: b.remove_theme_stylebox_override(state)
	for button: Button in %Games.get_children():
		button.flat = illustrated
		button.add_theme_color_override("font_color", Color.TRANSPARENT if illustrated and skin.bundle.texts != null else ThemeColors.TEXT)
		button.add_theme_color_override("font_hover_color", Color.TRANSPARENT if illustrated and skin.bundle.texts != null else ThemeColors.TEXT)
		button.add_theme_color_override("font_focus_color", Color.TRANSPARENT if illustrated and skin.bundle.texts != null else ThemeColors.TEXT)
	shop_button.flat = illustrated
	shop_button.text = "" if illustrated else "Exchange Shop"
	balance.text = wallet()
	for i in 4:
		var record: Dictionary = profile.data.records[Profile.GAMES[i]]
		records[i].text = tr("Easy %d  ·  Hard %d") % [record.easy,record.hard]


func wallet() -> String:
	return tr("Bits %s  ·  Gems %s") % [Numbers.grouped(profile.data.bits), Numbers.grouped(profile.data.gems)]


func open_shop() -> void:
	$Plane/Menu.hide()
	$Plane/Shop.show()
	page = 0
	var tree := skin.bundle.audited_tree("arcade_menu","exchange",Bundle.ARCADE_MENU)
	registered_shop = not tree.is_empty() and skin.bundle.texts != null
	shop_fallback.visible = not registered_shop
	for key: String in shop_actions:
		var b: Button = shop_actions[key]
		if not b.has_meta("fallback_rect"): b.set_meta("fallback_rect",b.get_rect())
		var rect: Rect2 = b.get_meta("fallback_rect")
		if registered_shop:
			var p := preload("res://customizer/panel_geometry.gd").named(tree,29786,2,key)
			rect = skin.bundle.hit_rect(tree,p,1,[],"arcade_menu"); rect.position += STORE_ORIGIN
			Clips.hitbox(b); b.text = ""
		else:
			for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: b.remove_theme_stylebox_override(state)
			b.flat = false; b.text = b.accessibility_name
		b.position = rect.position; b.size = rect.size
	if registered_shop and hosts.shop_bg.get_child_count() == 0: build_shop_ink(tree)
	refresh_shop()
	offers[0].grab_focus()


func turn_page(delta: int) -> void:
	page = posmod(page+delta,4)
	refresh_shop()


func build_shop_ink(tree: Dictionary) -> void:
	var index = skin.bundle.indices[skin.bundle.modules.arcade_menu.leaf_assets]
	for p: Dictionary in Bundle.placements(tree,29786,2):
		var id := int(p.symbolId); var xf := Bundle.placement_matrix(p)
		if id in [24590,28493]:
			var face: Dictionary = Bundle.placements(tree,id)[0]
			id = int(face.symbolId); xf *= Bundle.placement_matrix(face)
		if id in [28819,24587,29779,29781,24408]:
			var sprite := Sprite2D.new(); sprite.centered = false
			sprite.texture = skin.bundle.scene_leaf("arcade_menu",tree,id)
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sprite.transform = xf * index.leaf_transform(str(id)); hosts.shop_bg.add_child(sprite)
		elif id in [29760,29778,29780]:
			var leaf := Clips.DrawView.TextLeaf.new(); hosts.shop_bg.add_child(leaf)
			if id == 29760: leaf.configure(skin.bundle.texts.entries[id],p,skin.bundle.fonts,"exchange",true)
			else: shop_fields[str(p.instanceName)] = [leaf,p]


func shop_text(key: String, value: String) -> void:
	if not registered_shop: return
	var leaf: Clips.DrawView.TextLeaf = shop_fields[key][0]; var cmd: Dictionary = shop_fields[key][1].duplicate()
	if leaf.command.get("text_value") == value: return
	if leaf.layout != null: leaf.layout.free()
	cmd.text_value = value
	leaf.configure(skin.bundle.texts.entries[int(cmd.symbolId)],cmd,skin.bundle.fonts,"exchange",true)


func draw_reserves(placements: Array) -> void:
	var reserves: Control = hosts.reserves
	reserves.hide()
	for p: Dictionary in placements:
		if p.symbolId == 29785:
			reserves.position = STORE_ORIGIN + Bundle.placement_matrix(p).origin
			reserves.visible = skin.screen_layer(reserves,"exchange",page+1,[],{},"arcade_menu",29785)
			break


func refresh_shop() -> void:
	shop_balance.text = wallet()
	page_label.text = (tr("Page %d") % (page+1)) + "/4"
	var tree := skin.bundle.audited_tree("arcade_menu","exchange",Bundle.ARCADE_MENU)
	var placements := Bundle.placements(tree,29786,2)
	draw_reserves(placements)
	shop_text("bitsx",Numbers.grouped(profile.data.bits)); shop_text("pagenum",page_label.text)
	for i in 8:
		var index := page*8+i
		var active := index < Profile.EXCHANGE_UNITS.size()
		var host := items[i]
		var button := offers[i]
		host.visible = active
		button.visible = active
		if not active: continue
		var unit: int = Profile.EXCHANGE_UNITS[index]
		var lb: int = profile.data.exchange_units.get(str(unit),-1)
		var price := profile.exchange_price(unit)
		var title := tr("Unit %d") % unit
		var badge := tr("New") if lb < 0 else "LB.%d" % lb
		var cost := "%d Bits" % price if price else tr("Sold out")
		var origin := Vector2(26+214*(i%4),72+169*(i/4))
		for p: Dictionary in placements:
			if p.instanceName == "itemx%d" % (i+1): origin = STORE_ORIGIN + Bundle.placement_matrix(p).origin
		host.position = origin
		var element := 1+index/4
		var poses := [{"path":[2,1],"frame":unit},{"path":[26],"frame":2}]
		for depth in [7,9,13]: poses.append({"path":[2,depth],"frame":element})
		var fields := {"namex":title,"bitsx":str(price),"unitbuyx.lvlx":badge,"unitbuyx.lvlxx":badge,
			"itemx":"1/1" if lb < 0 else "%d/20" % (20-lb)}
		var art := not tree.is_empty() and skin.screen_layer(host,"exchange",1 if price else 2,poses,fields,"arcade_menu",29777)
		button.flat = art
		button.disabled = price == 0 or not profile.issue.is_empty()
		button.position = origin
		button.size = Vector2(200,155)
		button.accessibility_name = "%s · %s · %s" % [title,badge,cost]
		if registered_shop:
			var p := preload("res://customizer/panel_geometry.gd").named(tree,29786,2,"buybt%d" % (i+1))
			var rect := skin.bundle.hit_rect(tree,p,1,[],"arcade_menu")
			button.position = STORE_ORIGIN+rect.position; button.size = rect.size
			if not button.has_theme_stylebox_override("normal"): Clips.hitbox(button)
			button.text = ""
		else:
			for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]: button.remove_theme_stylebox_override(state)
			button.text = "%s\n%s\n%s" % [title,badge,cost]
	if not skin.issues.is_empty(): page_label.text = preload("res://common/player_message.gd").problem(", ".join(skin.issues.values()),"Some artwork is unavailable.")
	shop_text("pagenum",page_label.text)


func buy(i: int) -> void:
	var unit: int = Profile.EXCHANGE_UNITS[page*8+i]
	var issue := profile.exchange(unit)
	if not issue.is_empty() and issue == profile.issue: issue = preload("res://common/player_message.gd").problem(issue,"Could not save changes.")
	refresh_shop()
	page_label.text = issue if not issue.is_empty() else tr("Unit %d acquired · LB %d") % [unit,profile.data.exchange_units[str(unit)]]
	shop_text("pagenum",page_label.text)


func close_shop() -> void:
	$Plane/Shop.hide()
	$Plane/Menu.show()
	refresh_menu()
	shop_button.grab_focus()


func close() -> void:
	hide()
	heading.show()
	shop_fields.clear()
	for child in hosts.shop_bg.get_children(): child.free()
	skin.clear()
	profile = null
	closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if $Plane/Shop.visible: close_shop()
		else: close()


func _exit_tree() -> void:
	skin.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and profile != null:
		refresh_locale.call_deferred()


func refresh_locale() -> void:
	if not is_inside_tree() or not visible or profile == null: return
	if $Plane/Shop.visible: refresh_shop()
	else: refresh_menu()
