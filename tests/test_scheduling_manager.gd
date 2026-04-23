extends GutTest
# Tests for scheduling_manager.gd
#
# We instantiate the real scheduling_manager.tscn. It already contains
# $Chef, $ArrivalOrders, and $ReadyQueue as children, so we don't manually
# wire anything up.
#
# Since we're using the real scene, "did we call chef.stop()?" style
# assertions become observable-state checks: was the chef idle afterward?
# Is the paused order back in the ready queue? Is the new order in the
# queue too?
#
# Adjust SCHEDULING_MANAGER_SCENE_PATH if your scene lives elsewhere.


const SCHEDULING_MANAGER_SCENE_PATH := "res://scenes/scheduling_manager.tscn"


func _make_manager() -> SchedulingManager:
	var scene := load(SCHEDULING_MANAGER_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update SCHEDULING_MANAGER_SCENE_PATH" %
		SCHEDULING_MANAGER_SCENE_PATH)
	var sm: SchedulingManager = scene.instantiate()
	add_child_autofree(sm)
	return sm


# How many orders sit in the ready queue's inner container. Counting real
# children means we're verifying the end-to-end effect of add/remove.
func _queue_size(sm: SchedulingManager) -> int:
	var container = sm.ready_queue.get_node("HBoxContainer/QueueBox/QueueContainer")
	return container.get_child_count()


func _queue_has_order(sm: SchedulingManager, order: SushiOrder) -> bool:
	var container = sm.ready_queue.get_node("HBoxContainer/QueueBox/QueueContainer")
	for child in container.get_children():
		if child.sushi_order == order:
			return true
	return false


func _queue_order_at(sm: SchedulingManager, index: int) -> SushiOrder:
	var container = sm.ready_queue.get_node("HBoxContainer/QueueBox/QueueContainer")
	if index >= container.get_child_count():
		return null
	return container.get_child(index).sushi_order


# ==================================================================
# set_algorithm
# ==================================================================

func test_set_algorithm_updates_ready_queue_state():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	assert_eq(sm.ready_queue.current_algorithm, Types.ALGORITHM.FCFS)


func test_set_algorithm_to_each_type():
	# Sanity check that every algorithm value round-trips through set_algorithm.
	var sm = _make_manager()
	for algo in [Types.ALGORITHM.FCFS, Types.ALGORITHM.SRJF,
				 Types.ALGORITHM.PRIORITY, Types.ALGORITHM.RR]:
		sm.set_algorithm(algo)
		assert_eq(sm.ready_queue.current_algorithm, algo,
			"set_algorithm(%s) should stick" % Types.ALGORITHM.keys()[algo])


func test_set_algorithm_pauses_active_prep_and_requeues():
	# If the chef is mid-prep when the user changes algorithm, the order
	# must stop and go back into the ready queue for the new algorithm to
	# re-rank it.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var active = SushiOrder.new(Types.SUSHI.SALMON)
	sm.chef.prep(active)
	assert_true(sm.chef.is_prep())

	sm.set_algorithm(Types.ALGORITHM.SRJF)

	assert_false(sm.chef.is_prep(), "Chef should stop when algorithm changes")
	assert_false(active.is_being_prep, "Order should no longer be flagged as in prep")
	assert_true(_queue_has_order(sm, active),
		"Paused order should be re-inserted into the ready queue")


func test_set_algorithm_while_idle_does_not_crash():
	var sm = _make_manager()
	# Chef is idle, no paused order — just a sort should happen.
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	sm.set_algorithm(Types.ALGORITHM.RR)
	assert_false(sm.chef.is_prep())


func test_set_algorithm_preserves_elapsed_prep_on_paused_order():
	# An order that's been partially prepared when the algorithm changes
	# should keep its progress — otherwise changing algorithm mid-prep would
	# reset the cook timer.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var active = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	sm.chef.prep(active)
	sm.chef._process(4.0)  # 4 seconds of progress
	assert_almost_eq(active.elapsed_prep_time, 4.0, 0.001)

	sm.set_algorithm(Types.ALGORITHM.SRJF)

	assert_almost_eq(active.elapsed_prep_time, 4.0, 0.001,
		"Progress should be preserved when an order is requeued")


# ==================================================================
# set_quantum_time
# ==================================================================

func test_set_quantum_time_updates_chef():
	var sm = _make_manager()
	sm.set_quantum_time(3.5)
	assert_eq(sm.chef.quantum_time, 3.5)


func test_set_quantum_time_accepts_zero():
	# quantum_time == 0 is the "RR disabled" sentinel — chef._process guards
	# on `quantum_time > 0.0`.
	var sm = _make_manager()
	sm.set_quantum_time(0.0)
	assert_eq(sm.chef.quantum_time, 0.0)


