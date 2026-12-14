extends RefCounted


static func capture(qa, battle, output: String, label: String) -> void:
	if not qa.check(not battle.get_node("Page").is_visible_in_tree(),"Native battle page exposed"): return
	for hit: Control in battle.plane.hits.values(): qa.check(hit.tooltip_text.is_empty(),"Battle tooltip")
	if output.is_empty(): return
	await qa.settle()
	var image: Image = qa.root.get_texture().get_image()
	var path := output.path_join("%s-%dx%d-%s.png"%[TranslationServer.get_locale(),qa.root.size.x,qa.root.size.y,label])
	if qa.check(image!=null and image.get_size()==qa.root.size and image.save_png(path)==OK,"Battle capture: "+label): qa.shots+=1


static func run(qa, battle, output: String) -> void:
	var plane = battle.plane; plane.set_process(false)
	if not qa.check(plane.hits.has("botnav:unitsbt"),"Units not reachable from combat selector"): return
	await capture(qa,battle,output,"battle-entry")
	qa.click(plane.hits["storybt:"])
	if not qa.check(plane.stage_frame==37 and plane.hits.has("battlestartbt:startx"),"Story did not open"): return
	qa.click(plane.hits["battlestartbt:startx"])
	if not qa.check(battle.real_party and battle.next_event=="prepare","Story wave not started"): return
	battle.advance()
	var live: Dictionary = battle.economy.units_state(battle.bundle)
	var team: Array = live.parties[live.party-1]; var allies: Array = battle.board.battle.allies
	for i in team.size():
		var id: int = team[i]
		qa.check(allies[i].id==(null if id==0 else id) and (id==0 or allies[i].active_rank==live.active[id-1]),"Live ally or skill not in its selected slot")
	for step in 250:
		if battle.next_event=="basic_impact": break
		if battle.next_event.is_empty() or battle.prep_error: break
		if battle.next_event=="side_delay_tick": battle.finish_delay()
		else: battle.advance()
	if not qa.check(battle.next_event=="basic_impact" and plane.stage_frame==84 and not plane.hits.has("botnav:unitsbt"),"No actual attack in wave"): return
	battle.advance(); await capture(qa,battle,output,"battle-wave")
	var before: Dictionary = battle.economy.data.duplicate(true)
	battle.confirm_exit(true); battle.advance(); battle.settle()
	qa.check(battle.receipt.get("earned_xp",-1)==0 and battle.economy.data.account_xp==before.account_xp and battle.economy.data.unit_progress.xp==before.unit_progress.xp,"Defeat atomically preserves unearned XP")
	battle.enter_home(); plane.set_process(true)
