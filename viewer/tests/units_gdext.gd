extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Bundle = preload("res://common/bundle.gd")
const Profile = preload("res://common/profile_economy.gd")
const Fight = preload("res://combat/combat.tscn")
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		push_error(label)
	return ok


func isolated() -> bool:
	var base := OS.get_environment("UNITS_QA_ROOT").replace("\\","/").simplify_path().to_lower().trim_suffix("/")
	if not base.is_absolute_path() or preload("res://tests/qa_paths.gd").is_profile(base) or not FileAccess.file_exists(base.path_join(".units-qa")): return false
	for env in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		var dir := OS.get_environment(env).replace("\\","/").simplify_path().to_lower()
		if dir != base and not dir.begins_with(base+"/"): return false
	return OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower().begins_with(base+"/")


func buy(p: Profile, b: Bundle, id: int, kind: String, items := []) -> bool:
	var action := {"id":id,"kind":kind}
	if kind == "enhance": action.items = items
	var result := p.units_apply(b,action)
	return check(result.ok,"Units %s: %s" % [kind,result.get("error","")])


func exercise(b: Bundle) -> void:
	var p := Profile.for_tree(self) as Profile
	var legacy := p.initial(); legacy.gold = 500; legacy.gems = 14; legacy.bits = 4000; legacy.tickets = 3
	legacy.exchange_units = {"32":2}; legacy.combat_units = {"5":7}; legacy.pets = {"5":8}; legacy.records.memory.hard = 120
	var starter_key := str(b.units_data.initial.parties[0][0]); var pet_key := str(b.units_data.initial.pet_parties[0][0])
	legacy.combat_units[starter_key] = 0; legacy.pets[pet_key] = 2
	if not check(p.persist(legacy).is_empty(),"Write isolated legacy economy profile"): return
	var digest := FileAccess.get_sha256(p.path)
	var fresh := Profile.new(); var opened := fresh.units_open(b)
	if not check(opened.ok,str(opened)): return
	var fresh_state := fresh.units_state(b)
	check(fresh_state.copies.count(-1)==270 and fresh_state.stock.count(0)==140 and fresh_state.parties.size()==10 and fresh_state.pet_parties.size()==6,"7 + 10 starters, distinct selectors")
	if not check(p.restore().is_empty() and p.units_open(b).ok and FileAccess.get_sha256(p.path)==digest,"No write while migrating"): return
	check(p.data.gold==500 and p.data.gems==14 and p.data.bits==4000 and p.data.tickets==3 and p.data.records==legacy.records and p.data.combat_units["5"]==7 and p.data.pets["5"]==8 and p.data.exchange_units["32"]==2,"Legacy profile assets preserved")
	check(p.units_open(b).ok and p.data.combat_units[starter_key]==1 and p.data.pets[pet_key]==3,"Starter copies add to previously earned stock exactly once")
	var id: int = Profile.EXCHANGE_UNITS[0]; var idx := id-1
	if not check(p.exchange(id).is_empty() and p.exchange(id).is_empty() and p.units_state(b).copies[idx]==1 and p.data.bits==0,"Exchange acquisition / duplicate / exact balance"): return
	var gacha: RefCounted = ClassDB.instantiate(&"GachaSession")
	if not check(gacha.configure(b.gacha_data,472).ok,"Local Gacha catalog"): return
	var receipt := p.gacha_purchase(gacha,7,1,[900,0,0])
	if not check(receipt.ok and p.units_state(b).copies[receipt.items[0].id-1]==receipt.items[0].after and p.data.tickets==2,"Gacha updates same collection"): return
	var rules := b.units_data
	var awake: Dictionary = rules.awaken[0]; var active: Dictionary = rules.skills.active[0]
	var cap := int(awake.cap_xp); var price := int(rules.enhance.gold_each)
	# Seed an earned-XP boundary and exact balances without embedding private costs.
	var seeded := p.data.duplicate(true); seeded.unit_progress.xp[idx] = cap-1
	seeded.gold = price + int(awake.gold) + int(active.gold); seeded.materials[0] = 1
	for i in 3:
		seeded.materials[3+i] = int(active.materials[i]); seeded.materials[6+i] = int(awake.materials[i])
	if not check(p.persist(seeded).is_empty(),"Seed boundary fixture"): return
	var blocked := Profile.new(); blocked.data = p.data.duplicate(true); blocked.path = "user://absent/economy.json"
	var before := blocked.data.duplicate(true)
	check(not blocked.units_apply(b,{"kind":"enhance","id":id,"items":[1,0,0]}).ok and blocked.data==before,"Write failure rolls back costs and XP")
	var state := p.units_state(b)
	for bad: Variant in [null, true, {"kind":"equip","slot":1,"id":id+0.5}, {"kind":"equip_pet","slot":11,"id":1}, {"kind":"awaken","id":278}, {"kind":"enhance","id":id,"items":[0,0,gacha]}]:
		check(not b.units_session.call(&"apply",state,p.data.gold,p.data.materials,bad).ok,"Reject invalid FFI action")
	var invalid := state.duplicate(true); invalid.parties[0][1] = invalid.parties[0][0]
	check(not b.units_session.call(&"apply",invalid,p.data.gold,p.data.materials,{"kind":"party","team":2}).ok,"Reject, never repair, duplicate loaded slots")
	if not buy(p,b,id,"enhance",[1,0,0]): return
	check(p.data.unit_progress.xp[idx]==cap and p.data.gold==seeded.gold-price and p.data.materials[0]==0,"Enhance truncates XP, not cost")
	if not buy(p,b,id,"active") or not buy(p,b,id,"awaken"): return
	check(p.data.gold==0 and p.data.materials.count(0)==9 and p.data.unit_progress.xp[idx]==int(awake.next_xp) and p.data.unit_progress.active[idx]==2 and p.data.unit_progress.passive[idx]==1 and p.units_state(b).copies[idx]==1,"Exact prices, awakening independent of LB and passive")
	for action: Dictionary in [{"kind":"party","team":2},{"kind":"pet_party","team":3},{"kind":"equip","slot":1,"id":id}]:
		if not check(p.units_apply(b,action).ok,"Switch formation or equip"): return
	for slot in range(2,8):
		if not check(p.units_apply(b,{"kind":"equip","slot":slot,"id":0}).ok,"Allow incomplete team"): return
	var prior_xp: Array = p.data.unit_progress.xp.duplicate(); var prior_account: int = p.data.account_xp
	var game = Fight.instantiate(); game.bundle=b; root.add_child(game)
	if not check(game.real_party and game.board.get("phase")=="menu","Real campaign starts, not demo"):
		game.free(); return
	game.select_stage(); game.start_attempt(false); game.advance()
	var allies: Array = game.board.battle.allies; var member: Dictionary = allies[0]
	var base: float = b.combat_data.units[idx].hp
	var grown := int(base)+floori((int(awake.level)+1)*base/10.0*1.05)
	var hp := int(grown*(1.0+0.01*game.board.battle.hp_pct))
	check(member.id==id and member.active_rank==2 and member.max_hp==hp and game.board.battle.hp_pct>0 and allies.filter(func(a): return a.id==null).size()==6,"Live ID, LB, level, skill, pet HP and six empty slots")
	for step in 2000:
		if game.next_event.is_empty() or game.prep_error: break
		if game.next_event=="side_delay_tick": game.finish_delay()
		else: game.advance()
	if not check(game.board.outcome=="victory" and not game.get_node("%Settle").disabled,"Fight with edited team won"):
		game.free(); return
	digest = FileAccess.get_sha256(p.path); before = p.data.duplicate(true); var path := p.path
	p.path = blocked.path; game.settle(); p.path=path
	check(p.data==before and FileAccess.get_sha256(path)==digest and not game.session.snapshot().settled,"Disk failure preserves unsettled battle and previous save")
	game.settle()
	var paid: Dictionary = game.receipt
	if not check(not paid.is_empty() and paid.earned_xp>0,"Settlement retried exactly once"): game.free(); return
	prior_xp[idx] += paid.earned_xp
	check(p.data.unit_progress.xp==prior_xp and p.data.account_xp==prior_account+paid.earned_xp and p.data.gems==before.gems+paid.gems and p.data.gold==before.gold+paid.gold and p.data.materials==paid.snapshot.profile.materials and p.data.campaign.fronts[0]==2,"One complete campaign transaction")
	digest=FileAccess.get_sha256(p.path); game.settle(); check(FileAccess.get_sha256(p.path)==digest,"No duplicate settlement")
	game.free()
	var output := []; var args := ["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--reopen",digest,str(id),str(prior_xp[idx]),str(p.data.account_xp),str(p.data.gold),str(p.data.gems)]
	var rc := OS.execute(OS.get_executable_path(),args,output,true); var log := "".join(output)
	check(rc==0 and "UNITS_REOPEN_OK" in log and not "ERROR:" in log,"Fresh process: "+log)