func test_set_quantum_time_repeatedly():
	# Successive updates are common when the user drags the spin box.
	var sm = _make_manager()
	for v in [1.0, 2.5, 0.5, 10.0]:
		sm.set_quantum_time(v)
		assert_eq(sm.chef.quantum_time, v)


# ==================================================================
# add_new_order — FCFS (no preemption)
# ==================================================================

func test_fcfs_add_adds_to_ready_queue():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var order = SushiOrder.new(Types.SUSHI.IKURA)
	sm.add_new_order(order)
	assert_true(_queue_has_order(sm, order))


func test_fcfs_never_preempts_active_prep():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var in_prep = SushiOrder.new(Types.SUSHI.TUNA)
	sm.chef.prep(in_prep)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(sm.chef.is_prep(),
		"FCFS is non-preemptive — the active prep must keep going")
	assert_eq(sm.chef.current_prep_order, in_prep)


func test_fcfs_multiple_orders_enqueue_in_arrival_order():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var a = SushiOrder.new(Types.SUSHI.TUNA)
	var b = SushiOrder.new(Types.SUSHI.TAMAGO)
	var c = SushiOrder.new(Types.SUSHI.IKURA)
	sm.add_new_order(a)
	sm.add_new_order(b)
	sm.add_new_order(c)
	assert_eq(_queue_size(sm), 3)
	# FCFS preserves insertion order.
	assert_eq(_queue_order_at(sm, 0), a)
	assert_eq(_queue_order_at(sm, 1), b)
	assert_eq(_queue_order_at(sm, 2), c)


# ==================================================================
# add_new_order — SRJF preemption
# ==================================================================

func test_srjf_preempts_when_shorter_job_arrives():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	var long_job = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	sm.chef.prep(long_job)

	var short_job = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	sm.add_new_order(short_job)

	assert_false(sm.chef.is_prep(),
		"Chef should have been preempted by the shorter job")
	assert_false(long_job.is_being_prep)
	assert_true(_queue_has_order(sm, long_job),
		"Preempted job should be back in the ready queue")
	assert_true(_queue_has_order(sm, short_job),
		"New short job should also be in the ready queue")


func test_srjf_does_not_preempt_for_longer_job():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	var short_job = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	sm.chef.prep(short_job)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TUNA))  # 16s
	assert_true(sm.chef.is_prep())
	assert_eq(sm.chef.current_prep_order, short_job)


func test_srjf_does_not_preempt_for_equal_length_job():
	# `<` check in the source — not `<=` — so an identically-long job should
	# NOT preempt.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	var first = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	sm.chef.prep(first)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))  # also 5s
	assert_true(sm.chef.is_prep(),
		"Equal-length arrival must not preempt under SRJF")


func test_srjf_preemption_uses_remaining_not_total():
	# A fresh Tuna (16s total) arriving against an almost-finished Tuna
	# (16s total, 15s elapsed → 1s remaining) should NOT preempt. The
	# comparison must be on remaining prep time.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	var nearly_done = SushiOrder.new(Types.SUSHI.TUNA)
	nearly_done.elapsed_prep_time = 15.0  # 1s remaining
	sm.chef.prep(nearly_done)

	var fresh_shorter_total = SushiOrder.new(Types.SUSHI.SHRIMP)  # 8s total
	sm.add_new_order(fresh_shorter_total)

	# 8s remaining vs 1s remaining → do not preempt.
	assert_true(sm.chef.is_prep(),
		"SRJF must compare remaining-time, not original-time")
	assert_eq(sm.chef.current_prep_order, nearly_done)


# ==================================================================
# add_new_order — PRIORITY preemption
# ==================================================================

func test_priority_preempts_non_vip_when_vip_arrives():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	var non_vip = SushiOrder.new(Types.SUSHI.TUNA, false)
	sm.chef.prep(non_vip)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, true))
	assert_false(sm.chef.is_prep(),
		"VIP arrival must preempt a non-VIP prep")
	assert_true(_queue_has_order(sm, non_vip))


func test_priority_does_not_preempt_vip_for_vip():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	var vip_in_prep = SushiOrder.new(Types.SUSHI.TUNA, true)
	sm.chef.prep(vip_in_prep)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, true))
	assert_true(sm.chef.is_prep(),
		"VIP should not preempt another VIP — they queue normally")
	assert_eq(sm.chef.current_prep_order, vip_in_prep)


func test_priority_does_not_preempt_for_non_vip():
	# A non-VIP arrival must never preempt, VIP or not.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	var vip_in_prep = SushiOrder.new(Types.SUSHI.TUNA, true)
	sm.chef.prep(vip_in_prep)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, false))
	assert_true(sm.chef.is_prep())


