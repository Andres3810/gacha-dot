extends RefCounted

const STAGE := Rect2(0,0,900,500)
const EPS := 0.002

var plane
var check: Callable
var where: String
var stage_to_window: Transform2D
var regions := {}


func verify(ui, page: String, assertion: Callable) -> void:
	plane = ui.plane; check = assertion
	var window: Rect2 = plane.get_viewport().get_visible_rect()
	where = "%s/%s/%s" % [page,TranslationServer.get_locale(),window.size]
	stage_to_window = plane.surface.get_global_transform_with_canvas()
	var k := minf(window.size.x/900,window.size.y/500)
	var expected := Transform2D(0,Vector2.ONE*k,0,window.get_center()-STAGE.size*k/2)
	expect(plane.surface.clip_contents and plane.surface.size == STAGE.size and stage_to_window.is_equal_approx(expected),"stage fit")
	var depth := -1; var rows: Array = plane.LAYOUT.data[str(plane.stage_frame)]
	for i in rows.size():
		var row: Array = rows[i]
		var node: Control = plane.host(row[1])
		expect(row[0] > depth and node.get_index() == i and node.z_index == 0,"depth: "+str(row[1]))
		depth = row[0]
	var polys := {}
	for tag: String in plane.hits:
		var h: Control = plane.hits[tag]
		expect(h.tooltip_text.is_empty(),"tooltip: "+tag)
		if not h.is_visible_in_tree(): continue
		var xf := stage_to_window.affine_inverse()*h.get_global_transform_with_canvas()
		var poly := xf*PackedVector2Array([Vector2.ZERO,Vector2(h.size.x,0),h.size,Vector2(0,h.size.y)])
		inside(tag,xf*Rect2(Vector2.ZERO,h.size))
		for other: String in polys:
			expect(Geometry2D.intersect_polygons(poly,polys[other]).is_empty(),"hit overlap: %s/%s" % [tag,other])
		polys[tag] = poly
	match page:
		"modes":
			var sheet := one("id29333",29332)
			region("mode cards",sheet)
			var col := 0
			for tag in ["storybt:","towermodetbt:","trainingmodebt:","shadowmodebt:"]:
				var width := sheet.size.x/4
				aligned(tag,Rect2(sheet.position+Vector2(col*width,0),Vector2(width,sheet.size.y))); col += 1
			region("heading",one("battletext",29339)); region("home",hit_box("botnav:homebt"))
		"stage":
			var slot := 0
			for id in [29355,29344,29348,29349,29350,29351,29352]:
				slot += 1; var disc := one("stagediscs",id); region(str(id),disc)
				expect(disc.encloses(hit_box("stagediscs:discbt%d" % slot).grow(-5)),"disc hit off center: %d" % slot)
			region("rows",one("stages",29359)); region("scene",one("stages",29360))
			var plates := leaves("stages",29364)
			expect(plates.size() == 4,"four stage plates")
			for i in plates.size(): aligned("stages:stage%d.bt" % (i+1),plates[i])
			region("back",hit_box("id29395:backbt")); region("card",one("battleinfo1",29377))
			var start := one("battlestartbt",29396); region("start",start); aligned("battlestartbt:startx",start)
			region("party",one("id29376",29374)); region("chapter",one("chbt",29408))
			region("home",hit_box("botnav:homebt")); region("battle nav",hit_box("botnav:battlebt"))
		"battle", "wave2":
			region("target HP",one("enehpbar",30932)); region("menu",hit_box("batui:menubt"))
			var switches := leaves("batui",30924)
			expect(switches.size() == 3,"three OFF switch plates")
			for i in switches.size():
				var tag: String = ["autobt","speedbt","repeatbt"][i]; region(tag,switches[i]); aligned("batui:"+tag,switches[i])
			region("MP",one("mpshow",30945)); region("buffs",one("buffside",30967))
			for i in ui.board.battle.enemies.size():
				var enemy: Dictionary = ui.board.battle.enemies[i]; if not enemy.alive or enemy.id == null: continue
				var key := "ene%d" % (i+1)
				var v = plane.skin.views[plane.host(key)]; var body := Rect2()
				# Targets can have different body IDs on the second wave. Measure the composed hierarchy, not a guessed slot size.
				for n in v.sprites.size():
					if visible_leaf(v,n): body = merge(body,visual_box(v,n))
				region(key,body); expect(hit_box(key+":selectbt").has_point(body.get_center()),key+" hit off body")
			var cards := leaves("battleui",25173); var occupied: int = ui.board.battle.allies.filter(func(u): return u.id != null).size()
			expect(cards.size() == occupied,"occupied portraits")
			for i in cards.size(): region("card%d" % i,cards[i]); aligned("battleui:skillbt%d" % (i+1),cards[i])
			var backs := leaves("battleui",30881); expect(backs.size() == occupied,"no detached backings under empty slots")
			for box: Rect2 in backs: inside("lower card backing",box)
		"victory", "defeat":
			for key in ["battlebg","battleui","batui","enehpbar","mpshow","buffside","fightstart","gameoptions"]:
				expect(not plane.hosts.has(key),"live battle layer in results: "+key)
			expect(ui.get_node("Backdrop/Sky/Art").texture == null,"arena still mirrored outside stage")
			var sheet: TextureRect = plane.host("battlebg2").get_node("ResultSheet")
			var extent := stage_to_window.affine_inverse()*sheet.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,sheet.size)
			expect(extent.encloses(STAGE),"result sheet does not cover stage")
			region("heading",one("resultsd",31091 if page == "victory" else 31093))
			if page == "victory":
				var art = plane.skin.views[plane.host("lastatkani")]; var card := Rect2()
				for i in art.sprites.size():
					if visible_leaf(art,i): card = merge(card,visual_box(art,i))
				region("last actor",card); expect(card.end.x < 262.25,"last actor behind outcome panel")
			for key in ["xpobtained","djlvlx","resultsxp"]:
				var text = plane.host(key).get_child(0)
				region(key,stage_to_window.affine_inverse()*text.layout.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,text.layout.size))
			region("XP bar",one("resultxpbar",31144))
			var cards := leaves("resultsparty",25173); var bars := leaves("resultsparty",31095)
			var occupied: int = ui.board.battle.allies.filter(func(u): return u.id != null).size()
			expect(cards.size() == occupied and bars.size() == occupied,"one portrait and XP bar per occupied slot")
			for i in cards.size(): region("portrait%d" % i,cards[i])
			for i in bars.size(): region("unitXP%d" % i,bars[i])
			if page == "victory":
				region("DJ level up",one("levelupshow",31107))
				var badges := leaves("resultsparty",31107)
				expect(badges.size() == cards.size(),"level-up badges for all five crossing units")
				for i in mini(badges.size(),cards.size()): expect(cards[i].encloses(badges[i]),"badge spills outside card %d" % i)
			region("loot",one("resultsparty",31100)); region("chests",one("resultsparty",31106))
			var count := 3 if page == "victory" else 2
			expect(polys.size() == count and leaves("resultbts",31146).size() == count,"wrong number of result controls/plates")
			expect(leaves("resultbts",31152).is_empty() and leaves("resultbts",31156).is_empty(),"boss HP summary in results")
			for pair in [["battlehomebt",25876,31148],["retrybattlebt",30927,31149],["nextbattlebt",11247,31150]]:
				if page == "defeat" and pair[0] == "nextbattlebt":
					expect(not polys.has("resultbts:nextbattlebt") and leaves("resultbts",11247).is_empty() and leaves("resultbts",31150).is_empty(),"Next leaked into defeat")
					continue
				var icon := one("resultbts",pair[1]); region(pair[0],icon)
				inside("result caption",one("resultbts",pair[2]))
				expect(Geometry2D.is_point_in_polygon(icon.get_center(),polys["resultbts:"+str(pair[0])]),"result icon outside hit: "+str(pair[0]))


