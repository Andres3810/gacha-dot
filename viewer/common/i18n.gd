extends Node
# Idioma de la interfaz. Los textos de escenas y scripts son las claves en inglés;
# el español vive en un catálogo en memoria, sin archivos importados.

const Store = preload("res://common/local_store.gd")
const Data = preload("res://scripts/draw_data.gd")
const Spanish = preload("res://common/i18n_es.gd")
const LANGUAGES := {"en": "English", "es": "Español"}
const DEFAULT := "en"
const FPS_LIMITS := [60, 90, 120, 240, 0]
const HUD_CORNERS := ["top_right", "bottom_right", "bottom_left", "top_left"]
signal preference_result
signal sandbox_changed(enabled: bool)
signal animator_changed(enabled: bool)

var prefs_path := "user://ui_preferences.json"
var revision := Store.Revision.new(65536)
var language := DEFAULT
var welcome_seen := false
var fps_limit := 60
var profiler_corner := 0
var sandbox_mode := false
var animator_enabled := false
var preference_issue := ""
var catalog: Translation
var dirty := false
var locale_queued := false
var write_delay := Timer.new()


func _enter_tree() -> void:
	if OS.has_feature("android"): add_child(preload("res://common/android_back.gd").new())
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title.call_deferred(ProjectSettings.get_setting("application/config/name"))
	write_delay.one_shot = true
	write_delay.wait_time = 0.12
	write_delay.ignore_time_scale = true
	write_delay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(write_delay)
	write_delay.timeout.connect(flush_pending)
	catalog = Translation.new()
	catalog.locale = "es"
	for key: String in Spanish.MESSAGES:
		catalog.add_message(key, Spanish.MESSAGES[key])
	TranslationServer.add_translation(catalog)
	# El idioma del sistema no decide: sin preferencia guardada se usa inglés.
	TranslationServer.set_locale(DEFAULT)
	# Un arnés que maneja su propio SceneTree elige su archivo de preferencias y llama a restore().
	if get_tree().get_script() == null:
		restore()


func restore() -> void:
	if not flush_pending(): return
	preference_issue = ""
	welcome_seen = false
	var saved := DEFAULT
	var cap := 60
	var sandbox := false
	var animator := false
	profiler_corner = 0
	revision.capture(prefs_path)
	if Store.IOS.enabled and revision.hash.is_empty():
		preference_issue = tr("Language preference is invalid; using English.")
	elif FileAccess.file_exists(prefs_path):
		var reader := Data.new()
		var prefs := reader.read_object(prefs_path)
		if reader.error.is_empty() and prefs.keys().all(func(k): return k in ["language", "welcome_seen", "fps_limit", "profiler_corner", "sandbox_mode", "oc_animator"]) and LANGUAGES.has(prefs.get("language")) and prefs.get("welcome_seen", false) is bool:
			saved = prefs.language
			welcome_seen = prefs.get("welcome_seen", false)
			var value: Variant = prefs.get("fps_limit", 60)
			if Data.integer(value) and int(value) in FPS_LIMITS: cap = int(value)
			else: preference_issue = tr("Invalid FPS limit; using 60.")
			var corner := HUD_CORNERS.find(prefs.get("profiler_corner", HUD_CORNERS[0]))
			if corner >= 0: profiler_corner = corner
			else: preference_issue = tr("Invalid profiler corner; using top right.")
			if prefs.get("sandbox_mode", false) is bool: sandbox = prefs.get("sandbox_mode", false)
			else: preference_issue = tr("Invalid Sandbox Mode preference; using Off.")
			if prefs.get("oc_animator", false) is bool: animator = prefs.get("oc_animator", false)
			else: preference_issue = tr("Invalid OC Animator preference; using Off.")
		else:
			preference_issue = tr("Language preference is invalid; using English.")
	apply(saved)
	apply_fps(cap)
	apply_sandbox(sandbox)
	apply_animator(animator)


func apply_fps(cap: int) -> void:
	assert(cap in FPS_LIMITS)
	fps_limit = cap
	Engine.max_fps = cap
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if cap == 60 else DisplayServer.VSYNC_DISABLED)


func choose_fps(cap: int) -> void:
	apply_fps(cap)
	dirty = true
	persist(welcome_seen)


func rotate_profiler() -> void:
	profiler_corner = (profiler_corner + 1) % HUD_CORNERS.size()
	dirty = true
	if not persist(welcome_seen): push_error(preference_issue)


func apply(code: String) -> void:
	assert(LANGUAGES.has(code))
	language = code
	apply_locale()


func apply_locale() -> void:
	locale_queued = false
	if TranslationServer.get_locale() != language: TranslationServer.set_locale(language)


# Cambia el idioma en vivo y lo guarda. No toca slots, audio ni economía.
func choose(code: String) -> void:
	assert(LANGUAGES.has(code))
	if code == language and preference_issue.is_empty(): return
	language = code
	dirty = true
	if not locale_queued:
		locale_queued = true
		apply_locale.call_deferred()
	write_delay.start()


func flush_pending() -> bool:
	if locale_queued: apply_locale()
	return not dirty or persist(welcome_seen)


func apply_sandbox(enabled: bool) -> void:
	if sandbox_mode != enabled:
		sandbox_mode = enabled
		sandbox_changed.emit(enabled)


func choose_sandbox(enabled: bool) -> bool:
	return write_preferences(welcome_seen, enabled, animator_enabled)


func apply_animator(enabled: bool) -> void:
	if animator_enabled != enabled:
		animator_enabled = enabled
		animator_changed.emit(enabled)


func choose_animator(enabled: bool) -> bool:
	return write_preferences(welcome_seen, sandbox_mode, enabled)


func persist(seen: bool) -> bool:
	return write_preferences(seen, sandbox_mode, animator_enabled)


func write_preferences(seen: bool, sandbox: bool, animator: bool) -> bool:
	write_delay.stop()
	if locale_queued: apply_locale()
	var prefs := {"language": language}
	if fps_limit != 60: prefs.fps_limit = fps_limit
	if profiler_corner != 0: prefs.profiler_corner = HUD_CORNERS[profiler_corner]
	if seen: prefs.welcome_seen = true
	if sandbox: prefs.sandbox_mode = true
	if animator: prefs.oc_animator = true
	preference_issue = Store.write_text(prefs_path, JSON.stringify(prefs), revision)
	if preference_issue.is_empty():
		dirty = false
		welcome_seen = seen
		apply_sandbox(sandbox)
		apply_animator(animator)
	preference_result.emit()
	return preference_issue.is_empty()


func _notification(what: int) -> void:
	if Store.IOS.enabled and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]: return # Coordinated by ViewerAudio.
	if dirty and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		if not flush_pending(): push_error(preference_issue)


func _exit_tree() -> void:
	if not flush_pending(): push_error(preference_issue)
	TranslationServer.remove_translation(catalog)
	catalog = null
