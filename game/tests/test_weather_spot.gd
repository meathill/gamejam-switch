extends GutTest
## 远程天气目标：view 是特效和镜头对准的真实地点，选中范围本身不可见


func _make_spot() -> WeatherSpot:
	var spot := WeatherSpot.new()
	spot.position = Vector2(-200, -950)
	spot.size = Vector2(450, 350)
	spot.view = Rect2(7000, -450, 1200, 1)
	add_child(spot)
	return spot


func test_effect_rect_and_view_center_come_from_view() -> void:
	var spot := _make_spot()
	assert_eq(spot.get_effect_rect(), Rect2(7000, -450, 1200, 1))
	assert_eq(spot.get_view_center(), Vector2(7600, -449.5))
	spot.free()


func test_target_rect_is_selection_area() -> void:
	var spot := _make_spot()
	assert_eq(spot.get_target_rect(), Rect2(Vector2(-200, -950), Vector2(450, 350)))
	spot.free()


func test_spot_is_in_group_and_delays_effect() -> void:
	var spot := _make_spot()
	assert_true(spot.is_in_group(WeatherTarget.GROUP))
	assert_eq(spot.get_effect_delay(), Level.FOCUS_PAN_SECONDS)
	spot.free()


func _make_spot_without_view() -> WeatherSpot:
	var spot := WeatherSpot.new()
	spot.position = Vector2(100, 100)
	spot.size = Vector2(300, 200)
	spot.accepts = [Weather.Type.RAIN]
	add_child(spot)
	return spot


func test_no_view_uses_own_top_edge_and_no_delay() -> void:
	var spot := _make_spot_without_view()
	assert_false(spot.has_view())
	assert_eq(spot.get_effect_rect(), Rect2(100, 100, 300, 1))
	assert_eq(spot.get_effect_delay(), 0.0)
	watch_signals(GameState)
	var result := spot.cast_weather(Weather.Type.RAIN, 1)
	assert_true(result.is_success)
	assert_signal_not_emitted(GameState, "focus_requested", "没有 view 不切镜头")
	spot.free()


func test_requires_blocks_cast_and_emits_refused() -> void:
	var spot := _make_spot_without_view()
	var stub := StubTarget.new()
	add_child_autofree(stub)
	spot.requirements = [Requirement.new(stub, { "stage": 1 })]
	watch_signals(spot)
	var refused := spot.cast_weather(Weather.Type.RAIN, 1)
	assert_false(refused.is_success)
	assert_eq(refused.reason_text, "条件还不满足")
	assert_signal_emitted_with_parameters(spot, "level_event", ["refused"])
	stub.is_met = true
	var result := spot.cast_weather(Weather.Type.RAIN, 1)
	assert_true(result.is_success)
	spot.free()


class StubTarget:
	extends Node
	var is_met: bool = false


	func get_unmet_reason(_condition: Dictionary) -> String:
		return "" if is_met else "条件还不满足"
