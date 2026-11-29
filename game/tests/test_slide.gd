extends GutTest
## 滑降：沿路线滑行，停靠点停住（解锁输入但锁移动、钉住位置），resume 继续，终点发 arrived

const PLAYER_SCENE := "res://scenes/player/player.tscn"


func _make_setup() -> Dictionary:
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	player.global_position = Vector2.ZERO
	add_child_autofree(player)
	var slide := Slide.new()
	slide.path = PackedVector2Array([Vector2(0, 0), Vector2(400, 300), Vector2(800, 300)])
	slide.stops = PackedInt32Array([1])
	slide.speed = 900.0
	add_child_autofree(slide)
	return { "slide": slide, "player": player }


func test_stop_pins_player_then_resume_arrives() -> void:
	var setup := _make_setup()
	var slide := setup["slide"] as Slide
	var player := setup["player"] as Player
	watch_signals(slide)
	slide._interact()
	assert_signal_emitted_with_parameters(slide, "level_event", ["departed"])
	await wait_seconds(0.7)
	assert_signal_emitted_with_parameters(slide, "level_event", ["stop_1"])
	assert_almost_eq(player.global_position.x, 400.0, 2.0)
	assert_almost_eq(player.global_position.y, 300.0, 2.0)
	assert_false(player.is_input_locked, "停靠时解锁输入（可以施放天气）")
	assert_true(player.is_move_locked, "停靠时锁住移动")
	# 停靠期间小猫被钉在停靠点，重力拉不走
	player.global_position += Vector2(50, 50)
	await wait_physics_frames(3)
	assert_almost_eq(player.global_position.x, 400.0, 2.0)
	slide.do_resume({})
	assert_true(player.is_input_locked)
	assert_false(player.is_move_locked)
	await wait_seconds(0.7)
	assert_signal_emitted_with_parameters(slide, "level_event", ["arrived"])
	# 终点下方没有地面，小猫到站后受重力下落，只比 x
	assert_almost_eq(player.global_position.x, 800.0, 2.0)
	assert_false(player.is_input_locked)
	assert_false(player.is_move_locked)


func test_no_stops_goes_straight_to_end() -> void:
	var setup := _make_setup()
	var slide := setup["slide"] as Slide
	var player := setup["player"] as Player
	slide.stops = PackedInt32Array()
	watch_signals(slide)
	slide._interact()
	await wait_seconds(1.2)
	assert_signal_emitted_with_parameters(slide, "level_event", ["arrived"])
	assert_eq(get_signal_emit_count(slide, "level_event"), 2, "只有 departed 和 arrived")
	assert_almost_eq(player.global_position.x, 800.0, 2.0)
