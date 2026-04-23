extends GutTest
# Tests for hud.gd
#
# HUD is a Panel with many @onready children. For unit testing we:
#   1. Construct the script with `.new()` (which does NOT call _ready).
#   2. Manually inject stub Label nodes at the paths HUD expects.
#   3. Call public methods and inspect state.
#
# This approach exercises real logic (score accumulation, life loss, game-over
# signal emission) without needing the actual .tscn file.

const HUD_SCENE_PATH = "res://scenes/hud.tscn"

# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------

func _make_hud() -> HUD:
	var scene := load(HUD_SCENE_PATH) as PackedScene
	assert_not_null(scene, "Could not load %s — update HUD_SCENE_PATH" % HUD_SCENE_PATH)
	var hud: HUD = scene.instantiate()
	add_child_autofree(hud)
	# _ready runs on add_child(), which calls reset() — state is initialised.
	return hud


# ------------------------------------------------------------------
# reset()
# ------------------------------------------------------------------

func test_reset_zeros_state():
	var hud = _make_hud()
	hud._score = 999
	hud._total_wait_time = 42.0
	hud.orders_served = 5
	hud.orders_failed = 3
	hud.reset()
	assert_eq(hud._score, 0)
	assert_eq(hud._total_wait_time, 0.0)
	assert_eq(hud.orders_served, 0)
	assert_eq(hud.orders_failed, 0)


func test_reset_restores_full_hearts():
	var hud = _make_hud()
	hud.orders_failed = 3
	hud.reset()
	var lives_label: Label = hud.get_node("MarginContainer/HBoxContainer/Lives/Box/Value")
	assert_eq(lives_label.text, "❤️❤️❤️❤️❤️", "Reset should show all 5 full hearts")


# ------------------------------------------------------------------
# add_score / increment_orders_served
# ------------------------------------------------------------------

func test_add_score_accumulates():
	var hud = _make_hud()
	hud.add_score(100)
	hud.add_score(50)
	assert_eq(hud._score, 150)
	var score_label: Label = hud.get_node("MarginContainer/HBoxContainer/Score/Box/Value")
	assert_eq(score_label.text, "150")


func test_add_score_accepts_negative():
	# calculate_score() can return penalised values; HUD must not clamp.
	var hud = _make_hud()
	hud.add_score(100)
	hud.add_score(-30)
	assert_eq(hud._score, 70)


func test_increment_orders_served_updates_label():
	var hud = _make_hud()
	hud.increment_orders_served()
	hud.increment_orders_served()
	assert_eq(hud.orders_served, 2)
	var served_label: Label = hud.get_node("MarginContainer/HBoxContainer/VBoxContainer/OrderServed/Value")
	assert_eq(served_label.text, "2")


# ------------------------------------------------------------------
# Lives & game over
# ------------------------------------------------------------------

func test_life_loss_removes_one_heart():
	var hud = _make_hud()
	hud.increment_orders_failed()
	var lives_label: Label = hud.get_node("MarginContainer/HBoxContainer/Lives/Box/Value")
	assert_eq(lives_label.text, "❤️❤️❤️❤️🖤")


func test_game_over_signal_on_five_failures():
	var hud = _make_hud()
	watch_signals(hud)
	for i in range(4):
		hud.increment_orders_failed()
	assert_signal_emit_count(hud, "game_over", 0, "Should not emit before 5th failure")
	hud.add_score(42)  # so we can verify the payload carries the current score
	hud.increment_orders_failed()
	assert_signal_emit_count(hud, "game_over", 1)
	assert_signal_emitted_with_parameters(hud, "game_over", [42])

# ------------------------------------------------------------------
# get_total_orders
# ------------------------------------------------------------------

func test_get_total_orders_sums_served_and_failed():
	var hud = _make_hud()
	hud.increment_orders_served()
	hud.increment_orders_served()
	hud.increment_orders_failed()
	assert_eq(hud.get_total_orders(), 3)


# ------------------------------------------------------------------
# Time formatting
# ------------------------------------------------------------------

func test_format_time_below_one_minute():
	var hud = _make_hud()
	assert_eq(hud._format_time(0.0), "00:00")
	assert_eq(hud._format_time(5.9), "00:05")  # floored
	assert_eq(hud._format_time(59.0), "00:59")


func test_format_time_crosses_minute_boundary():
	var hud = _make_hud()
	assert_eq(hud._format_time(60.0), "01:00")
	assert_eq(hud._format_time(125.5), "02:05")


func test_update_time_elapsed_formats_into_label():
	var hud = _make_hud()
	hud.update_time_elapsed(90.0)
	var time_label: Label = hud.get_node("MarginContainer/HBoxContainer/TimeElapsed/Box/Value")
	assert_eq(time_label.text, "01:30")


# ------------------------------------------------------------------
# Pause signal
# ------------------------------------------------------------------

func test_pause_signal_emits():
	var hud = _make_hud()
	watch_signals(hud)
	hud._on_pause_button_pressed()
	assert_signal_emitted(hud, "pause_button_pressed")


# ------------------------------------------------------------------
# Known bug guard
# ------------------------------------------------------------------

func test_add_wait_time_division_has_operator_precedence_bug():
	# The current line is:
	#   "%.2f" % (_total_wait_time / orders_served + orders_failed)
	# which is parsed as: (_total_wait_time / orders_served) + orders_failed
	# That's almost certainly a bug — the intent is to divide by
	# (orders_served + orders_failed). We pin the current (buggy) behaviour so
	# the fix, when it happens, will be deliberate.
	var hud = _make_hud()
	hud.orders_served = 2
	hud.orders_failed = 3
	hud.add_wait_time(10.0)  # _total_wait_time becomes 10.0
	var avg_label: Label = hud.get_node("MarginContainer/HBoxContainer/VBoxContainer/AvgWaitTime/Value")
	# Buggy: 10/2 + 3 = 8.00
	# Intended: 10 / (2+3) = 2.00
	assert_eq(avg_label.text, "8.00",
		"If this now reads '2.00' the parenthesisation was fixed — update the test.")


func test_add_wait_time_first_call_divides_by_zero():
	# game.gd calls hud.add_wait_time() BEFORE increment_orders_served/failed,
	# so on the very first finished order, orders_served == 0 and we divide
	# by zero. In GDScript `10.0 / 0` gives `inf`, which the %.2f format
	# would render as "inf". This test records the current behaviour so a
	# future fix (e.g. guarding with an if-check) is deliberate.
	var hud = _make_hud()
	# orders_served and orders_failed start at 0 after _ready/reset.
	hud.add_wait_time(10.0)
	var avg_label: Label = hud.get_node("MarginContainer/HBoxContainer/VBoxContainer/AvgWaitTime/Value")
	# 10.0 / 0 + 0 -> inf -> "inf"
	assert_eq(avg_label.text, "inf",
		"First call divides 10.0 by orders_served=0. Bug or by design?")
