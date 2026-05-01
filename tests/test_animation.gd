extends GutTest


const ANIMATION_SCENE_PATH := "res://scenes/animation.tscn"


func _make_animation() -> AnimationPlayer:
	var scene := load(ANIMATION_SCENE_PATH) as PackedScene
	assert_not_null(scene,
		"Could not load %s — update ANIMATION_SCENE_PATH" % ANIMATION_SCENE_PATH)
	var anim: AnimationPlayer = scene.instantiate()
	add_child_autofree(anim)  # triggers _ready
	return anim


# ==================================================================
# _ready — initial visibility state
# ==================================================================
# The script's only job is to put the overlay in the correct starting state
# for a fade_in animation: black overlay fully opaque on top, label hidden.

func test_ready_color_rect_starts_fully_opaque():
	var anim = _make_animation()
	var color_rect: ColorRect = anim.get_node("ColorRect")
	assert_eq(color_rect.modulate, Color(1, 1, 1, 1),
		"ColorRect must start at full modulate so fade_in has something to fade")


func test_ready_color_rect_is_visible():
	var anim = _make_animation()
	var color_rect: ColorRect = anim.get_node("ColorRect")
	assert_true(color_rect.visible,
		"ColorRect must be visible at startup — fade_in animation reveals the scene by fading it OUT")


func test_ready_label_is_hidden():
	var anim = _make_animation()
	var label: Label = anim.get_node("Label")
	assert_false(label.visible,
		"Countdown label only appears during the 'countdown' animation")


# ==================================================================
# Animation library — required animations exist
# ==================================================================
# The Game and MainMenu scenes call play("fade_in"), play("fade_out") and
# play("countdown") by name. If any of these go missing, the lifecycle
# transitions break silently. Lock them down.

func test_has_fade_in_animation():
	var anim = _make_animation()
	assert_true(anim.has_animation("fade_in"),
		"fade_in is required — Game/MainMenu play it on scene entry")


func test_has_fade_out_animation():
	var anim = _make_animation()
	assert_true(anim.has_animation("fade_out"),
		"fade_out is required — Game/MainMenu play it on scene exit")


func test_has_countdown_animation():
	var anim = _make_animation()
	assert_true(anim.has_animation("countdown"),
		"countdown is required — Game plays it before gameplay starts")


# ==================================================================
# Animation properties — sanity checks on durations
# ==================================================================
# These guard against accidental edits to the AnimationLibrary that would
# break game timing. Source values: fade_in/fade_out = 0.9s, countdown = 4s.

func test_fade_in_has_nonzero_length():
	var anim = _make_animation()
	var a := anim.get_animation("fade_in")
	assert_gt(a.length, 0.0, "fade_in must have a non-zero duration")


func test_fade_out_has_nonzero_length():
	var anim = _make_animation()
	var a := anim.get_animation("fade_out")
	assert_gt(a.length, 0.0, "fade_out must have a non-zero duration")


func test_countdown_length_matches_3_2_1_go_pacing():
	# Game.gd awaits this animation before starting gameplay. If someone
	# trims the length, the countdown jingle gets cut off.
	var anim = _make_animation()
	var a := anim.get_animation("countdown")
	assert_eq(a.length, 4.0,
		"countdown should remain 4s long: 3, 2, 1, GO! pacing")


# ==================================================================
# Script / class metadata
# ==================================================================

func test_extends_animation_player():
	var anim = _make_animation()
	assert_true(anim is AnimationPlayer,
		"animation.gd extends AnimationPlayer so callers can play() its animations")
