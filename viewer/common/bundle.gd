extends RefCounted

const DrawData = preload("res://scripts/draw_data.gd")
const LocalStore = preload("res://common/local_store.gd")
const Cards = preload("res://minigames/memory_match_assets.gd")
const AudioBank = preload("res://common/audio_bank.gd")
const FontBank = preload("res://common/font_bank.gd")
const TextBank = preload("res://common/text_bank.gd")
const EMBEDDED := DrawData.EMBEDDED
const PANEL_CACHE_LIMIT := 8
const MODULES := ["character", "backgrounds", "ui", "memory_match", "minigames", "combat", "combat_ui", "combat_secret", "combat_data", "audio", "fonts", "texts", "screens", "arcade_menu", "arcade_play", "arcade_messages", "presets", "studio", "gacha", "gacha_data", "units", "units_data", "extra_slots"]
const UNITS := {"plate":28919,"detail":29044,"party":29082,"hint":29086,"heading":29089,"enhance":29195,"grid":29279,"pets":29323,"pet_notice":29327,"pet_heading":29330}
const UNITS_FRAMES := {28919:1,29044:1,29082:1,29086:3,29089:2,29195:2,29279:1,29323:1,29327:2,29330:2}
const GACHA := {"preview":29852,"materials":29867,"banner":29949,"pages":29976,"heading":29979,
	"insufficient":29984,"rates":30030,"results":30115,"result_actions":30131,"result_heading":30133,
	"speed":30135,"chat":30137,"invocation":30166,"unit_reveal":30183,"skip":30186}
const GACHA_FRAMES := {29852:84,29867:2,29949:1,29976:5,29979:2,29984:36,30030:10,30115:3,30131:12,
	30133:1,30135:2,30137:1,30166:170,30183:72,30186:1}
const GACHA_LEAVES := {"retry_plate":30065,"pull_plate":30067}
const STUDIO := {"scene_tools":31198,"actor_tools":31214,"actor_slots":31222,"scene_slots":31285,
	"objects":31311,"pets":31332,"move":31341,"chat":31374,"face":31400,"pose":31407,
	"narrator":31479,"narrator_display":31481,"quick_edit":31523,"stage_border":31524,"pet_entity":2250,"object_entity":4272}
const STUDIO_FRAMES := {31198:1,31214:1,31222:1,31285:2,31311:3,31332:3,31341:2,31374:2,
	31400:2,31407:2,31479:2,31481:2,31523:2,31524:1,2250:1,4272:1}
const ARCADE_PLAY := {"click":24492,"info_plate":29789,"info":29813,"difficulty":29821,"back":29823,
	"start":29832,"record":29838,"rates":29848,"checks":30200,"green_pad":30217,"pink_pad":30220,
	"gains":30236,"round_clear":30239,"arrow_hit":30241,"dance_lives":30261,"pause":30263,
	"loss":30267,"confirm":30277,"results":30328,"ready":30334,"zone":199,"usagi_controls":30511,
	"release":30513,"threat":30522,"memory_hud":30538,"bonus":30542}
const ARCADE_MENU := {"backdrop":28917, "cards":29752, "bits":29755, "heading":29758, "exchange":29786, "memory_stage":30524}
# Módulos autónomos: una carpeta y un índice propios; nunca bloquean a los módulos visuales.
const INDEXED := {"audio": AudioBank, "fonts": FontBank, "texts": TextBank}
const HOME := {"actor": "character", "base": "backgrounds", "backdrop": "backgrounds", "foreground": "backgrounds"}
const MINIGAMES := {"whack_hud": 30348, "whack_hole": 30355, "dance_stage": 30190,
	"left_dancer": 30226, "right_dancer": 30232, "left_panel": 30214, "right_panel": 30207,
	"cue": 30249, "dance_hud": 30258, "usagi_back": 30358, "usagi_ground": 30364,
	"usagi_front": 30384, "usagi_target": 30372, "usagi_hud": 30482}
const PLATE := 30335
const UI_ROOTS := {"top_bar":25541, "slots":25837, "navigation":25905, "customizer":28001,
	"background_picker":28303, "palette":28343, "home_beats":24517, "news_banner":25568,
	"gift_button":25572, "tool_strip":25576, "free_gems":25680, "editor_slot":25842,
	"gift_panel":28074, "news_panel":28117, "slot_exchange":28161, "home_profile":28179,
	"restore_ui":28345, "release_input":28347, "code_panel":28413, "ad_panel":28456,
	"ad_wait":28460, "tutorial":28645, "music_transition":28654, "rating":28671,
	"player_profile":28729, "loading":28734}
const HOME_LAYOUT := [25541, 25539, 25568, 25555, 25572, 25576, 25680, 25837, 25833, 25905, 28001, 24589, 4277]
const EDITOR_ROOTS := [25842, 25905, 28001, 28074, 28117, 28161, 28179, 28303, 28343, 28413, 28729, 25576, 25680]
const COMBAT := {"arena": 30608, "enemy": 30877, "party": 30901, "hud": 30931}
const COMBAT_SECRET := {"illustration":29255}
const COMBAT_UI := {"modes":29333,"shadow_lock":29338,"heading":29341,"discs":29358,
	"stages":29373,"guide":24461,"card_plate":29376,"card":29393,"back":29395,"start":29407,
	"chapter":29410,"chapters":29428,"towers":29485,"tower_set":29488,"tower_sets":29496,
	"shadow_training":29524,"grade_lock":29528,"grade":29540,"shadow_grades":29555,"bosses":29582,
	"boss_card":29711,"difficulty":29723,"clear_mark":29728,"boss_notice":29731,"reset":29740,
	"fire":30879,"auto_message":30914,"target_stats":30944,"mp":30966,"team_stats":30969,
	"team_boost":30987,"enemy_boost":31005,"wave_intro":31020,"skill":31042,"pause":31073,
	"repeat":30591,"last_actor":31078,"result_shade":31081,"secret_end":31087,"result_plate":31088,
	"outcome":31094,"rewards":31137,"level_up":31108,"xp_bar":31145,"result_actions":31158}