func expect(ok: bool, message: String) -> void:
	check.call(ok,where+": "+message)


func inside(key: String, box: Rect2) -> void:
	expect(box.has_area() and STAGE.grow(EPS).encloses(box),"outside/empty %s: %s" % [key,box])


func region(key: String, box: Rect2) -> void:
	inside(key,box)
	for other: String in regions: expect(not box.intersects(regions[other]),"visual overlap: %s/%s" % [key,other])
	regions[key] = box


func hit_box(tag: String) -> Rect2:
	var h: Control = plane.hits.get(tag)
	if h == null or not h.is_visible_in_tree(): expect(false,"missing hit: "+tag); return Rect2()
	return stage_to_window.affine_inverse()*h.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,h.size)


func aligned(tag: String, art: Rect2) -> void:
	var hit := hit_box(tag); var overlap := hit.intersection(art).get_area()
	expect(overlap > 0.85 * maxf(hit.get_area(),art.get_area()),"receiver does not cover plate: %s %s / %s" % [tag,hit,art])


func visible_leaf(v, i: int) -> bool:
	if v.sprites[i] == null or not v.sprites[i].visible: return false
	var ct: Dictionary = v.batch.items[i].color_transform
	return ct.multipliers[3] > 0 or ct.offsets[3] > 0


func visual_box(v, i: int) -> Rect2:
	var view_xf: Transform2D = stage_to_window.affine_inverse()*v.get_global_transform_with_canvas()*v.view.canvas_transform
	expect(view_xf.is_equal_approx(v.get_parent().get_transform()),"lost stage registration: "+str(v.get_parent().name))
	var local := Rect2(Vector2.ZERO,v.framing_size(v.batch.items[i]))
	var ink: Rect2 = v.sprites[i].transform*local
	expect(v.shared_bounds.grow(EPS).encloses(ink),"subviewport clips leaf %d" % int(v.batch.items[i].symbol_id))
	return view_xf*v.sprites[i].transform*local


func leaves(key: String, id: int) -> Array[Rect2]:
	var result: Array[Rect2] = []; var v = plane.skin.views.get(plane.host(key))
	if v != null and v.is_visible_in_tree():
		for i in v.sprites.size():
			if int(v.batch.items[i].symbol_id) == id and visible_leaf(v,i): result.append(visual_box(v,i))
	return result


func one(key: String, id: int) -> Rect2:
	var all := leaves(key,id); expect(all.size() == 1,"expected one %s/%d" % [key,id])
	return all[0] if all.size() == 1 else Rect2()


func merge(a: Rect2, b: Rect2) -> Rect2:
	return a.merge(b) if a.has_area() else b
