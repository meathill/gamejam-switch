extends GutTest
## AmbientWeather：施法来一阵画面变化，到时淡回平时天气；连续施放只有最后一次负责恢复

const SHORT := 0.05


func _make(base_rain: float) -> AmbientWeather:
	var ambient := AmbientWeather.new(base_rain)
	add_child_autofree(ambient)
	return ambient


func test_overcast_level_has_no_rain() -> void:
	var ambient := _make(0.0)
	assert_null(ambient.rain)
	assert_eq(ambient.get_light_color().a, 0.0)
	assert_eq(ambient.get_shade_color().a, 0.0)


func test_drizzle_starts_at_base_alpha() -> void:
	var ambient := _make(0.25)
	assert_not_null(ambient.rain)
	assert_almost_eq(ambient.rain.alpha, 0.25, 0.001)


func test_sun_burst_stops_drizzle_then_restores() -> void:
	var ambient := _make(0.25)
	ambient.play_burst(Weather.Type.SUN, 0.3, SHORT)
	await wait_seconds(AmbientWeather.RAMP_SECONDS + 0.1)
	assert_almost_eq(ambient.rain.alpha, 0.0, 0.001)
	assert_eq(ambient.get_light_color(), AmbientWeatherRules.SUN_LIGHT)
	await wait_seconds(0.5)
	assert_almost_eq(ambient.rain.alpha, 0.25, 0.001)
	assert_eq(ambient.get_light_color().a, 0.0)


func test_wind_changes_nothing() -> void:
	var ambient := _make(0.25)
	ambient.play_burst(Weather.Type.WIND, SHORT, SHORT)
	await wait_seconds(0.2)
	assert_almost_eq(ambient.rain.alpha, 0.25, 0.001)
	assert_eq(ambient.get_shade_color().a, 0.0)


func test_cast_signal_triggers_burst() -> void:
	var ambient := _make(0.0)
	ambient.connect_casts()
	GameState.weather_cast.emit(null, Weather.Type.SNOW)
	await wait_seconds(AmbientWeather.RAMP_SECONDS + 0.1)
	assert_eq(ambient.get_shade_color(), AmbientWeatherRules.SNOW_SHADE)


func test_later_burst_replaces_earlier_restore() -> void:
	var ambient := _make(0.25)
	ambient.play_burst(Weather.Type.SUN, 0.2, SHORT)
	await wait_seconds(0.3)
	# 第一阵还没结束就放雪：第一阵的恢复被取消，画面按雪走
	ambient.play_burst(Weather.Type.SNOW, 0.6, SHORT)
	await wait_seconds(AmbientWeather.RAMP_SECONDS + 0.2)
	assert_almost_eq(ambient.rain.alpha, 0.0, 0.001, "第一阵的恢复不能提前把细雨拉回来")
	assert_eq(ambient.get_shade_color(), AmbientWeatherRules.SNOW_SHADE)
	assert_eq(ambient.get_light_color().a, 0.0)
	await wait_seconds(0.8)
	assert_almost_eq(ambient.rain.alpha, 0.25, 0.001)


func test_fade_out_clears_drizzle_for_good() -> void:
	var ambient := _make(0.25)
	ambient.fade_out(SHORT)
	await wait_seconds(0.2)
	assert_almost_eq(ambient.rain.alpha, 0.0, 0.001)
	ambient.play_burst(Weather.Type.SUN, SHORT, SHORT)
	await wait_seconds(AmbientWeather.RAMP_SECONDS + 0.3)
	assert_almost_eq(ambient.rain.alpha, 0.0, 0.001, "通关后不再恢复细雨")


func test_lasting_effect_keeps_emitting_then_stops() -> void:
	var holder := Node2D.new()
	add_child_autofree(holder)
	var particles := WeatherEffect.spawn(holder, Weather.Type.RAIN, Rect2(0, 0, 1920, 1), 1, 1.0, 0.3, 900.0)
	assert_false(particles.one_shot)
	assert_true(particles.emitting)
	assert_eq(particles.global_position.y, -900.0)
	await wait_seconds(0.5)
	assert_false(particles.emitting, "到时停止发射")
	await wait_seconds(particles.lifetime + 0.3)
	assert_false(is_instance_valid(particles), "落完后释放")


func test_target_effect_is_one_screen_wide() -> void:
	var holder := Node2D.new()
	add_child_autofree(holder)
	var zone := WaterZone.new()
	zone.size = Vector2(300, 160)
	zone.position = Vector2(2800, 0)
	holder.add_child(zone)
	var particles := WeatherEffect.spawn_on_target(holder, Weather.Type.SNOW, zone, 1)
	assert_false(particles.one_shot)
	assert_gte(particles.emission_rect_extents.x * 2.0, AmbientWeatherRules.BURST_WIDTH)
	assert_almost_eq(particles.global_position.x, 2950.0, 0.5)
	var sun := WeatherEffect.spawn_on_target(holder, Weather.Type.SUN, zone, 1)
	assert_true(sun.one_shot, "日照仍是一次性的")
