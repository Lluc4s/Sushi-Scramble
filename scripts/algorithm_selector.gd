extends OptionButton
class_name AlgorithmSelector


signal algorithm_changed(new_algorithm: Types.ALGORITHM)
signal round_robin_quantum_changed(new_quantum_time: float)


@onready var _round_robin_panel = $RoundRobinPanel
@onready var _spin_box = $RoundRobinPanel/MarginContainer/HBoxContainer/SpinBox
const DEFAULT_QUANTUM_TIME = 2.0


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_round_robin_panel.hide()
	_spin_box.set_value_no_signal(DEFAULT_QUANTUM_TIME)


func reset():
	select(0)
	_on_item_selected(0)
	emit_signal("algorithm_changed", get_item_id(0))
	disabled = false
	_spin_box.set_value_no_signal(DEFAULT_QUANTUM_TIME)
	for index in get_item_count():
		set_item_disabled(index, false)


func only_show(algorithm: Types.ALGORITHM):
	for index in get_item_count():
		var id = get_item_id(index)
		set_item_disabled(index, id != algorithm)
	show_popup()


func _on_item_selected(index: int) -> void:
	var selected_algorithm: Types.ALGORITHM = get_item_id(index)
	emit_signal("algorithm_changed", selected_algorithm)
	
	if selected_algorithm == Types.ALGORITHM.RR:
		_round_robin_panel.show()
		emit_signal("round_robin_quantum_changed", _spin_box.value)
	else:
		_round_robin_panel.hide()
		
	for i in get_item_count():
		set_item_disabled(i, i == index)


func _on_spin_box_value_changed(new_value: float) -> void:
	print("new: " + str(new_value))
	emit_signal("round_robin_quantum_changed", new_value)
