extends GutTest


const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"

var main_menu: Control


# ─────────────────────────────────────────────────────────────
# Setup / Teardown
# ─────────────────────────────────────────────────────────────
func before_each() -> void:
	main_menu = _make_main_menu()
	add_child_autofree(main_menu)
	# Wait a frame so @onready vars resolve and _ready runs
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────
func _make_main_menu() -> Control:
	var scene := load(MAIN_MENU_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update MAIN_MENU_SCENE_PATH" %
		MAIN_MENU_SCENE_PATH)
	var mm := scene.instantiate() as Control
	# Silence the autoplaying background music so tests run quietly
	# and don't depend on the Music bus existing.
	var bgm := mm.get_node_or_null("BackgroundMusic") as AudioStreamPlayer
	if bgm:
		bgm.autoplay = false
		bgm.stream = null
	return mm


func _animation_player() -> AnimationPlayer:
	return main_menu.get_node("Animation") as AnimationPlayer


func _signal_connects_to(sig: Signal, method_name: String) -> bool:
	for conn in sig.get_connections():
		if conn["callable"].get_method() == method_name:
			return true
	return false


# ─────────────────────────────────────────────────────────────
# _ready()
# ─────────────────────────────────────────────────────────────
func test_ready_plays_fade_in_animation() -> void:
	assert_eq(_animation_player().current_animation, "fade_in",
		"_ready should play 'fade_in' animation")
	assert_true(_animation_player().is_playing(),
		"AnimationPlayer should be playing after _ready")


# ─────────────────────────────────────────────────────────────
# _on_start_button_pressed()
#
# We deliberately do NOT await the function. Awaiting would let it
# reach get_tree().change_scene_to_file(), which would derail the
# test runner. Instead we let the function suspend at its internal
# `await _animation.animation_finished` and assert on what happened
# before the await.
# ─────────────────────────────────────────────────────────────
func test_start_button_plays_fade_out_animation() -> void:
	main_menu._on_start_button_pressed()

	assert_eq(_animation_player().current_animation, "fade_out",
		"_on_start_button_pressed should play 'fade_out' animation")
	assert_true(_animation_player().is_playing(),
		"AnimationPlayer should be playing fade_out")

	# Stop the animation so the suspended coroutine never resumes
	# and triggers change_scene_to_file. stop() does not emit
	# animation_finished, so this is safe.
	_animation_player().stop()


# ─────────────────────────────────────────────────────────────
# Button wiring (sanity check on the .tscn)
# ─────────────────────────────────────────────────────────────
func test_start_button_is_connected() -> void:
	var btn: Button = main_menu.get_node("ButtonsContainer/StartButton")
	assert_true(_signal_connects_to(btn.pressed, "_on_start_button_pressed"),
		"StartButton.pressed should be connected to _on_start_button_pressed")


func test_exit_button_is_connected() -> void:
	var btn: Button = main_menu.get_node("ButtonsContainer/ExitButton")
	assert_true(_signal_connects_to(btn.pressed, "_on_exit_button_pressed"),
		"ExitButton.pressed should be connected to _on_exit_button_pressed")
