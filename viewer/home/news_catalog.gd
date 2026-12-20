extends RefCounted

const PATH := "res://data/news.json"
var path := PATH
var entries: Array[Dictionary] = []
var issue := ""


func read() -> void:
	entries.clear()
	issue = ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var err := FileAccess.get_open_error()
		if err != ERR_FILE_NOT_FOUND or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			issue = error_string(err)
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		issue = "JSON:%d: %s" % [json.get_error_line() + 1, json.get_error_message()]
		return
	if not json.data is Array:
		issue = "JSON: []"
		return
	var ids := {}
	var valid: Array[Dictionary] = []
	var slug := RegEx.create_from_string(r"\A[a-z0-9]+(?:-[a-z0-9]+)*\z")
	var iso := RegEx.create_from_string(r"\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z")
	for row: Variant in json.data:
		var where := "[%d]." % valid.size()
		if not row is Dictionary or not row.get("id") is String or not slug.search(row.id) or ids.has(row.id):
			issue = where + "id"
			return
		if not row.get("date") is String or not iso.search(row.date) or not valid_date(row.date):
			issue = where + "date"
			return
		for lang: String in ["en", "es"]:
			if not row.get(lang) is Dictionary:
				issue = where + lang
				return
			for field: String in ["tag", "title", "summary", "body"]:
				if not row[lang].get(field) is String or row[lang][field].strip_edges().is_empty():
					issue = where + lang + "." + field
					return
		ids[row.id] = true
		valid.append(row)
	valid.sort_custom(func(a, b): return a.id < b.id if a.date == b.date else a.date > b.date)
	entries = valid


static func valid_date(iso: String) -> bool:
	var year := iso.left(4).to_int()
	var month := iso.substr(5, 2).to_int()
	var day := iso.right(2).to_int()
	if year == 0 or month < 1 or month > 12: return false
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return day >= 1 and day <= [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]


static func date_caption(iso: String, lang: String) -> String:
	var parts := iso.split("-")
	return "%s/%s/%s" % [parts[2], parts[1], parts[0]] if lang == "es" else "%s/%s/%s" % [parts[1], parts[2], parts[0]]


func empty_caption() -> String:
	return tr("No local news yet.") if issue.is_empty() else tr("News unavailable")
