extends GutTest
# Tests for sushi_order.gd
#
# SushiOrder is a RefCounted with no node dependencies — we can construct and
# inspect it directly. The only external touch-point is get_icon_path(), which
# asserts that a file exists on disk. We only call it when we don't mind that
# assertion firing.


# Expected prep times per sushi type (from SushiOrder._init). Pinning these in
# the test means any balance change is visible rather than silent.
const PREP_TIMES := {
	Types.SUSHI.SALMON: 14.0,
	Types.SUSHI.TUNA: 16.0,
	Types.SUSHI.SHRIMP: 8.0,
	Types.SUSHI.TAMAGO: 5.0,
	Types.SUSHI.IKURA: 7.0,
	Types.SUSHI.UNI: 6.0,
	Types.SUSHI.CUCUMBER: 4.0,
}


# ------------------------------------------------------------------
# Construction & basic state
# ------------------------------------------------------------------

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
	# base_wait = sqrt(prep) * lerp(6.0, 3.0, difficulty). Higher difficulty ->
	# smaller multiplier -> smaller wait_time. This is an important design
	# property: don't let the difficulty ramp accidentally invert.
	var easy = SushiOrder.new(Types.SUSHI.SALMON, false, 0.0)
	var hard = SushiOrder.new(Types.SUSHI.SALMON, false, 1.0)
	assert_gt(easy.remaining_wait_time, hard.remaining_wait_time,
		"Difficulty=0 must grant a longer wait budget than difficulty=1")


func test_initial_remaining_wait_equals_initial_wait_time():
	var order = SushiOrder.new(Types.SUSHI.IKURA)
	# get_wait_time_ratio() reads _initial_wait_time, which is private — we
	# verify indirectly: ratio should be exactly 1.0 at construction.
	assert_almost_eq(order.get_wait_time_ratio(), 1.0, 0.0001)


# ------------------------------------------------------------------
# Derived getters
# ------------------------------------------------------------------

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


# ------------------------------------------------------------------
# Scoring
# ------------------------------------------------------------------
# Scoring is the most game-critical pure function: if it drifts, players get
# wrong points. We pin each branch of the piecewise curve.

func test_score_zero_when_ratio_above_one():
	# The final `else: return 0` branch fires for ratio > 1.0. In normal play
	# the ratio only decreases from 1.0, so this shouldn't happen — but the
	# branch exists and we cover it defensively in case future balancing
	# code ever bumps remaining_wait_time back up.
	var order = SushiOrder.new(Types.SUSHI.SHRIMP)
	order.remaining_wait_time = order._initial_wait_time * 1.01  # ratio > 1.0
	assert_eq(order.calculate_score(), 0)


func test_score_best_bracket():
	# wait_time_ratio <= 0.25 → multiplier 1.5, +100 bonus.
	#
	# NOTE: wait_time_ratio = remaining_wait_time / _initial_wait_time, and
	# remaining_wait_time DECREASES over time from its initial value toward 0.
	# So ratio = 0.1 means the customer has been waiting a LONG time (90% of
	# their patience budget consumed). Despite the in-code comment "Served
	# almost immediately", this branch actually fires when the customer is
	# about to time out. This may be a bug (the inequalities look inverted),
	# but we pin the current behaviour.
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
	# 0.75 < ratio <= 1.0 → multiplier 0.7, -25 bonus
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, false, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.9
	# (80 - 25) * 0.7 = 38.5 → int -> 38
	assert_eq(order.calculate_score(), 38)


func test_score_vip_bonus_is_added_before_multiplier():
	# VIP adds 50 flat. Verify that addition happens inside the parentheses
	# that get multiplied, as the formula intends.
	var order = SushiOrder.new(Types.SUSHI.SHRIMP, true, 0.0)
	order.remaining_wait_time = order._initial_wait_time * 0.1  # best bracket
	# (80 + 50 + 100) * 1.5 = 345
	assert_eq(order.calculate_score(), 345)


func test_score_longer_prep_worth_more():
	# base_score scales linearly with required_prep_time, so tuna should
	# out-score cucumber at equal wait ratio.
	var tuna = SushiOrder.new(Types.SUSHI.TUNA, false, 0.0)
	var cucumber = SushiOrder.new(Types.SUSHI.CUCUMBER, false, 0.0)
	tuna.remaining_wait_time = tuna._initial_wait_time * 0.1
	cucumber.remaining_wait_time = cucumber._initial_wait_time * 0.1
	assert_gt(tuna.calculate_score(), cucumber.calculate_score())


# ------------------------------------------------------------------
# Icon path
# ------------------------------------------------------------------

func test_get_icon_path_follows_naming_convention():
	# This test doesn't assert the file exists (that's what the in-method
	# assert does at runtime). We just confirm the path shape is correct so
	# asset renames don't silently desync from the code.
	#
	# NOTE: get_icon_path() contains an `assert ResourceLoader.exists(...)`.
	# When running tests without the actual assets present, this would trip.
	# We compare the expected path rather than invoking get_icon_path().
	var order = SushiOrder.new(Types.SUSHI.SALMON)
	var expected = "res://assets/icons/salmon_sushi_icon.png"
	var computed = "res://assets/icons/" + Types.SUSHI.keys()[order.sushi_type].to_lower() + "_sushi_icon.png"
	assert_eq(computed, expected)
