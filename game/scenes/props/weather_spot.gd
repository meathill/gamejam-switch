@tool
class_name WeatherSpot
extends WeatherTarget
## 远程天气目标：对远处某个区域施放限定的天气，有 view 时成功后镜头切到真实地点看效果再回来。
## 没有 view 时不切镜头（本地效果点）：特效落在自身范围顶边、立即生成。
## 原点是矩形左上角（pos），size 是选中范围，不可见；status 显示在状态栏，HUD 右上角列出行供点击预览。

const FOCUS_SECONDS := 3.0

@export var size: Vector2 = Vector2(400, 200)
@export var status: String = ""
## 接受的天气
var accepts: Array[Weather.Type] = []
## 真实地点（世界坐标矩形）：特效落在顶边，镜头对准中心；空 Rect2 表示不切镜头
var view: Rect2 = Rect2()
## 前置条件（关卡数据的 requires）：不满足时施放被拒并发 refused 事件
var requirements: Array[Requirement] = []


func _init() -> void:
	# _init 不自动链调父类，WeatherTarget 的 weather_targets 组要在这里加上
	add_to_group(GROUP)


func get_display_name() -> String:
	return display_name if display_name else "天气点"


func get_status_text() -> String:
	return status


func has_view() -> bool:
	return view.has_area()


func get_target_rect() -> Rect2:
	return Rect2(global_position, size)


func get_effect_rect() -> Rect2:
	if has_view():
		return view
	# 没有 view：特效落在自身范围的顶边
	return Rect2(global_position.x, global_position.y, size.x, 1.0)


func get_view_center() -> Vector2:
	return view.get_center()


func get_effect_delay() -> float:
	# 特效等镜头补间到位再放，不然粒子寿命（0.8–1.3 秒）在镜头到达前就放完了；不切镜头时立即生成
	return Level.FOCUS_PAN_SECONDS if has_view() else 0.0


func _cast(weather: Weather.Type, _direction: int) -> CastResult:
	if not accepts.has(weather):
		var names: Array[String] = []
		for accepted in accepts:
			names.append(Weather.get_display_name(accepted))
		return CastResult.fail("这里只能用" + "或".join(names))
	var reason := Requirement.first_unmet(requirements)
	if reason:
		level_event.emit("refused")
		return CastResult.fail(reason)
	# 先看原因后看后果：view 焦点先入队，联动（比如涨满溃泄）触发的焦点排在后面
	if has_view():
		GameState.request_focus(get_view_center(), FOCUS_SECONDS)
	level_event.emit(Weather.get_key(weather))
	return CastResult.ok()