const SCREENS := {"title_background":24516, "title_beats":24518, "title_caption":24520, "title_brand":24468,
	"title_prompt":24528, "title_exit_fade":24553, "title_particle":4281, "screen_fade":24496, "options_panel":28741, "options_beats":28736, "options_toggle":28739,
	"options_header_plate":28771, "options_header":28774, "options_labels":28769}

var config_path := "user://home_bundle.json"
var folder := ""
var error := ""
var modules := {}
var indices := {}
var trees := {}
var cards: Cards
var source_hash := ""
var scale_factor := 1
var audio: AudioBank
var audio_issue := ""
var fonts: FontBank
var fonts_issue := ""
var texts: TextBank
var texts_issue := ""
var arcade_messages := {}
var combat_data := {}
var combat_data_error := ""
var gacha_data := {}
var units_data := {}
var units_session: RefCounted
var initial_slots := PackedStringArray()
var reserve_template := {}
var preset_clubs := []
var has_compositor := false
var preset_compositor: RefCounted:
	get:
		if DrawData.IOS.enabled and has_compositor and not preset_compositor:
			var actor := tree_for("actor")
			if not verified_tree(actor): return null
			preset_compositor = create_compositor(actor.path)
		return preset_compositor
var initial_objects := {}
var hub_manifest := {}
var panel_batches := {}
var document := RegEx.create_from_string(r"\A(?:[a-z0-9_-]+/)*[a-z0-9_-]+\.json\z")
var role_name := RegEx.create_from_string(r"\A[a-z][a-z0-9_]*\z")
var device := RegEx.create_from_string(r"(?i)(?:\A|/)(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|/|\z)")


static func mod_manager() -> Node:
	return LocalStore.Refs.manager()


static func bind_native(target: RefCounted) -> String:
	var mods := mod_manager()
	return mods.bind_native(target) if mods else ""


static func mod_entry(field: int, n: int) -> Dictionary:
	var mods := mod_manager()
	if not mods: return {}
	var category: String = mods.category_for_field(field)
	return mods.entry(category,n) if not category.is_empty() else {}


static func field_max(field: int, vanilla: int) -> int:
	var mods := mod_manager()
	if not mods: return vanilla
	var category: String = mods.category_for_field(field)
	return mods.effective_max(category,vanilla) if not category.is_empty() else vanilla


const Sandbox = preload("res://common/ios_files.gd")


func remember(path: String) -> String:
	if Sandbox.IOS.enabled:
		if not Sandbox.safe(config_path) or (path not in ["",EMBEDDED] and not Sandbox.valid_data(path,EMBEDDED)):
			return tr("The saved bundle location is invalid. Choose the folder again.")
	return LocalStore.write_text(config_path, JSON.stringify({"folder": "" if path == EMBEDDED else path}))


static var _ios_pack_checked := false


static func built_in() -> String:
	if Sandbox.IOS.enabled and not _ios_pack_checked:
		_ios_pack_checked = true
		var pack := OS.get_executable_path().get_base_dir().path_join("embedded_data.pck")
		# Never replace scripts or resources from the exported main pack.
		if FileAccess.file_exists(pack) and not ProjectSettings.load_resource_pack(pack, false):
			push_warning("Could not mount built-in game data; use GameData instead.")
	return EMBEDDED if FileAccess.file_exists(EMBEDDED + "/bundle.json") else ""


func recalled_folder() -> String:
	if Sandbox.IOS.enabled:
		error = ""
		var revision := Sandbox.revision(config_path,4096)
		if revision == "absent": return built_in()
		if not revision.is_empty():
			var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
			if saved is Dictionary and saved.get("folder") is String:
				if saved.folder == "": return built_in()
				if saved.folder == Sandbox.DATA and Sandbox.valid_data(saved.folder,EMBEDDED): return Sandbox.DATA
		error = tr("The saved bundle location is invalid. Choose the folder again.")
		return built_in()
	if not FileAccess.file_exists(config_path):
		return built_in()
	var reader := DrawData.new()
	var config := reader.read_object(config_path)
	if not reader.error.is_empty() or not config.get("folder") is String:
		error = tr("The saved bundle location is invalid. Choose the folder again.")
		return ""
	return config.folder if not config.folder.is_empty() else built_in()


func fail(message: String) -> bool:
	error = message
	return false


func check_document(relative: Variant) -> bool:
	if not relative is String or not document.search(relative) or device.search(relative):
		return fail(tr("Relative JSON path not allowed: %s") % str(relative))
	var issue := DrawData.check_file(folder, relative)
	return issue.is_empty() or fail(issue)


func check_index(relative: String) -> bool:
	if indices.has(relative):
		return true
	var path := folder.path_join(relative)
	var index := DrawData.new()
	if not index.load_index(path, true):
		return fail(index.error)
	if not index.leaf_hash is String or index.leaf_hash.to_lower() != source_hash or index.raster_scale != scale_factor:
		return fail(relative + tr(": hash or scale differs from the manifest."))
	var directories := {}
	var base := path.get_base_dir()
	for entry: Dictionary in index.assets.values():
		if device.search(entry.png):
			return fail(tr("Reserved image path: ") + entry.png)
		if DrawData.apk_assets(base):
			var issue := DrawData.check_file(base, entry.png)
			if not issue.is_empty(): return fail(issue)
			continue
		var dir: String = entry.png.get_base_dir()
		if not directories.has(dir):
			var parent := base
			for segment in dir.split("/", false):
				var handle := DirAccess.open(parent)
				if handle == null or handle.is_link(segment): return fail(tr("Folder is inaccessible or a link: ") + dir)
				parent = parent.path_join(segment)
			var listing := DirAccess.open(parent)
			if listing == null: return fail(tr("Folder is inaccessible: ") + dir)
			directories[dir] = listing
		var name: String = entry.png.get_file()
		var listing: DirAccess = directories[dir]
		if listing.is_link(name): return fail(tr("Links are not allowed: ") + entry.png)
		if not listing.file_exists(name): return fail(tr("File not found: ") + entry.png)
	indices[relative] = index
	return true


