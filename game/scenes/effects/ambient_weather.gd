class_name AmbientWeather
extends Node
## 平时天气 + 施法时的一阵画面变化。平时是阴天（base_rain = 0）或细雨（0~1 是雨幕透明度）；
## 施放雪/日照时细雨停下、画面偏冷/偏暖，BURST_SECONDS 后淡回平时。连续施放时只有最后一次负责恢复。
## 雨雪粒子本身由 WeatherEffect 锚定在目标上，这里只管全屏的细雨和色罩。

## 进入这阵天气的补间时长
const RAMP_SECONDS := 0.5
const OUTRO_SECONDS := 3.0

var base_rain: float
## base_rain 为 0 时没有雨幕
var rain: RainOverlay
var _shade: ColorRect
var _light: ColorRect
var _tween: Tween


func _init(rain_alpha: float = 0.0) -> void:
	base_rain = rain_alpha


func _ready() -> void:
	if base_rain > 0.0:
		rain = RainOverlay.new()
		rain.alpha = base_rain
		add_child(rain)
	# 色罩在雨幕（layer 5）和 HUD 之下、关卡画面之上
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_shade = _make_rect(layer, AmbientWeatherRules.shade_for(Weather.Type.WIND), CanvasItemMaterial.BLEND_MODE_MIX)
	_light = _make_rect(layer, AmbientWeatherRules.light_for(Weather.Type.WIND), CanvasItemMaterial.BLEND_MODE_ADD)


## 关卡里施法成功就来一阵；序章直接调用 play_burst
func connect_casts() -> void:
	GameState.weather_cast.connect(_on_weather_cast)


func play_burst(
	weather: Weather.Type,
	seconds: float = AmbientWeatherRules.BURST_SECONDS,
	fade_seconds: float = AmbientWeatherRules.FADE_SECONDS,
) -> void:
	if not AmbientWeatherRules.affects_ambient(weather):
		return
	_restart_tween()
	_tween_to(AmbientWeatherRules.drizzle_alpha_during(weather, base_rain),
		AmbientWeatherRules.light_for(weather), AmbientWeatherRules.shade_for(weather), RAMP_SECONDS)
	_tween.chain().tween_interval(seconds)
	_tween.chain()
	_tween_to(base_rain, AmbientWeatherRules.light_for(Weather.Type.WIND), AmbientWeatherRules.shade_for(Weather.Type.WIND), fade_seconds)


## 地下不显示细雨
func set_active(active: bool) -> void:
	if rain:
		rain.visible = active


## 通关：细雨和色罩慢慢收掉，之后不再恢复
func fade_out(seconds: float = OUTRO_SECONDS) -> void:
	base_rain = 0.0
	_restart_tween()
	_tween_to(0.0, AmbientWeatherRules.light_for(Weather.Type.WIND), AmbientWeatherRules.shade_for(Weather.Type.WIND), seconds)


func get_light_color() -> Color:
	return _light.color


func get_shade_color() -> Color:
	return _shade.color


func _on_weather_cast(_target: WeatherTarget, weather: Weather.Type) -> void:
	play_burst(weather)


func _restart_tween() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()


func _tween_to(rain_alpha: float, light: Color, shade: Color, seconds: float) -> void:
	if rain:
		_tween.tween_property(rain, "alpha", rain_alpha, seconds)
	_tween.tween_property(_light, "color", light, seconds)
	_tween.tween_property(_shade, "color", shade, seconds)


func _make_rect(layer: CanvasLayer, color: Color, blend: CanvasItemMaterial.BlendMode) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = color
	var material := CanvasItemMaterial.new()
	material.blend_mode = blend
	rect.material = material
	layer.add_child(rect)
	return rect
