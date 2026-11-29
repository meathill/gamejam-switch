@tool
class_name Floe
extends WeatherTarget
## 浮冰：随波浪上下浮动的冰块平台，下雨把它冻住后停在水面上方的固定高度（成为固定落脚点）。
## 原点是平台顶面中点的基准位置，y = sin(TAU*(t/period+phase))*amplitude 上下浮动。

const THICKNESS := 30.0
## 冻住后平台顶面停在的位置（相对原点）：要高于湖面水线（原点下 10px），不然猫站上去会淹水
const FROZEN_Y := -40.0
const FREEZE_SECONDS := 0.35
## 选中范围：顶面中点左右各加这个宽度、上方和下方的余量
const TARGET_SIDE := 200.0
const TARGET_ABOVE := 400.0
const TARGET_BELOW := 100.0
const ICE_COLOR := Color(0.72, 0.86, 0.98)
const ICE_COLOR_FROZEN := Color(0.88, 0.95, 1.0)

@export var width: float = 220.0:
	set(value):
		width = value
		queue_redraw()
@export var amplitude: float = 90.0
@export var period: float = 2.4
@export_range(0.0, 1.0) var phase: float = 0.0
## 自定义贴图（拉伸绘制）；空时画淡蓝冰块多边形
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()

var is_frozen: bool = false

var _time: float = 0.0
var _body: AnimatableBody2D
## 平台碰撞体的当前 y（相对原点），绘制时同步用
var _body_y: float = 0.0:
	set(value):
		_body_y = value
		if _body:
			_body.position.y = value
		queue_redraw()


func _ready() -> void:
	_body = AnimatableBody2D.new()
	_body.sync_to_physics = true
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, THICKNESS)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = Vector2(0, THICKNESS / 2.0)
	_body.add_child(collision)
	add_child(_body)
	if Engine.is_editor_hint():
		return
	_body_y = _wave_y()


func _physics_process(delta: float) -> void:
	if is_frozen or Engine.is_editor_hint():
		return
	_time += delta
	_body_y = _wave_y()


func _wave_y() -> float:
	return sin(TAU * (_time / period + phase)) * amplitude


func get_display_name() -> String:
	return display_name if display_name else "浮冰"


func get_status_text() -> String:
	return "已冻住" if is_frozen else "浮动中"


func get_target_rect() -> Rect2:
	return Rect2(
		global_position + Vector2(-width / 2.0 - TARGET_SIDE, -TARGET_ABOVE),
		Vector2(width + TARGET_SIDE * 2.0, TARGET_ABOVE + amplitude + TARGET_BELOW))


func get_effect_rect() -> Rect2:
	return Rect2(global_position.x - width / 2.0, global_position.y + _body_y, width, 1.0)


func _cast(weather: Weather.Type, _direction: int) -> CastResult:
	match weather:
		Weather.Type.RAIN:
			if is_frozen:
				return CastResult.fail("浮冰已经冻住了")
			is_frozen = true
			create_tween().tween_property(self, "_body_y", FROZEN_Y, FREEZE_SECONDS)
			level_event.emit("frozen")
			state_changed.emit(self)
			queue_redraw()
			return CastResult.ok()
		Weather.Type.SUN:
			return CastResult.fail("山上太冷，晒不化")
		Weather.Type.SNOW:
			return CastResult.fail("浮冰晃得厉害，雪积不住")
		Weather.Type.WIND:
			return CastResult.fail("风推不动冰块")
	return CastResult.fail("这里施放不了天气")


func _draw() -> void:
	var top := _body.position.y if _body else _wave_y()
	var color := ICE_COLOR_FROZEN if is_frozen else ICE_COLOR
	if texture:
		draw_texture_rect(texture, Rect2(-width / 2.0, top, width, THICKNESS * 2.0), false)
		return
	# 淡蓝冰块：上下略带起伏的多边形
	var polygon := PackedVector2Array([
		Vector2(-width / 2.0, top + 4.0), Vector2(-width / 2.0 + 10.0, top),
		Vector2(width / 2.0 - 10.0, top), Vector2(width / 2.0, top + 4.0),
		Vector2(width / 2.0 - 8.0, top + THICKNESS), Vector2(-width / 2.0 + 8.0, top + THICKNESS),
	])
	draw_colored_polygon(polygon, color)
	draw_line(polygon[1], polygon[2], color.lightened(0.3), 3.0)
