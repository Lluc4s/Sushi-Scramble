extends Control
class_name Chef

signal prep_completed(completed_order: SushiOrder)
signal quantum_time_reached(order_to_add_to_queue: SushiOrder)

@onready var _chef_sprite = $ChefSprite
@onready var _order_detail_panel = $OrderDetailPanel
@onready var _sushi_label = $OrderDetailPanel/MarginContainer/VBoxContainer/SushiLabel
@onready var _sushi_icon = $OrderDetailPanel/MarginContainer/VBoxContainer/SushiIcon
@onready var _prep_progress_bar =  $OrderDetailPanel/MarginContainer/VBoxContainer/PrepProgressBar

var current_prep_order: SushiOrder
var quantum_time: float
var elapsed_quantum_time: float

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	current_prep_order = null
	quantum_time = 0.0
	elapsed_quantum_time = 0.0
	_order_detail_panel.hide()
	_chef_sprite.play("shaping_rice")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if current_prep_order:
		current_prep_order.elapsed_prep_time += delta
		elapsed_quantum_time += delta
		_prep_progress_bar.value = current_prep_order.elapsed_prep_time
		
		var remaining = current_prep_order.get_remaining_prep_time()
		# ✅ PRIORITY: job completion FIRST
		if remaining <= 0:
			complete_current_order()
			return
		# ✅ THEN quantum check
		if quantum_time > 0.0 and elapsed_quantum_time >= quantum_time:
			preempt_current_order()
			return
		# Change timer color based on progress
		var progress = current_prep_order.elapsed_prep_time / current_prep_order.required_prep_time
		if progress < 0.3:
			_prep_progress_bar.modulate = Color.RED  # Almost done
		elif progress < 0.6:
			_prep_progress_bar.modulate = Color.YELLOW  # Halfway
		else:
			_prep_progress_bar.modulate = Color.GREEN  # Just started


func is_prep() -> bool:
	return current_prep_order != null


func is_prep_order(sushi_order: SushiOrder) -> bool:
	return current_prep_order == sushi_order


func prep(sushi_order: SushiOrder) -> void:
	_sushi_label.text = sushi_order.get_type_name()
	_sushi_icon.texture = load(sushi_order.get_icon_path())
	_prep_progress_bar.max_value = sushi_order.required_prep_time
	_prep_progress_bar.value = sushi_order.elapsed_prep_time
	_order_detail_panel.show()
	sushi_order.is_being_prep = true
	current_prep_order = sushi_order
	elapsed_quantum_time = 0.0
	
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


func stop() -> SushiOrder:
	var paused_sushi_order = current_prep_order
	current_prep_order.is_being_prep = false
	reset_chef()
	return paused_sushi_order


func complete_current_order():
	if current_prep_order == null:
		return
	emit_signal("prep_completed", current_prep_order)
	reset_chef()
	

func preempt_current_order():
	if current_prep_order == null:
		return
	emit_signal("quantum_time_reached", current_prep_order)
	current_prep_order.is_being_prep = false
	reset_chef()


func reset_chef():
	current_prep_order = null
	_order_detail_panel.hide()
	_chef_sprite.play("shaping_rice")
