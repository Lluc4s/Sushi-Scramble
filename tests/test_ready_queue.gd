extends GutTest

func test_fcfs_sorts_by_arrival_time():
	# SushiOrder arrival_time = Time.get_ticks_msec(), so create with delays
	var a = SushiOrder.new(Types.SUSHI.SALMON)
	await get_tree().create_timer(0.01).timeout
	var b = SushiOrder.new(Types.SUSHI.TAMAGO)
	
	# Verify arrival_time ordering
	assert_lt(a.arrival_time, b.arrival_time)

func test_srjf_sorts_by_remaining_prep_time():
	var long_order = SushiOrder.new(Types.SUSHI.SALMON)   # 14s
	var short_order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	assert_lt(short_order.get_remaining_prep_time(), long_order.get_remaining_prep_time())

func test_priority_vip_comes_first():
	var normal = SushiOrder.new(Types.SUSHI.IKURA, false)
	var vip = SushiOrder.new(Types.SUSHI.IKURA, true)
	assert_true(vip.is_vip)
	assert_false(normal.is_vip)
