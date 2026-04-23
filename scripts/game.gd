extends Control
class_name Game


@onready var scheduling_manager = $SchedulingManager
@onready var hud = $HUD
@onready var menu =  $Menu
@onready var algorithm_selector = $AlgorithmSelector
@onready var background_music = $BackgroundMusic
@onready var game_over_sfx = $GameOverSFX
@onready var animation_player = $Animation
# ───────────────────────────────────────────────── Difficulty state
var time_elapsed: float = 0.0
var difficulty: float = 0.0 # smooth 0.0 → 1.0
var _spawn_countdown: float = 0.0

const DIFF_TAU = 240.0 # seconds to reach ~63 % of max difficulty
const MAX_ARRIVAL_ORDERS_COUNT = 5
const BURST_PROB_MAX  = 0.8 # burst chance ceiling at full difficulty

# Sushi types grouped by prep time — used to build meaningful burst patterns
const SHORT_TYPES = [Types.SUSHI.TAMAGO, Types.SUSHI.CUCUMBER]              # 3 s
const MEDIUM_TYPES = [Types.SUSHI.IKURA, Types.SUSHI.SHRIMP, Types.SUSHI.UNI]  # 6–8 s
const LONG_TYPES  = [Types.SUSHI.TUNA, Types.SUSHI.SALMON]                  # 10–15 s


# ───────────────────────────────────────────────── Lifecycle
func _ready() -> void:
	set_process(false)
	animation_player.play("fade_in")
	await animation_player.animation_finished
	DialogueManager.show_dialogue_balloon(load("res://dialogues/tutorial.dialogue"), "ask", [self])
	


func _process(delta: float) -> void:
	time_elapsed += delta
	hud.update_time_elapsed(time_elapsed)
	difficulty = 1.0 - exp(-time_elapsed / DIFF_TAU)
	
	_spawn_countdown -= delta
	if _spawn_countdown <= 0.0:
		var burst_prob = lerp(0.35, BURST_PROB_MAX, difficulty)
		var chance = randf()
		if chance <= burst_prob:
			await _spawn_burst()
		else:
			await _spawn_single()
			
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
	while scheduling_manager.arrival_orders.count() >= 4:
		await get_tree().process_frame
	# Completely random type, VIP chance grows slightly with difficulty
	var type = Types.SUSHI.values().pick_random()
	var is_vip = randf() < lerp(0.10, 0.30, difficulty)
	scheduling_manager.add_new_order(SushiOrder.new(type, is_vip, difficulty))


func _spawn_burst() -> void:
	print("burst")
	var count = randi_range(2, 4)
	print("count: " + str(count))
	while scheduling_manager.arrival_orders.count() > 0:
		await get_tree().process_frame
	
	var burst_type = [Types.ALGORITHM.SRJF, Types.ALGORITHM.PRIORITY, Types.ALGORITHM.RR].pick_random()
	match burst_type:
		# One long task + 1–3 short tasks  →  rewards SJF
		Types.ALGORITHM.SRJF:
			scheduling_manager.add_new_order(SushiOrder.new(LONG_TYPES.pick_random(), false, difficulty)) # the long one
			for i in count:
				scheduling_manager.add_new_order(SushiOrder.new(SHORT_TYPES.pick_random(), false, difficulty)) # short fillers

		# 2–4 VIP tasks in a row  →  rewards Priority Scheduling
		Types.ALGORITHM.PRIORITY:
			for i in count:
				scheduling_manager.add_new_order(SushiOrder.new(MEDIUM_TYPES.pick_random(), true, difficulty)) # all VIP

		# Mixed types, no VIPs  →  rewards Round Robin
		Types.ALGORITHM.RR:
			for i in count:
				var type = Types.SUSHI.values().pick_random()
				scheduling_manager.add_new_order(SushiOrder.new(type, false, difficulty)) # no VIPs, fair spread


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
			pass
		Types.ALGORITHM.RR:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.IKURA))
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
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
		Types.ALGORITHM.RR:
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.SALMON))
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.TAMAGO))
			scheduling_manager.add_new_order(SushiOrder.new(Types.SUSHI.CUCUMBER))
			number_of_orders_to_wait = 3
	while hud.get_total_orders() < number_of_orders_to_wait:
		await get_tree().process_frame
	hud.reset()
	algorithm_selector.reset()
	algorithm_selector.disabled = false


# -------------------------------------- Signals --------------------------------------
func _on_algorithm_selector_algorithm_changed(new_algorithm: Types.ALGORITHM) -> void:
	print("received_new_algo: " + str(new_algorithm))
	scheduling_manager.set_algorithm(new_algorithm)


func _on_algorithm_selector_round_robin_quantum_changed(new_quantum_time: float) -> void:
	print("received_new_quantum_time: " + str(new_quantum_time))
	scheduling_manager.set_quantum_time(new_quantum_time)


func _on_scheduling_manager_order_finished(sushi_order: SushiOrder, is_served: bool) -> void:
	hud.add_wait_time(sushi_order.remaining_wait_time)
	hud.add_score(sushi_order.calculate_score())
	if is_served:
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
