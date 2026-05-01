extends GutTest


const GAME_SCENE_PATH := "res://scenes/game.tscn"

var _game: Game


# ─────────────────────────────────────── Setup / Teardown ───────────────────────────────────────
func before_each() -> void:
	# Ensure tree isn't paused from a previous test that exercised pause/game-over
	get_tree().paused = false

	var scene: PackedScene = load(GAME_SCENE_PATH)
	assert_not_null(scene, "Game scene must load from %s" % GAME_SCENE_PATH)

	_game = scene.instantiate()
	_game.skip_tutorial = true  # bypass the DialogueManager tutorial branch

	# add_child_autofree so GUT cleans up after the test
	add_child_autofree(_game)

	# _ready awaits the fade_in animation, then calls _start_game which awaits the
	# countdown animation. We don't want to wait for the full ~5s countdown in every
	# test, so we just give the engine a few frames to let _ready run, and then
	# in tests that need it we'll force the post-countdown state manually.
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	get_tree().paused = false
	_game = null


# Helper: skip past the fade_in + countdown so _process is enabled and the game
# is in its "running" state. This still awaits real animations but only when
# the test actually depends on the running state.
func _await_game_running() -> void:
	# _ready -> fade_in -> _start_game -> countdown -> set_process(true)
	# We poll until set_process flips on, capped so a broken test fails fast.
	var max_frames := 6000
	var frames := 0
	while not _game.is_processing() and frames < max_frames:
		await get_tree().process_frame
		frames += 1
	assert_true(_game.is_processing(), "Game should be processing after countdown finishes")


# ─────────────────────────────────────── Scene wiring ───────────────────────────────────────
func test_scene_instantiates_with_required_children() -> void:
	assert_not_null(_game.scheduling_manager, "scheduling_manager onready ref should resolve")
	assert_not_null(_game.hud, "hud onready ref should resolve")
	assert_not_null(_game.menu, "menu onready ref should resolve")
	assert_not_null(_game.algorithm_selector, "algorithm_selector onready ref should resolve")
	assert_not_null(_game.animation_player, "animation_player onready ref should resolve")


func test_initial_state_processing_disabled() -> void:
	# In _ready, set_process(false) is called immediately. Even after a couple of
	# frames the fade_in animation is still running, so the game should not yet be
	# running its difficulty/spawn loop.
	# (We grab the state right at the top of before_each's two-frame wait.)
	# Note: by the time this assertion runs, fade_in may have finished and
	# _start_game's countdown may have begun — but countdown takes ~4s so
	# is_processing() should still be false here.
	assert_false(_game.is_processing(), "Game should not be processing during fade/countdown")


func test_initial_difficulty_and_time_zero() -> void:
	assert_eq(_game.time_elapsed, 0.0, "time_elapsed starts at 0")
	assert_eq(_game.difficulty, 0.0, "difficulty starts at 0")


# ─────────────────────────────────────── Algorithm signal wiring ───────────────────────────────────────
func test_algorithm_changed_signal_propagates_to_scheduling_manager() -> void:
	# Emit the selector signal directly — this exercises the connection in game.tscn.
	_game.algorithm_selector.emit_signal("algorithm_changed", Types.ALGORITHM.FCFS)
	await get_tree().process_frame
	assert_eq(
		_game.scheduling_manager.selected_algorithm,
		Types.ALGORITHM.FCFS,
		"SchedulingManager.selected_algorithm should match emitted value"
	)

	_game.algorithm_selector.emit_signal("algorithm_changed", Types.ALGORITHM.SRJF)
	await get_tree().process_frame
	assert_eq(_game.scheduling_manager.selected_algorithm, Types.ALGORITHM.SRJF)


func test_round_robin_quantum_signal_propagates_to_scheduling_manager() -> void:
	_game.algorithm_selector.emit_signal("round_robin_quantum_changed", 3.5)
	await get_tree().process_frame
	assert_eq(
		_game.scheduling_manager.selected_quantum_time,
		3.5,
		"SchedulingManager.selected_quantum_time should match emitted value"
	)


# ─────────────────────────────────────── Order finished → HUD ───────────────────────────────────────
func test_order_finished_served_increments_hud_orders_served() -> void:
	var order := SushiOrder.new(Types.SUSHI.TAMAGO, false, 0.0)
	var orders_served_before: int = _game.hud.orders_served

	_game._on_scheduling_manager_order_finished(order, true)
	await get_tree().process_frame

	assert_eq(
		_game.hud.orders_served,
		orders_served_before + 1,
		"orders_served should increment when is_served=true"
	)
	assert_eq(_game.hud.orders_failed, 0, "orders_failed should not change on a served order")


func test_order_finished_failed_increments_hud_orders_failed() -> void:
	var order := SushiOrder.new(Types.SUSHI.TAMAGO, false, 0.0)
	var orders_failed_before: int = _game.hud.orders_failed

	_game._on_scheduling_manager_order_finished(order, false)
	await get_tree().process_frame

	assert_eq(
		_game.hud.orders_failed,
		orders_failed_before + 1,
		"orders_failed should increment when is_served=false"
	)


