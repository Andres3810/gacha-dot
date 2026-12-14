extends "res://tests/home_bundle_persistence_gdext.gd"


func exercise() -> void:
	var session: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var legacy := Bundle.new()
	check(legacy.open(folder,session) and legacy.studio_tree("pose").is_empty(), "Legacy v1 remains usable without Studio")
	var roles := {}
	for role: String in Bundle.STUDIO:
		var id: int = Bundle.STUDIO[role]
		var frames := []
		for i in Bundle.STUDIO_FRAMES[id]: frames.append([Fixture.placed(1,60)])
		roles[role] = role + ".json"
		if not tree(roles[role],id,[Fixture.timeline(id,frames)]): return
	manifest.modules.studio = {"leaf_assets":"art/index.json","timelines":roles}
	if not json("bundle.json",manifest): return
	var candidate := Bundle.new()
	check(candidate.open(folder,session),candidate.error)
	for role: String in roles: check(candidate.studio_tree(role).get("root") == Bundle.STUDIO[role],role)
	var original: String = roles.pose
	roles.pose = roles.face
	json("bundle.json",manifest)
	check(not candidate.open(folder,session) and not candidate.modules.has("studio"),"Reject a valid tree in the wrong role")
	roles.erase("pose")
	json("bundle.json",manifest)
	check(not candidate.open(folder,session),"Reject an incomplete module")
	roles.pose = original
	json("bundle.json",manifest)
	tree(original,31407,[Fixture.timeline(31407,[[]])])
	check(not candidate.open(folder,session),"Reject a missing open frame")
