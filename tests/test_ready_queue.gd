extends GutTest
## Unit tests for ReadyQueue (res://scripts/ready_queue.gd)
##
## Run with the GUT plugin (https://github.com/bitwes/Gut).

const READY_QUEUE_SCENE_PATH := "res://scenes/ready_queue.tscn"
const QUEUE_ITEM_SCENE_PATH := "res://scenes/queue_item.tscn"

var ready_queue: ReadyQueue


# ─────────────────────────────────────────────────────────────
# Setup / Teardown
# ─────────────────────────────────────────────────────────────
func before_each() -> void:
	ready_queue = _make_ready_queue()
	add_child_autofree(ready_queue)
	# Wait a frame so @onready vars resolve
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────
func _make_ready_queue() -> ReadyQueue:
	var scene := load(READY_QUEUE_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update READY_QUEUE_SCENE_PATH" %
		READY_QUEUE_SCENE_PATH)
	var queue_item_scene := load(QUEUE_ITEM_SCENE_PATH) as PackedScene
	assert_not_null(queue_item_scene,
		"Could not load %s — update QUEUE_ITEM_SCENE_PATH" %
		QUEUE_ITEM_SCENE_PATH)
	var rq := scene.instantiate() as ReadyQueue
	# _queue_item_scene is normally injected via scheduling_manager.tscn override,
	# so we wire it up manually here.
	rq._queue_item_scene = queue_item_scene
	return rq


func _make_order(sushi_type: Types.SUSHI, is_vip: bool = false, arrival_time: int = -1) -> SushiOrder:
	var order := SushiOrder.new(sushi_type, is_vip)
	# Override arrival_time so tests are deterministic
	# (multiple orders created in the same ms otherwise tie)
	if arrival_time >= 0:
		order.arrival_time = arrival_time
	return order


func _order_at(index: int) -> SushiOrder:
	var item := ready_queue._queue_container.get_child(index) as QueueItem
	return item.sushi_order


func _queue_size() -> int:
	return ready_queue._queue_container.get_child_count()


# ─────────────────────────────────────────────────────────────
# is_empty()
# ─────────────────────────────────────────────────────────────
func test_is_empty_returns_true_on_fresh_queue() -> void:
	assert_true(ready_queue.is_empty(), "A new queue should be empty")


func test_is_empty_returns_false_after_add() -> void:
	ready_queue.add(_make_order(Types.SUSHI.SALMON))
	assert_false(ready_queue.is_empty(), "Queue should not be empty after add()")


# ─────────────────────────────────────────────────────────────
# add()
# ─────────────────────────────────────────────────────────────
func test_add_increases_size_by_one() -> void:
	ready_queue.add(_make_order(Types.SUSHI.SALMON))
	assert_eq(_queue_size(), 1)
	ready_queue.add(_make_order(Types.SUSHI.TUNA))
	assert_eq(_queue_size(), 2)


func test_add_appends_to_back() -> void:
	var first := _make_order(Types.SUSHI.SALMON)
	var second := _make_order(Types.SUSHI.TUNA)
	var third := _make_order(Types.SUSHI.IKURA)
	ready_queue.add(first)
	ready_queue.add(second)
	ready_queue.add(third)
	assert_eq(_order_at(0), first, "First-added order should be at index 0")
	assert_eq(_order_at(1), second, "Second-added order should be at index 1")
	assert_eq(_order_at(2), third, "Third-added order should be at index 2")


# ─────────────────────────────────────────────────────────────
# add_to_front()
# ─────────────────────────────────────────────────────────────
func test_add_to_front_places_item_at_index_zero() -> void:
	var existing := _make_order(Types.SUSHI.SALMON)
	var pushed := _make_order(Types.SUSHI.TUNA)
	ready_queue.add(existing)
	ready_queue.add_to_front(pushed)
	assert_eq(_order_at(0), pushed, "Front-added order should be at index 0")
	assert_eq(_order_at(1), existing, "Existing order should be shifted back")


func test_add_to_front_on_empty_queue() -> void:
	var order := _make_order(Types.SUSHI.SHRIMP)
	ready_queue.add_to_front(order)
	assert_eq(_queue_size(), 1)
	assert_eq(_order_at(0), order)


