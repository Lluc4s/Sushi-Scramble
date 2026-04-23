extends GutTest
# Tests for order_bubble.gd
#
# We load the real order_bubble.tscn. This gives us all the @onready
# targets (VisualOffset, BubbleImage, WaitTimeProgressBar, WaitTimeLabel,
# SushiIcon, PrepTimeLabel, VIPIcon, SushiSprite, CustomerSprite, and both
# audio players) without any scaffolding.
#
# Requirements for these tests to run:
#   - res://scenes/order_bubble.tscn exists (adjust path if not)
#   - Sushi icon PNGs exist at res://assets/icons/*_sushi_icon.png because
#     create() calls load() on those paths.
#
# Things we deliberately DO NOT test:
#   - complete() — spawns particles via `_complete_particles.instantiate()`
#     which requires an @export set in the editor, plays audio, awaits
#     signal chains, and adds children to `get_tree().current_scene`. Too
#     entangled with the live tree for a unit test.
#   - _leave_gracefully tween finalisation — it's pure Godot engine tween
#     behaviour.


const ORDER_BUBBLE_SCENE_PATH := "res://scenes/order_bubble.tscn"


func _make_bubble() -> OrderBubble:
	var scene := load(ORDER_BUBBLE_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update ORDER_BUBBLE_SCENE_PATH" % ORDER_BUBBLE_SCENE_PATH)
	var bubble: OrderBubble = scene.instantiate()
	add_child_autofree(bubble)  # triggers _ready
	return bubble


# ==================================================================
# _ready — initial visibility
# ==================================================================

func test_ready_hides_vip_icon():
	var b = _make_bubble()
	assert_false(b.get_node("VisualOffset/VIPIcon").visible,
		"VIP icon should start hidden (turned on later per-order)")


func test_ready_hides_sushi_sprite():
	var b = _make_bubble()
	assert_false(b.get_node("SushiSprite").visible,
		"SushiSprite only appears during the 'complete' pop animation")


func test_ready_hides_customer_sprite():
	var b = _make_bubble()
	assert_false(b.get_node("CustomerSprite").visible,
		"CustomerSprite only appears on complete (smile) or timeout (angry)")


func test_ready_disables_processing():
	# _ready calls set_process(false). Processing only resumes after create().
	# This matters because _process() assumes sushi_order is non-null.
	var b = _make_bubble()
	assert_false(b.is_processing(),
		"Bubble must not process before create() assigns sushi_order")


# ==================================================================
# create()
# ==================================================================

func test_create_assigns_sushi_order():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	assert_eq(b.sushi_order, order)


func test_create_starts_processing():
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO))
	assert_true(b.is_processing(),
		"create() should enable _process so the wait timer ticks")


func test_create_sets_prep_time_label():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TUNA)  # 16s prep
	b.create(order)
	var label: Label = b.get_node("VisualOffset/Content/PrepTimeLabel")
	# The source uses: str(sushi_order.required_prep_time) + "s"
	# In Godot, str(16.0) → "16" (trailing zeros dropped), so expected is "16s".
	assert_eq(label.text, str(order.required_prep_time) + "s")


func test_create_configures_wait_time_progress_bar():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	var pb: TextureProgressBar = b.get_node("VisualOffset/WaitTimeProgressBar")
	assert_eq(pb.max_value, order.remaining_wait_time,
		"Progress bar max should mirror the order's initial wait budget")
	assert_almost_eq(pb.value, order.remaining_wait_time, 0.01,
		"Progress bar starts full")
	assert_eq(pb.modulate, Color.GREEN,
		"Bar starts green — plenty of time")


func test_create_non_vip_does_not_hide_vip_icon_beyond_ready():
	# There's a subtle logic quirk here: `if sushi_order.is_vip: _vip_icon.hide()`.
	# That HIDES the icon when is_vip — the opposite of what you'd expect.
	# _ready also already hides it. So:
	#   - non-VIP: hidden by _ready, untouched by create() → still hidden
	#   - VIP: hidden by _ready, hidden again by create() → still hidden
	# In both cases the icon is hidden, which looks like a bug. We pin the
	# current behaviour so a deliberate fix is visible.
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO, false))  # non-VIP
	assert_false(b.get_node("VisualOffset/VIPIcon").visible)


func test_create_vip_vip_icon_still_hidden_known_quirk():
	# See note above — the source inverts the VIP-icon visibility. A VIP
	# order's icon is hidden in both _ready and create, so it never shows.
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO, true))  # VIP
	assert_false(b.get_node("VisualOffset/VIPIcon").visible,
		"KNOWN QUIRK: `if is_vip: _vip_icon.hide()` likely meant `.show()`. " +
		"If this test now fails, the VIP icon logic was fixed — update it.")


# ==================================================================
# _process — wait-time countdown
# ==================================================================

func test_process_decreases_remaining_wait_time():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	var before = order.remaining_wait_time
	b._process(1.0)
	assert_almost_eq(order.remaining_wait_time, before - 1.0, 0.001)


func test_process_updates_wait_time_label():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	b._process(0.3)
	var label: Label = b.get_node("VisualOffset/WaitTimeLabel")
	# Source: "%.1f" % remaining_wait_time
	assert_eq(label.text, "%.1f" % order.remaining_wait_time)


