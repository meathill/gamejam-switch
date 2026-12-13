extends GutTest
## 一阵天气的规则：风不改画面，雪和日照让平时细雨停下，雨雪范围至少一屏宽


func test_wind_does_not_affect_ambient() -> void:
	assert_false(AmbientWeatherRules.affects_ambient(Weather.Type.WIND))
	for weather in [Weather.Type.RAIN, Weather.Type.SNOW, Weather.Type.SUN]:
		assert_true(AmbientWeatherRules.affects_ambient(weather), Weather.get_key(weather))


func test_only_rain_and_snow_last() -> void:
	assert_true(AmbientWeatherRules.is_lasting(Weather.Type.RAIN))
	assert_true(AmbientWeatherRules.is_lasting(Weather.Type.SNOW))
	assert_false(AmbientWeatherRules.is_lasting(Weather.Type.SUN))
	assert_false(AmbientWeatherRules.is_lasting(Weather.Type.WIND))


func test_snow_and_sun_stop_the_drizzle() -> void:
	assert_eq(AmbientWeatherRules.drizzle_alpha_during(Weather.Type.SNOW, 0.25), 0.0)
	assert_eq(AmbientWeatherRules.drizzle_alpha_during(Weather.Type.SUN, 0.25), 0.0)
	assert_eq(AmbientWeatherRules.drizzle_alpha_during(Weather.Type.RAIN, 0.25), 0.25)
	assert_eq(AmbientWeatherRules.drizzle_alpha_during(Weather.Type.WIND, 0.25), 0.25)


func test_only_sun_adds_light() -> void:
	assert_gt(AmbientWeatherRules.light_for(Weather.Type.SUN).a, 0.0)
	for weather in [Weather.Type.RAIN, Weather.Type.SNOW, Weather.Type.WIND]:
		assert_eq(AmbientWeatherRules.light_for(weather).a, 0.0, Weather.get_key(weather))


func test_shade_for_rain_and_snow_only() -> void:
	assert_gt(AmbientWeatherRules.shade_for(Weather.Type.RAIN).a, 0.0)
	assert_gt(AmbientWeatherRules.shade_for(Weather.Type.SNOW).a, 0.0)
	assert_eq(AmbientWeatherRules.shade_for(Weather.Type.SUN).a, 0.0)
	assert_eq(AmbientWeatherRules.shade_for(Weather.Type.WIND).a, 0.0)


func test_widen_keeps_center_and_reaches_one_screen() -> void:
	var narrow := AmbientWeatherRules.widen(Rect2(2800, 100, 300, 1))
	assert_eq(narrow.size.x, AmbientWeatherRules.BURST_WIDTH)
	assert_eq(narrow.get_center().x, 2950.0)
	assert_eq(narrow.position.y, 100.0)
	var wide := AmbientWeatherRules.widen(Rect2(0, 0, 3000, 1))
	assert_eq(wide.size.x, 3000.0, "比一屏宽的目标保持原宽")


func test_fall_height_is_lower_underground() -> void:
	assert_eq(AmbientWeatherRules.fall_height_for(0.0, 600.0), AmbientWeatherRules.FALL_HEIGHT)
	assert_eq(AmbientWeatherRules.fall_height_for(900.0, 600.0), AmbientWeatherRules.FALL_HEIGHT_UNDERGROUND)
	assert_eq(AmbientWeatherRules.fall_height_for(0.0, INF), AmbientWeatherRules.FALL_HEIGHT)
