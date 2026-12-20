extends MarginContainer

const Bundle = preload("res://common/bundle.gd")
const PlayerMessage = preload("res://common/player_message.gd")
const UIClips = preload("res://common/ui_clips.gd")
const Navigation = preload("res://hub/navigation.gd")
const EXTENSION := Navigation.EXTENSION
const AudioManager = preload("res://common/audio_manager.gd")
const Typography = preload("res://common/typography.gd")
const ProfileEconomy = preload("res://common/profile_economy.gd")
const Numbers = preload("res://common/number_format.gd")
@onready var audio: AudioManager = get_node("/root/ViewerAudio")
@onready var fonts: Typography = get_node("/root/ViewerFonts")
@onready var economy: ProfileEconomy = ProfileEconomy.for_tree(get_tree())

var bundle := Bundle.new()
var skin := UIClips.new()
var session: RefCounted
var plate_view: TextureRect
const SafeArea = preload("res://common/safe_area.gd")
const ArcadePlane = preload("res://minigames/arcade_plane.gd")
var plane: ArcadePlane


func _enter_tree() -> void:
	SafeArea.mount(self, Vector2.ZERO, false, $Column)
	if SafeArea.IOS.enabled and has_node("%Seed"): %Seed.hide()


func recover_controls() -> void:
	if SafeArea.IOS.enabled and is_instance_valid(plane):
		plane.hide()
		$Column.show()


func open_plane(game: String) -> bool:
	var candidate := ArcadePlane.new()
	add_child(candidate)
	if not candidate.setup(self,bundle,game):
		candidate.free(); return false
	plane = candidate
	return true


func open_arcade(type: StringName, music: String) -> bool:
	Navigation.load_native_if_present()
	if not Navigation.can_use(type):
		%Start.disabled = true
		%HUD.text = tr("This mini game is unavailable.")
		return false
	session = ClassDB.instantiate(type)
	if not economy.issue.is_empty():
		%Start.disabled = true
		%HUD.text = PlayerMessage.problem(economy.issue,"Account progress and records are unavailable.")
		return false
	if bundle.modules.is_empty() and Navigation.can_use(&"CharaEngine"):
		var path := bundle.recalled_folder()
		if not path.is_empty(): bundle.open_games(path)
	audio.bind(bundle.audio)
	fonts.bind(bundle.fonts)
	audio.play_context("arcade",music)
	if not bundle.error.is_empty() or not bundle.audio_issue.is_empty():
		%ArtNotice.text = PlayerMessage.problem(bundle.error,"Some artwork is unavailable.") if not bundle.error.is_empty() else PlayerMessage.problem(bundle.audio_issue,"Sound unavailable.")
		%ArtNotice.show()
	if not bundle.modules.has("minigames"): return false
	skin.bind(bundle)
	return true


func paint(host: Control, role: String, frame := 1, overrides := [], registered := false) -> bool:
	if skin.bundle == null: return false
	var ok := skin.game_paint(host, role, frame, overrides, registered)
	if not ok:
		%ArtNotice.text = PlayerMessage.problem(", ".join(skin.issues.values()),"Some artwork is unavailable.")
		%ArtNotice.show()
	return ok


func pose(role: String, label: String, symbol := 0) -> int:
	var tree := bundle.game_tree(role)
	return tree.get("labels", {}).get(symbol if symbol else tree.get("root", 0), {}).get(label, 0)


func plate(host: TextureRect, registered := false) -> void:
	var index := bundle.game_plate()
	if index == null: return
	var key := str(Bundle.PLATE)
	host.texture = index.textures.get(key)
	if host.texture == null:
		%ArtNotice.text = PlayerMessage.problem(str(index.missing.get(key)),"Some artwork is unavailable.")
		%ArtNotice.show()
		return
	plate_view = host
	host.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	$Backdrop/Sky/Art.texture = host.texture
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	host.material = mat
	if registered:
		host.position = index.leaf_transform(key).origin
		host.size = host.texture.get_size() / index.density(index.assets[key])
	host.show()


func _exit_tree() -> void:
	audio.clear()
	fonts.clear()
	if is_instance_valid(plate_view): plate_view.texture = null
	plate_view = null
	skin.clear()
	bundle = null
	session = null
