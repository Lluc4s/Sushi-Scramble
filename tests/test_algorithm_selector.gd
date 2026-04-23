extends GutTest
# Tests for algorithm_selector.gd
#
# AlgorithmSelector extends OptionButton and controls a side panel for the
# round-robin quantum. Most logic is signal dispatch; we test signal
# emission and the enable/disable helpers. We do NOT exercise the popup
# UI — that's UI, not logic.

const ALGO_SELECTOR_SCENE_PATH := "res://scenes/algorithm_selector.tscn"
const ALGO_SELECTOR_SCRIPT = preload("res://scripts/algorithm_selector.gd")


# Minimal substitute panel with a SpinBox so @onready resolves.
func _make_selector() -> AlgorithmSelector:
	var scene := load(ALGO_SELECTOR_SCENE_PATH) as PackedScene
	assert_not_null(scene, "Could not load %s — update ALGO_SELECTOR_SCENE_PATH" % ALGO_SELECTOR_SCENE_PATH)
	var sel: AlgorithmSelector = scene.instantiate()
	add_child_autofree(sel)  # triggers _ready
	return sel


# ------------------------------------------------------------------
# _ready
# ------------------------------------------------------------------

func test_ready_hides_round_robin_panel():
	var sel = _make_selector()
	var panel: PanelContainer = sel.get_node("RoundRobinPanel")
	assert_false(panel.visible, "RR panel should start hidden")


func test_ready_sets_default_quantum_time():
	var sel = _make_selector()
	var spin: SpinBox = sel.get_node("RoundRobinPanel/MarginContainer/HBoxContainer/SpinBox")
	assert_eq(spin.value, ALGO_SELECTOR_SCRIPT.DEFAULT_QUANTUM_TIME)


# ------------------------------------------------------------------
# reset()
# ------------------------------------------------------------------

func test_reset_enables_selector():
	var sel = _make_selector()
	sel.disabled = true
	sel.reset()
	assert_false(sel.disabled)


func test_reset_re_enables_all_items():
	var sel = _make_selector()
	# Disable all items (as `only_show` would do).
	for i in range(sel.get_item_count()):
		sel.set_item_disabled(i, true)
	sel.reset()
	for i in range(sel.get_item_count()):
		assert_false(sel.is_item_disabled(i),
			"Item %d should be re-enabled after reset" % i)


func test_reset_emits_algorithm_changed_with_first_item_id():
	var sel = _make_selector()
	watch_signals(sel)
	sel.reset()
	assert_signal_emitted(sel, "algorithm_changed")
	var expected = sel.get_item_id(0)
	assert_signal_emitted_with_parameters(sel, "algorithm_changed", [expected])


func test_reset_restores_default_quantum_time():
	var sel = _make_selector()
	var spin: SpinBox = sel.get_node("RoundRobinPanel/MarginContainer/HBoxContainer/SpinBox")
	spin.set_value_no_signal(7.5)
	sel.reset()
	assert_eq(spin.value, ALGO_SELECTOR_SCRIPT.DEFAULT_QUANTUM_TIME)


# ------------------------------------------------------------------
# only_show()
# ------------------------------------------------------------------

func test_only_show_disables_other_algorithms():
	# Used for the tutorial flow: force the player to pick a specific algorithm.
	var sel = _make_selector()
	sel.only_show(Types.ALGORITHM.FCFS)
	for i in range(sel.get_item_count()):
		var id = sel.get_item_id(i)
		if id == Types.ALGORITHM.FCFS:
			assert_false(sel.is_item_disabled(i),
				"The chosen algorithm must stay enabled")
		else:
			assert_true(sel.is_item_disabled(i),
				"Other algorithms must be disabled in tutorial mode")


# ------------------------------------------------------------------
# _on_item_selected
# ------------------------------------------------------------------

func test_selecting_rr_shows_panel_and_emits_quantum_signal():
	var sel = _make_selector()
	watch_signals(sel)
	# Find the RR index.
	var rr_index := -1
	for i in range(sel.get_item_count()):
		if sel.get_item_id(i) == Types.ALGORITHM.RR:
			rr_index = i
			break
	assert_ne(rr_index, -1)
	sel._on_item_selected(rr_index)
	var panel: PanelContainer = sel.get_node("RoundRobinPanel")
	assert_true(panel.visible, "RR panel should appear when RR is selected")
	assert_signal_emitted(sel, "round_robin_quantum_changed")
	assert_signal_emitted(sel, "algorithm_changed")


func test_selecting_non_rr_hides_panel():
	var sel = _make_selector()
	# Force the panel open first.
	sel.get_node("RoundRobinPanel").show()
	# Find FCFS index.
	var fcfs_index := -1
	for i in range(sel.get_item_count()):
		if sel.get_item_id(i) == Types.ALGORITHM.FCFS:
			fcfs_index = i
			break
	sel._on_item_selected(fcfs_index)
	var panel: PanelContainer = sel.get_node("RoundRobinPanel")
	assert_false(panel.visible, "RR panel should hide when a non-RR algorithm is selected")


# ------------------------------------------------------------------
# _on_spin_box_value_changed
# ------------------------------------------------------------------

func test_spin_box_forwards_quantum_value():
	var sel = _make_selector()
	watch_signals(sel)
	sel._on_spin_box_value_changed(3.25)
	assert_signal_emitted_with_parameters(sel, "round_robin_quantum_changed", [3.25])
