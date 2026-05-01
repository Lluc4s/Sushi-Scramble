extends Control
class_name Chef
signal prep_completed(completed_order: SushiOrder)
signal quantum_time_reached(order_to_add_to_queue: SushiOrder)


@onready var _chef_sprite = $ChefSprite
@onready var _order_detail_panel = $OrderDetailPanel
@onready var _sushi_label = $OrderDetailPanel/MarginContainer/VBoxContainer/SushiLabel
@onready var _sushi_icon = $OrderDetailPanel/MarginContainer/VBoxContainer/SushiIcon
@onready var _prep_progress_bar =  $OrderDetailPanel/MarginContainer/VBoxContainer/PrepProgressBar
@onready var _quantum_time_progress_bar = $QuantumTimeProgressBar
@onready var _quantum_time_progress_bar_label =  $QuantumTimeProgressBar/Label


var current_prep_order: SushiOrder
var _quantum_time: float
var _remaining_quantum_time: float


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	current_prep_order = null
	_quantum_time = 0.0
	_remaining_quantum_time = 0.0
	_quantum_time_progress_bar.hide()
	_order_detail_panel.hide()
	_chef_sprite.play("shaping_rice")


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if current_prep_order:
		current_prep_order.elapsed_prep_time += delta
		_prep_progress_bar.value = current_prep_order.elapsed_prep_time
		
		if _quantum_time:
			_remaining_quantum_time -= delta
			_quantum_time_progress_bar.value = _remaining_quantum_time
		
		
		var remaining = current_prep_order.get_remaining_prep_time()
		# ✅ PRIORITY: job completion FIRST
		if remaining <= 0.0:
			complete_current_order()
			return
		# ✅ THEN quantum check
		if _quantum_time and _remaining_quantum_time <= 0.0:
			var preempted_sushi_order = preempt()
			emit_signal("quantum_time_reached", preempted_sushi_order)
			return
		
		# Change progress bar color based on progress
		var progress = current_prep_order.elapsed_prep_time / current_prep_order.required_prep_time
		if progress < 0.3:
			_prep_progress_bar.modulate = Color.RED 
		elif progress < 0.6:
			_prep_progress_bar.modulate = Color.YELLOW
		else:
			_prep_progress_bar.modulate = Color.GREEN


func set_quantum_time(new_quantum_time: float):
	_quantum_time = new_quantum_time
	_quantum_time_progress_bar.max_value = new_quantum_time
	_quantum_time_progress_bar.value = new_quantum_time
	_quantum_time_progress_bar_label.text = "%.1f" % new_quantum_time
	_remaining_quantum_time = new_quantum_time


func is_prep() -> bool:
	return current_prep_order != null


func is_prep_order(sushi_order: SushiOrder) -> bool:
	return current_prep_order == sushi_order


func prep(sushi_order: SushiOrder, quantum_time: float = 0.0) -> void:
	_sushi_label.text = sushi_order.get_type_name()
	_sushi_icon.texture = load(sushi_order.get_icon_path())
	_prep_progress_bar.max_value = sushi_order.required_prep_time
	_prep_progress_bar.value = sushi_order.elapsed_prep_time
	_order_detail_panel.show()
	sushi_order.is_being_prep = true
	current_prep_order = sushi_order
	
	if quantum_time: set_quantum_time(quantum_time)
	_quantum_time_progress_bar.visible = true if quantum_time else false
	
	match current_prep_order.sushi_type:
		Types.SUSHI.SALMON:
			_chef_sprite.play("salmon_nigiri")
		Types.SUSHI.TUNA:
			_chef_sprite.play("tuna_nigiri")
		Types.SUSHI.SHRIMP:
			_chef_sprite.play("shrimp_nigiri")
		Types.SUSHI.TAMAGO:
			_chef_sprite.play("tamago_sushi")
		Types.SUSHI.IKURA:
			_chef_sprite.play("ikura_sushi")
		Types.SUSHI.UNI:
			_chef_sprite.play("uni_sushi")
		Types.SUSHI.CUCUMBER:
			_chef_sprite.play("cucumber_maki")


func preempt() -> SushiOrder:
	var preempted_sushi_order = current_prep_order
	current_prep_order.is_being_prep = false
	_reset_chef()
	return preempted_sushi_order


func complete_current_order():
	if current_prep_order == null:
		return
	emit_signal("prep_completed", current_prep_order)
	_reset_chef()


func _reset_chef():
	current_prep_order = null
	_order_detail_panel.hide()
	_quantum_time_progress_bar.hide()
	set_quantum_time(0.0)
	_chef_sprite.play("shaping_rice")
