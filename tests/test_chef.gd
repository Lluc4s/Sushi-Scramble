extends GutTest
# Tests for chef.gd
#
# We instantiate the real chef.tscn. This gives us:
#   - Correct @onready paths without any stub scaffolding
#   - The real AnimatedSprite2D so prep()'s animation switching actually runs
#   - The real ProgressBar so its value/max_value are observable
#
# Requirement: the sushi icon assets must exist on disk (res://assets/icons/
# *_sushi_icon.png) because prep() calls load() on them and get_icon_path()
# asserts existence.
#
# Adjust CHEF_SCENE_PATH if your scene lives elsewhere.


const CHEF_SCENE_PATH := "res://scenes/chef.tscn"


func _make_chef() -> Chef:
	var scene := load(CHEF_SCENE_PATH) as PackedScene
	assert_not_null(scene, "Could not load %s — update CHEF_SCENE_PATH" % CHEF_SCENE_PATH)
	var chef: Chef = scene.instantiate()
	add_child_autofree(chef)  # triggers _ready
	return chef


# ------------------------------------------------------------------
# Initial state
# ------------------------------------------------------------------

func test_starts_idle():
	var chef = _make_chef()
	assert_null(chef.current_prep_order)
	assert_eq(chef.quantum_time, 0.0)
	assert_eq(chef.elapsed_quantum_time, 0.0)
	assert_false(chef.is_prep())


func test_order_detail_panel_starts_hidden():
	var chef = _make_chef()
	var panel: Panel = chef.get_node("OrderDetailPanel")
	assert_false(panel.visible, "OrderDetailPanel should start hidden")


# ------------------------------------------------------------------
# prep() — now using the real method, not a stub
# ------------------------------------------------------------------

func test_prep_sets_current_order():
	var chef = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	chef.prep(order)
	assert_eq(chef.current_prep_order, order)
	assert_true(chef.is_prep())
	assert_true(order.is_being_prep)


func test_prep_resets_quantum_elapsed():
	# When a new order starts, the quantum timer must restart from 0 or the
	# new order would be preempted prematurely.
	var chef = _make_chef()
	chef.elapsed_quantum_time = 99.0
	chef.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_eq(chef.elapsed_quantum_time, 0.0)


func test_prep_shows_order_detail_panel():
	var chef = _make_chef()
	chef.prep(SushiOrder.new(Types.SUSHI.SALMON))
	var panel: Panel = chef.get_node("OrderDetailPanel")
	assert_true(panel.visible)


func test_prep_configures_progress_bar_max():
	var chef = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s prep
	chef.prep(order)
	var pb: ProgressBar = chef.get_node("OrderDetailPanel/MarginContainer/VBoxContainer/PrepProgressBar")
	assert_eq(pb.max_value, 16.0)
	assert_eq(pb.value, 0.0)


func test_prep_writes_sushi_name_to_label():
	var chef = _make_chef()
	chef.prep(SushiOrder.new(Types.SUSHI.IKURA))
	var label: Label = chef.get_node("OrderDetailPanel/MarginContainer/VBoxContainer/SushiLabel")
	assert_eq(label.text, "Ikura")


func test_prep_plays_correct_animation_per_type():
	# Each sushi type should cause the chef sprite to play its matching
	# animation. We verify via AnimatedSprite2D.animation.
	var chef = _make_chef()
	var expected_anims := {
		Types.SUSHI.SALMON: "salmon_nigiri",
		Types.SUSHI.TUNA: "tuna_nigiri",
		Types.SUSHI.SHRIMP: "shrimp_nigiri",
		Types.SUSHI.TAMAGO: "tamago_sushi",
		Types.SUSHI.IKURA: "ikura_sushi",
		Types.SUSHI.UNI: "uni_sushi",
		Types.SUSHI.CUCUMBER: "cucumber_maki",
	}
	var sprite: AnimatedSprite2D = chef.get_node("ChefSprite")
	for sushi_type in expected_anims.keys():
		chef.prep(SushiOrder.new(sushi_type))
		assert_eq(
			sprite.animation,
			expected_anims[sushi_type],
			"Wrong animation for %s" % Types.SUSHI.keys()[sushi_type]
		)
		chef.reset_chef()  # clear between iterations


# ------------------------------------------------------------------
# is_prep / is_prep_order
# ------------------------------------------------------------------

func test_is_prep_reflects_current_order():
	var chef = _make_chef()
	assert_false(chef.is_prep())
	chef.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(chef.is_prep())


func test_is_prep_order_identity_check():
	var chef = _make_chef()
	var tamago = SushiOrder.new(Types.SUSHI.TAMAGO)
	var salmon = SushiOrder.new(Types.SUSHI.SALMON)
	chef.prep(tamago)
	assert_true(chef.is_prep_order(tamago))
	assert_false(chef.is_prep_order(salmon))


# ------------------------------------------------------------------
# _process — completion
# ------------------------------------------------------------------

func test_process_advances_elapsed_prep_time():
	var chef = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s prep
	chef.prep(order)
	chef._process(1.5)
	assert_almost_eq(order.elapsed_prep_time, 1.5, 0.0001)
	assert_almost_eq(chef.elapsed_quantum_time, 1.5, 0.0001)