func test_process_updates_progress_bar_value():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	b._process(0.5)
	var pb: TextureProgressBar = b.get_node("VisualOffset/WaitTimeProgressBar")
	assert_almost_eq(pb.value, order.remaining_wait_time, 0.01)


# ==================================================================
# _process — progress-bar colour thresholds
# ==================================================================

func test_progress_bar_stays_green_when_ratio_above_06():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	# Ratio defaults to 1.0 after create; one tiny tick keeps us well above 0.6.
	b._process(0.01)
	var pb: TextureProgressBar = b.get_node("VisualOffset/WaitTimeProgressBar")
	assert_eq(pb.modulate, Color.GREEN)


func test_progress_bar_turns_gold_when_ratio_between_03_and_06():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	# Force ratio to 0.5: set remaining to half of initial.
	order.remaining_wait_time = order._initial_wait_time * 0.5
	b._process(0.001)  # tiny tick so the else branch runs
	var pb: TextureProgressBar = b.get_node("VisualOffset/WaitTimeProgressBar")
	assert_eq(pb.modulate, Color.GOLD)


func test_progress_bar_turns_red_when_ratio_below_03():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	# Force ratio to 0.2.
	order.remaining_wait_time = order._initial_wait_time * 0.2
	b._process(0.001)
	var pb: TextureProgressBar = b.get_node("VisualOffset/WaitTimeProgressBar")
	assert_eq(pb.modulate, Color.RED)


# ==================================================================
# _process — timeout trigger
# ==================================================================

func test_process_emits_timeout_when_wait_hits_zero():
	var b = _make_bubble()
	watch_signals(b)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	# Drain the wait budget with one big tick.
	b._process(order.remaining_wait_time + 0.1)
	assert_signal_emitted(b, "timeout",
		"Bubble must fire timeout when remaining_wait_time reaches zero")


func test_process_emits_timeout_with_self_as_payload():
	var b = _make_bubble()
	watch_signals(b)
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	b._process(order.remaining_wait_time + 0.1)
	# The signal is declared `timeout(order_bubble: OrderBubble)` and fires
	# with `self` — ArrivalOrder's handler relies on this to look up the
	# underlying sushi_order.
	assert_signal_emitted_with_parameters(b, "timeout", [b])


func test_process_stops_after_timeout():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	b._process(order.remaining_wait_time + 0.1)
	assert_false(b.is_processing(),
		"_timeout() should disable processing so we don't keep ticking")


# ==================================================================
# _process — prepping branch
# ==================================================================

func test_process_updates_prep_time_label_when_being_prepped():
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	order.is_being_prep = true
	order.elapsed_prep_time = 2.0  # 3.0 remaining of 5.0
	b._process(0.016)
	var label: Label = b.get_node("VisualOffset/Content/PrepTimeLabel")
	# Source: "%.1f" % get_remaining_prep_time() + "s"
	var expected = "%.1f" % order.get_remaining_prep_time() + "s"
	assert_eq(label.text, expected)


func test_process_does_not_drain_wait_time_while_prepping():
	# Important contract: once an order is being prepped, its wait-budget
	# should freeze. Otherwise a slow-prep order could time out mid-cook.
	var b = _make_bubble()
	var order = SushiOrder.new(Types.SUSHI.TAMAGO)
	b.create(order)
	order.is_being_prep = true
	var before = order.remaining_wait_time
	b._process(10.0)  # huge tick — wait time would normally timeout
	assert_eq(order.remaining_wait_time, before,
		"Wait time must not tick down while the order is being prepared")


# ==================================================================
# _bubble_image_opacity — clamping
# ==================================================================
# The method clamps to [0, 100] then divides by 100 for alpha. It creates
# a tween internally; we can't easily read the final alpha synchronously,
# but we can verify the method doesn't crash on out-of-range inputs.

func test_bubble_image_opacity_accepts_in_range():
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO))
	b._bubble_image_opacity(50)
	pass_test("Accepts in-range input without error")


func test_bubble_image_opacity_clamps_above_100():
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO))
	# The source calls `clamp(opacity, 0, 100)` — no crash, and no invalid
	# alpha would be tweened.
	b._bubble_image_opacity(250)
	pass_test("Clamps above 100 without error")


func test_bubble_image_opacity_clamps_below_zero():
	var b = _make_bubble()
	b.create(SushiOrder.new(Types.SUSHI.TAMAGO))
	b._bubble_image_opacity(-50)
	pass_test("Clamps below 0 without error")


# ==================================================================
# Script / signal metadata
# ==================================================================

func test_class_name_is_reachable():
	# If the class_name is ever dropped from the source, this line won't
	# compile — which means the whole test file fails to parse.
	var t = OrderBubble
	assert_not_null(t)


#func test_timeout_signal_is_declared():
	#var signals = OrderBubble.get_script_signal_list() if OrderBubble else []
	#var names = []
	#for s in signals:
		#names.append(s.name)
	#assert_has(names, "timeout")


func test_extends_control():
	var b = _make_bubble()
	assert_true(b is Control,
		"OrderBubble must extend Control to participate in HBoxContainer layout")
