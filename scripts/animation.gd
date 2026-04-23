extends AnimationPlayer


@onready var color_rect = $ColorRect
@onready var label = $Label


func _ready() -> void:
	color_rect.modulate = Color(1, 1, 1, 1)
	color_rect.visible = true
	label.visible = false
