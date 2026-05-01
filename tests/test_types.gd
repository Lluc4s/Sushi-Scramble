extends GutTest


func test_algorithm_none_is_zero():
	assert_eq(Types.ALGORITHM.NONE, 0, "NONE must be 0 — used as sentinel in SchedulingManager._process")


func test_algorithm_numeric_values_are_stable():
	assert_eq(Types.ALGORITHM.NONE, 0)
	assert_eq(Types.ALGORITHM.FCFS, 1)
	assert_eq(Types.ALGORITHM.SRJF, 2)
	assert_eq(Types.ALGORITHM.PRIORITY, 3)
	assert_eq(Types.ALGORITHM.RR, 4)


func test_algorithm_has_all_expected_keys():
	var keys = Types.ALGORITHM.keys()
	assert_has(keys, "NONE")
	assert_has(keys, "FCFS")
	assert_has(keys, "SRJF")
	assert_has(keys, "PRIORITY")
	assert_has(keys, "RR")
	assert_eq(keys.size(), 5, "Unexpected number of algorithms — did you add one without updating this test?")


func test_sushi_has_seven_types():
	assert_eq(Types.SUSHI.keys().size(), 7)


func test_sushi_has_expeted_names():
	for sushi_type in Types.SUSHI.values():
		var name_from_key = Types.SUSHI.keys()[sushi_type]
		assert_eq(
			Types.SUSHI[name_from_key],
			sushi_type,
			"Key/value mismatch for SUSHI %s" % name_from_key
		)
