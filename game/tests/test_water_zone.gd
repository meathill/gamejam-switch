extends GutTest

const TIMEOUT := 3.0


func _make_zone(level: int, polluted: bool = false, docks: PackedFloat32Array = PackedFloat32Array()) -> WaterZone:
	var zone := WaterZone.new()
	zone.size = Vector2(1000, 260)
	zone.level = level
	zone.is_polluted = polluted
	zone.dock_positions = docks
	return zone


func _add_raft(zone: WaterZone, dock_index: int) -> Raft:
	var raft := Raft.new()
	raft.dock_index = dock_index
	zone.add_child(raft)
	return raft


func test_do_set_seconds_controls_tween_duration() -> void:
	var zone := _make_zone(2)
	add_child_autofree(zone)
	var start_y := zone._display_surface_y
	zone.do_set({ "level": 0, "seconds": 5.0 })
	assert_eq(zone.level, 0, "level 立即更新")
	await wait_seconds(1.0)
	assert_true(zone._is_busy, "长补间还没结束，水域仍忙")
	assert_gt(absf(zone.get_surface_y_for(0) - zone._display_surface_y), 10.0, "1 秒时水面离目标还远")
	await wait_seconds(4.5)
	assert_false(zone._is_busy)
	assert_almost_eq(zone._display_surface_y, zone.get_surface_y_for(0), 1.0)
	assert_ne(zone._display_surface_y, start_y)


func test_rain_raises_level_and_floats_raft() -> void:
	var zone := _make_zone(1, false, PackedFloat32Array([100, 500, 900]))
	var raft := _add_raft(zone, 0)
	add_child_autofree(zone)
	var resting_y := raft.position.y
	assert_true(zone.apply_weather(Weather.Type.RAIN).is_success)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(zone.level, 2)
	assert_lt(raft.position.y, resting_y, "raft should float up")


func test_wind_moves_raft_toward_direction() -> void:
	var zone := _make_zone(2, false, PackedFloat32Array([100, 500, 900]))
	var raft := _add_raft(zone, 0)
	add_child_autofree(zone)
	assert_true(zone.apply_weather(Weather.Type.WIND, 1).is_success)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(raft.dock_index, 1)
	assert_almost_eq(raft.position.x, 500.0, 0.5)


func test_wind_fails_at_lane_end() -> void:
	var zone := _make_zone(2, false, PackedFloat32Array([100, 500]))
	_add_raft(zone, 0)
	add_child_autofree(zone)
	assert_eq(zone.apply_weather(Weather.Type.WIND, -1).reason, WaterRules.Reason.NO_DOCK)


func test_wind_fails_without_raft() -> void:
	var zone := _make_zone(2)
	add_child_autofree(zone)
	assert_eq(zone.apply_weather(Weather.Type.WIND, 1).reason, WaterRules.Reason.NO_RAFT)


func test_frozen_zone_locks_raft() -> void:
	var zone := _make_zone(2, false, PackedFloat32Array([100, 500]))
	_add_raft(zone, 0)
	add_child_autofree(zone)
	zone.apply_weather(Weather.Type.SNOW)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(zone.apply_weather(Weather.Type.WIND, 1).reason, WaterRules.Reason.FROZEN_NO_WIND)


func test_cast_is_rejected_while_animating() -> void:
	var zone := _make_zone(0)
	add_child_autofree(zone)
	assert_true(zone.apply_weather(Weather.Type.RAIN).is_success)
	assert_eq(zone.apply_weather(Weather.Type.RAIN).reason, WaterRules.Reason.BUSY)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(zone.level, 1)


func _make_switch(channel: WaterZone) -> Lever:
	var lever := Lever.new()
	lever.lever_name = "排水开关"
	lever.requirements.append(Requirement.new(channel, { "is": "deep" }))
	add_child_autofree(lever)
	return lever