func test_order_finished_served_adds_score_to_hud() -> void:
	# Tamago: required_prep_time = 5.0, base_score = 50, no VIP. With remaining_wait_time
	# fresh from _init the wait_time_ratio is 1.0 so we land in the (0.75, 1.0] bucket:
	# multiplier 0.7, bonus -25 → int((50 + 0 - 25) * 0.7) = 17.
	var order := SushiOrder.new(Types.SUSHI.TAMAGO, false, 0.0)
	var expected_score := order.calculate_score()
	assert_gt(expected_score, 0, "Sanity: expected_score should be positive for this fresh order")

	_game._on_scheduling_manager_order_finished(order, true)
	await get_tree().process_frame

	# We can't poke HUD's private _score, but we can check the displayed value.
	var score_label: Label = _game.hud.get_node(
		"MarginContainer/HBoxContainer/Score/Box/Value"
	)
	assert_eq(
		score_label.text,
		str(expected_score),
		"HUD score label should reflect the order's calculated score"
	)


# ─────────────────────────────────────── Pause / Game Over flow ───────────────────────────────────────
func test_pause_button_pauses_tree_and_shows_menu() -> void:
	assert_false(get_tree().paused, "Tree starts unpaused")

	_game._on_hud_pause_button_pressed()
	# show_mode awaits a tween, give it a frame to start
	await get_tree().process_frame

	assert_true(get_tree().paused, "Tree should be paused after pause button pressed")
	assert_true(_game.menu.visible, "Menu should be visible after pause button pressed")


func test_menu_close_unpauses_tree() -> void:
	# Put it into the paused state first
	_game._on_hud_pause_button_pressed()
	await get_tree().process_frame
	assert_true(get_tree().paused)

	_game._on_menu_close_button_presssed()
	await get_tree().process_frame

	assert_false(get_tree().paused, "Tree should be unpaused after menu close signal")


func test_game_over_pauses_tree_and_shows_menu() -> void:
	assert_false(get_tree().paused)

	_game._on_hud_game_over(1234)
	await get_tree().process_frame

	assert_true(get_tree().paused, "Tree should be paused on game over")
	assert_true(_game.menu.visible, "Menu should be visible on game over")

	# Verify the score was passed through to the menu's display
	var score_value: Label = _game.menu.get_node("MenuPanel/ContentsContainer/Score/ScoreValue")
	assert_eq(score_value.text, "1234", "Menu score label should reflect final score")


# ─────────────────────────────────────── Spawning behaviour ───────────────────────────────────────
func test_spawn_single_adds_one_order_when_arrival_below_cap() -> void:
	var arrival = _game.scheduling_manager.arrival_orders
	var before = arrival.count()
	# Precondition: the arrival list shouldn't already be at/over the spawn cap
	assert_lt(before, 4, "Test precondition: arrival_orders should be below 4 at start")

	_game._spawn_single()
	await get_tree().process_frame

	assert_eq(arrival.count(), before + 1, "_spawn_single should add exactly one order")


func test_spawn_single_does_nothing_when_arrival_full() -> void:
	# Fill arrival_orders up to 4
	for i in range(4):
		_game.scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, false, 0.0))
	await get_tree().process_frame

	var before = _game.scheduling_manager.arrival_orders.count()
	assert_eq(before, 4, "Setup: arrival_orders should be full at 4")

	_game._spawn_single()
	await get_tree().process_frame

	assert_eq(
		_game.scheduling_manager.arrival_orders.count(),
		before,
		"_spawn_single should not add when arrival count >= 4"
	)


func test_spawn_burst_does_nothing_when_space_too_small() -> void:
	# A burst needs > 2 free slots. Fill to leave only 2 slots free (count = 3, max = 5).
	for i in range(3):
		_game.scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, false, 0.0))
	await get_tree().process_frame

	var before = _game.scheduling_manager.arrival_orders.count()
	_game._spawn_burst()
	await get_tree().process_frame

	assert_eq(
		_game.scheduling_manager.arrival_orders.count(),
		before,
		"_spawn_burst should bail out when available_space <= 2"
	)


func test_spawn_burst_adds_at_least_three_when_arrival_empty() -> void:
	var arrival = _game.scheduling_manager.arrival_orders
	assert_eq(arrival.count(), 0, "Setup: arrival should be empty")

	_game._spawn_burst()
	await get_tree().process_frame

	# A burst is always 3..available_space orders; with empty arrival, available = 5.
	var added = arrival.count()
	assert_between(
		added, 3, _game.MAX_ARRIVAL_ORDERS_COUNT,
		"_spawn_burst should add between 3 and MAX orders when arrival is empty"
	)


# ─────────────────────────────────────── Difficulty curve ───────────────────────────────────────
func test_difficulty_increases_while_processing() -> void:
	# Wait for the real game-running state so _process actually runs
	await _await_game_running()

	var d0 := _game.difficulty
	# Run a few frames and confirm difficulty has moved upward
	for i in range(1000):
		await get_tree().process_frame

	assert_gt(_game.difficulty, d0, "difficulty should grow while the game is processing")
	assert_lte(_game.difficulty, 1.0, "difficulty should never exceed 1.0")
	assert_gte(_game.difficulty, 0.0, "difficulty should never be negative")
