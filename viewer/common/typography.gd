extends Node
# Gestor tipográfico: instala el tema global y le aplica las fuentes del bundle por rol.
# Sin módulo `fonts` todo el texto usa la tipografía nativa con el mismo tema.

const Bank = preload("res://common/font_bank.gd")
const GachaTheme = preload("res://common/gacha_dot_theme.gd")

var theme: Theme
var bank: Bank


func _enter_tree() -> void:
	theme = GachaTheme.build()
	get_tree().root.theme = theme
	get_tree().scene_changed.connect(enable_scaled_text)


func enable_scaled_text() -> void:
	var scene := get_tree().current_scene as CanvasItem
	if scene != null: scene.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED


func bind(source: Bank) -> void:
	if source == bank: return
	if bank != null:
		# Shaped runs still refer to the old font RIDs until the queued UI layout completes.
		retire_after_layout(bank)
	bank = source
	GachaTheme.set_fonts(theme, bank.fonts if bank != null else {})


func retire_after_layout(_previous: Bank) -> void:
	var tree := get_tree()
	await tree.process_frame
	await tree.process_frame


func clear() -> void:
	bind(null)


# Fuente de un rol de spec/fonts.md; null cuando el bundle no la trae.
func font(role: String) -> Font:
	return bank.fonts.get(role) if bank != null else null


func _exit_tree() -> void:
	if get_tree().root.theme == theme: get_tree().root.theme = null
	bank = null
	theme = null
