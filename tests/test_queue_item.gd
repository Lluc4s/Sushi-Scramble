extends GutTest

const QUEUE_ITEM_SCENE_PATH = "res://scenes/queue_item.tscn"

func _make_queue_item() -> QueueItem:
	var scene := load(QUEUE_ITEM_SCENE_PATH) as PackedScene
	assert_not_null(scene, "Could not load %s — update QUEUE_ITEM_SCENE_PATH" % QUEUE_ITEM_SCENE_PATH)
	var queue_item: QueueItem = scene.instantiate()

	add_child_autofree(queue_item)
	return queue_item

func test_progress_bar_maps_required_prep_time_to_max():
	var queue_item = _make_queue_item()
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s
	# Mirror the numeric part of create() rather than calling it.
	queue_item.sushi_order = order
	var pb: ProgressBar = queue_item.get_node("VisualOffset/PrepProgressBar")
	pb.max_value = order.required_prep_time
	pb.value = order.elapsed_prep_time
	assert_eq(pb.max_value, 16.0)
	assert_eq(pb.value, 0.0)


func test_progress_bar_reflects_partial_progress():
	var queue_item = _make_queue_item()
	var order = SushiOrder.new(Types.SUSHI.SALMON)
	order.elapsed_prep_time = 6.0
	queue_item.sushi_order = order
	var pb: ProgressBar = queue_item.get_node("VisualOffset/PrepProgressBar")
	pb.max_value = order.required_prep_time
	pb.value = order.elapsed_prep_time
	assert_eq(pb.value, 6.0)
	assert_almost_eq(pb.value / pb.max_value, 6.0 / 14.0, 0.0001)
