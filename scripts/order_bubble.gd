extends Control
class_name OrderBubble
signal timeout(order_bubble: OrderBubble)


@export var _complete_particles: PackedScene
@onready var _visual_offset = $VisualOffset
@onready var _bubble_image = $VisualOffset/BubbleImage
@onready var _wait_time_progress_bar = $VisualOffset/WaitTimeProgressBar
@onready var _wait_time_label = $VisualOffset/WaitTimeProgressBar/WaitTimeLabel
@onready var _sushi_icon = $VisualOffset/Content/SushiIcon
@onready var _prep_time_label = $VisualOffset/Content/PrepTimeLabel
@onready var _vip_icon = $VisualOffset/VIPIcon
@onready var _sushi_sprite = $SushiSprite
@onready var _customer_sprite = $CustomerSprite
@onready var _complete_sound = $CompleteSound
@onready var _angry_sound = $AngrySound
var sushi_order: SushiOrder
var _prep_tween: Tween


func _ready() -> void:
	set_process(false)
	_vip_icon.visible = false
	_sushi_sprite.visible = false
	_customer_sprite.visible = false


func _process(delta) -> void:
	if sushi_order.is_being_prep:
		_bubble_image.self_modulate = Color(0.651, 0.447, 1.0)
		_prep_time_label.text = "%.1f" % sushi_order.get_remaining_prep_time() + "s"
		if not _prep_tween: _prep_animation()
	else:
		_bubble_image.self_modulate = Color(1, 1, 1, 1)
		sushi_order.remaining_wait_time -= delta
		if _prep_tween:
			_prep_tween.kill()
			_prep_tween = null
		if sushi_order.remaining_wait_time <= 0:
			_timeout()
			return
		_wait_time_progress_bar.value = sushi_order.remaining_wait_time
		_wait_time_label.text = "%.1f" % sushi_order.remaining_wait_time
		
		# Change color based on remaining wait time
		var wait_time_ratio = sushi_order.get_wait_time_ratio()
		if wait_time_ratio < 0.3:
			_wait_time_progress_bar.modulate = Color.RED
			_bubble_image_opacity(50)
		elif wait_time_ratio < 0.6:
			_wait_time_progress_bar.modulate = Color.GOLD
			_bubble_image_opacity(70)
		else:
			_wait_time_progress_bar.modulate = Color.GREEN


func create(new_order: SushiOrder) -> void:
	sushi_order = new_order
	_prep_time_label.text = str(sushi_order.required_prep_time) + "s"
	_sushi_icon.texture = load(sushi_order.get_icon_path())
	_sushi_sprite.texture = load(sushi_order.get_icon_path())
	if sushi_order.is_vip: _vip_icon.show()
	_wait_time_progress_bar.max_value = sushi_order.remaining_wait_time
	_wait_time_progress_bar.value = sushi_order.remaining_wait_time
	_wait_time_label.text = "%.1f" % sushi_order.remaining_wait_time
	_wait_time_progress_bar.modulate = Color.GREEN
	set_process(true)
	_play_entry_animation()


func complete() -> void:
	_bubble_image.self_modulate = Color(1, 1, 1, 1)
	if _prep_tween:
			_prep_tween.kill()
			_prep_tween = null
	
	set_process(false)
	_sushi_sprite.visible = true
	
	var pop = create_tween()
	pop.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_sushi_sprite, "scale", Vector2(0.6, 0.6), 0.15)
	pop.chain().tween_property(_sushi_sprite, "scale", Vector2(0.3, 0.3), 0.1)
	await pop.finished
	
	# Spawn particle at the sprite's global position
	_sushi_sprite.visible = false
	_customer_sprite.play("smile")
	_customer_sprite.visible = true
	var particle = _complete_particles.instantiate()
	particle.global_position = _sushi_sprite.global_position
	get_tree().current_scene.add_child(particle)
	particle.emitting = true
	_complete_sound.play()
	await _complete_sound.finished
	_leave_gracefully()

func _timeout() -> void:
	set_process(false)
	emit_signal("timeout", self)
	_customer_sprite.play("angry")
	_customer_sprite.visible = true
	_angry_sound.play()
	await _angry_sound.finished
	_leave_gracefully()

func _play_entry_animation() -> void:
	_visual_offset.position.x += 1000  # start off-screen (relative)

	var tween = create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_BACK)
	tween.tween_property(_visual_offset, "position:x", 0, 0.4)


func _prep_animation() -> void:
	# Bounce when cooking
	_prep_tween = create_tween()
	_prep_tween.set_loops()
	_prep_tween.set_trans(Tween.TRANS_SINE)
	_prep_tween.tween_property(_sushi_icon, "rotation", deg_to_rad(5), 0.2)
	_prep_tween.chain().tween_property(_sushi_icon, "rotation", deg_to_rad(-5), 0.2)
	_prep_tween.chain().tween_property(_sushi_icon, "rotation", deg_to_rad(-0), 0.2)
	_prep_tween.tween_property(self, "scale", scale * 1.05, 0.3)
	_prep_tween.chain().tween_property(self, "scale", scale, 0.3)
	


func _leave_gracefully() -> void:
	# Disable processing so it doesn't try to update UI while dying
	set_process(false) 
	var tween = create_tween()
	tween.set_parallel(true) # Animate everything at once
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.set_trans(Tween.TRANS_SINE)
	# 1. Fade out and shrink
	tween.tween_property(self, "modulate:a", 0, 0.3)
	tween.tween_property(self, "scale", Vector2.ZERO, 0.3)
	# 2. Crucial: Shrink the horizontal space it occupies
	# This makes the other bubbles "slide" into the empty spot
	tween.tween_property(self, "custom_minimum_size:x", 0, 0.3)
	# 3. Final cleanup
	tween.set_parallel(false)
	tween.tween_callback(queue_free)

func _bubble_image_opacity(opacity: int) -> void:
	opacity = clamp(opacity, 0, 100)
	var alpha_value = opacity / 100.0
	
	# Temporary tint the bubble
	var tween = create_tween()
	tween.tween_property(_bubble_image, "modulate:a", alpha_value, 0.5)
	
