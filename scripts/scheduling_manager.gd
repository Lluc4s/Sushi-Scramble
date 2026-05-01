extends Control
class_name SchedulingManager
signal order_finished(sushi_order: SushiOrder, is_served: bool)

@onready var chef: Chef = $Chef
@onready var arrival_orders: ArrivalOrders = $ArrivalOrders
@onready var ready_queue: ReadyQueue = $ReadyQueue

var selected_algorithm: Types.ALGORITHM
var selected_quantum_time: float

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if selected_algorithm != Types.ALGORITHM.NONE and not ready_queue.is_empty() and not chef.is_prep():
		# Ready queue is always get re-sorted when necessaaryy, so the first order of the queue is always the next order.
		var next_order_to_prep: SushiOrder = ready_queue.pop_front()
		chef.prep(next_order_to_prep, selected_quantum_time if selected_algorithm == Types.ALGORITHM.RR else 0.0)


func set_algorithm(new_algorithm: Types.ALGORITHM):
	selected_algorithm = new_algorithm
	
	# Preempt the current preparing order, if any, so the new algorithm can choose the next order from a new re-sorted ready queue.
	if chef.is_prep():
		var preempted_sushi_order = chef.preempt()
		ready_queue.add(preempted_sushi_order)
	
	# Re-sort the queue under the new algorithm's ordering requirements.
	# For round robin, re-sort the queue by arrival time (FCFS) as it has no ordering requirement
	if new_algorithm == Types.ALGORITHM.RR:
		ready_queue.sort(Types.ALGORITHM.FCFS)
	else:
		ready_queue.sort(new_algorithm)


func set_quantum_time(new_quantum_time: float) -> void:
	selected_quantum_time = new_quantum_time
	if chef.is_prep():
		var preempted_sushi_order = chef.preempt()
		ready_queue.add_to_front(preempted_sushi_order)


func add_new_order(new_order: SushiOrder) -> void:
	arrival_orders.add(new_order)
	ready_queue.add(new_order)
	
	# Only check for preemption and re-sort the ready queue everytime the new order is added, if current algorithm is either SRJF or Priority
	match selected_algorithm:
			Types.ALGORITHM.SRJF:
				if chef.is_prep() and new_order.get_remaining_prep_time() < chef.current_prep_order.get_remaining_prep_time():
					var preempted_sushi_order = chef.preempt()
					ready_queue.add(preempted_sushi_order)
				ready_queue.sort(selected_algorithm)
			
			Types.ALGORITHM.PRIORITY:
				if chef.is_prep() and new_order.is_vip and not chef.current_prep_order.is_vip:
					var preempted_sushi_order = chef.preempt()
					ready_queue.add(preempted_sushi_order)
				ready_queue.sort(selected_algorithm)


func _on_arrival_orders_order_timeout(failed_order: SushiOrder) -> void:
	emit_signal("order_finished", failed_order, false)
	if chef.is_prep_order(failed_order): chef.preempt()
	ready_queue.remove(failed_order)


func _on_chef_prep_completed(completed_order: SushiOrder) -> void:
	emit_signal("order_finished", completed_order, true)
	print("✅ Order ", completed_order.get_type_name(), " cooked!")
	arrival_orders.remove_order_bubble(completed_order)


func _on_chef_quantum_time_reached(order_to_add_to_queue: SushiOrder) -> void:
	ready_queue.add(order_to_add_to_queue)
