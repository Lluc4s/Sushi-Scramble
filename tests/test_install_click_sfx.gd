extends GutTest
# Tests for install_click_sfx.gd
#
# InstallClickSFX has a scene — we instantiate it instead of building a
# FakeAudio stub. The scene bundles the script's node with its $ClickSFX
# child (an AudioStreamPlayer), so @onready resolves naturally.
#
# To avoid actually playing audio during tests, we clear the stream on
# the ClickSFX player. Calling play() on a player with no stream is a
# no-op rather than an error.
#
# _ready() walks get_parent() to find buttons. That means we must add
# the installer as a child of the parent we're testing — which parents
# must exist in the scene tree BEFORE the installer is added so _ready
# can see them.
#
# Adjust INSTALL_CLICK_SFX_SCENE_PATH if yours lives elsewhere.


const INSTALL_CLICK_SFX_SCENE_PATH := "res://scenes/install_click_sfx.tscn"


func _make_installer() -> Node:
	var scene := load(INSTALL_CLICK_SFX_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update INSTALL_CLICK_SFX_SCENE_PATH" %
		INSTALL_CLICK_SFX_SCENE_PATH)
	var installer: Node = scene.instantiate()
	# Blank out the audio stream so play() during tests is silent and safe.
	var audio: AudioStreamPlayer = installer.get_node("ClickSFX")
	audio.stream = null
	return installer


# Helper: set up a parent tree, then drop the installer in. The installer's
# _ready walks `get_parent()`, so the tree under `parent` must already be
# populated before we call `parent.add_child(installer)`.
func _install_into(parent: Node) -> Node:
	var installer = _make_installer()
	parent.add_child(installer)
	return installer


# ==================================================================
# _connect_all_buttons — direct children
# ==================================================================

func test_connects_direct_button_child():
	var parent = Control.new()
	add_child_autofree(parent)
	var button = Button.new()
	parent.add_child(button)

	_install_into(parent)

	assert_eq(button.pressed.get_connections().size(), 1,
		"Button should have exactly one listener wired up")


func test_connects_multiple_sibling_buttons():
	var parent = Control.new()
	add_child_autofree(parent)
	var b1 = Button.new()
	var b2 = Button.new()
	var b3 = Button.new()
	parent.add_child(b1)
	parent.add_child(b2)
	parent.add_child(b3)

	_install_into(parent)

	for b in [b1, b2, b3]:
		assert_eq(b.pressed.get_connections().size(), 1,
			"Each sibling button should be connected")


# ==================================================================
# _connect_all_buttons — recursion
# ==================================================================

func test_connects_deeply_nested_buttons():
	# Heart of the recursion test: a button three levels down should
	# still be wired up.
	var root = Control.new()
	add_child_autofree(root)
	var mid = VBoxContainer.new()
	root.add_child(mid)
	var inner = MarginContainer.new()
	mid.add_child(inner)
	var deep_button = Button.new()
	inner.add_child(deep_button)

	_install_into(root)

	assert_eq(deep_button.pressed.get_connections().size(), 1,
		"A button nested three levels deep must still be connected")


func test_connects_buttons_at_mixed_depths():
	# Shallow and deep buttons in the same tree should both get connected.
	var root = Control.new()
	add_child_autofree(root)
	var shallow_btn = Button.new()
	root.add_child(shallow_btn)
	var nested = VBoxContainer.new()
	root.add_child(nested)
	var deep_btn = Button.new()
	nested.add_child(deep_btn)

	_install_into(root)

	assert_eq(shallow_btn.pressed.get_connections().size(), 1)
	assert_eq(deep_btn.pressed.get_connections().size(), 1)


# ==================================================================
# _connect_all_buttons — non-Button nodes are skipped
# ==================================================================

func test_ignores_non_button_children():
	# Labels, TextureRects, etc. must not get connected. The test is
	# really "does the walker not crash on non-Button children".
	var parent = Control.new()
	add_child_autofree(parent)
	parent.add_child(Label.new())
	parent.add_child(TextureRect.new())
	parent.add_child(ColorRect.new())

	_install_into(parent)

	pass_test("Non-Button children were walked without error")


func test_empty_parent_subtree_is_safe():
	# An InstallClickSFX whose parent has no children at all should _ready
	# cleanly — no crash, no connections made.
	var parent = Control.new()
	add_child_autofree(parent)
	_install_into(parent)
	pass_test("Empty subtree walked without error")


# ==================================================================
# _connect_all_buttons — subclasses of Button
# ==================================================================

func test_connects_button_subclasses():
	# CheckBox, OptionButton, etc. extend Button. They should all be
	# caught by the `if node is Button` check.
	var parent = Control.new()
	add_child_autofree(parent)
	var check = CheckBox.new()  # CheckBox extends Button
	var option = OptionButton.new()  # OptionButton extends Button
	parent.add_child(check)
	parent.add_child(option)

	_install_into(parent)

	assert_eq(check.pressed.get_connections().size(), 1,
		"CheckBox (a Button subclass) should get connected")
	assert_eq(option.pressed.get_connections().size(), 1,
		"OptionButton (a Button subclass) should get connected")


# ==================================================================
# End-to-end: button press reaches the audio player
# ==================================================================

func test_button_press_triggers_click_sfx_handler():
	# We can't easily observe audio playback (stream is null in tests).
	# Instead we observe that the handler is reachable: pressing the
	# button causes the `pressed` signal's bound callable to fire. We
	# use `get_connections` again but verify the target is the installer.
	var parent = Control.new()
	add_child_autofree(parent)
	var button = Button.new()
	parent.add_child(button)

	var installer = _install_into(parent)

	var connections = button.pressed.get_connections()
	assert_eq(connections.size(), 1)
	var connection = connections[0]
	# In Godot 4, connection.callable.get_object() returns the receiver.
	assert_eq(connection.callable.get_object(), installer,
		"The button's connection should target the installer's handler")
	assert_eq(connection.callable.get_method(), "_on_button_pressed",
		"The connection should bind to _on_button_pressed")