# ─────────────────────────────────────────────────────────────
# pop_front()
# ─────────────────────────────────────────────────────────────
func test_pop_front_returns_first_order() -> void:
	var first := _make_order(Types.SUSHI.SALMON)
	var second := _make_order(Types.SUSHI.TUNA)
	ready_queue.add(first)
	ready_queue.add(second)
	var popped := ready_queue.pop_front()
	assert_eq(popped, first, "pop_front should return the first-added order")


func test_pop_front_removes_item_from_queue() -> void:
	ready_queue.add(_make_order(Types.SUSHI.SALMON))
	ready_queue.pop_front()
	# queue_free() is deferred — wait one frame for the child to actually leave
	await get_tree().process_frame
	assert_true(ready_queue.is_empty(), "Queue should be empty after popping the only item")


func test_pop_front_advances_to_next_item() -> void:
	var first := _make_order(Types.SUSHI.SALMON)
	var second := _make_order(Types.SUSHI.TUNA)
	ready_queue.add(first)
	ready_queue.add(second)
	ready_queue.pop_front()
	await get_tree().process_frame
	assert_eq(_queue_size(), 1)
	assert_eq(_order_at(0), second, "After popping front, second order should be at index 0")


# ─────────────────────────────────────────────────────────────
# remove()
# ─────────────────────────────────────────────────────────────
func test_remove_specific_order_keeps_others() -> void:
	var a := _make_order(Types.SUSHI.SALMON)
	var b := _make_order(Types.SUSHI.TUNA)
	var c := _make_order(Types.SUSHI.IKURA)
	ready_queue.add(a)
	ready_queue.add(b)
	ready_queue.add(c)
	ready_queue.remove(b)
	await get_tree().process_frame
	assert_eq(_queue_size(), 2)
	assert_eq(_order_at(0), a)
	assert_eq(_order_at(1), c)


func test_remove_front_item() -> void:
	var a := _make_order(Types.SUSHI.SALMON)
	var b := _make_order(Types.SUSHI.TUNA)
	ready_queue.add(a)
	ready_queue.add(b)
	ready_queue.remove(a)
	await get_tree().process_frame
	assert_eq(_queue_size(), 1)
	assert_eq(_order_at(0), b)


# ─────────────────────────────────────────────────────────────
# sort() — FCFS
# ─────────────────────────────────────────────────────────────
func test_sort_fcfs_orders_by_arrival_time() -> void:
	var first := _make_order(Types.SUSHI.SALMON, false, 100)
	var second := _make_order(Types.SUSHI.TUNA, false, 200)
	var third := _make_order(Types.SUSHI.IKURA, false, 300)

	# Add in non-arrival order
	ready_queue.add(third)
	ready_queue.add(first)
	ready_queue.add(second)

	ready_queue.sort(Types.ALGORITHM.FCFS)

	assert_eq(_order_at(0), first, "Earliest arrival should be at front")
	assert_eq(_order_at(1), second)
	assert_eq(_order_at(2), third, "Latest arrival should be at back")


# ─────────────────────────────────────────────────────────────
# sort() — SRJF
# ─────────────────────────────────────────────────────────────
func test_sort_srjf_orders_by_remaining_prep_time() -> void:
	# Prep times from sushi_order.gd:
	# CUCUMBER = 4, TAMAGO = 5, IKURA = 7, SALMON = 14, TUNA = 16
	var tuna := _make_order(Types.SUSHI.TUNA)        # 16
	var cucumber := _make_order(Types.SUSHI.CUCUMBER) # 4
	var salmon := _make_order(Types.SUSHI.SALMON)     # 14
	var tamago := _make_order(Types.SUSHI.TAMAGO)     # 5

	ready_queue.add(tuna)
	ready_queue.add(cucumber)
	ready_queue.add(salmon)
	ready_queue.add(tamago)

	ready_queue.sort(Types.ALGORITHM.SRJF)

	assert_eq(_order_at(0), cucumber, "Shortest job (4s) should be first")
	assert_eq(_order_at(1), tamago,   "Second-shortest (5s) should be second")
	assert_eq(_order_at(2), salmon,   "Third-shortest (14s) should be third")
	assert_eq(_order_at(3), tuna,     "Longest (16s) should be last")


