extends Control


@onready var _animation = $Animation


func _ready() -> void:
	_animation.play("fade_in")
	await _animation.animation_finished


func _on_start_button_pressed() -> void:
	_animation.play("fade_out")
	await _animation.animation_finished
	get_tree().change_scene_to_file("res://scenes/game.tscn")


func _on_options_button_pressed() -> void:
	pass


func _on_exit_button_pressed() -> void:
	await $InstallClickSFX.click_sfx.finished
	get_tree().quit()
