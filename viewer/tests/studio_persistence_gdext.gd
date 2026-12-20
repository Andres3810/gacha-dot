extends SceneTree

const State = preload("res://studio/studio_state.gd")
const Store = preload("res://common/local_store.gd")
const EXT := "res://native/chara.gdextension"

class Catalog extends RefCounted:
	var initial_objects := {}

var catalog := Catalog.new()
var folder := ""
var checks := 0
var failures := 0
var changes := 0
var shared_changes := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok


func session() -> RefCounted:
	return ClassDB.instantiate(&"CharaEditorSession")


func state(filename := "stage.dat") -> State:
	var result := State.new()
	result.path = folder.path_join(filename)
	return result


func encode(doc: Dictionary) -> String:
	doc.erase("sha256")
	doc.version = 1
	doc.sha256 = JSON.stringify(doc).sha256_text()
	return JSON.stringify(doc)


func patch_token(text: String, offset: int, token: String, separator := "|") -> String:
	var fields := text.split(separator,true)
	fields[offset] = token
	return separator.join(fields)


func exercise() -> bool:
	var s := state()
	var g := session()
	catalog.initial_objects[30] = Store.Entities.initial(false,30)
	catalog.initial_objects[30].modelo = 97
	if not check(s.bind(g,catalog).is_empty(),"Bind missing file"): return false
	s.changed.connect(func(): changes += 1)
	s.slots_changed.connect(func(): shared_changes += 1)
	check(s.get_entity("actor",10).y == 436 and not s.get_entity("actor",1).on,"Initial placement")
	check(s.get_entity("actor",11).is_empty() and s.get_entity("pet",0).is_empty() and s.get_entity("prop",1).is_empty(),"One-based slot bounds")
	check(s.get_record("object",30).modelo == 97 and s.get_record("pet",20).mensaje == "","Read sparse shared and bundle records")
	check(s.flush().is_empty() and not FileAccess.file_exists(s.path) and not g.has_meta(Store.Entities.META),"Inspecting fresh state never writes a file or materializes inventory")
	check(not s.has_memory(1) and s.memory_background(0) == 0 and not s.load_memory(1).is_empty() and not s.save_memory(16).is_empty(),"Empty and invalid memories")
	var bg := s.background
	bg.id = 41
	var row := s.get_record("object",30)
	row.modelo = 2
	check(s.background.id == 1 and s.get_record("object",30).modelo == 97 and catalog.initial_objects[30].modelo == 97,"Returned values do not alias live state or catalog")
	check(not s.set_narrator({"message":"valid","size":5}).is_empty() and s.narrator.message == "","Reject late invalid header without partial edit")
	for invalid: Variant in [INF,-INF,NAN,"15",2147483648]:
		check(not s.set_entity("actor",1,{"x":invalid,"on":true}).is_empty() and not s.get_entity("actor",1).on,"Invalid coordinate rejected")
	check(not s.set_entity("object",1,{"chat":"unsupported"}).is_empty() and not s.set_entity("actor",1,{"flip":2}).is_empty(),"Invalid placement fields")
	check(not s.set_record("pet",2,{"mensaje":"bad¦text"}).is_empty() and not s.set_record("object",1,{"color 4":"0x+FFFFF"}).is_empty() and not s.set_narrator({"name":"x|y"}).is_empty(),"Reject ambiguous delimiters and signed hex")
	check(s.set_entity("actor",1,{"on":false}).is_empty() and not s.dirty and changes == 0,"No-op or rejected edits do not notify")
	var neighbors := {}
	for name in ["save_slots.dat","ui_preferences.json","profile_economy.json"]:
		var name_path := folder.path_join(name)
		check(Store.write_text(name_path,"independent-"+name).is_empty(),"Create neighbor")
		neighbors[name_path] = FileAccess.get_sha256(name_path)
	check(g.set_active_slot(5).ok and g.set_background(18).ok and g.set_foreground(9).ok,"Native selector fixture")
	for i in 10:
		check(g.set_fields(i,{16:50+i,79:1+i,82:2+i,83:4+i,17:3*i,19:i,20:2,43:2,3:"bio %d"%i}).ok,"Seed actor %d"%i)
		check(s.set_entity("actor",i+1,{"on":true,"flip":i%2 == 0,"step":i+2,"x":-7.75-i,"y":8.5+i,"chat":"actor %d"%i}).is_empty(),"Stage actor %d"%i)
	# The native button API limits pose to 600; legitimate saved map poses 601–603 are not buttons.
	var saved: String = g.export_save_payload().payload
	var parts := saved.split("¦")
	parts[10] = patch_token(parts[10],18,"603")
	check(g.import_save_payload("¦".join(parts)).ok,"Map pose source")
	check(s.set_entity("actor",1,{"rotation":357}).is_empty() and g.get_field(0,17).value == 357 and shared_changes == 1,"Studio writes actor rotation to the native slot")
	check(s.set_record("object",30,{"desplazamiento Y":-300,"color 4":"0xabC099"}).is_empty(),"Live object local height exceeds narrow preset bounds")
	check(s.set_record("pet",20,{"nombre":"test name","mensaje":"test\nmessage", "sombra":0,"visibilidad":2,"RGB de bocadillo 2":"0x1234ab"}).is_empty(),"Extended pet record")
	var meta: Dictionary = g.get_meta(Store.Entities.META)
	check(meta[Store.Entities.PET][20].mensaje == "test\nmessage" and meta[Store.Entities.OBJECT][30]["desplazamiento Y"] == -300,"Real inventory, not a scene-only copy")
	var slots := Store.new()
	slots.save_path = folder.path_join("roundtrip-slots.dat")
	var native_copy := session()
	check(slots.save(g,true).is_empty() and slots.restore(native_copy).is_empty() and native_copy.get_meta(Store.Entities.META) == meta,"Existing slot store accepts live extended inventory")
	var invalid_record := Store.Entities.initial(false,1)
	invalid_record["desplazamiento Y"] = -201
	check(not Store.Entities.decode({Store.Entities.OBJECT:{"1":invalid_record}},{}),"Object preset contract remains narrower")
	check(s.set_entity("pet",20,{"on":true,"step":22,"chat":"placement","rotation":355,"x":1234.875,"y":-18.75}).is_empty(),"Independent pet placement")
	check(s.set_entity("object",30,{"on":true,"step":17,"rotation":125,"y":-303}).is_empty(),"Independent object placement")
	check(s.set_narrator({"mode":3,"position":2,"name_font":20,"message_font":7,"size":4,"name":"speaker","message":"line\nλ界🌱","message_bg":"0x1337aF"}).is_empty(),"Narrator fields")
	check(s.set_background({"id":495,"foreground":40,"base1":"0xa1b2c3","x":-300,"y":200,"step_x":20,"step_y":12,"intensity":20,"foreground_intensity":1}).is_empty(),"Background fields")
	if not check(s.save_memory(1).is_empty() and not s.dirty and FileAccess.file_exists(s.path),"Saving memory is durable before returning"): return false
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(s.path))
	var scene: PackedStringArray = doc.scenestring.split("|")
	var envelope: PackedStringArray = doc.extrascenestring.split("¦")
	var snap := envelope[0].split("|")
	if not check(scene.size()==403 and snap.size()==1163 and envelope.size()==30,"Independent exact wire counts"): return false
	check(doc.objectstring.count("|")==299 and doc.petstring.count("|")==399 and snap.slice(0,403)==scene and envelope[15]=="495" and envelope[16]=="0","Wire prefix, separate current inventory, ordered thumbnail block")
	check(scene[23]=="2" and scene[42]=="1" and scene[52]=="actor 9" and scene[62]=="11" and scene[63]=="-7" and scene[82]=="17", "Actor column order and truncation")
	check(scene[102]=="2" and scene[142]=="placement" and scene[162]=="22" and scene[182]=="1234" and scene[202]=="-18" and scene[222]=="355" and scene[402]=="125", "Last independent placements")
	check(snap[548]=="97" and snap[550]=="-300" and snap[701]=="0xabC099" and snap[895]=="test name" and snap[896]=="test\nmessage" and snap[901]=="0", "Inventory blocks are slot-major")
	check(snap[1072]=="603" and snap[1082]=="10" and snap[1092]=="11" and snap[1102]=="13" and snap[1103]=="357" and snap[1122]=="9" and snap[1142]=="0x1234ab" and snap[1162]=="2","Six actor groups then color and visibility tails")
	check(s.get_entity("actor",1).x == -7.75 and s.get_entity("pet",20).x == 1234.875,"Saving must not truncate live coordinates")
	var restored := state()
	var blank := session()
	if not check(restored.bind(blank,catalog).is_empty(),"Restore valid sidecar"): return false
	check(restored.get_entity("actor",1).x == -7 and restored.get_entity("actor",10).y == 17 and blank.get_field(9,16).value == 1,"Current load truncates placement, never applies snapshot actor columns")
	check(restored.get_record("pet",20) == s.get_record("pet",20) and restored.get_record("object",30) == s.get_record("object",30),"Current independent inventory restored without a slot file")
	meta[Store.Entities.PET][20].nombre = "newer editor name"
	var home := state()
	check(home.bind(g,catalog).is_empty() and home.get_record("pet",20).nombre == "newer editor name" and home.dirty,"Newer materialized editor inventory wins on entry")
	for i in 10:
		check(g.set_fields(i,{16:100+i,79:21,82:22,83:21,17:3,19:10,20:3,43:4,3:"kept %d"%i}).ok,"Post-snapshot actor edits")
	check(s.set_background({"id":2}).is_empty() and s.set_record("pet",20,{"mensaje":"later"}).is_empty() and s.set_entity("actor",1,{"on":false}).is_empty(),"Change scene after snapshot")
	check(s.save_memory(15).is_empty() and s.memory_background(1)==495 and s.memory_background(15)==2,"Last memory does not alias first")
	if not check(s.load_memory(1).is_empty() and s.dirty,"Recall first memory"): return false
	for i in 10:
		var f: Dictionary = g.get_all_fields(i).fields
		check(f.poseId == (603 if i==9 else 50+i) and f.headOrientationFrame==1+i and f.nearHandId==2+i and f.farHandId==4+i and f.figureRotation==(357 if i==0 else 3*i) and f.shadowId==i, "Restore six recorded fields for slot %d"%i)
		check(f.headOrderFrame==3 and f.shirtId==4 and f.biography=="kept %d"%i,"Snapshot did not restore unrelated actor fields")
	check(g.get_active_slot()==5 and g.get_scene_state().background==18 and g.get_scene_state().foreground==9,"Preserve editor selection and independent stage selectors")
	check(s.background.id==495 and s.narrator.message=="line\nλ界🌱" and s.get_entity("actor",1).x==-7 and s.get_record("pet",20).mensaje=="test\nmessage" and s.get_record("pet",20).nombre=="test name" and s.get_entity("pet",20).chat=="placement","Complete scene and independent chat sources")
	check(s.flush().is_empty() and not s.dirty,"Commit recalled memory as current only")
	var reopened := state()
	check(reopened.bind(session(),null).is_empty() and reopened.memory_background(1)==495 and reopened.memory_background(15)==2 and reopened.background.id==495,"Independent persisted memories, thumbnails and current scene")
	for key: String in neighbors: check(FileAccess.get_sha256(key)==neighbors[key],"Unrelated file must remain byte-identical: "+key.get_file())
	return true


