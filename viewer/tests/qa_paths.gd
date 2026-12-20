extends RefCounted


# Reject profile trees even when the caller supplied a QA marker inside one.
static func is_profile(path: String) -> bool:
	for part in path.replace("\\", "/").simplify_path().to_lower().split("/", false):
		if part in ["profile", "perfil"] or "perfil-" in part or part.begins_with("profile-"):
			return true
	return false
