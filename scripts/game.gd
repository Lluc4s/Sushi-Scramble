extends Control
class_name Game


@onready var scheduling_manager = $SchedulingManager
@onready var hud = $HUD
@onready var menu =  $Menu
@onready var algorithm_selector = $AlgorithmSelector
@onready var background_music = $BackgroundMusic
@onready var game_over_sfx = $GameOverSFX
@onready var animation_player = $Animation

var skip_tutorial: bool = false
# ───────────────────────────────────────────────── Difficulty state
var time_elapsed: float = 0.0
var difficulty: float = 0.0 # smooth 0.0 → 1.0
var _spawn_countdown: float = 0.0

const DIFF_TAU = 240.0 # seconds to reach ~63 % of max difficulty
const MAX_ARRIVAL_ORDERS_COUNT = 5
const BURST_PROB_MAX  = 0.8 # burst chance ceiling at full difficulty

# Sushi types grouped by prep time — used to build meaningful burst patterns
const SHORT_TYPES = [Types.SUSHI.TAMAGO, Types.SUSHI.CUCUMBER] 
const MEDIUM_TYPES = [Types.SUSHI.IKURA, Types.SUSHI.SHRIMP, Types.SUSHI.UNI]
const LONG_TYPES  = [Types.SUSHI.TUNA, Types.SUSHI.SALMON]


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	set_process(false)
	animation_player.play("fade_in")
	await animation_player.animation_finished
	if skip_tutorial:
		_start_game()
	else:
		DialogueManager.show_dialogue_balloon(load("res://dialogues/tutorial.dialogue"), "ask", [self])
	

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	time_elapsed += delta
	hud.update_time_elapsed(time_elapsed)
	difficulty = 1.0 - exp(-time_elapsed / DIFF_TAU)
	
	_spawn_countdown -= delta
	if _spawn_countdown <= 0.0:
		var burst_prob = lerp(0.35, BURST_PROB_MAX, difficulty)
		var chance = randf()
		if chance <= burst_prob:
			_spawn_burst()
		else:
			_spawn_single()
			
		# Interval shrinks from 1.5–3.0 s  →  0.4–1.2 s as difficulty rises
		var t_max = lerp(15.0, 10.0, difficulty)
		_spawn_countdown = randf_range(5.0, t_max)


func _start_game() -> void:
	# Just to make sure these are reset before game start
	hud.reset()
	algorithm_selector.reset()
	
	# Play Countdown and start the process
	_spawn_countdown = 2.0  # first spawn interval if 0.0 then it's too instant
	animation_player.play("countdown")
	await animation_player.animation_finished
	set_process(true)
	background_music.play()


# -------------------------------------- Spawn --------------------------------------
func _spawn_single() -> void:
	# If there's more than 4 order in the arrival orders, just skip it
	if scheduling_manager.arrival_orders.count() >= 4:
		return
	# Completely random type, no VIP
	var type = Types.SUSHI.values().pick_random()
	scheduling_manager.add_new_order(SushiOrder.new(type, false, difficulty))


func _spawn_burst() -> void:
	var available_space = MAX_ARRIVAL_ORDERS_COUNT - scheduling_manager.arrival_orders.count()
	# Need at least 3 slots free for a burst to feel like a burst
	if available_space <= 2:
		return
	
	# Pick a random burst size that fits in the available space
	var count = randi_range(3, available_space)
	print("burst count: " + str(count))
	
	var burst_type = [Types.ALGORITHM.SRJF, Types.ALGORITHM.PRIORITY, Types.ALGORITHM.RR].pick_random()
	var orders_to_spawn: Array[SushiOrder] = []
	
	match burst_type:
		# Mix of long and short → SRJF pulls shorts forward, FCFS suffers
		Types.ALGORITHM.SRJF:
			var long_count = randi_range(1, min(2, count - 2))
			var short_count = count - long_count
			for i in long_count:
				orders_to_spawn.append(SushiOrder.new(LONG_TYPES.pick_random(), false, difficulty))
			for i in short_count:
				orders_to_spawn.append(SushiOrder.new(SHORT_TYPES.pick_random(), false, difficulty))
		
		# 1–2 VIPs in a crowd of regulars → VIPs need to jump the queue
		Types.ALGORITHM.PRIORITY:
			var vip_count = randi_range(1, min(2, count - 2))
			var normal_count = count - vip_count
			for i in vip_count:
				orders_to_spawn.append(SushiOrder.new(MEDIUM_TYPES.pick_random(), true, difficulty))
			for i in normal_count:
				var type = Types.SUSHI.values().pick_random()
				orders_to_spawn.append(SushiOrder.new(type, false, difficulty))
		
		# Varied lengths, no VIPs → RR keeps everyone making visible progress
		Types.ALGORITHM.RR:
			# Guarantee variety: at least one long, one short, rest random
			orders_to_spawn.append(SushiOrder.new(LONG_TYPES.pick_random(), false, difficulty))
			orders_to_spawn.append(SushiOrder.new(SHORT_TYPES.pick_random(), false, difficulty))
			for i in count - 2:
				var type = Types.SUSHI.values().pick_random()
				orders_to_spawn.append(SushiOrder.new(type, false, difficulty))
	
	orders_to_spawn.shuffle()
	for order in orders_to_spawn:
		scheduling_manager.add_new_order(order)


