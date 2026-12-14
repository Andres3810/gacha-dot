extends Node2D


func _ready() -> void:
	var screen := get_parent() as Control
	screen.resized.connect(fit)
	fit()


func fit() -> void:
	# A Node2D shields the backdrop from its screen's Container layout.
	$Sky.size = (get_parent() as Control).size