var meta_version := ""


# Preserve the proven physical-path route until direct pack loading has parity.
var meta_bytes := -1


func measure_metadata() -> int:
	var root := DirAccess.open("user://embedded_meta")
	if not root: return -1
	var total := 0
	var version_name := RegEx.create_from_string(r"\A[a-f0-9]{16}\z")
	var owned := RegEx.create_from_string(r"\A[a-f0-9]{64}\.json\z")
	for version in root.get_directories():
		if not version_name.search(version) or root.is_link(version): continue
		var dir := DirAccess.open(root.get_current_dir().path_join(version))
		if not dir: return -1
		for name in dir.get_files():
			if dir.is_link(name): continue
			var path := dir.get_current_dir().path_join(name)
			if version != meta_version and owned.search(name) and FileAccess.get_sha256(path) == name.get_basename():
				if dir.remove(name) == OK: continue
			var file := FileAccess.open(path, FileAccess.READ)
			if not file: return -1
			total += file.get_length()
		if version != meta_version and dir.get_files().is_empty() and dir.get_directories().is_empty(): root.remove(version)
	return total


func native_tree_path(source: String) -> String:
	if folder != EMBEDDED: return source
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty() or meta_version.is_empty():
		fail("Cannot hash embedded metadata: " + source.get_file()); return ""
	var dir := DirAccess.open(ProjectSettings.globalize_path("user://"))
	for segment in ["embedded_meta", meta_version]:
		if not dir or dir.is_link(segment) or (not dir.dir_exists(segment) and dir.make_dir(segment) not in [OK, ERR_ALREADY_EXISTS]) or dir.change_dir(segment) != OK:
			fail("Cannot open embedded metadata cache"); return ""
	var name := digest + ".json"
	var dest := dir.get_current_dir().path_join(name)
	if dir.is_link(name):
		fail(tr("Links are not allowed: ") + name); return ""
	if DrawData.IOS.enabled and meta_bytes < 0:
		meta_bytes = measure_metadata()
		if meta_bytes < 0 or meta_bytes > 64 * DrawData.IOS.MIB:
			fail("Cannot verify metadata cache quota"); return ""
	if FileAccess.file_exists(dest) and FileAccess.get_sha256(dest) == digest: return dest
	var tmp := "%s.%d.%d.tmp" % [name, OS.get_process_id(), Time.get_ticks_usec()]
	if DrawData.IOS.enabled:
		var input := FileAccess.open(source, FileAccess.READ)
		if not input or input.get_length() > 64 * DrawData.IOS.MIB - meta_bytes or dir.get_space_left() < input.get_length() or dir.is_link(tmp) or dir.file_exists(tmp):
			fail("Not enough space for verified game metadata."); return ""
		meta_bytes += input.get_length()
		input.close()
	var temp_path := dir.get_current_dir().path_join(tmp)
	var bytes := FileAccess.get_file_as_bytes(source)
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file:
		var written := not bytes.is_empty() and file.store_buffer(bytes)
		file.flush(); written = written and file.get_error() == OK; file.close()
		if written and FileAccess.get_sha256(temp_path) == digest and dir.rename(tmp, name) == OK: return dest
	if dir.file_exists(tmp) and dir.remove(tmp) != OK:
		fail("Cannot remove temporary embedded metadata: " + tmp); return ""
	if not dir.is_link(name) and FileAccess.file_exists(dest) and FileAccess.get_sha256(dest) == digest: return dest
	fail("Cannot verify or install embedded metadata: " + source.get_file()); return ""