func test_sort_srjf_uses_remaining_not_total_prep_time() -> void:
	# Make TUNA "almost done" so its remaining time beats CUCUMBER
	var tuna := _make_order(Types.SUSHI.TUNA)         # required = 16
	tuna.elapsed_prep_time = 15.0                      # remaining = 1
	var cucumber := _make_order(Types.SUSHI.CUCUMBER) # remaining = 4

	ready_queue.add(cucumber)
	ready_queue.add(tuna)

	ready_queue.sort(Types.ALGORITHM.SRJF)

	assert_eq(_order_at(0), tuna,
		"Tuna with 1s remaining should beat cucumber with 4s remaining")
	assert_eq(_order_at(1), cucumber)


# ─────────────────────────────────────────────────────────────
# sort() — PRIORITY
# ─────────────────────────────────────────────────────────────
func test_sort_priority_puts_vips_before_non_vips() -> void:
	var regular_a := _make_order(Types.SUSHI.SALMON, false, 100)
	var vip_a     := _make_order(Types.SUSHI.TUNA,   true,  200)
	var regular_b := _make_order(Types.SUSHI.IKURA,  false, 300)
	var vip_b     := _make_order(Types.SUSHI.SHRIMP, true,  400)

	ready_queue.add(regular_a)
	ready_queue.add(vip_a)
	ready_queue.add(regular_b)
	ready_queue.add(vip_b)

	ready_queue.sort(Types.ALGORITHM.PRIORITY)

	assert_true(_order_at(0).is_vip,  "Index 0 should be a VIP")
	assert_true(_order_at(1).is_vip,  "Index 1 should be a VIP")
	assert_false(_order_at(2).is_vip, "Index 2 should be non-VIP")
	assert_false(_order_at(3).is_vip, "Index 3 should be non-VIP")


func test_sort_priority_breaks_vip_ties_by_arrival_time() -> void:
	var vip_late  := _make_order(Types.SUSHI.SALMON, true, 500)
	var vip_early := _make_order(Types.SUSHI.TUNA,   true, 100)

	ready_queue.add(vip_late)
	ready_queue.add(vip_early)

	ready_queue.sort(Types.ALGORITHM.PRIORITY)

	assert_eq(_order_at(0), vip_early, "Earlier-arriving VIP should be first")
	assert_eq(_order_at(1), vip_late)


func test_sort_priority_breaks_non_vip_ties_by_arrival_time() -> void:
	var late  := _make_order(Types.SUSHI.SALMON, false, 500)
	var early := _make_order(Types.SUSHI.TUNA,   false, 100)

	ready_queue.add(late)
	ready_queue.add(early)

	ready_queue.sort(Types.ALGORITHM.PRIORITY)

	assert_eq(_order_at(0), early, "Earlier-arriving non-VIP should be first")
	assert_eq(_order_at(1), late)


# ─────────────────────────────────────────────────────────────
# sort() — RR (no-op)
# ─────────────────────────────────────────────────────────────
func test_sort_rr_preserves_existing_order() -> void:
	var first := _make_order(Types.SUSHI.SALMON, false, 300)  # late arrival
	var second := _make_order(Types.SUSHI.TUNA,  false, 100)  # earliest
	var third := _make_order(Types.SUSHI.CUCUMBER, false, 200)

	ready_queue.add(first)
	ready_queue.add(second)
	ready_queue.add(third)

	ready_queue.sort(Types.ALGORITHM.RR)

	# RR should NOT reorder — insertion order is preserved
	assert_eq(_order_at(0), first)
	assert_eq(_order_at(1), second)
	assert_eq(_order_at(2), third)


# ─────────────────────────────────────────────────────────────
# sort() — empty queue
# ─────────────────────────────────────────────────────────────
func test_sort_on_empty_queue_does_not_crash() -> void:
	ready_queue.sort(Types.ALGORITHM.FCFS)
	ready_queue.sort(Types.ALGORITHM.SRJF)
	ready_queue.sort(Types.ALGORITHM.PRIORITY)
	ready_queue.sort(Types.ALGORITHM.RR)
	assert_true(ready_queue.is_empty())