func _locked_message(channel_level: int, frozen: bool = false) -> String:
	var channel := _make_zone(channel_level)
	channel.zone_name = "排水槽"
	channel.is_frozen = frozen
	add_child_autofree(channel)
	return Requirement.first_unmet(_make_switch(channel).requirements)


## 回归：排水槽只下过一次雨（浅水）时，开关还提示“排水槽是干的”，让人以为雨水没用
func test_switch_requirement_explains_what_is_missing() -> void:
	assert_string_contains(_locked_message(0), "干")
	assert_string_contains(_locked_message(1), "不够")
	assert_string_contains(_locked_message(2, true), "冻")
	assert_eq(_locked_message(2), "")


func test_custom_hint_overrides_generated_reason() -> void:
	var channel := _make_zone(0)
	add_child_autofree(channel)
	var requirement := Requirement.new(channel, { "is": "deep", "hint": "先灌满排水槽" })
	assert_eq(requirement.get_unmet_reason(), "先灌满排水槽")


func test_station_starts_after_switch_is_pulled() -> void:
	var channel := _make_zone(2)
	add_child_autofree(channel)
	var lever := _make_switch(channel)
	var station := DrainageStation.new()
	station.start_delay = 0.1
	station.requirements.append(Requirement.new(lever, { "is": "pulled" }))
	add_child_autofree(station)
	await wait_physics_frames(3)
	assert_false(station.is_running)
	lever.call("_interact")
	# 先发 powering（点灯），start_delay 后才运转并发 started
	await wait_for_signal(station.level_event, TIMEOUT)
	assert_false(station.is_running)
	await wait_until(func() -> bool: return station.is_running, TIMEOUT)
	assert_true(station.is_running)


func test_lower_action_drains_and_cleans() -> void:
	var plaza := _make_zone(2, true)
	add_child_autofree(plaza)
	plaza.do_lower({ "clean": true })
	await wait_for_signal(plaza.state_changed, TIMEOUT)
	assert_eq(plaza.level, 1)
	assert_false(plaza.is_polluted)


func test_unblock_action_allows_weather_again() -> void:
	var plaza := _make_zone(1)
	plaza.blocked_weathers = { "snow": "会冻坏站顶的大叔" }
	add_child_autofree(plaza)
	assert_false(plaza.cast_weather(Weather.Type.SNOW, 1).is_success)
	plaza.do_unblock({ "weather": "snow" })
	assert_true(plaza.cast_weather(Weather.Type.SNOW, 1).is_success)


func test_is_dangerous() -> void:
	var rapid_shallow := _make_zone(1)
	rapid_shallow.is_rapid = true
	add_child_autofree(rapid_shallow)
	assert_true(rapid_shallow.is_dangerous(), "急流浅水也危险")
	rapid_shallow.is_frozen = true
	assert_false(rapid_shallow.is_dangerous(), "结冰的急流可以走")
	rapid_shallow.is_frozen = false
	rapid_shallow.level = 0
	assert_false(rapid_shallow.is_dangerous(), "干涸的急流不危险")
	var calm_shallow := _make_zone(1)
	add_child_autofree(calm_shallow)
	assert_false(calm_shallow.is_dangerous(), "普通浅水可以蹚")
	calm_shallow.level = 2
	assert_true(calm_shallow.is_dangerous(), "普通深水危险")
	calm_shallow.is_frozen = true
	assert_false(calm_shallow.is_dangerous(), "冰面不危险")


func test_raft_ashore_event_when_raft_reaches_last_dock() -> void:
	var zone := _make_zone(2, false, PackedFloat32Array([100, 500, 900]))
	_add_raft(zone, 0)
	add_child_autofree(zone)
	var events: Array[String] = []
	zone.level_event.connect(events.append)
	zone.apply_weather(Weather.Type.WIND, 1)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(events, ["rafts_moving"], "中途靠站不发 raft_ashore")
	zone.apply_weather(Weather.Type.WIND, 1)
	await wait_for_signal(zone.state_changed, TIMEOUT)
	assert_eq(events, ["rafts_moving", "rafts_moving", "raft_ashore"])