# El parser nativo conserva el árbol validado; no conservar además el DOM JSON.
func check_tree(relative: String, index: DrawData, home_role: String, session: RefCounted) -> bool:
	var source := folder.path_join(relative)
	var path: String = trees[relative].path if trees.has(relative) else native_tree_path(source)
	if path.is_empty(): return false
	var engine: RefCounted
	if home_role != "" or not trees.has(relative):
		var reply: Dictionary
		if home_role != "":
			reply = session.call(&"load_timelines", home_role, path)
		else:
			if not ClassDB.can_instantiate(&"CharaEngine"): return fail(tr("Character editing is unavailable (the DLL is missing)."))
			engine = ClassDB.instantiate(&"CharaEngine")
			var issue := bind_native(engine)
			if not issue.is_empty(): return fail(issue)
			reply = engine.call(&"load_timelines", path)
		if not reply.ok:
			return fail(str(reply.error))
	if not trees.has(relative):
		var reader := DrawData.new()
		var tree := reader.read_object(source)
		if not reader.error.is_empty() or tree.get("swfSha256") != source_hash:
			return fail(relative + tr(": unreadable tree or hash differs from the manifest."))
		var frames := {}
		var placed := {}
		var selectors := {}
		var labels := {}
		var cue_children := {}
		var layout := {}
		var frame_layout := {}
		var editor_ui := int(tree.rootSymbolId) in EDITOR_ROOTS or int(tree.rootSymbolId) == 25837
		var home_ui := int(tree.rootSymbolId) in HOME_LAYOUT
		var screen := int(tree.rootSymbolId) in SCREENS.values() or int(tree.rootSymbolId) in ARCADE_MENU.values() or int(tree.rootSymbolId) in ARCADE_PLAY.values() or int(tree.rootSymbolId) in COMBAT_UI.values() or int(tree.rootSymbolId) in COMBAT.values() or int(tree.rootSymbolId) in COMBAT_SECRET.values()
		screen = screen or STUDIO_FRAMES.has(int(tree.rootSymbolId)) or GACHA_FRAMES.has(int(tree.rootSymbolId)) or UNITS_FRAMES.has(int(tree.rootSymbolId)) or int(tree.rootSymbolId) in [28345,28347,28456]
		var item_banks := {26423:true, 26526:true, 26532:true, 26618:true, 27250:true, 27315:true, 27847:true, 27964:true, 28000:true}
		if tree.rootSymbolId == 28001:
			# These preview banks are not children of the gallery's item selector.
			for id in [4271,173,2249,2248,2180,2215,2247]: item_banks[id] = true
			for timeline: Dictionary in tree.timelines:
				if timeline.symbolId != 27250: continue
				for state: Dictionary in timeline.frames:
					for child: Dictionary in state.placements: item_banks[int(child.symbolId)] = true
				break
		var arcade := int(tree.rootSymbolId) in MINIGAMES.values() or int(tree.rootSymbolId) == 30526
		for timeline: Dictionary in tree.timelines:
			var news_root: bool = tree.rootSymbolId == 25568 and timeline.symbolId == tree.rootSymbolId
			frames[int(timeline.symbolId)] = timeline.frames.size()
			if screen or arcade or editor_ui or (home_ui and int(timeline.symbolId) in HOME_LAYOUT):
				layout[int(timeline.symbolId)] = timeline.frames[0].placements
			elif home_role == "actor":
				var named := []
				for p: Dictionary in timeline.frames[0].placements:
					if p.instanceName is String and not p.instanceName.is_empty():
						named.append({"instanceName":p.instanceName,"symbolId":int(p.symbolId)})
				if not named.is_empty(): layout[int(timeline.symbolId)] = named
			if screen or arcade or news_root or (editor_ui and (timeline.symbolId == tree.rootSymbolId or int(tree.rootSymbolId) in [25837,25842,28161] or int(timeline.symbolId) == 25831 or (tree.rootSymbolId == 28001 and item_banks.has(int(timeline.symbolId))))):
				# Continuation frames share their predecessor's placements, not a second DOM.
				var states := []
				for state: Dictionary in timeline.frames:
					if not states.is_empty() and states.back() == state.placements:
						states.append(states.back())
					else: states.append(state.placements)
				frame_layout[int(timeline.symbolId)] = states
			for frame: Dictionary in timeline.frames:
				if arcade or news_root:
					for label: String in frame.labels:
						labels.get_or_add(int(timeline.symbolId), {})[label.to_lower()] = int(frame.number)
				for placement: Dictionary in frame.placements:
					placed[int(placement.symbolId)] = true
					if timeline.symbolId == tree.rootSymbolId and (int(placement.symbolId) in [25836, 25886, 28330] or (tree.rootSymbolId == 30355 and placement.symbolId == 30350 and placement.visible != false)):
						selectors[Vector2i(int(frame.number), int(placement.symbolId))] = int(placement.depth)
					if timeline.symbolId == 30249 and frame.placements.size() == 1 and placement.visible != false:
						cue_children[int(frame.number)] = Vector2i(int(placement.depth), int(placement.symbolId))
		for id: int in frames:
			placed.erase(id)
		trees[relative] = {"path": path, "frames": frames, "root": int(tree.rootSymbolId), "leaves": placed.keys(), "selectors": selectors, "labels": labels, "cue_children": cue_children, "layout": layout, "frame_layout": frame_layout, "engine": engine}
		if DrawData.IOS.enabled:
			trees[relative].engine = null
			trees[relative].verified_hash = FileAccess.get_sha256(path)
			trees[relative].relative = relative
	for id: int in trees[relative].leaves:
		if not index.assets.has(str(id)) and not index.unsupported.has(str(id)):
			return fail(tr("%s: leaf %d is missing from the index.") % [relative, id])
	return true


func check_module(name: String, module: Variant, session: RefCounted) -> bool:
	if not module is Dictionary or not module.keys().all(func(k): return k in ["timelines", "leaf_assets", "leaf_roots", "clip_map"]):
		return fail(name + tr(": invalid module definition."))
	if not module.get("timelines") is Dictionary or module.timelines.is_empty():
		return fail(name + tr(": timelines by role are required."))
	if name == "studio" and (module.size() != 2 or module.timelines.size() != STUDIO.size() or not module.timelines.has_all(STUDIO.keys())):
		return fail("studio: " + tr("Expected all sixteen Studio roots."))
	if name == "gacha":
		var leaves: Variant = module.get("leaf_roots")
		if (module.size() != 3 or module.timelines.size() != GACHA.size() or not module.timelines.has_all(GACHA.keys())
				or not leaves is Dictionary or leaves.size() != GACHA_LEAVES.size() or not leaves.has_all(GACHA_LEAVES.keys())):
			return fail("gacha: " + tr("Expected fifteen trees and two direct leaves."))
	if name == "units":
		var leaves: Variant = module.get("leaf_roots")
		if module.size() != 3 or module.timelines.size() != UNITS.size() or not module.timelines.has_all(UNITS.keys()) or not leaves is Dictionary or leaves.size() != 1 or not Cards.is_leaf_id(leaves.get("pet_plate")) or int(leaves.pet_plate) != 29280:
			return fail("units: " + tr("Expected ten trees and one pet plate."))
	if not check_document(module.get("leaf_assets")) or not check_index(module.leaf_assets):
		return false
	var index: DrawData = indices[module.leaf_assets]
	if module.has("leaf_roots"):
		if not module.leaf_roots is Dictionary or module.leaf_roots.is_empty():
			return fail(name + tr(": invalid leaf_roots."))
		for role: String in module.leaf_roots:
			var id: Variant = module.leaf_roots[role]
			if not role_name.search(role) or not Cards.is_leaf_id(id) or not index.assets.has(str(int(id))):
				return fail(name + tr(": invalid leaf root: ") + role)
			if name == "gacha" and int(id) != GACHA_LEAVES[role]:
				return fail(name + tr(": invalid leaf root: ") + role)
	for role: String in module.timelines:
		if not role_name.search(role):
			return fail(name + tr(": invalid role name: ") + role)
		var relative: Variant = module.timelines[role]
		if not check_document(relative) or not check_tree(relative, index, role if session != null and HOME.get(role) == name else "", session):
			return false
		if name == "studio":
			var id: int = STUDIO[role]
			if trees[relative].root != id or trees[relative].frames.get(id) != STUDIO_FRAMES[id]:
				return fail("studio.%s: %s" % [role,tr("Unexpected root or frame count.")])
		if name == "gacha":
			var id: int = GACHA[role]
			if trees[relative].root != id or trees[relative].frames.get(id) != GACHA_FRAMES[id]:
				return fail("gacha.%s: %s" % [role,tr("Unexpected root or frame count.")])
		if name == "units":
			var id: int = UNITS[role]
			if trees[relative].root != id or trees[relative].frames.get(id) != UNITS_FRAMES[id]:
				return fail("units.%s: %s" % [role,tr("Unexpected root or frame count.")])
	if name == "memory_match" and not module.has("clip_map"):
		return fail(tr("memory_match: clip_map is missing."))
	if module.has("clip_map"):
		if not check_document(module.clip_map):
			return false
		var reader := DrawData.new()
		var mapping := reader.read_object(folder.path_join(module.clip_map))
		var recipes := Cards.new()
		if not reader.error.is_empty():
			return fail(reader.error)
		if mapping.get("swfSha256") != source_hash:
			return fail(tr("clip_map: hash differs from the manifest."))
		if not recipes.parse_recipes(mapping):
			return fail("clip_map: " + recipes.status)
		var neighbor: Variant = mapping.get("timelines", "timelines-v2.json")
		if not neighbor is String or neighbor.get_file() != neighbor:
			return fail(tr("clip_map: timelines must be a neighboring JSON file."))
		var relative: String = module.clip_map.get_base_dir().path_join(neighbor)
		if not check_document(relative) or not check_tree(relative, index, "", session):
			return false
		if name == "memory_match" and module.timelines.get("board") != relative:
			return fail(tr("clip_map: the tree does not match the declared board."))
		if name == "memory_match":
			recipes.engine = clip_engine(trees[relative])
			if recipes.engine == null: return false
			recipes.batch.use_index(index)
			recipes.folder = folder.path_join(module.leaf_assets).get_base_dir()
			recipes.status = tr("Card art: backs and faces from the bundle.")
			cards = recipes
	return true


