extends Control
class_name SchedulingManager
signal order_finished(sushi_order: SushiOrder, is_served: bool)

@onready var chef = $Chef
@onready var arrival_orders = $ArrivalOrders
@onready var ready_queue = $ReadyQueue


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if ready_queue.current_algorithm != Types.ALGORITHM.NONE and not ready_queue.is_empty() and not chef.is_prep():
		var order_to_prep = ready_queue.get_next_order()
		chef.prep(order_to_prep)


func _show_message(text, color):
	# Create floating message
	var msg = Label.new()
	msg.text = text
	msg.modulate = color
	msg.position = Vector2(400, 300)  # Center of screen
	msg.add_theme_font_size_override("font_size", 24)
	add_child(msg)
	# Animate and remove
	var tween = create_tween()
	tween.tween_property(msg, "position:y", msg.position.y - 100, 1.5)
	tween.parallel().tween_property(msg, "modulate:a", 0, 1.5)
	tween.tween_callback(msg.queue_free)


func set_algorithm(new_algorithm: Types.ALGORITHM):
	print("ready_new: " + str(new_algorithm))
	ready_queue.current_algorithm = new_algorithm
	if new_algorithm == Types.ALGORITHM.RR: ready_queue.sort(Types.ALGORITHM.FCFS)
	if chef.is_prep():
		var paused_sushi_order = chef.stop()
		ready_queue.add(paused_sushi_order)
	else:
		ready_queue.sort()


func set_quantum_time(new_quantum_time: float) -> void:
	print("chef_set_quantum_time: " + str(new_quantum_time))
	chef.quantum_time = new_quantum_time


func get_all_orders() -> Array[SushiOrder]:
	var sushi_orders: Array[SushiOrder] = []
	for order_bubble: OrderBubble in arrival_orders.get_children():
		sushi_orders.append(order_bubble.sushi_order)
	return sushi_orders


func add_new_order(new_order: SushiOrder) -> void:
	match ready_queue.current_algorithm:
			Types.ALGORITHM.SRJF:
				if chef.is_prep() and new_order.get_remaining_prep_time() < chef.current_prep_order.get_remaining_prep_time():
					print("srjf shorter arrived")
					var paused_sushi_order = chef.stop()
					ready_queue.add(paused_sushi_order)
			Types.ALGORITHM.PRIORITY:
				if chef.is_prep() and new_order.is_vip and not chef.current_prep_order.is_vip:
					var paused_sushi_order = chef.stop()
					ready_queue.add(paused_sushi_order)
	ready_queue.add(new_order)
	arrival_orders.add(new_order)


func _on_arrival_orders_order_timeout(failed_order: SushiOrder) -> void:
	emit_signal("order_finished", failed_order, false)
	_show_message("Order Timeout!", Color.RED)
	if chef.is_prep_order(failed_order): chef.stop()
	ready_queue.remove(failed_order)


func _on_chef_prep_completed(completed_order: SushiOrder) -> void:
	emit_signal("order_finished", completed_order, true)
	print("✅ Order ", completed_order.get_type_name(), " cooked!")
	_show_message("Order Completed!", Color.GREEN)
	arrival_orders.remove_order_bubble(completed_order)


func _on_chef_quantum_time_reached(order_to_add_to_queue: SushiOrder) -> void:
	print("reached")
	ready_queue.add(order_to_add_to_queue)
