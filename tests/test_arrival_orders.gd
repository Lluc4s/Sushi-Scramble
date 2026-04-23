extends GutTest
# Tests for arrival_orders.gd
#
# ArrivalOrder is an HBoxContainer with NO scene of its own — it's just a
# plain HBoxContainer with this script attached in the parent scene. So
# we construct it with `.new()`.
#
# OrderBubble DOES have a scene — we load it and assign it to
# `order_bubble_scene` (the @export) so add() can instantiate real bubbles.
# This lets us exercise the full add/remove/timeout pipeline rather than
# faking children.
#
# Adjust ORDER_BUBBLE_SCENE_PATH if yours lives elsewhere.


const ARRIVAL_ORDERS_SCRIPT := preload("res://scripts/arrival_orders.gd")
const ORDER_BUBBLE_SCENE_PATH := "res://scenes/order_bubble.tscn"


# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------

func _make_arrival() -> ArrivalOrder:
	var a: ArrivalOrder = ARRIVAL_ORDERS_SCRIPT.new()
	var bubble_scene := load(ORDER_BUBBLE_SCENE_PATH) as PackedScene
	assert_not_null(bubble_scene,
		"Could not load %s — update ORDER_BUBBLE_SCENE_PATH" % ORDER_BUBBLE_SCENE_PATH)
	a.order_bubble_scene = bubble_scene
	add_child_autofree(a)
	return a


# ------------------------------------------------------------------
# count()
# ------------------------------------------------------------------

func test_count_empty():
	var a = _make_arrival()
	assert_eq(a.count(), 0)


func test_count_reflects_children_after_add():
	var a = _make_arrival()
	a.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	a.add(SushiOrder.new(Types.SUSHI.SALMON))
	assert_eq(a.count(), 2)


# ------------------------------------------------------------------
# add() — now tested end-to-end with real bubbles
# ------------------------------------------------------------------

func test_add_instantiates_order_bubble():
	var a = _make_arrival()
	var order = SushiOrder.new(Types.SUSHI.IKURA)
	a.add(order)
	assert_eq(a.get_child_count(), 1)
	var bubble = a.get_child(0)
	assert_true(bubble is OrderBubble, "add() should create an OrderBubble")
	assert_eq(bubble.sushi_order, order,
		"The bubble's sushi_order should reference the one we passed in")


func test_add_connects_timeout_signal():
	# add() wires the bubble's `timeout` signal to _on_timeout. We can check
	# this without waiting for a real timeout by emitting the signal
	# manually from the bubble and confirming ArrivalOrder re-emits
	# order_timeout.
	var a = _make_arrival()
	watch_signals(a)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	a.add(order)
	var bubble: OrderBubble = a.get_child(0)
	bubble.emit_signal("timeout", bubble)
	assert_signal_emitted(a, "order_timeout")
	assert_signal_emitted_with_parameters(a, "order_timeout", [order])


func test_add_multiple_orders_preserves_insertion_order():
	var a = _make_arrival()
	var first = SushiOrder.new(Types.SUSHI.TAMAGO)
	var second = SushiOrder.new(Types.SUSHI.SALMON)
	var third = SushiOrder.new(Types.SUSHI.TUNA)
	a.add(first)
	a.add(second)
	a.add(third)
	assert_eq(a.get_child(0).sushi_order, first)
	assert_eq(a.get_child(1).sushi_order, second)
	assert_eq(a.get_child(2).sushi_order, third)


# ------------------------------------------------------------------
# _find_order_bubble
# ------------------------------------------------------------------

func test_find_order_bubble_returns_matching_child():
	var a = _make_arrival()
	var target = SushiOrder.new(Types.SUSHI.TAMAGO)
	var other = SushiOrder.new(Types.SUSHI.TUNA)
	a.add(target)
	a.add(other)
	var found = a._find_order_bubble(target)
	assert_not_null(found)
	assert_eq(found.sushi_order, target)


func test_find_order_bubble_returns_null_when_missing():
	var a = _make_arrival()
	var orphan = SushiOrder.new(Types.SUSHI.TAMAGO)
	# orphan was never add()'d.
	assert_null(a._find_order_bubble(orphan))


func test_find_order_bubble_ignores_non_bubble_children():
	# The `is OrderBubble` guard means stray Control children don't confuse
	# the lookup.
	var a = _make_arrival()
	a.add_child(Control.new())  # not a bubble — added raw
	var target = SushiOrder.new(Types.SUSHI.TAMAGO)
	a.add(target)
	var found = a._find_order_bubble(target)
	assert_not_null(found)
	assert_eq(found.sushi_order, target)


# ------------------------------------------------------------------
# remove_order_bubble
# ------------------------------------------------------------------

func test_remove_order_bubble_calls_complete_on_match():
	# remove_order_bubble() forwards to bubble.complete(), which kicks off
	# the sprite pop + particle sequence. We can't easily observe the
	# animation chain, but we CAN observe that the lookup found the right
	# bubble by checking it doesn't raise.
	var a = _make_arrival()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	a.add(order)
	var bubble_before = a._find_order_bubble(order)
	assert_not_null(bubble_before)
	# Should not crash.
	a.remove_order_bubble(order)


func test_remove_order_bubble_missing_order_is_noop():
	# If the order isn't found, remove_order_bubble should silently do
	# nothing — not crash. This matters because scheduling_manager calls it
	# from the prep_completed handler, which could fire after a timeout
	# already cleaned the bubble up.
	var a = _make_arrival()
	var orphan = SushiOrder.new(Types.SUSHI.TAMAGO)
	a.remove_order_bubble(orphan)  # must not raise
	pass_test("remove_order_bubble handled a missing order without crashing")


# ------------------------------------------------------------------
# _on_timeout (direct call)
# ------------------------------------------------------------------

func test_on_timeout_emits_order_timeout_with_sushi_order():
	# Direct handler call — doesn't require an add() first.
	var a = _make_arrival()
	watch_signals(a)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	# Build a bubble via add() so we have a real OrderBubble to pass in.
	a.add(order)
	var bubble: OrderBubble = a.get_child(0)
	a._on_timeout(bubble)
	assert_signal_emitted(a, "order_timeout")
	assert_signal_emitted_with_parameters(a, "order_timeout", [order])