func run() -> void:
	if not check(isolated(),"Isolated APPDATA and marker required"): quit(1); return
	var args := OS.get_cmdline_user_args()
	if args.size()==7 and args[0]=="--reopen":
		var p := Profile.new(); var id := int(args[2])
		if check(p.restore().is_empty() and FileAccess.get_sha256(p.path)==args[1] and p.data.unit_progress.xp[id-1]==int(args[3]) and p.data.unit_progress.active[id-1]==2 and p.data.exchange_units[str(id)]==1 and p.data.unit_progress.party==2 and p.data.unit_progress.parties[1][0]==id and p.data.unit_progress.pet_party==3 and p.data.campaign.fronts[0]==2 and [p.data.account_xp,p.data.gold,p.data.gems]==[int(args[4]),int(args[5]),int(args[6])],"Profile across processes"): print("UNITS_REOPEN_OK")
		quit(int(failures>0)); return
	if not check(args.size()==2 and args[0]=="--external-bundle" and args[1].is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(args[1]),"Pass private bundle path"): quit(1); return
	Nav.load_native_if_present()
	if not check(Nav.can_use(&"UnitsSession"),"Missing UnitsSession"): quit(1); return
	var base := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var neighbors := {}
	for name: String in ["save_slots.dat","studio_state.dat","audio_preferences.json","ui_preferences.json"]:
		var path := "user://"+name
		if not check(not FileAccess.file_exists(path) and Profile.Store.write_text(path,"isolated sentinel").is_empty(),"Fresh isolated neighbor: "+name): quit(1); return
		neighbors[path] = FileAccess.get_sha256(path)
	var b := Bundle.new(); b.folder=args[1]; b.source_hash=Bundle.FontBank.SOURCE
	var manifest:=Bundle.DrawData.new().read_object(b.folder.path_join("bundle.json"))
	if not check(b.read_units_data(manifest.modules.units_data) and b.read_combat_data(manifest.modules.combat_data) and b.read_gacha_data(manifest.modules.gacha_data),b.error): quit(1); return
	var invalid: Dictionary = manifest.modules.units.duplicate(true); invalid.timelines.erase("grid")
	check(not b.check_module("units",invalid,null),"Refuse incomplete roots")
	invalid = manifest.modules.units.duplicate(true); invalid.leaf_roots.pet_plate=7
	check(not b.check_module("units",invalid,null),"Refuse wrong direct leaf"); b.error=""
	invalid = b.units_data.duplicate(true); invalid.skills.passive[0].materials[1] = -1
	check(not b.units_session.configure(invalid).ok,"Reject damaged progression")
	# The data-only pass deliberately omits render trees; the separate plane test opens the entire bundle.
	for name in ["units","units_data","combat_data"]: b.modules[name]=manifest.modules[name]
	var weak_session: WeakRef = weakref(b.units_session)
	exercise(b); b=null; await process_frame
	for path: String in neighbors: check(FileAccess.get_sha256(path)==neighbors[path],"Unchanged neighbor: "+path)
	var end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(weak_session.get_ref()==null and base==0 and end==0,"Release FFI / nodes")
	print("UNITS_CORE failures=%d orphans=%d->%d"%[failures,base,end]); quit(int(failures>0))