func verified_tree(tree: Dictionary) -> bool:
	if not tree.has("verified_hash"): return false
	var issue := DrawData.check_file("user://", "embedded_meta/%s/%s.json" % [meta_version, tree.verified_hash]) if folder == EMBEDDED else DrawData.check_file(folder, tree.relative)
	if not issue.is_empty() or tree.verified_hash.is_empty() or FileAccess.get_sha256(tree.path) != tree.verified_hash:
		return fail(tr("Game data changed. Reload the folder."))
	return true


func clip_engine(tree: Dictionary) -> RefCounted:
	# Un rol opcional puede referenciar un árbol que sólo se cargó en el editor.
	if tree.engine == null:
		if DrawData.IOS.enabled and not verified_tree(tree): return null
		var engine: RefCounted = ClassDB.instantiate(&"CharaEngine")
		var issue := bind_native(engine)
		if not issue.is_empty():
			fail(issue); return null
		var reply: Dictionary = engine.call(&"load_timelines", tree.path)
		if not reply.ok:
			fail(reply.error)
			return null
		tree.engine = engine
	return tree.engine


# Una instancia candidata por selección: nunca publicar una carga parcial.
func open(path: String, session: RefCounted = null, hub: RefCounted = null) -> bool:
	if session:
		var issue := bind_native(session)
		if not issue.is_empty(): return fail(issue)
	return read_modules(path, session, "", hub)


# En arranque directo no se importa Home ni su catálogo.
func open_games(path: String) -> bool:
	return read_modules(path, null, "minigames")


func open_combat(path: String) -> bool:
	return read_modules(path, null, "combat")


func open_audio(path: String) -> bool:
	return read_modules(path, null, "audio")


func ios_trim() -> void:
	panel_batches.clear()
	if has_compositor: preset_compositor = null
	for tree: Dictionary in trees.values(): tree.engine = null


