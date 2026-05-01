extends Panel
class_name HUD
signal game_over(final_score: int)
signal pause_button_pressed


const LIVES: int = 5
@onready var _time_elapased_val = $MarginContainer/HBoxContainer/TimeElapsed/Box/Value
@onready var _score_val = $MarginContainer/HBoxContainer/Score/Box/Value
@onready var _lives_val = $MarginContainer/HBoxContainer/Lives/Box/Value
@onready var _avg_wait_time_val = $MarginContainer/HBoxContainer/VBoxContainer/AvgWaitTime/Value
@onready var _order_served_val = $MarginContainer/HBoxContainer/VBoxContainer/OrderServed/Value
@onready var _pause_button = $MarginContainer/HBoxContainer/PauseButton
var _score: int
var _total_wait_time: float
var orders_failed: int
var orders_served: int


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	reset()


func reset() -> void:
	_score = 0
	_total_wait_time = 0.0
	orders_failed = 0
	orders_served = 0
	_time_elapased_val.text = "00:00"
	_score_val.text = "0"
	_lives_val.text = "❤️❤️❤️❤️❤️"
	_avg_wait_time_val.text = "0.00"
	_order_served_val.text = "0"


func update_time_elapsed(new_time: float) -> void:
	_time_elapased_val.text = _format_time(new_time)


func add_score(add_amount: int) -> void:
	_score += add_amount
	_score_val.text = str(_score)


func add_wait_time(add_amount: float) -> void:
	if add_amount < 0:
		push_warning("Negative wait time: %f" % [add_amount])
	_total_wait_time += add_amount
	_avg_wait_time_val.text = "%.2f" % (_total_wait_time / (orders_served + orders_failed))


func increment_orders_served() -> void:
	orders_served += 1
	_order_served_val.text = str(orders_served)


func increment_orders_failed() -> void:
	orders_failed += 1
	_lives_val.text = "❤️".repeat(LIVES - orders_failed) + "🖤".repeat(orders_failed)
	if orders_failed >= LIVES: emit_signal("game_over", _score)


func get_total_orders() -> int:
	return orders_served + orders_failed


# Helper function to format time as MM:SS
func _format_time(time_sec: float) -> String:
	var total_time_sec = int(time_sec)
	var minutes = total_time_sec / 60
	var remaining_time_sec = total_time_sec % 60
	return "%02d:%02d" % [minutes, remaining_time_sec]


func _on_pause_button_pressed() -> void:
	emit_signal("pause_button_pressed")
