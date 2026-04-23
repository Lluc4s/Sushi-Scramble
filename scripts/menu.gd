extends CanvasLayer
class_name Menu
signal close_button_presssed
signal restart_button_presssed
signal quit_button_presssed

enum MODE {
	PAUSE,
	GAME_OVER
}

@onready var _background_color_rect = $BackgroundColorRect
@onready var _menu_panel = $MenuPanel
@onready var _title = $MenuPanel/Title
@onready var _SFX_BUS_ID = AudioServer.get_bus_index("SFX")
@onready var _MUSIC_BUS_ID = AudioServer.get_bus_index("Music")


func _ready() -> void:
	# Sync sliders to whatever the buses are currently set to in the editor
	$MenuPanel/ContentsContainer/VolumeSliders/MusicVolumeSlider.set_value_no_signal(AudioServer.get_bus_volume_db(_MUSIC_BUS_ID))
	$MenuPanel/ContentsContainer/VolumeSliders/SFXVolumeSlider.set_value_no_signal(AudioServer.get_bus_volume_db(_SFX_BUS_ID))


func show_mode(mode: MODE) -> void:
	match mode:
		MODE.PAUSE:
			_title.text = "Pause"
		MODE.GAME_OVER:
			_title.text = "Game Over!"
	$MenuPanel/CloseButton.visible = true if mode == MODE.PAUSE else false
	$MenuPanel/ContentsContainer/VolumeSliders.visible = true if mode == MODE.PAUSE else false
	$MenuPanel/ContentsContainer/Score.visible = true if mode == MODE.GAME_OVER else false
	await _fade_in_show()


func set_score_value(score: int) -> void:
	$MenuPanel/ContentsContainer/Score/ScoreValue.text = str(score)


func _fade_in_show() -> void:
	_background_color_rect.modulate.a = 0.0
	_menu_panel.modulate.a = 0.0
	show()
	var tween = create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(_background_color_rect, "modulate:a", 1.0, 0.4)
	tween.tween_property(_menu_panel, "modulate:a", 1.0, 0.4)
	await tween.finished

func _fade_out_hide() -> void:
	var tween = create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(_background_color_rect, "modulate:a", 0.0, 0.4)
	tween.tween_property(_menu_panel, "modulate:a", 0.0, 0.4)
	await tween.finished
	hide()


func _on_close_button_pressed() -> void:
	await _fade_out_hide()
	emit_signal("close_button_presssed")


func _on_restart_button_pressed() -> void:
	await _fade_out_hide()
	emit_signal("restart_button_presssed")


func _on_quit_button_pressed() -> void:
	await _fade_out_hide()
	emit_signal("quit_button_presssed")


func _on_yes_button_pressed() -> void:
	await _fade_out_hide()
	emit_signal("tutorial", true)


func _on_no_button_pressed() -> void:
	await _fade_out_hide()
	emit_signal("tutorial", false)


func _on_music_volume_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(_MUSIC_BUS_ID, value)
	AudioServer.set_bus_mute(_MUSIC_BUS_ID, value == -20)


func _on_sfx_volume_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(_SFX_BUS_ID, value)
	AudioServer.set_bus_mute(_SFX_BUS_ID, value == -20)
