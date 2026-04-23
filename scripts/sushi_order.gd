extends RefCounted
class_name SushiOrder

var sushi_type: Types.SUSHI
var required_prep_time: float # burst time
var elapsed_prep_time: float
var _initial_wait_time: float
var remaining_wait_time: float
var is_vip: bool
var is_being_prep: bool
var arrival_time: int


func _init(_sushi_type: Types.SUSHI, _is_vip: bool = false, _difficulty: float = 1.0):
	sushi_type = _sushi_type
	
	match sushi_type:
		Types.SUSHI.SALMON:
			required_prep_time = 14.0
		Types.SUSHI.TUNA:
			required_prep_time = 16.0
		Types.SUSHI.SHRIMP:
			required_prep_time = 8.0
		Types.SUSHI.TAMAGO:
			required_prep_time = 5.0
		Types.SUSHI.IKURA:
			required_prep_time = 7.0
		Types.SUSHI.UNI:
			required_prep_time = 6.0
		Types.SUSHI.CUCUMBER:
			required_prep_time = 4.0
	
	elapsed_prep_time = 0.0
	is_vip = _is_vip
	is_being_prep = false
	arrival_time = Time.get_ticks_msec()
	
	var base_wait = sqrt(required_prep_time) * lerp(6.0, 3.0, _difficulty)
	_initial_wait_time = base_wait
	if _is_vip: _initial_wait_time *= 0.6
	remaining_wait_time = _initial_wait_time

func get_type_name() -> String:
	return Types.SUSHI.keys()[sushi_type].capitalize()	


func get_icon_path() -> String:
	var icon_path = "res://assets/icons/" + Types.SUSHI.keys()[sushi_type].to_lower() + "_sushi_icon.png"
	assert(ResourceLoader.exists(icon_path), "Missing icon for: " + Types.SUSHI.keys()[sushi_type].capitalize())
	return icon_path


func get_remaining_prep_time() -> float:
	return required_prep_time - elapsed_prep_time

func get_wait_time_ratio() -> float:
	return remaining_wait_time / _initial_wait_time

func calculate_score() -> int:
	var base_score = required_prep_time * 10
	var vip_bonus = 50 if is_vip else 0
	
	# How much of the wait budget was consumed — lower is better
	var wait_time_ratio = get_wait_time_ratio()
	
	var time_multiplier = 1.0
	var time_bonus = 0
	
	if wait_time_ratio <= 0.25:
		# Served almost immediately — very efficient algorithm choice
		time_multiplier = 1.5
		time_bonus = 100
	elif wait_time_ratio <= 0.5:
		time_multiplier = 1.2
		time_bonus = 50
	elif wait_time_ratio <= 0.75:
		time_multiplier = 1.0
		time_bonus = 0
	elif wait_time_ratio <= 1.0:
		# Barely made it — poor algorithm choice but survived
		time_multiplier = 0.7
		time_bonus = -25
	else:
		return 0
	
	return int((base_score + vip_bonus + time_bonus) * time_multiplier)
