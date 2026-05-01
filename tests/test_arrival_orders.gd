extends GutTest


const ARRIVAL_ORDERS_PATH := "res://scenes/arrival_orders.tscn"
const ORDER_BUBBLE_SCENE_PATH := "res://scenes/order_bubble.tscn"


# Note: arrival_orders.tscn does not exist as a standalone scene in the project
# — ArrivalOrders is configured inline inside scheduling_manager.tscn. We build
# it programmatically here, which is simpler and matches what the script needs:
# an HBoxContainer with order_bubble_scene set.
func _make_arrival_orders() -> ArrivalOrders:
	var ao := ArrivalOrders.new()
	var bubble_scene := load(ORDER_BUBBLE_SCENE_PATH) as PackedScene
	assert_not_null(bubble_scene,
		"Could not load %s — update ORDER_BUBBLE_SCENE_PATH" % ORDER_BUBBLE_SCENE_PATH)
	ao.order_bubble_scene = bubble_scene
	add_child_autofree(ao)  # triggers _ready
	return ao


# ==================================================================
# count() — initial state
# ==================================================================

func test_count_returns_zero_on_fresh_instance():
	var ao = _make_arrival_orders()
	assert_eq(ao.count(), 0,
		"A newly-instantiated ArrivalOrders should have no order bubbles")


# ==================================================================
# add() — creates and configures an OrderBubble
# ==================================================================

func test_add_increments_count():
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_eq(ao.count(), 1)


func test_add_multiple_increments_count_each_time():
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	ao.add(SushiOrder.new(Types.SUSHI.TUNA))
	ao.add(SushiOrder.new(Types.SUSHI.SALMON))
	assert_eq(ao.count(), 3)


func test_add_creates_an_order_bubble_child():
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	var child = ao.get_child(0)
	assert_true(child is OrderBubble,
		"add() should instantiate an OrderBubble from order_bubble_scene")


func test_add_assigns_sushi_order_to_bubble():
	var ao = _make_arrival_orders()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.add(order)
	var bubble: OrderBubble = ao.get_child(0)
	assert_eq(bubble.sushi_order, order,
		"add() must call create(order) on the bubble so the order is wired up")


func test_add_connects_bubble_timeout_to_handler():
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	var bubble: OrderBubble = ao.get_child(0)
	assert_gt(bubble.timeout.get_connections().size(), 0,
		"add() must connect bubble.timeout so the manager learns about expiries")


# ==================================================================
# _find_order_bubble — internal lookup
# ==================================================================

func test_find_order_bubble_returns_matching_bubble():
	var ao = _make_arrival_orders()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.add(order)
	var found = ao._find_order_bubble(order)
	assert_not_null(found)
	assert_eq(found.sushi_order, order)


func test_find_order_bubble_returns_null_for_unknown_order():
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	var unknown_order = SushiOrder.new(Types.SUSHI.TUNA)
	assert_null(ao._find_order_bubble(unknown_order),
		"Lookup for an order that was never added must return null")


func test_find_order_bubble_returns_null_when_empty():
	var ao = _make_arrival_orders()
	assert_null(ao._find_order_bubble(SushiOrder.new(Types.SUSHI.TAMAGO)))


func test_find_order_bubble_picks_correct_one_among_many():
	var ao = _make_arrival_orders()
	var o1 = SushiOrder.new(Types.SUSHI.TAMAGO)
	var o2 = SushiOrder.new(Types.SUSHI.TUNA)
	var o3 = SushiOrder.new(Types.SUSHI.SALMON)
	ao.add(o1)
	ao.add(o2)
	ao.add(o3)
	var found = ao._find_order_bubble(o2)
	assert_eq(found.sushi_order, o2,
		"_find_order_bubble must return the right bubble when many exist")


# ==================================================================
# remove_order_bubble() — kicks off the complete animation
# ==================================================================
# remove_order_bubble calls bubble.complete(), which is an async tween that
# eventually queue_frees the node. We can't easily await that here, but we
# can verify complete() was invoked by checking its synchronous side effects:
# OrderBubble.complete() calls set_process(false) before awaiting.

func test_remove_order_bubble_disables_processing_on_target():
	var ao = _make_arrival_orders()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.add(order)
	var bubble: OrderBubble = ao.get_child(0)
	assert_true(bubble.is_processing(), "Sanity: bubble processes after add()")
	ao.remove_order_bubble(order)
	assert_false(bubble.is_processing(),
		"complete() should disable processing as its first synchronous step")


func test_remove_order_bubble_with_unknown_order_is_safe():
	# Source guards via `if order_bubble_to_remove:` — calling with an order
	# that was never added must not crash.
	var ao = _make_arrival_orders()
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	var phantom = SushiOrder.new(Types.SUSHI.TUNA)
	ao.remove_order_bubble(phantom)
	pass_test("remove_order_bubble silently ignores unknown orders")


func test_remove_order_bubble_when_empty_is_safe():
	var ao = _make_arrival_orders()
	var phantom = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.remove_order_bubble(phantom)
	pass_test("remove_order_bubble on an empty container does not crash")


# ==================================================================
# order_timeout signal — bubble timeout is forwarded to the manager
# ==================================================================

func test_order_timeout_fires_when_bubble_emits_timeout():
	var ao = _make_arrival_orders()
	watch_signals(ao)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.add(order)
	var bubble: OrderBubble = ao.get_child(0)
	bubble.timeout.emit(bubble)
	assert_signal_emitted(ao, "order_timeout")


func test_order_timeout_carries_underlying_sushi_order():
	# SchedulingManager relies on receiving the SushiOrder (not the bubble)
	# so it can remove it from the ready queue and update the chef.
	var ao = _make_arrival_orders()
	watch_signals(ao)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	ao.add(order)
	var bubble: OrderBubble = ao.get_child(0)
	bubble.timeout.emit(bubble)
	assert_signal_emitted(ao, "order_timeout")
	var params = get_signal_parameters(ao, "order_timeout")
	assert_eq(params, [order],
		"order_timeout must carry the SushiOrder, not the bubble")


func test_order_timeout_not_emitted_without_bubble_timeout():
	var ao = _make_arrival_orders()
	watch_signals(ao)
	ao.add(SushiOrder.new(Types.SUSHI.TAMAGO))
	ao.add(SushiOrder.new(Types.SUSHI.TUNA))
	assert_signal_not_emitted(ao, "order_timeout")


func test_order_timeout_correct_when_multiple_orders_present():
	# Ensure the right SushiOrder is forwarded when many bubbles exist.
	var ao = _make_arrival_orders()
	watch_signals(ao)
	var o1 = SushiOrder.new(Types.SUSHI.TAMAGO)
	var o2 = SushiOrder.new(Types.SUSHI.TUNA)
	var o3 = SushiOrder.new(Types.SUSHI.SALMON)
	ao.add(o1)
	ao.add(o2)
	ao.add(o3)
	var bubble_for_o2: OrderBubble = ao._find_order_bubble(o2)
	bubble_for_o2.timeout.emit(bubble_for_o2)
	assert_signal_emitted(ao, "order_timeout")
	var params = get_signal_parameters(ao, "order_timeout")
	assert_eq(params, [o2],
		"The forwarded order must be the one whose bubble timed out")


# ==================================================================
# Script / class metadata
# ==================================================================

func test_class_name_is_reachable():
	var t = ArrivalOrders
	assert_not_null(t)


func test_extends_hbox_container():
	var ao = _make_arrival_orders()
	assert_true(ao is HBoxContainer,
		"ArrivalOrders must extend HBoxContainer to lay out bubbles in a row")
