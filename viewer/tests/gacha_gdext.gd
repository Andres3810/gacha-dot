extends SceneTree

const Nav = preload("res://hub/navigation.gd")
const Profile = preload("res://common/profile_economy.gd")
const Bundle = preload("res://common/bundle.gd")
var failures := 0
var session_ref: WeakRef


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok: failures += 1; push_error(message)
	return ok


func tape(values: Array, n: int) -> Array:
	var samples := []
	for i in n: samples.append_array(values)
	return samples


func settle(doc: Dictionary) -> void:
	var game: RefCounted = ClassDB.instantiate(&"GachaSession")
	session_ref = weakref(game)
	if not check(game.call(&"configure",doc,472).ok,"Valid audited local catalog"): return
	var p := Profile.new()
	if not check(p.restore().is_empty() and not FileAccess.file_exists(p.path),"Fresh isolated profile"): return
	p.data.gems = 205; p.data.tickets = 11; p.data.gold = 1000; p.data.bits = 512
	var stock := {"units":{},"pets":{},"materials":p.data.materials,"gems":5,"gold":0,"tickets":0,"counter":0}
	var scripted: RefCounted=ClassDB.instantiate(&"GachaSession")
	scripted.set_script(Profile)
	check(not p.gacha_purchase(scripted,1,1).ok and not FileAccess.file_exists(p.path),"Only an unscripted native session may supply wallet receipts")
	for bad: Variant in [1.0,true,"1",-1,0,19,null,game]:
		check(not game.call(&"prepare",bad,1,stock,null).ok,"Bad FFI page")
	for bad: Variant in [40.0,true,4,null]: check(not game.call(&"prepare",1,bad,stock,null).ok,"Bad FFI quantity")
	for bad: Variant in [{"00":0},{"278":0},{"2":true},{"1":21},{1:10}]:
		var corrupted := stock.duplicate(true); corrupted.units=bad
		check(not game.call(&"prepare",1,1,corrupted,[1,0]).ok,"Bad FFI inventory")
	for bad: Variant in [game,[1,0,1],[1,0.0],[1,-1],[0],[901]]:
		check(not game.call(&"prepare",1,1,stock,bad).ok,"Bad explicit tape")
	var pending: Dictionary = game.call(&"prepare",1,1,stock,null)
	check(pending.ok and not game.call(&"prepare",1,1,stock,null).ok and not game.call(&"configure",doc,1).ok,"Exactly one pending settlement")
	check(not game.call(&"finish",1).ok and game.call(&"finish",false).ok and not game.call(&"finish",true).ok,"Cancel once, strictly boolean")
	check(game.call(&"prepare",1,1,stock,null)==pending and game.call(&"finish",true).ok,"Cancel leaves seeded stream at the original word")
	var missing := Profile.new(); missing.path="user://absent/economy.json"; missing.data=p.data.duplicate(true)
	var before := missing.data.duplicate(true)
	check(not missing.gacha_purchase(game,1,40).ok and missing.data==before and not FileAccess.file_exists(missing.path),"I/O failure publishes no reward or debit")
	var failed_write := Profile.new(); failed_write.path="user://protected-economy"
	check(DirAccess.make_dir_absolute(failed_write.path)==OK,"Create a directory blocking the final rename")
	failed_write.data=p.data.duplicate(true)
	var replay: RefCounted=ClassDB.instantiate(&"GachaSession")
	check(replay.call(&"configure",doc,91).ok,"Seed replay for I/O rollback")
	check(not failed_write.gacha_purchase(replay,1,40).ok and failed_write.data==before and DirAccess.dir_exists_absolute(failed_write.path),"A failed final rename does not publish")
	for name: String in DirAccess.get_files_at("user://"):
		check(not name.begins_with("protected-economy."),"Temporary file removed after rename failure")
	var s1:=game.call(&"configure",doc,91) as Dictionary
	var retried: Dictionary=replay.call(&"prepare",1,1,stock,null)
	check(s1.ok and retried==game.call(&"prepare",1,1,stock,null),"Failed writes do not consume RNG")
	check(replay.call(&"finish",false).ok and game.call(&"finish",false).ok,"Close staged retries")
	var blocked := Profile.new(); var denied := blocked.gacha_purchase(game,7,1,[])
	check(not denied.ok and denied.get("code")=="insufficient" and not FileAccess.file_exists(p.path),"Insufficient: no draws, no disk write")
	var one := p.gacha_purchase(game,1,1,[901,0,0]); if not check(one.ok,"Single unit purchase"): return
	var id: int = one.items[0].id; var key := str(id)
	check(one.items[0].before==-1 and one.items[0].after==0 and p.data.combat_units[key]==0 and p.data.gems==200,"First unit LB0, exact debit")
	var ten := p.gacha_purchase(game,7,10,tape([900,0,0],10)); if not check(ten.ok,"Ticket batch"): return
	check(ten.items.size()==10 and ten.items[9].after==10 and p.data.combat_units[key]==10 and p.data.tickets==1,"Tickets guarantee unit, not new")
	var forty := p.gacha_purchase(game,1,40,tape([901,0,0],40)); if not check(forty.ok,"Forty-unit batch"): return
	check(forty.items.size()==40 and forty.items[9].after==20 and forty.items[9].gold==0 and forty.items[10].gold==2000 and forty.gold==60000 and p.data.combat_units[key]==20 and p.data.gems==0,"In-order cap crossings; batch gold once")
	var gold := p.gacha_purchase(game,8,1,[811,0]); if not check(gold.ok,"Gold material"): return
	check(p.data.materials==[0,1,0,0,0,0,0,0,0] and p.data.gold==60000 and p.data.gacha_counter==51,"Grade-major draw stored at family-major offset")
	var ticket := p.gacha_purchase(game,8,40,tape([1000],40)); if not check(ticket.ok,"Gold ticket batch"): return
	check(p.data.tickets==41 and p.data.gold==20000 and p.data.gacha_counter==51,"Gold never advances counter")
	p.data.gems=50
	var pets := p.gacha_purchase(game,1,10,tape([800,0],10)); if not check(pets.ok,"Ten-pet batch"): return
	var pet_key := str(pets.items[0].id)
	check(p.data.pets[pet_key]==10 and p.data.gems==0 and p.data.bits==512 and p.data.gacha_counter==61,"Pet progression without extra guarantee")
	var digest := FileAccess.get_sha256(p.path)
	check(not p.gacha_purchase(game,7,40,[]).ok and not p.gacha_purchase(game,1,10,[]).ok and FileAccess.get_sha256(p.path)==digest,"Invalid/insufficient repeat leaves physical bytes intact")
	var output := []
	var exit_code := OS.execute(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--reopen",key,pet_key,digest],output,true)
	var log := "".join(output)
	check(exit_code==0 and "GACHA_REOPEN_OK" in log and not ("ERROR:" in log or "ObjectDB" in log or "panicked" in log),"Separate process reload: " + log)


func run() -> void:
	var marked := OS.get_environment("GACHA_QA_ROOT").replace("\\","/").simplify_path().trim_suffix("/").to_lower()
	var userdata := OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if not check(marked.is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(marked) and userdata.begins_with(marked+"/") and FileAccess.file_exists(marked.path_join(".gacha-qa")),"Set GACHA_QA_ROOT to a marked temporary APPDATA"): quit(1); return
	var args := OS.get_cmdline_user_args()
	if args.size()==4 and args[0]=="--reopen":
		var p:=Profile.new()
		if check(p.restore().is_empty() and p.data.combat_units=={args[1]:20} and p.data.pets=={args[2]:10} and [p.data.gems,p.data.tickets,p.data.gold,p.data.bits,p.data.gacha_counter]==[0,41,20000,512,61] and p.data.materials==[0,1,0,0,0,0,0,0,0] and FileAccess.get_sha256(p.path)==args[3],"Physical receipt changed"): print("GACHA_REOPEN_OK")
		quit(1 if failures else 0); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var neighbors: Dictionary={}
	for name: String in ["save_slots.dat","studio_state.dat","audio_preferences.json","ui_preferences.json"]:
		var path: String="user://"+name
		if name in ["save_slots.dat","studio_state.dat"] and not FileAccess.file_exists(path): check(Profile.Store.write_text(path,"QA sentinel").is_empty(),"Create isolated neighbor")
		neighbors[path]=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	Nav.load_native_if_present()
	if not check(args.size()==2 and args[0]=="--external-bundle" and args[1].is_absolute_path() and not preload("res://tests/qa_paths.gd").is_profile(args[1]) and ClassDB.can_instantiate(&"GachaSession"),"Expected native extension and --external-bundle PATH"): quit(1); return
	var b:=Bundle.new(); b.folder=args[1]; b.source_hash=Bundle.FontBank.SOURCE
	var reader:=Bundle.DrawData.new(); var manifest:=reader.read_object(b.folder.path_join("bundle.json"))
	if not check(manifest.get("modules",{}).has_all(["gacha","gacha_data"]) and b.read_gacha_data(manifest.modules.gacha_data),b.error): quit(1); return
	var visual:=Bundle.new()
	if not check(visual.read_modules(b.folder,null,"gacha"),visual.error): quit(1); return
	for role: String in Bundle.GACHA:
		check(visual.gacha_tree(role).get("root")==Bundle.GACHA[role],"Missing Gacha role: "+role)
	var broken: Dictionary=manifest.modules.gacha.duplicate(true); broken.timelines.erase("skip")
	check(not b.check_module("gacha",broken,null),"Incomplete tree module rejected")
	broken=manifest.modules.gacha.duplicate(true); broken.leaf_roots.retry_plate=30067
	check(not b.check_module("gacha",broken,null),"Incorrect direct leaf rejected")
	var validator: RefCounted=ClassDB.instantiate(&"GachaSession")
	for mutation in 5:
		var bad:=b.gacha_data.duplicate(true)
		match mutation:
			0: bad.banners[0].bands[0].through=800.9
			1: bad.banners[0].offers[0].cost=0
			2: bad.source_swf_sha256="a".repeat(64)
			3: bad.banners[7].bands[0].pools=[]
			4: bad.overflow_gold.unit=1999
		check(not validator.call(&"configure",bad,0).ok,"Corrupt catalog rejected")
	settle(b.gacha_data)
	await process_frame
	check(session_ref != null and session_ref.get_ref()==null,"Released native session after FFI rejection of live handles")
	for path: String in neighbors:
		var hash_after := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
		check(hash_after==neighbors[path],"Unchanged isolated neighbor: "+path)
	var after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before==0 and after==0,"Orphan nodes")
	print("Gacha core: %d failure(s), %d -> %d orphans"%[failures,before,after]); quit(1 if failures else 0)
