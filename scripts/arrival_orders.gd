extends HBoxContainer
class_name ArrivalOrders
signal order_timeout(sushi_order: SushiOrder)


@export var order_bubble_scene: PackedScene


func count() -> int:
	return get_child_count()


func add(sushi_order: SushiOrder) -> void:
	# create an instance and connect signals
	var order_bubble = order_bubble_scene.instantiate()
	order_bubble.connect("timeout", _on_timeout)
	# Add to container
	add_child(order_bubble)
	order_bubble.create(sushi_order)


func remove_order_bubble(sushi_order: SushiOrder) -> void:
	var order_bubble_to_remove = _find_order_bubble(sushi_order)
	if order_bubble_to_remove: order_bubble_to_remove.complete()


func _find_order_bubble(sushi_order: SushiOrder) -> OrderBubble:
	for order_bubble in get_children():
		if order_bubble is OrderBubble and order_bubble.sushi_order == sushi_order:
			return order_bubble
	return null


func _on_timeout(order_bubble: OrderBubble) -> void:
	print("⏰ Order ", order_bubble.sushi_order.get_type_name(), " timed out and left!")
	emit_signal("order_timeout", order_bubble.sushi_order)