func test_priority_non_vip_on_non_vip_does_not_preempt():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	var first = SushiOrder.new(Types.SUSHI.TUNA, false)
	sm.chef.prep(first)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, false))
	assert_true(sm.chef.is_prep())
	assert_eq(sm.chef.current_prep_order, first)


# ==================================================================
# add_new_order — RR (arrival never preempts; only quantum does)
# ==================================================================

func test_rr_arrival_does_not_preempt():
	# Round-robin preemption is driven by the quantum timer inside Chef,
	# not by arrivals. Arrival alone must never preempt.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.RR)
	var in_prep = SushiOrder.new(Types.SUSHI.TUNA)
	sm.chef.prep(in_prep)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(sm.chef.is_prep())
	assert_eq(sm.chef.current_prep_order, in_prep)


func test_rr_vip_arrival_does_not_preempt():
	# Even a VIP doesn't preempt under RR — only the quantum does.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.RR)
	var in_prep = SushiOrder.new(Types.SUSHI.TUNA, false)
	sm.chef.prep(in_prep)
	sm.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO, true))
	assert_true(sm.chef.is_prep())


# ==================================================================
# Handler: order_timeout
# ==================================================================

func test_timeout_emits_order_finished_with_false():
	var sm = _make_manager()
	watch_signals(sm)
	var failed = SushiOrder.new(Types.SUSHI.TAMAGO)
	sm.add_new_order(failed)
	sm._on_arrival_orders_order_timeout(failed)
	assert_signal_emitted(sm, "order_finished")
	assert_signal_emitted_with_parameters(sm, "order_finished", [failed, false])


func test_timeout_stops_chef_if_prepping_the_failed_order():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var failed = SushiOrder.new(Types.SUSHI.SALMON)
	sm.add_new_order(failed)
	sm.chef.prep(failed)
	sm._on_arrival_orders_order_timeout(failed)
	assert_false(sm.chef.is_prep(),
		"Chef should stop if it's currently prepping the failed order")


func test_timeout_does_not_stop_chef_if_prepping_different_order():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var in_prep = SushiOrder.new(Types.SUSHI.TAMAGO)
	var failed = SushiOrder.new(Types.SUSHI.SALMON)
	sm.add_new_order(in_prep)
	sm.add_new_order(failed)
	sm.chef.prep(in_prep)
	sm._on_arrival_orders_order_timeout(failed)
	assert_true(sm.chef.is_prep(),
		"Chef must continue prepping a different order when another times out")
	assert_eq(sm.chef.current_prep_order, in_prep)


func test_timeout_removes_order_from_ready_queue():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var failed = SushiOrder.new(Types.SUSHI.SALMON)
	sm.add_new_order(failed)
	assert_true(_queue_has_order(sm, failed))
	sm._on_arrival_orders_order_timeout(failed)
	# ReadyQueue.remove() calls queue_free — wait a frame for the node to
	# actually leave the tree.
	await get_tree().process_frame
	assert_false(_queue_has_order(sm, failed),
		"Timed-out order should be removed from the ready queue")


# ==================================================================
# Handler: prep_completed
# ==================================================================

func test_prep_completed_emits_order_finished_with_true():
	var sm = _make_manager()
	watch_signals(sm)
	var completed = SushiOrder.new(Types.SUSHI.SHRIMP)
	sm._on_chef_prep_completed(completed)
	assert_signal_emitted(sm, "order_finished")
	assert_signal_emitted_with_parameters(sm, "order_finished", [completed, true])


func test_prep_completed_via_process_tick_fires_order_finished():
	# End-to-end: add an order, prep it, advance the chef past its prep
	# time, and verify the order_finished(served=true) signal fires. This
	# exercises the real chef→manager signal wiring.
	var sm = _make_manager()
	watch_signals(sm)
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	sm.add_new_order(order)
	sm.chef.prep(order)
	sm.chef._process(5.0)  # completion threshold
	assert_signal_emitted(sm, "order_finished")
	assert_signal_emitted_with_parameters(sm, "order_finished", [order, true])


# ==================================================================
# Handler: quantum_time_reached
# ==================================================================

func test_quantum_time_reached_requeues_order():
	# When the RR quantum fires in the chef, the order goes back into the
	# ready queue to rotate turns.
	var sm = _make_manager()
	var rotated = SushiOrder.new(Types.SUSHI.TUNA)
	sm._on_chef_quantum_time_reached(rotated)
	assert_true(_queue_has_order(sm, rotated))


func test_quantum_end_to_end_via_process_tick():
	# End-to-end: RR mode with a 2s quantum, chef preps a long job, advance
	# past the quantum, and verify the job ends up back in the ready queue.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.RR)
	sm.set_quantum_time(2.0)
	var long_job = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	sm.chef.prep(long_job)
	sm.chef._process(2.0)  # quantum reached
	assert_false(sm.chef.is_prep(),
		"Quantum expiry should leave the chef idle")
	assert_true(_queue_has_order(sm, long_job),
		"Preempted-by-quantum job should be re-queued")


