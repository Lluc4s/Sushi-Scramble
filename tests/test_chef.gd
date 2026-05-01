extends GutTest


const CHEF_SCENE_PATH := "res://scenes/chef.tscn"


func _make_chef() -> Chef:
	var scene := load(CHEF_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update CHEF_SCENE_PATH" % CHEF_SCENE_PATH)
	var chef: Chef = scene.instantiate()
	add_child_autofree(chef)  # triggers _ready
	return chef


# ==================================================================
# _ready — initial state
# ==================================================================

func test_ready_has_no_current_prep_order():
	var c = _make_chef()
	assert_null(c.current_prep_order,
		"Chef should start idle with no order")


func test_ready_is_prep_returns_false():
	var c = _make_chef()
	assert_false(c.is_prep(),
		"is_prep() must be false on a freshly-readied chef")


func test_ready_quantum_time_is_zero():
	var c = _make_chef()
	assert_eq(c._quantum_time, 0.0)
	assert_eq(c._remaining_quantum_time, 0.0)


func test_ready_hides_order_detail_panel():
	var c = _make_chef()
	assert_false(c.get_node("OrderDetailPanel").visible,
		"OrderDetailPanel only shows once an order is being prepped")


func test_ready_hides_quantum_progress_bar():
	var c = _make_chef()
	assert_false(c.get_node("QuantumTimeProgressBar").visible,
		"Quantum bar only shows under Round Robin scheduling")


# ==================================================================
# is_prep / is_prep_order
# ==================================================================

func test_is_prep_true_after_prep():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(c.is_prep())


func test_is_prep_order_matches_assigned_order():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	assert_true(c.is_prep_order(order),
		"is_prep_order should return true for the order currently being prepped")


func test_is_prep_order_false_for_other_order():
	var c = _make_chef()
	var order_a = SushiOrder.new(Types.SUSHI.TAMAGO)
	var order_b = SushiOrder.new(Types.SUSHI.TUNA)
	c.prep(order_a)
	assert_false(c.is_prep_order(order_b))


func test_is_prep_order_false_when_idle():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	assert_false(c.is_prep_order(order),
		"An idle chef is not prepping any order")


# ==================================================================
# prep()
# ==================================================================

func test_prep_assigns_current_prep_order():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	assert_eq(c.current_prep_order, order)


func test_prep_marks_order_as_being_prepped():
	# Critical contract: prep() flips is_being_prep so OrderBubble freezes its
	# wait-time countdown. If this regresses, orders time out mid-cook.
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	assert_true(order.is_being_prep)


func test_prep_shows_order_detail_panel():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(c.get_node("OrderDetailPanel").visible)


func test_prep_sets_sushi_label_text():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	var label: Label = c.get_node("OrderDetailPanel/MarginContainer/VBoxContainer/SushiLabel")
	assert_eq(label.text, order.get_type_name())


func test_prep_configures_progress_bar_max_to_required_prep_time():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	c.prep(order)
	var pb: ProgressBar = c.get_node("OrderDetailPanel/MarginContainer/VBoxContainer/PrepProgressBar")
	assert_eq(pb.max_value, order.required_prep_time)


func test_prep_without_quantum_hides_quantum_bar():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))  # quantum_time defaults to 0.0
	assert_false(c.get_node("QuantumTimeProgressBar").visible,
		"No quantum passed → no Round Robin → hide quantum bar")


func test_prep_with_quantum_shows_quantum_bar():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO), 2.5)
	assert_true(c.get_node("QuantumTimeProgressBar").visible,
		"Round Robin: quantum bar visible while prepping")


func test_prep_with_quantum_sets_quantum_time():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO), 2.5)
	assert_eq(c._quantum_time, 2.5)
	assert_eq(c._remaining_quantum_time, 2.5,
		"Quantum starts full when an order begins prepping")


# ==================================================================
# set_quantum_time
# ==================================================================

func test_set_quantum_time_updates_internal_state():
	var c = _make_chef()
	c.set_quantum_time(3.0)
	assert_eq(c._quantum_time, 3.0)
	assert_eq(c._remaining_quantum_time, 3.0)


func test_set_quantum_time_updates_progress_bar_max():
	var c = _make_chef()
	c.set_quantum_time(4.0)
	var pb: TextureProgressBar = c.get_node("QuantumTimeProgressBar")
	assert_eq(pb.max_value, 4.0)
	assert_eq(pb.value, 4.0)


func test_set_quantum_time_updates_label():
	var c = _make_chef()
	c.set_quantum_time(2.5)
	var label: Label = c.get_node("QuantumTimeProgressBar/Label")
	# Source uses "%.1f" % new_quantum_time
	assert_eq(label.text, "%.1f" % 2.5)


# ==================================================================
# preempt()
# ==================================================================

func test_preempt_returns_current_order():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	var returned = c.preempt()
	assert_eq(returned, order,
		"preempt() must hand back the order so it can be re-queued")


func test_preempt_clears_is_being_prep_flag():
	# Mirror of test_prep_marks_order_as_being_prepped — preempt must un-flag
	# so the OrderBubble resumes its wait-time countdown.
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	c.preempt()
	assert_false(order.is_being_prep)


