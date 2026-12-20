extends RefCounted

const Spanish = preload("res://common/i18n_es.gd")


static func message(catalog: Dictionary, kind: String, id: int, locale: String) -> String:
	if kind not in ["intro", "roll"]: return ""
	var spanish: Array = Spanish.ARCADE_INTRO if kind == "intro" else Spanish.ARCADE_ROLL
	var entries: Variant = catalog.get(kind)
	if not entries is Array or entries.size() != spanish.size() or id < 1 or id > entries.size(): return ""
	var source: Variant = entries[id-1]
	if not source is String or source.is_empty(): return ""
	if locale.get_slice("_", 0) == "es" and spanish[id-1] != null: return spanish[id-1]
	return source
