extends Control
class_name ReadyQueue

@export var _queue_item_scene: PackedScene
@onready var _queue_container = $HBoxContainer/QueueBox/QueueContainer

func is_empty() -> bool:
	return _queue_container.get_child_count() == 0


func pop_front() -> SushiOrder:
	var queue_item: QueueItem = _queue_container.get_child(0)
	queue_item.queue_free()
	return queue_item.sushi_order


func add(order_to_add: SushiOrder) -> void:
	var queue_item: QueueItem = _queue_item_scene.instantiate()
	_queue_container.add_child(queue_item)
	queue_item.create(order_to_add)


func add_to_front(order_to_add: SushiOrder) -> void:
	var queue_item: QueueItem = _queue_item_scene.instantiate()
	_queue_container.add_child(queue_item)
	_queue_container.move_child(queue_item, 0)
	queue_item.create(order_to_add)


func remove(order_to_remove: SushiOrder) -> void:
	var queue_item := _find_queue_item_for_order(order_to_remove)
	queue_item.queue_free()


func sort(algorithm_type: Types.ALGORITHM) -> void:
	# Pull data out of children, sort, then reorder nodes to match
	var items: Array[QueueItem] = []
	for child in _queue_container.get_children():
		items.append(child as QueueItem)

	match algorithm_type:
		Types.ALGORITHM.FCFS:
			items.sort_custom(func(a, b): return a.sushi_order.arrival_time < b.sushi_order.arrival_time)
		Types.ALGORITHM.SRJF:
			items.sort_custom(func(a, b): return a.sushi_order.get_remaining_prep_time() < b.sushi_order.get_remaining_prep_time())
		Types.ALGORITHM.PRIORITY:
			items.sort_custom(_priority_sort)
		Types.ALGORITHM.RR:
			pass

	for i in range(items.size()):
		_queue_container.move_child(items[i], i)

# Helper to find if a UI node already exists for a specific order
func _find_queue_item_for_order(order_to_find: SushiOrder) -> QueueItem:
	for queue_item: QueueItem in _queue_container.get_children():
		if queue_item.sushi_order == order_to_find:
			return queue_item
	return null


func _priority_sort(a: QueueItem, b: QueueItem) -> bool:
	if a.sushi_order.is_vip != b.sushi_order.is_vip:
		return a.sushi_order.is_vip # VIPs (true) come before non-VIPs (false)
	return a.sushi_order.arrival_time < b.sushi_order.arrival_time