func read_modules(path: String, session: RefCounted, only: String, hub: RefCounted = null) -> bool:
	if DrawData.IOS.enabled: DrawData.IOS.watch(self)
	hub_manifest = {}
	panel_batches.clear()
	modules = {}
	indices = {}
	trees = {}
	cards = null
	audio = null
	audio_issue = ""
	fonts = null
	fonts_issue = ""
	texts = null
	texts_issue = ""
	arcade_messages.clear()
	combat_data = {}
	combat_data_error = ""
	gacha_data = {}
	units_data = {}
	units_session = null
	initial_slots.clear()
	reserve_template = {}
	preset_clubs.clear()
	has_compositor = false
	preset_compositor = null
	initial_objects.clear()
	error = ""
	if not path.is_absolute_path() or (not DrawData.apk_assets(path) and not DirAccess.dir_exists_absolute(path)):
		return fail(tr("The bundle folder does not exist."))
	folder = path
	if not check_document("bundle.json"):
		return false
	meta_bytes = -1
	meta_version = FileAccess.get_sha256(EMBEDDED + "/bundle.json").left(16) if folder == EMBEDDED else ""
	var reader := DrawData.new()
	var manifest := reader.read_object(folder.path_join("bundle.json"))
	if not reader.error.is_empty():
		return fail(reader.error)
	if manifest.size() != 4 or not manifest.has_all(["schema_version", "source_swf_sha256", "scale", "modules"]) or not DrawData.integer(manifest.schema_version) or manifest.schema_version != 1:
		return fail(tr("bundle.json: a v1 manifest is required."))
	if not manifest.source_swf_sha256 is String or not RegEx.create_from_string(r"\A[0-9a-f]{64}\z").search(manifest.source_swf_sha256):
		return fail(tr("bundle.json: invalid SHA-256."))
	if not DrawData.integer(manifest.scale) or int(manifest.scale) not in [1, 2, 4] or not manifest.modules is Dictionary or manifest.modules.is_empty():
		return fail(tr("bundle.json: invalid scale or modules."))
	source_hash = manifest.source_swf_sha256
	scale_factor = int(manifest.scale)
	var selected := [only]
	if only == "combat": selected.append_array(["combat_data", "units", "units_data"])
	if only == "minigames": selected.append("arcade_messages")
	if only == "memory_match": selected.append("arcade_menu")
	if only == "combat" and manifest.modules.has("combat_ui"): selected.append_array(["combat_ui","combat_secret","arcade_menu","screens","ui"])
	if manifest.modules.has("arcade_play"):
		if only in ["minigames","memory_match"]: selected.append_array(["arcade_play","arcade_menu","screens","ui"])
		elif only in ["combat","hub"]: selected.append("arcade_play")
	var reuse: bool = hub != null and hub.folder == path and hub.hub_manifest == manifest
	var accepted := {}
	if reuse:
		indices = hub.indices.duplicate()
		trees = hub.trees.duplicate()
	for name: String in manifest.modules:
		if name not in MODULES:
			return fail(tr("Unknown module: ") + name)
		if name in INDEXED: continue
		if not only.is_empty() and name not in selected: continue
		if reuse and hub.modules.has(name):
			if name == "extra_slots": reserve_template = hub.reserve_template
			if name == "combat_data": combat_data = hub.combat_data
			if name == "gacha_data": gacha_data = hub.gacha_data
			if name == "units_data":
				units_data = hub.units_data
				units_session = hub.units_session
			if name == "presets":
				initial_slots = hub.initial_slots.duplicate()
				preset_clubs = hub.preset_clubs.duplicate()
				initial_objects = hub.initial_objects.duplicate()
			accepted[name] = hub.modules[name]
			continue
		if name == "presets":
			if not read_initial_slots(manifest.modules[name]): return false
		elif name == "extra_slots":
			if not read_reserves(manifest.modules[name]): return false
		elif name == "arcade_messages":
			if not read_arcade_messages(manifest.modules[name]): return false
		elif name == "gacha_data":
			if not read_gacha_data(manifest.modules[name]): return false
		elif name == "units_data":
			if not read_units_data(manifest.modules[name]): return false
		elif name == "combat_data":
			if not read_combat_data(manifest.modules[name]):
				combat_data_error = error
				return false
		elif not check_module(name, manifest.modules[name], session):
			return false
		accepted[name] = manifest.modules[name]
	# Un problema en un modulo autonomo deja los demas en uso.
	for name: String in INDEXED:
		if not manifest.modules.has(name): continue
		if name == "texts" and not only.is_empty() and not accepted.has("arcade_play") and not accepted.has("combat_ui"): continue
		if reuse and hub.modules.has(name):
			set(name,hub.get(name))
			accepted[name] = hub.modules[name]
			continue
		var module: Variant = manifest.modules[name]
		var issue := ""
		if not module is Dictionary or module.size() != 1 or not module.has("index"):
			match name:
				"audio": issue = tr("Invalid audio module definition.")
				"fonts": issue = tr("Invalid fonts module definition.")
				"texts": issue = tr("Invalid text index.")
		elif not check_document(module.index):
			issue = error
			error = ""
		else:
			var bank: RefCounted = INDEXED[name].new()
			issue = bank.call(&"read_index", folder.path_join(module.index), source_hash)
			if issue.is_empty():
				set(name, bank)
				accepted[name] = module
		set(name + "_issue", issue)
	for visual: String in ["ui","screens","arcade_menu","arcade_play","combat_ui","combat_secret","studio","gacha","units"]:
		if texts != null and accepted.has(visual):
			texts_issue = texts.check_leaves(indices[accepted[visual].leaf_assets])
			if not texts_issue.is_empty():
				texts = null
				accepted.erase("texts")
	if fonts != null and texts != null:
		fonts_issue = fonts.load_text_fonts(texts.font_ids)
		if not fonts_issue.is_empty():
			fonts = null
			accepted.erase("fonts")
	if accepted.is_empty():
		for issue: String in [audio_issue, fonts_issue, texts_issue]:
			if not issue.is_empty(): return fail(issue)
	modules = accepted
	if session and not preset_clubs.is_empty() and modules.has("character") and ui_tree("customizer").get("frames",{}).get(26423)==400 and DisplayServer.get_name()!="headless":
		has_compositor = true
		if not DrawData.IOS.enabled:
			preset_compositor = create_compositor(tree_for("actor").path)
			if not preset_compositor: return false
	if only == "hub": hub_manifest = manifest
	return true


func create_compositor(path: String) -> RefCounted:
	var scratch: RefCounted = ClassDB.instantiate(&"CharaEditorSession")
	var binding := bind_native(scratch)
	if not binding.is_empty():
		fail(binding); return null
	var result: Dictionary = scratch.load_timelines("actor", path)
	if result.ok: result = scratch.set_anim_geometry(actor_geometry())
	if not result.ok:
		fail(result.error); return null
	return scratch


func actor_geometry() -> Dictionary:
	var geometry := {}
	var index: DrawData = indices[modules.character.leaf_assets]
	for key: String in index.assets:
		var e: Dictionary = index.assets[key]
		geometry[int(key)] = Rect2(e.offset_x,e.offset_y,e.width,e.height)
	return geometry


func read_gacha_data(module: Variant) -> bool:
	if not module is Dictionary or module.size() != 1 or not module.has("index"): return fail("gacha_data: index")
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if source_hash != FontBank.SOURCE or doc.get("source_swf_sha256") != source_hash: return fail("gacha_data: unsupported source hash")
	if not ClassDB.can_instantiate(&"GachaSession"): return fail(tr("Gacha needs the native extension."))
	var validator: RefCounted = ClassDB.instantiate(&"GachaSession")
	var result: Dictionary = validator.call(&"configure",doc,0)
	if not result.ok: return fail("gacha_data: " + str(result.error))
	gacha_data = doc
	return true


func read_combat_data(module: Variant) -> bool:
	if not module is Dictionary or module.size() != 1 or not module.has("index"): return fail("combat_data: index")
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if source_hash != FontBank.SOURCE: return fail("combat_data: unsupported source hash")
	var issue := preload("res://combat/encounter_data.gd").validate(doc,source_hash)
	if not issue.is_empty(): return fail("combat_data: " + issue)
	combat_data = doc
	return true


