extends GutTest


const MENU_SCENE_PATH := "res://scenes/menu.tscn"


func _make_menu() -> Menu:
	var scene := load(MENU_SCENE_PATH) as PackedScene
	assert_not_null(scene, "Could not load %s — update MENU_SCENE_PATH" % MENU_SCENE_PATH)
	var menu: Menu = scene.instantiate()
	add_child_autofree(menu)  # triggers _ready
	return menu


# ------------------------------------------------------------------
# set_score_value
# ------------------------------------------------------------------

func test_set_score_value_writes_to_label():
	var menu = _make_menu()
	menu.set_score_value(1234)
	var label: Label = menu.get_node("MenuPanel/ContentsContainer/Score/ScoreValue")
	assert_eq(label.text, "1234")


# ------------------------------------------------------------------
# show_mode - synchronous state changes
# ------------------------------------------------------------------
# show_mode awaits a tween at the end. We don't await it; instead we inspect
# state right after calling (the coroutine yields at the tween). This means
# the synchronous prefix has already run, which is what we want to verify.

func test_show_mode_pause_sets_title():
	var menu = _make_menu()
	menu.show_mode(Menu.MODE.PAUSE)  # returns a coroutine we ignore
	var title: Label = menu.get_node("MenuPanel/Title")
	assert_eq(title.text, "Pause")


func test_show_mode_game_over_sets_title():
	var menu = _make_menu()
	menu.show_mode(Menu.MODE.GAME_OVER)
	var title: Label = menu.get_node("MenuPanel/Title")
	assert_eq(title.text, "Game Over!")


func test_show_mode_pause_shows_close_and_volume_hides_score():
	var menu = _make_menu()
	menu.show_mode(Menu.MODE.PAUSE)
	assert_true(menu.get_node("MenuPanel/CloseButton").visible)
	assert_true(menu.get_node("MenuPanel/ContentsContainer/VolumeSliders").visible)
	assert_false(menu.get_node("MenuPanel/ContentsContainer/Score").visible)


func test_show_mode_game_over_hides_close_and_volume_shows_score():
	var menu = _make_menu()
	menu.show_mode(Menu.MODE.GAME_OVER)
	assert_false(menu.get_node("MenuPanel/CloseButton").visible)
	assert_false(menu.get_node("MenuPanel/ContentsContainer/VolumeSliders").visible)
	assert_true(menu.get_node("MenuPanel/ContentsContainer/Score").visible)


# ------------------------------------------------------------------
# Volume sliders
# ------------------------------------------------------------------
# These handlers poke the AudioServer directly. Since buses may not exist
# during tests (bus indices would be -1), we guard each test by checking
# the bus exists and skipping otherwise.

func test_music_volume_slider_sets_bus_volume_if_bus_exists():
	var menu = _make_menu()
	var bus_id = AudioServer.get_bus_index("Music")
	if bus_id == -1:
		pending("Music bus not configured in test environment")
		return
	menu._on_music_volume_slider_value_changed(-10.0)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus_id), -10.0, 0.01)


func test_music_volume_minus_20_mutes_bus():
	# The code mutes the bus when the slider reads exactly -20.
	var menu = _make_menu()
	var bus_id = AudioServer.get_bus_index("Music")
	if bus_id == -1:
		pending("Music bus not configured in test environment")
		return
	menu._on_music_volume_slider_value_changed(-20.0)
	assert_true(AudioServer.is_bus_mute(bus_id),
		"Sliding to -20 should mute the music bus")
	# Restore for other tests.
	AudioServer.set_bus_mute(bus_id, false)


# ------------------------------------------------------------------
# MODE enum
# ------------------------------------------------------------------

func test_mode_enum_has_pause_and_game_over():
	assert_has(Menu.MODE.keys(), "PAUSE")
	assert_has(Menu.MODE.keys(), "GAME_OVER")