func test_preempt_resets_chef_to_idle():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	c.preempt()
	assert_null(c.current_prep_order)
	assert_false(c.is_prep())


func test_preempt_hides_order_detail_panel():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	c.preempt()
	assert_false(c.get_node("OrderDetailPanel").visible)


func test_preempt_clears_quantum_state():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO), 2.5)
	c.preempt()
	assert_eq(c._quantum_time, 0.0,
		"Preemption resets quantum so a follow-up FCFS prep doesn't inherit it")


# ==================================================================
# complete_current_order — direct call
# ==================================================================

func test_complete_current_order_emits_prep_completed():
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	c.complete_current_order()
	assert_signal_emitted(c, "prep_completed")


func test_complete_current_order_emits_with_order_payload():
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	c.complete_current_order()
	assert_signal_emitted_with_parameters(c, "prep_completed", [order])


func test_complete_current_order_resets_chef():
	var c = _make_chef()
	c.prep(SushiOrder.new(Types.SUSHI.TAMAGO))
	c.complete_current_order()
	assert_null(c.current_prep_order)
	assert_false(c.is_prep())


func test_complete_current_order_when_idle_is_safe():
	# Source guards against double-completion: if current_prep_order is null,
	# return early without emitting. Important — otherwise Game would tally
	# a phantom served order.
	var c = _make_chef()
	watch_signals(c)
	c.complete_current_order()
	assert_signal_not_emitted(c, "prep_completed",
		"Calling complete on an idle chef must not emit a phantom signal")


# ==================================================================
# _process — prep-time accumulation
# ==================================================================

func test_process_accumulates_elapsed_prep_time():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	c._process(0.5)
	assert_almost_eq(order.elapsed_prep_time, 0.5, 0.001)


func test_process_does_nothing_when_idle():
	# No order assigned → _process should be a no-op. This guards against a
	# regression where _process touches null state.
	var c = _make_chef()
	watch_signals(c)
	c._process(1.0)
	assert_signal_not_emitted(c, "prep_completed")
	assert_signal_not_emitted(c, "quantum_time_reached")


# ==================================================================
# _process — completion via timer
# ==================================================================

func test_process_emits_prep_completed_when_time_elapses():
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	c.prep(order)
	# One big tick past required_prep_time.
	c._process(order.required_prep_time + 0.1)
	assert_signal_emitted(c, "prep_completed")


func test_process_completion_resets_chef():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order)
	c._process(order.required_prep_time + 0.1)
	assert_null(c.current_prep_order,
		"After completion, chef returns to idle automatically")


# ==================================================================
# _process — quantum expiry (Round Robin)
# ==================================================================

func test_process_emits_quantum_time_reached_when_quantum_expires():
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s — won't complete
	c.prep(order, 2.0)  # 2s quantum
	c._process(2.1)  # blow through the quantum
	assert_signal_emitted(c, "quantum_time_reached")


func test_process_quantum_expiry_carries_preempted_order():
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TUNA)
	c.prep(order, 2.0)
	c._process(2.1)
	# SchedulingManager relies on this payload to re-queue the order.
	assert_signal_emitted_with_parameters(c, "quantum_time_reached", [order])


func test_process_quantum_expiry_resets_chef():
	var c = _make_chef()
	var order = SushiOrder.new(Types.SUSHI.TUNA)
	c.prep(order, 2.0)
	c._process(2.1)
	assert_null(c.current_prep_order,
		"Quantum expiry preempts the order, returning chef to idle")


func test_process_does_not_emit_quantum_when_no_quantum_set():
	# FCFS / SRJF / Priority all pass quantum_time = 0. The quantum branch
	# in _process is gated by `if _quantum_time` so it must stay silent.
	var c = _make_chef()
	watch_signals(c)
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	c.prep(order)  # no quantum
	c._process(5.0)
	assert_signal_not_emitted(c, "quantum_time_reached",
		"Non-RR algorithms must never trigger quantum preemption")


# ==================================================================
# _process — completion-vs-quantum tiebreaker
# ==================================================================
# This is the trickiest bit of the chef's logic. When an order's prep time
# AND its quantum expire on the same frame, the source comments say
# "PRIORITY: job completion FIRST". Locking that down here.

func test_process_completion_wins_when_both_expire_same_frame():
	var c = _make_chef()
	watch_signals(c)
	# Tamago = 5s prep. Set quantum to 5s as well, then advance 5.1s — both
	# the prep-time check and the quantum check would trigger this frame.
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	c.prep(order, 5.0)
	c._process(5.1)
	assert_signal_emitted(c, "prep_completed",
		"Completion takes priority over quantum expiry on the same frame")
	assert_signal_not_emitted(c, "quantum_time_reached",
		"Quantum signal must not fire when the order also completed this frame")


# ==================================================================
# Script / class metadata
# ==================================================================

func test_class_name_is_reachable():
	var t = Chef
	assert_not_null(t)


func test_extends_control():
	var c = _make_chef()
	assert_true(c is Control,
		"Chef must extend Control to fit in the Game scene's UI hierarchy")
