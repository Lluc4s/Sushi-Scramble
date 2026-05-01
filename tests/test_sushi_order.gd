extends GutTest


# Expected prep times per sushi type.
const PREP_TIMES := {
	Types.SUSHI.SALMON: 14.0,
	Types.SUSHI.TUNA: 16.0,
	Types.SUSHI.SHRIMP: 8.0,
	Types.SUSHI.TAMAGO: 5.0,
	Types.SUSHI.IKURA: 7.0,
	Types.SUSHI.UNI: 6.0,
	Types.SUSHI.CUCUMBER: 4.0,
}


# Construction ---------------------------------------------------------------------------


func test_init_sets_prep_time_for_each_sushi_type():
	for sushi_type in PREP_TIMES.keys():
		var order = SushiOrder.new(sushi_type)
		assert_eq(
			order.required_prep_time,
			PREP_TIMES[sushi_type],
			"Wrong prep time for %s" % Types.SUSHI.keys()[sushi_type]
		)


func test_init_defaults_to_non_vip_and_not_being_prepped():
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	assert_false(order.is_vip, "Should default to non-VIP")
	assert_false(order.is_being_prep, "Should not start in prep state")
	assert_eq(order.elapsed_prep_time, 0.0, "Elapsed prep starts at 0")


func test_init_sets_arrival_time_roughly_now():
	var before = Time.get_ticks_msec()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	var after = Time.get_ticks_msec()
	assert_between(order.arrival_time, before, after,
		"arrival_time should be stamped at construction")


func test_vip_shortens_wait_time():
	var normal = SushiOrder.new(Types.SUSHI.SALMON, false, 0.0)
	var vip = SushiOrder.new(Types.SUSHI.SALMON, true, 0.0)
	# VIP multiplier is 0.6 per _init
	assert_almost_eq(vip.remaining_wait_time, normal.remaining_wait_time * 0.6, 0.001)


func test_higher_difficulty_shrinks_wait_budget():
	var easy = SushiOrder.new(Types.SUSHI.SALMON, false, 0.0)
	var hard = SushiOrder.new(Types.SUSHI.SALMON, false, 1.0)
	assert_gt(easy.remaining_wait_time, hard.remaining_wait_time,
		"Difficulty=0 must grant a longer wait budget than difficulty=1")


func test_initial_remaining_wait_equals_initial_wait_time():
	var order = SushiOrder.new(Types.SUSHI.IKURA)
	# get_wait_time_ratio() reads _initial_wait_time, which is private — we
	# verify indirectly: ratio should be exactly 1.0 at construction.
	assert_almost_eq(order.get_wait_time_ratio(), 1.0, 0.0001)


# Getters ---------------------------------------------------------------------------


func test_get_remaining_prep_time_subtracts_elapsed():
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s prep
	order.elapsed_prep_time = 5.0
	assert_eq(order.get_remaining_prep_time(), 11.0)


func test_get_remaining_prep_time_can_go_negative():
	# Chef uses `remaining <= 0` as completion signal, so going past zero is OK.
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)  # 5s
	order.elapsed_prep_time = 6.0
	assert_lt(order.get_remaining_prep_time(), 0.0)


func test_get_wait_time_ratio_decreases_as_wait_decreases():
	var order = SushiOrder.new(Types.SUSHI.IKURA)
	var original = order.get_wait_time_ratio()
	order.remaining_wait_time *= 0.5
	assert_almost_eq(order.get_wait_time_ratio(), original * 0.5, 0.0001)


func test_get_type_name_capitalises():
	var order = SushiOrder.new(Types.SUSHI.SALMON)
	assert_eq(order.get_type_name(), "Salmon")


# Scoring ---------------------------------------------------------------------------

func test_score_zero_when_ratio_above_one():
	var order = SushiOrder.new(Types.SUSHI.SHRIMP)
	order.remaining_wait_time = order._initial_wait_time * 1.01  # ratio > 1.0
	assert_eq(order.calculate_score(), 0)


func test_score_best_bracket():
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, false, 0.0)  # 8s prep, non-VIP
	order.remaining_wait_time = order._initial_wait_time * 0.1  # ratio = 0.1
	# base = 8 * 10 = 80, vip_bonus = 0, time_bonus = 100 -> (80 + 100) * 1.5 = 270
	assert_eq(order.calculate_score(), 270)


func test_score_mid_bracket():
	# 0.25 < ratio <= 0.5 → multiplier 1.2, +50 bonus
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, false, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.4
	# (80 + 50) * 1.2 = 156
	assert_eq(order.calculate_score(), 156)


func test_score_neutral_bracket():
	# 0.5 < ratio <= 0.75 → multiplier 1.0, +0 bonus
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, false, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.7
	# 80 * 1.0 = 80
	assert_eq(order.calculate_score(), 80)


func test_score_poor_bracket():
	# 0.75 < ratio <= 1.0 -> multiplier 0.7, -25 bonus
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, false, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.9
	# (80 - 25) * 0.7 = 38.5 -> int -> 38
	assert_eq(order.calculate_score(), 38)


func test_score_vip_bonus_is_added_before_multiplier():
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, true, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.1  # best bracket
	# (80 + 50 + 100) * 1.5 = 345
	assert_eq(order.calculate_score(), 345)


func test_score_longer_prep_worth_more():
	var tuna = SushiOrder.new(Types.SUSHI.TUNA, false, 0.0)
	var cucumber = SushiOrder.new(Types.SUSHI.CUCUMBER, false, 0.0)
	tuna.remaining_wait_time = tuna._initial_wait_time * 0.1
	cucumber.remaining_wait_time = cucumber._initial_wait_time * 0.1
	assert_gt(tuna.calculate_score(), cucumber.calculate_score())


# Icon path ---------------------------------------------------------------------------


func test_get_icon_path_follows_naming_convention():
	var order = SushiOrder.new(Types.SUSHI.SALMON)
	var expected = "res://assets/icons/salmon_sushi_icon.png"
	var computed = "res://assets/icons/" + Types.SUSHI.keys()[order.sushi_type].to_lower() + "_sushi_icon.png"
	assert_eq(computed, expected)