func protection() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("stage.dat")))
	var s := state("damage.dat")
	var g := session()
	check(s.bind(g,catalog).is_empty() and s.set_entity("actor",2,{"x":27}).is_empty(),"Previous live state fixture")
	check(g.set_field(8,16,91).ok,"Actor corruption sentinel")
	var payload: String = g.export_save_payload().payload
	var damage: Array = ["", "{}", "{broken", JSON.stringify(good.merged({"objectstring":"short"},true))]
	for item: Array in [["scenestring",402,"356"],["scenestring",33,"3"],["scenestring",63,"12.5"],["petstring",399,"0"],["objectstring",299,"0x+FFFFF"]]:
		var doc := good.duplicate()
		doc[item[0]] = patch_token(doc[item[0]],item[1],item[2])
		damage.append(encode(doc))
	for token in [1063,1122,1142,1162]:
		var doc := good.duplicate()
		var entries: PackedStringArray = doc.extrascenestring.split("¦")
		entries[14] = patch_token(entries[14],token,"9999")
		doc.extrascenestring = "¦".join(entries)
		damage.append(encode(doc))
	var wrong_thumb := good.duplicate()
	wrong_thumb.extrascenestring = patch_token(good.extrascenestring,29,"5","¦")
	damage.append(encode(wrong_thumb))
	var short_snapshot := good.duplicate()
	short_snapshot.extrascenestring = patch_token(good.extrascenestring,14,"short","¦")
	damage.append(encode(short_snapshot))
	var wrong_type := good.duplicate()
	wrong_type.petstring = [good.petstring]
	damage.append(encode(wrong_type))
	for bad: String in damage:
		if not check(Store.write_text(s.path,bad).is_empty(),"Create corruption fixture"): return false
		check(not s.bind(g,catalog).is_empty() and s.protected_save and not s.flush().is_empty() and not s.save_memory(15).is_empty() and not s.load_memory(1).is_empty(),"Corrupt disk is protected against writes and recall")
		check(s.get_entity("actor",2).x==27 and not s.has_memory(1) and g.export_save_payload().payload==payload and not g.has_meta(Store.Entities.META),"Invalid current or unused last memory must not partially apply")
		check(FileAccess.get_file_as_string(s.path)==bad,"Original damaged bytes retained")
	for sequence: Array in [[0xc0,0xbc],[0x80],[0xf0,0x9f,0x8c],[0xe0,0x80,0x80],[0xed,0xa0,0x80],[0xf4,0x90,0x80,0x80],[0x61,0,0x62]]:
		var bytes := PackedByteArray(sequence)
		var file := FileAccess.open(s.path,FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		check(not s.bind(g,null).is_empty() and s.protected_save and FileAccess.get_file_as_bytes(s.path)==bytes,"Malformed text rejected before engine decoding, without replacing bytes")
	var first := state("race.dat")
	var second := state("race.dat")
	check(first.bind(session(),null).is_empty() and second.bind(session(),null).is_empty(),"Two first-open sessions")
	check(first.set_background({"id":14}).is_empty() and first.save_memory(2).is_empty(),"First writer")
	var hash := FileAccess.get_sha256(first.path)
	check(second.set_background({"id":2}).is_empty() and not second.save_memory(7).is_empty() and second.protected_save and second.dirty and not second.has_memory(7) and FileAccess.get_sha256(first.path)==hash,"File appearing after bind is not overwritten; failed memory not applied")
	check(second.bind(session(),null).is_empty() and second.set_background({"id":9}).is_empty() and second.flush().is_empty(),"Rebind legitimate competing save")
	hash = FileAccess.get_sha256(first.path)
	check(first.set_background({"id":10}).is_empty() and not first.flush().is_empty() and first.protected_save and FileAccess.get_sha256(first.path)==hash,"Previously valid file modified on disk is not overwritten")
	var retry := state("retry.dat")
	check(retry.bind(session(),null).is_empty() and retry.set_narrator({"message":"retry"}).is_empty(),"Retry fixture")
	DirAccess.make_dir_absolute(retry.path+".lock")
	check(not retry.save_memory(3).is_empty() and retry.dirty and not retry.protected_save and not retry.has_memory(3) and not FileAccess.file_exists(retry.path),"Busy lock does not commit a memory or discard edits")
	DirAccess.remove_absolute(retry.path+".lock")
	check(retry.save_memory(3).is_empty() and retry.has_memory(3) and not retry.dirty,"Retry writes state atomically")
	Store.write_text(retry.path,"changed after writing")
	check(not retry.save_memory(3).is_empty() and retry.protected_save and FileAccess.get_file_as_string(retry.path)=="changed after writing","Even identical explicit snapshot saves check the actual destination")
	return true


func all_memories() -> bool:
	var g := session()
	var s := state("fifteen.dat")
	if not check(s.bind(g,null).is_empty(),"Bind fifteen-memory fixture"): return false
	for n in range(1,16):
		for i in 10:
			var slot := i+1
			var issue := s.set_entity("actor",slot,{"x":n*100+slot+0.75,"y":-slot-0.875,"on":true})
			if not check(issue.is_empty(),"Seed memory %d actor %d: %s"%[n,slot,issue]): return false
		for kind: String in ["pet","object"]:
			for i in (20 if kind=="pet" else 30):
				var slot := i+1
				var edits := {"modelo":n+slot}
				if kind=="pet": edits.mensaje="%d:%d"%[n,slot]
				var issue := s.set_record(kind,slot,edits)
				if not check(issue.is_empty(),"Seed memory %d %s %d: %s"%[n,kind,slot,issue]): return false
		var issue := s.set_background({"id":n*10})
		if issue.is_empty(): issue = s.save_memory(n)
		if not check(issue.is_empty(),"Save memory %d: %s"%[n,issue]): return false
	var restored := state("fifteen.dat")
	if not check(restored.bind(session(),null).is_empty(),"Validate and reopen all fifteen snapshots"): return false
	for n in range(15,0,-1):
		if not check(restored.memory_background(n)==n*10 and restored.load_memory(n).is_empty() and restored.background.id==n*10,"Recall independent snapshot %d"%n): return false
		for i in 10:
			var row := restored.get_entity("actor",i+1)
			if not check(row.x==n*100+i+1 and row.y==-i-1,"Restore each actor placement"): return false
		for kind: String in ["pet","object"]:
			for i in (20 if kind=="pet" else 30):
				var row := restored.get_record(kind,i+1)
				if not check(row.modelo==n+i+1 and (kind!="pet" or row.mensaje=="%d:%d"%[n,i+1]),"Restore every independent inventory record"): return false
	return true


func run() -> void:
	var result := GDExtensionManager.load_extension(EXT)
	if not check(result in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED],"Native session DLL unavailable"):
		quit(1); return
	folder = ProjectSettings.globalize_path("user://studio-fixture-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if not check(DirAccess.make_dir_absolute(folder)==OK,"Create unique synthetic fixture"): quit(1); return
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if exercise():
		check(protection(),"Complete corruption tests")
		check(all_memories(),"Exercise all fifteen memories")
	else: check(false,"Complete persistence tests")
	for file in DirAccess.get_files_at(folder):
		check(not file.ends_with(".tmp"),"Atomic writer left a temporary file")
		DirAccess.remove_absolute(folder.path_join(file))
	check(DirAccess.remove_absolute(folder)==OK,"No lock or fixture directory left behind")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(before==after and after==0,"Orphan nodes")
	print("Studio persistence: %d checks, %d failures, %d -> %d orphans"%[checks,failures,before,after])
	quit(1 if failures else 0)
