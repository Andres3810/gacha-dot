extends RefCounted

const Profile = preload("res://common/profile_economy.gd")


static func install(tree: SceneTree, folder: String, name := "profile_economy.json") -> Profile:
	var p := Profile.new()
	p.path = folder.path_join(name)
	p.restore()
	tree.set_meta(Profile.ACTIVE, p)
	return p
