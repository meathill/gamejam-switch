extends GutTest
## 浮冰：上下浮动，下雨冻住后停住


func _make_floe() -> Floe:
	var floe := Floe.new()
	floe.amplitude = 90.0
	add_child_autofree(floe)
	return floe


func test_floe_floats_then_freezes() -> void:
	var floe := _make_floe()
	await wait_physics_frames(10)
	var y_before := floe._body_y
	await wait_physics_frames(10)
	assert_ne(y_before, floe._body_y, "浮冰在动")
	watch_signals(floe)
	var result := floe.cast_weather(Weather.Type.RAIN, 1)
	assert_true(result.is_success)
	assert_signal_emitted_with_parameters(floe, "level_event", ["frozen"])
	assert_true(floe.is_frozen)
	await wait_seconds(Floe.FREEZE_SECONDS + 0.2)
	assert_eq(floe._body_y, Floe.FROZEN_Y, "冻住后停在水面上方的固定高度")
	await wait_physics_frames(10)
	assert_eq(floe._body_y, Floe.FROZEN_Y, "冻住后不再移动")
	assert_eq(floe.get_status_text(), "已冻住")


func test_cast_failures() -> void:
	var floe := _make_floe()
	floe.is_frozen = true
	assert_eq(floe.cast_weather(Weather.Type.RAIN, 1).reason_text, "浮冰已经冻住了")
	floe.is_frozen = false
	assert_eq(floe.cast_weather(Weather.Type.SUN, 1).reason_text, "山上太冷，晒不化")
	assert_eq(floe.cast_weather(Weather.Type.SNOW, 1).reason_text, "浮冰晃得厉害，雪积不住")
	assert_eq(floe.cast_weather(Weather.Type.WIND, 1).reason_text, "风推不动冰块")


func test_target_rect_covers_wave_range() -> void:
	var floe := _make_floe()
	floe.position = Vector2(500, 300)
	var rect := floe.get_target_rect()
	assert_true(rect.has_point(Vector2(500, 300)))
	assert_true(rect.has_point(Vector2(500, 300 - 380)), "上方 400 内可选")
	assert_true(rect.has_point(Vector2(500, 300 + floe.amplitude + 60)), "下方覆盖振幅")