# -------------------------------------- Tutorials --------------------------------------
func demo(algorithm: Types.ALGORITHM) -> void:
	var number_of_orders_to_wait: int
	algorithm_selector.reset()
	algorithm_selector.only_show(algorithm)
	await algorithm_selector.algorithm_changed
	algorithm_selector.disabled = true
	match algorithm:
		Types.ALGORITHM.FCFS:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.IKURA))
			await get_tree().create_timer(3.5).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(3.5).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			number_of_orders_to_wait = 3
		Types.ALGORITHM.SRJF:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SALMON))
			await get_tree().create_timer(3.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			number_of_orders_to_wait = 3
		Types.ALGORITHM.PRIORITY:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SHRIMP))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER, true))
			number_of_orders_to_wait = 3
		Types.ALGORITHM.RR:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			await get_tree().create_timer(1.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SHRIMP))
			await get_tree().create_timer(1.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TUNA))
			number_of_orders_to_wait = 3
	while hud.get_total_orders() < number_of_orders_to_wait:
		await get_tree().process_frame
	hud.reset()

func show_limitation(algorithm: Types.ALGORITHM) -> void:
	var number_of_orders_to_wait: int
	match algorithm:
		Types.ALGORITHM.FCFS:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SALMON))
			await get_tree().create_timer(3.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			number_of_orders_to_wait = 3
		Types.ALGORITHM.SRJF:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SALMON))
			await get_tree().create_timer(3.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			number_of_orders_to_wait = 4
		Types.ALGORITHM.PRIORITY:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SHRIMP))
			await get_tree().create_timer(2.0).timeout
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.IKURA, true))
			number_of_orders_to_wait = 3
	while hud.get_total_orders() < number_of_orders_to_wait:
		await get_tree().process_frame
	hud.reset()
	algorithm_selector.reset()
	algorithm_selector.disabled = false


# ------------------------------------ Message ---------------------------------------
func _show_message(text, color):
	# Create floating message
	var msg = Label.new()
	msg.text = text
	msg.modulate = color
	msg.position = Vector2(400, 300)  # Center of screen
	msg.add_theme_font_size_override("font_size", 50)
	add_child(msg)
	# Animate and remove
	var tween = create_tween()
	tween.tween_property(msg, "position:y", msg.position.y - 100, 1.5)
	tween.parallel().tween_property(msg, "modulate:a", 0, 1.5)
	tween.tween_callback(msg.queue_free)
# -------------------------------------- Signals --------------------------------------
func _on_algorithm_selector_algorithm_changed(new_algorithm: Types.ALGORITHM) -> void:
	scheduling_manager.set_algorithm(new_algorithm)


func _on_algorithm_selector_round_robin_quantum_changed(new_quantum_time: float) -> void:
	scheduling_manager.set_quantum_time(new_quantum_time)


func _on_scheduling_manager_order_finished(sushi_order: SushiOrder, is_served: bool) -> void:
	hud.add_wait_time(sushi_order.remaining_wait_time)
	if is_served:
		var calculated_score = sushi_order.calculate_score()
		hud.add_score(calculated_score)
		if calculated_score > 0: _show_message("+" + str(calculated_score), Color.GREEN)
		hud.increment_orders_served()
	else:
		hud.increment_orders_failed()


func _on_hud_game_over(final_score: int) -> void:
	get_tree().paused = true
	background_music.stop()
	game_over_sfx.play()
	menu.set_score_value(final_score)
	menu.show_mode(Menu.MODE.GAME_OVER)


func _on_hud_pause_button_pressed() -> void:
	get_tree().paused = true
	menu.show_mode(Menu.MODE.PAUSE)


func _on_menu_close_button_presssed() -> void:
	get_tree().paused = false


func _on_menu_quit_button_presssed() -> void:
	get_tree().paused = false
	animation_player.play("fade_out")
	await animation_player.animation_finished
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_menu_restart_button_presssed() -> void:
	get_tree().paused = false
	animation_player.play("fade_out")
	await animation_player.animation_finished
	get_tree().reload_current_scene()