func test_process_emits_prep_completed_when_done():
	var chef = _make_chef()
	watch_signals(chef)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	chef.prep(order)
	chef._process(5.0)
	assert_signal_emitted(chef, "prep_completed")
	assert_signal_emitted_with_parameters(chef, "prep_completed", [order])


func test_process_resets_chef_after_completion():
	var chef = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	chef.prep(order)
	chef._process(5.0)
	assert_null(chef.current_prep_order)
	assert_false(chef.is_prep())
	var panel: Panel = chef.get_node("OrderDetailPanel")
	assert_false(panel.visible, "Panel should hide after completion")


# ------------------------------------------------------------------
# _process — quantum preemption
# ------------------------------------------------------------------

func test_quantum_expiry_emits_quantum_time_reached():
	var chef = _make_chef()
	watch_signals(chef)
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s prep, won't finish
	chef.prep(order)
	chef.quantum_time = 2.0
	chef._process(2.0)
	assert_signal_emitted(chef, "quantum_time_reached")
	assert_signal_emitted_with_parameters(chef, "quantum_time_reached", [order])
	assert_signal_emit_count(chef, "prep_completed", 0,
		"Should not complete — only 2/16 seconds elapsed")


func test_completion_beats_quantum_when_both_would_fire():
	# Regression guard for the comment in chef.gd:
	#   "✅ PRIORITY: job completion FIRST / ✅ THEN quantum check"
	# If this ordering inverts, a finishing task would be preempted and
	# re-queued instead of being served, losing the player a life.
	var chef = _make_chef()
	watch_signals(chef)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	chef.prep(order)
	chef.quantum_time = 1.0
	# Jump straight past both thresholds in one tick: elapsed=5.0 triggers
	# completion, and elapsed_quantum=5.0 >= quantum=1.0 would trigger
	# preemption too. Completion must win.
	chef._process(5.0)
	assert_signal_emitted(chef, "prep_completed")
	assert_signal_emit_count(chef, "quantum_time_reached", 0,
		"Completion must take priority over quantum preemption")


func test_quantum_zero_disables_preemption():
	var chef = _make_chef()
	watch_signals(chef)
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	chef.prep(order)
	chef.quantum_time = 0.0  # RR off
	# Ten seconds pass — if quantum were buggy-active this would preempt.
	chef._process(10.0)
	assert_signal_emit_count(chef, "quantum_time_reached", 0,
		"quantum_time=0 must mean 'no round-robin preemption'")


# ------------------------------------------------------------------
# stop() — manual stop (used when algorithm changes mid-prep)
# ------------------------------------------------------------------

func test_stop_returns_paused_order_and_marks_it_unprepped():
	var chef = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.SALMON)
	chef.prep(order)
	chef._process(3.0)  # rack up some elapsed
	var returned = chef.stop()
	assert_eq(returned, order)
	assert_false(order.is_being_prep)
	assert_null(chef.current_prep_order)
	assert_gt(order.elapsed_prep_time, 0.0,
		"Stop should not reset elapsed_prep_time — progress is preserved when re-queued")


func test_stop_hides_order_detail_panel():
	var chef = _make_chef()
	chef.prep(SushiOrder.new(Types.SUSHI.SALMON))
	chef.stop()
	var panel: Panel = chef.get_node("OrderDetailPanel")
	assert_false(panel.visible)


# ------------------------------------------------------------------
# Safety — no-op on null order
# ------------------------------------------------------------------

func test_complete_current_order_is_safe_when_idle():
	var chef = _make_chef()
	watch_signals(chef)
	# Should not crash and should not emit.
	chef.complete_current_order()
	assert_signal_emit_count(chef, "prep_completed", 0)


func test_preempt_current_order_is_safe_when_idle():
	var chef = _make_chef()
	watch_signals(chef)
	chef.preempt_current_order()
	assert_signal_emit_count(chef, "quantum_time_reached", 0)


# ------------------------------------------------------------------
# Process on idle chef
# ------------------------------------------------------------------

func test_process_while_idle_does_nothing():
	var chef = _make_chef()
	watch_signals(chef)
	# No crashes, no signals.
	chef._process(0.016)
	chef._process(1.0)
	assert_signal_emit_count(chef, "prep_completed", 0)
	assert_signal_emit_count(chef, "quantum_time_reached", 0)


# ------------------------------------------------------------------
# reset_chef plays the idle animation
# ------------------------------------------------------------------

func test_reset_chef_plays_shaping_rice_idle():
	# Completing or stopping sends the chef back to the default "shaping_rice"
	# loop. This catches regressions where a specific prep animation gets
	# "stuck" after a job ends.
	var chef = _make_chef()
	var sprite: AnimatedSprite2D = chef.get_node("ChefSprite")
	chef.prep(SushiOrder.new(Types.SUSHI.SALMON))
	assert_eq(sprite.animation, "salmon_nigiri")
	chef.reset_chef()
	assert_eq(sprite.animation, "shaping_rice")