func read_units_data(module: Variant) -> bool:
	if not module is Dictionary or module.size() != 1 or not module.has("index"): return fail("units_data: index")
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if source_hash != FontBank.SOURCE or doc.get("source_swf_sha256") != source_hash: return fail("units_data: unsupported source hash")
	if not ClassDB.can_instantiate(&"UnitsSession"): return fail(tr("Units needs the native extension."))
	var validator: RefCounted = ClassDB.instantiate(&"UnitsSession")
	var result: Dictionary = validator.call(&"configure",doc)
	if not result.ok: return fail("units_data: " + str(result.error))
	doc.initial = result.initial
	units_data = doc
	units_session = validator
	return true


func read_initial_slots(module: Variant) -> bool:
	if not module is Dictionary or not module.has("index") or not module.keys().all(func(key): return key in ["index","catalog","objects"]): return fail(tr("presets: invalid index reference."))
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if doc.size() != 3 or not DrawData.integer(doc.get("schema_version")) or doc.schema_version != 1 or doc.get("source_swf_sha256") != source_hash:
		return fail(tr("presets: invalid version or source hash."))
	if not doc.get("slots") is Array or doc.slots.size() != 10: return fail(tr("presets: expected ten ordered slots."))
	var rgb := RegEx.create_from_string(r"\A0x[0-9A-Fa-f]{6}\z")
	for i in doc.slots.size():
		var row: Variant = doc.slots[i]
		if not row is String or row.contains("¦") or row.count("|") != 444: return fail(tr("presets: invalid slot %d.") % (i+1))
		var fields: PackedStringArray = row.split("|")
		if fields[20] != "1": return fail(tr("presets: invalid slot %d.") % (i+1))
		for j in range(10,445):
			var token := fields[j]
			if j < 279:
				if not preset_integer(token):
					return fail(tr("presets: invalid integer at slot %d, field %d.") % [i+1,j])
			elif not rgb.search(token): return fail(tr("presets: invalid RGB at slot %d, field %d.") % [i+1,j])
	var inventory := {}
	if module.has("objects"):
		if not check_document(module.objects): return false
		var objects := reader.read_object(folder.path_join(module.objects))
		if not reader.error.is_empty(): return fail(reader.error)
		if objects.size() != 3 or not DrawData.integer(objects.get("schema_version")) or objects.schema_version != 1 or objects.get("source_swf_sha256") != source_hash or not objects.get("objects") is Array or objects.objects.size() != 30:
			return fail(tr("Invalid object inventory."))
		var numbered := {}
		for i in objects.objects.size(): numbered[str(i+1)] = objects.objects[i]
		if not LocalStore.Entities.decode({LocalStore.Entities.OBJECT:numbered},inventory): return fail(tr("Invalid object inventory."))
	if module.has("catalog") and not read_preset_catalog(module.catalog): return false
	initial_objects = inventory.get(LocalStore.Entities.OBJECT,{})
	initial_slots = PackedStringArray(doc.slots)
	return true


func read_reserves(module: Variant) -> bool:
	if module != {"index":"extra_slots/index.json"}: return fail("extra_slots: index")
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if doc.size() != 4 or not DrawData.integer(doc.get("schema_version")) or doc.schema_version != 1 or source_hash != FontBank.SOURCE or doc.get("source_swf_sha256") != source_hash:
		return fail("extra_slots: unsupported version or source hash")
	if not doc.get("names") is Array or doc.names.size() != 90 or not doc.get("template_tail") is String: return fail("extra_slots: incomplete template")
	var names := {}
	for label: Variant in doc.names:
		if not label is String or label.is_empty() or label.contains("|") or label.contains("¦") or names.has(label): return fail("extra_slots: invalid reserve name")
		names[label] = true
	var fields: PackedStringArray = doc.template_tail.split("|")
	if fields.size() != 444 or doc.template_tail.contains("¦"): return fail("extra_slots: invalid field count or delimiter")
	for i in range(9,278):
		if not preset_integer(fields[i]): return fail("extra_slots: invalid integer at %d" % (i+1))
	var rgb := RegEx.create_from_string(r"\A[0-9A-Fa-f]{6}\z")
	for i in range(278,444):
		if not rgb.search(fields[i]): return fail("extra_slots: invalid RGB at %d" % (i+1))
	reserve_template = doc
	return true


static func preset_integer(token: String) -> bool:
	return token.is_valid_int() and token.length() <= 11 and str(token.to_int()) == token and token.to_int() >= -2147483648 and token.to_int() <= 2147483647


func read_preset_catalog(path: Variant) -> bool:
	if not check_document(path): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(path))
	if not reader.error.is_empty(): return fail(reader.error)
	if doc.size() != 3 or not DrawData.integer(doc.get("schema_version")) or doc.schema_version != 1 or doc.get("source_swf_sha256") != source_hash or not doc.get("clubs") is Array or doc.clubs.size() != 40:
		return fail(tr("Invalid club preset catalog."))
	var rgb := RegEx.create_from_string(r"\A[0-9A-Fa-f]{6}\z")
	for i in doc.clubs.size():
		var club: Variant = doc.clubs[i]
		if not club is Dictionary or not DrawData.integer(club.get("id")) or club.id != i+1 or not club.get("entries") is Array or club.entries.size() != (80 if i == 0 else 10):
			return fail(tr("Invalid club preset catalog."))
		if club.size() != (3 if club.has("name") else 2) or (club.has("name") and (not club.name is String or club.name.is_empty())):
			return fail(tr("Invalid club preset catalog."))
		for j in club.entries.size():
			var row: Variant = club.entries[j]
			var issue := tr("Invalid preset in family %d, position %d.") % [i+1,j+1]
			if not row is Dictionary or row.size() != 2 or not DrawData.integer(row.get("pick")) or row.pick != j+1: return fail(issue)
			if not row.has("code"):
				if row.get("status") != ("randomizer" if i == 0 and j == 0 else "NO VERIFICADO"): return fail(issue)
				continue
			if row.has("status") or (i == 0 and j == 0) or not row.code is String or row.code.contains("¦"): return fail(issue)
			var fields: PackedStringArray = row.code.split("|")
			if fields.size() != 445: return fail(issue)
			for k in range(10,279):
				if not preset_integer(fields[k]): return fail(issue)
			for k in range(279,445):
				if not rgb.search(fields[k]): return fail(issue)
	preset_clubs = doc.clubs
	return true


