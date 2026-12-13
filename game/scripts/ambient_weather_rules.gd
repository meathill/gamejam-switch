class_name AmbientWeatherRules
extends RefCounted
## 施法带来的“一阵天气”：雨、雪只落在目标那一屏，持续 BURST_SECONDS 再用 FADE_SECONDS 淡回平时天气（阴天或关卡配置的细雨）。
## 这里只定义时长和画面参数，表现见 AmbientWeather、WeatherEffect。

const BURST_SECONDS := 3.0
const FADE_SECONDS := 1.5
## 雨、雪的落雨范围至少一屏宽，以目标为中心
const BURST_WIDTH := 1920.0
## 地面上的雨雪从这么高落下（在镜头外开始）；地下的落差小，不穿过洞顶
const FALL_HEIGHT := 900.0
const FALL_HEIGHT_UNDERGROUND := 480.0

## 叠加的暖光（加法混合）
const SUN_LIGHT := Color(1.0, 0.78, 0.45, 0.2)
## 覆盖的色罩（普通混合）
const SNOW_SHADE := Color(0.78, 0.88, 1.0, 0.14)
const RAIN_SHADE := Color(0.08, 0.1, 0.18, 0.12)


## 风只吹一阵风痕，不改变画面
static func affects_ambient(weather: Weather.Type) -> bool:
	return weather != Weather.Type.WIND


## 雨、雪持续下一阵，风和日照是一次性的
static func is_lasting(weather: Weather.Type) -> bool:
	return weather == Weather.Type.RAIN or weather == Weather.Type.SNOW


## 这阵天气期间平时细雨的透明度：雪和日照时细雨停下
static func drizzle_alpha_during(weather: Weather.Type, base: float) -> float:
	if weather == Weather.Type.SNOW or weather == Weather.Type.SUN:
		return 0.0
	return base


static func light_for(weather: Weather.Type) -> Color:
	return SUN_LIGHT if weather == Weather.Type.SUN else Color(SUN_LIGHT, 0.0)


static func shade_for(weather: Weather.Type) -> Color:
	match weather:
		Weather.Type.SNOW:
			return SNOW_SHADE
		Weather.Type.RAIN:
			return RAIN_SHADE
	return Color(RAIN_SHADE, 0.0)


## 目标的特效范围（顶边是落点）展宽到至少一屏，中心不变
static func widen(area: Rect2) -> Rect2:
	var width := maxf(area.size.x, BURST_WIDTH)
	return Rect2(area.get_center().x - width / 2.0, area.position.y, width, area.size.y)


static func fall_height_for(surface_y: float, underground_y: float) -> float:
	return FALL_HEIGHT_UNDERGROUND if surface_y > underground_y else FALL_HEIGHT
