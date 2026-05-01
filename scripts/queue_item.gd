extends Control
class_name QueueItem

@onready var _visual_offset = $VisualOffset
@onready var _prep_progress_bar = $VisualOffset/PrepProgressBar
@onready var _sushi_icon = $VisualOffset/SushiIcon
var sushi_order: SushiOrder

const CHEF_POSITION = Vector2(640, 50)

func create(order_to_create: SushiOrder) -> void:
	sushi_order = order_to_create
	_prep_progress_bar.max_value = sushi_order.required_prep_time
	_prep_progress_bar.value = sushi_order.elapsed_prep_time
	_sushi_icon.texture = load(sushi_order.get_icon_path())
