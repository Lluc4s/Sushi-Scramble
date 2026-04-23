extends GutTest
# Tests for types.gd
#
# Types is expected to be an autoload singleton in the project
# (Project Settings → Autoload → Name: "Types", Path: res://scripts/types.gd).
# The tests below rely on Types being globally resolvable.
#
# We pin the numeric values of ALGORITHM because they're used as OptionButton
# item IDs (see algorithm_selector.gd) and changing them would silently break
# the UI wiring.


func test_algorithm_none_is_zero():
	assert_eq(Types.ALGORITHM.NONE, 0, "NONE must be 0 — used as sentinel in SchedulingManager._process")


func test_algorithm_numeric_values_are_stable():
	# These IDs are persisted into the OptionButton in the editor. If any of
	# them shift, the AlgorithmSelector's _on_item_selected will dispatch the
	# wrong enum. Guard against accidental reordering.
	assert_eq(Types.ALGORITHM.NONE, 0)
	assert_eq(Types.ALGORITHM.FCFS, 1)
	assert_eq(Types.ALGORITHM.SJF, 2)
	assert_eq(Types.ALGORITHM.SRJF, 3)
	assert_eq(Types.ALGORITHM.PRIORITY, 4)
	assert_eq(Types.ALGORITHM.RR, 5)


func test_algorithm_has_all_expected_keys():
	var keys = Types.ALGORITHM.keys()
	assert_has(keys, "NONE")
	assert_has(keys, "FCFS")
	assert_has(keys, "SJF")
	assert_has(keys, "SRJF")
	assert_has(keys, "PRIORITY")
	assert_has(keys, "RR")
	assert_eq(keys.size(), 6, "Unexpected number of algorithms — did you add one without updating this test?")


func test_sushi_has_seven_types():
	# SushiOrder._init has a match-statement that depends on this exact set.
	# Adding a new type without updating SushiOrder is a silent bug (prep time
	# would be uninitialised).
	assert_eq(Types.SUSHI.keys().size(), 7)


func test_sushi_type_names_round_trip():
	# sushi_order.get_type_name() and get_icon_path() both rely on
	# Types.SUSHI.keys()[sushi_type] returning the enum name. Guard the
	# assumption that the keys array is indexed by enum value.
	for sushi_type in Types.SUSHI.values():
		var name_from_key = Types.SUSHI.keys()[sushi_type]
		assert_eq(
			Types.SUSHI[name_from_key],
			sushi_type,
			"Key/value mismatch for SUSHI %s" % name_from_key
		)