func read_arcade_messages(module: Variant) -> bool:
	if not module is Dictionary or module.size() != 1 or not module.has("index"): return fail(tr("Invalid text index."))
	if not check_document(module.index): return false
	var reader := DrawData.new()
	var doc := reader.read_object(folder.path_join(module.index))
	if not reader.error.is_empty(): return fail(reader.error)
	if doc.size() != 4 or doc.get("schema_version") != 1 or doc.get("source_swf_sha256") != source_hash: return fail(tr("Invalid text index."))
	for key: String in ["intro","roll"]:
		var count := (6 if key == "intro" else 100) if source_hash == FontBank.SOURCE else 0
		if not doc.get(key) is Array or doc[key].size() != count or not doc[key].all(func(s): return s is String and not s.is_empty()): return fail(tr("Invalid text index."))
	if source_hash == FontBank.SOURCE: arcade_messages = {"intro":doc.intro,"roll":doc.roll}
	return true


func home_issue() -> String:
	for role: String in HOME:
		if not modules.get(HOME[role], {}).get("timelines", {}).has(role):
			return tr("Home needs %s.%s.") % [HOME[role], role]
	return ""


func tree_for(role: String) -> Dictionary:
	return trees[modules[HOME[role]].timelines[role]]


func game_tree(role: String) -> Dictionary:
	return audited_tree("minigames", role, MINIGAMES)


func ui_tree(role: String) -> Dictionary:
	return audited_tree("ui", role, UI_ROOTS)


func studio_tree(role: String) -> Dictionary:
	return audited_tree("studio", role, STUDIO)


func gacha_tree(role: String) -> Dictionary:
	return audited_tree("gacha", role, GACHA)


func units_tree(role: String) -> Dictionary:
	return audited_tree("units", role, UNITS)


static func placements(tree: Dictionary, id: int, frame := 1) -> Array:
	if frame == 1: return tree.get("layout", {}).get(id, [])
	var states: Array = tree.get("frame_layout", {}).get(id, [])
	return states[frame-1] if frame > 0 and frame <= states.size() else []


static func placement_matrix(p: Dictionary) -> Transform2D:
	var m: Dictionary = p.matrix
	return Transform2D(Vector2(m.a, m.b), Vector2(m.c, m.d), Vector2(m.tx, m.ty))


func edit_box(id: int, transform: Transform2D) -> Rect2:
	if texts == null: return Rect2()
	var row: Dictionary = texts.entries.get(id,{})
	if row.get("tag") != "DefineEditText": return Rect2()
	var b: Array = row.bounds
	return transform * Rect2(b[0],b[1],b[2]-b[0],b[3]-b[1])


func hit_rect(tree: Dictionary, p: Dictionary, frame := 1, ancestors := [], module := "ui") -> Rect2:
	var id := int(p.symbolId)
	if id in ancestors: return Rect2()
	var index: DrawData = indices[modules[module].leaf_assets]
	var entry: Dictionary = index.assets.get(str(id), {})
	var box := Rect2()
	if not entry.is_empty():
		box = Rect2(entry.offset_x, entry.offset_y, entry.width, entry.height)
	else:
		for child: Dictionary in placements(tree, id, frame):
			if child.get("visible") == false: continue
			var r := hit_rect(tree, child, 1, ancestors + [id], module)
			if r.has_area(): box = box.merge(r) if box.has_area() else r
	return placement_matrix(p) * box if box.has_area() else Rect2()


func combat_tree(role: String) -> Dictionary:
	return audited_tree("combat", role, COMBAT)


func audited_tree(module: String, role: String, roots: Dictionary) -> Dictionary:
	var tree: Dictionary = trees.get(modules.get(module, {}).get("timelines", {}).get(role, ""), {})
	return tree if roots.has(role) and tree.get("root") == roots[role] else {}


func game_plate() -> DrawData:
	var module: Dictionary = modules.get("minigames", {})
	if module.get("leaf_roots", {}).get("whack_usagi_backplate") != PLATE:
		return null
	var index: DrawData = indices[module.leaf_assets]
	var key := str(PLATE)
	if DrawData.IOS.enabled:
		var plate := DrawData.new()
		plate.use_index(index)
		index = plate
	if not index.textures.has(key) and not index.missing.has(key):
		index.load_leaf(folder.path_join(module.leaf_assets).get_base_dir(), key)
	if DrawData.IOS.enabled and not index.textures.has(key):
		error = index.missing.get(key, index.error)
		return null
	return index


func scene_leaf(module: String, tree: Dictionary, id: int) -> Texture2D:
	if not tree.get("leaves", []).has(id): return null
	var relative: String = modules[module].leaf_assets
	var index: DrawData = indices[relative]
	var key := str(id)
	var texture := index.direct_leaf(folder.path_join(relative).get_base_dir(), key)
	if texture == null: error = index.missing.get(key, index.error)
	return texture


func prepare(role: String, draw: Dictionary) -> DrawData:
	return prepare_module(HOME[role], draw)


func prepare_module(module: String, draw: Dictionary) -> DrawData:
	var relative: String = modules[module].leaf_assets
	var data := DrawData.new()
	data.use_index(indices[relative])
	if module in ["ui", "screens", "arcade_menu", "arcade_play", "minigames", "memory_match", "combat", "combat_ui", "combat_secret", "studio", "gacha", "units"] and texts != null:
		data.text_bank = texts
		data.font_bank = fonts
	if data.prepare_draw_list(folder.path_join(relative).get_base_dir(), draw,false,mod_manager()) and not data.missing.is_empty():
		for commands: Array in [data.items] + data.masks:
			for command: Dictionary in commands:
				if command.has("mod_resource"): continue
				var id := str(int(command.symbol_id))
				if data.missing.has(id):
					data.error = str(data.missing[id])
					return data
	return data
