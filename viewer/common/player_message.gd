extends RefCounted

# Present the action the player can take, not the loader's paths or internal keys.
static var recent := {}

static func problem(detail: String, caption: String) -> String:
	if not detail.is_empty() and not recent.has(detail):
		if recent.size() >= 64: recent.clear()
		recent[detail] = true
		print("Game data: ", detail)
	return TranslationServer.translate(caption)