# ==================================================================
# _process auto-dispatch loop
# ==================================================================

func test_process_dispatches_queued_order_when_chef_idle():
	# SchedulingManager._process pulls from the ready queue whenever chef is
	# idle and an algorithm is set. We simulate one tick after enqueueing
	# an order and confirm dispatch happens.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	sm.add_new_order(order)
	assert_false(sm.chef.is_prep())

	sm._process(0.016)  # simulated tick

	assert_true(sm.chef.is_prep(),
		"Chef should start prepping the first queued order on the next tick")
	assert_eq(sm.chef.current_prep_order, order)


func test_process_does_not_dispatch_when_algorithm_is_none():
	# If the user hasn't picked an algorithm yet, the queue should freeze.
	var sm = _make_manager()
	sm.ready_queue.current_algorithm = Types.ALGORITHM.NONE
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	# We can't call add_new_order here — it would match on NONE too. Insert
	# directly into the queue instead.
	sm.ready_queue.add(order)

	sm._process(0.016)

	assert_false(sm.chef.is_prep(),
		"Chef must not dispatch while algorithm is NONE")


func test_process_does_not_dispatch_when_queue_empty():
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	sm._process(0.016)
	assert_false(sm.chef.is_prep())


func test_process_does_not_dispatch_when_chef_busy():
	# Chef is already prepping something. Even with another order in the
	# queue, _process shouldn't pull it until the chef is free.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var active = SushiOrder.new(Types.SUSHI.TUNA)
	sm.chef.prep(active)
	sm.ready_queue.add(SushiOrder.new(Types.SUSHI.TAMAGO))

	sm._process(0.016)

	assert_eq(sm.chef.current_prep_order, active,
		"Active prep should be preserved across ticks")


# ==================================================================
# get_all_orders
# ==================================================================

func test_get_all_orders_empty_initially():
	var sm = _make_manager()
	assert_eq(sm.get_all_orders().size(), 0)


# ==================================================================
# Multi-order scenarios (integration-flavoured)
# ==================================================================

func test_srjf_burst_preempts_repeatedly():
	# Under SRJF, a long job can be preempted multiple times as successively
	# shorter jobs arrive. Simulate: long prep → medium arrives, preempts →
	# short arrives, preempts again.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.SRJF)
	var tuna = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	sm.chef.prep(tuna)

	var shrimp = SushiOrder.new(Types.SUSHI.SHRIMP)  # 8s
	sm.add_new_order(shrimp)
	# Preempted; a new dispatch on the next tick would pick shrimp.
	sm._process(0.016)
	assert_eq(sm.chef.current_prep_order, shrimp,
		"After preemption, SRJF should dispatch the shortest (shrimp)")

	var tamago = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	sm.add_new_order(tamago)
	sm._process(0.016)
	assert_eq(sm.chef.current_prep_order, tamago,
		"A fresh shorter job should preempt again under SRJF")


func test_priority_vip_jumps_queue_on_dispatch():
	# With chef idle, multiple orders queued, dispatching under PRIORITY
	# should pick the VIP first even if it arrived last.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.PRIORITY)
	var non_vip_early = SushiOrder.new(Types.SUSHI.TAMAGO, false)
	non_vip_early.arrival_time = 1000
	var vip_late = SushiOrder.new(Types.SUSHI.TUNA, true)
	vip_late.arrival_time = 5000
	sm.add_new_order(non_vip_early)
	sm.add_new_order(vip_late)

	sm._process(0.016)
	assert_eq(sm.chef.current_prep_order, vip_late,
		"Under PRIORITY, the VIP should be dispatched first regardless of arrival order")


func test_algorithm_switch_mid_burst_reorders_queue():
	# Start in FCFS, queue up 3 orders of different prep lengths, then
	# switch to SRJF. The next dispatch should pick the shortest, not the
	# first-arrived.
	var sm = _make_manager()
	sm.set_algorithm(Types.ALGORITHM.FCFS)
	var tuna = SushiOrder.new(Types.SUSHI.TUNA)       # 16s
	var tamago = SushiOrder.new(Types.SUSHI.TAMAGO)   # 5s
	var salmon = SushiOrder.new(Types.SUSHI.SALMON)   # 14s
	sm.add_new_order(tuna)
	sm.add_new_order(tamago)
	sm.add_new_order(salmon)

	sm.set_algorithm(Types.ALGORITHM.SRJF)
	sm._process(0.016)

	assert_eq(sm.chef.current_prep_order, tamago,
		"After switching to SRJF the shortest (tamago) should be dispatched next")
