extends ScrollContainer

const Navigation = preload("res://hub/navigation.gd")
const SafeArea = preload("res://common/safe_area.gd")
const Bundle = preload("res://common/bundle.gd")
const AudioManager = preload("res://common/audio_manager.gd")
const Typography = preload("res://common/typography.gd")
var bundle := Bundle.new()
var session: RefCounted
var store: RefCounted
var passing_audio := false
var animation_time := 0.0
@onready var audio: AudioManager = get_node("/root/ViewerAudio")
@onready var fonts: Typography = get_node("/root/ViewerFonts")


func _ready() -> void:
	if Navigation.inspector_at_launch(get_tree()):
		Navigation.open_inspector.call_deferred(get_tree())
		return
	Navigation.load_native_if_present()
	var available := Navigation.can_use(&"CharaEngine")
	if available and session == null:
		var path := bundle.recalled_folder()
		if not path.is_empty(): bundle.read_modules(path,null,"hub")
	audio.bind(bundle.audio)
	fonts.bind(bundle.fonts)
	audio.play_context("home","title")
	%Status.text = tr("Ready to play.") if available else tr("Some activities are unavailable.")
	if not bundle.error.is_empty(): %Status.text = preload("res://common/player_message.gd").problem(bundle.error,"Could not load game data. Select another folder.")
	SafeArea.mount(self, SafeArea.FORM)
	if SafeArea.IOS.enabled: %Quit.hide()
	else:
		add_mode("Character Inspector", Navigation.INSPECTOR, true)
		%Quit.pressed.connect(get_tree().quit)
	add_mode("Home", Navigation.HOME, true)
	Navigation.add_games(%Modes, available)
	show()


func _exit_tree() -> void:
	if not passing_audio:
		audio.clear()
		fonts.clear()


func add_mode(title: String, path: String, enabled: bool) -> void:
	var button := Navigation.new()
	button.text = title
	button.destination = path
	button.disabled = not enabled
	%Modes.add_child(button)
