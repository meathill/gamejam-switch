@tool
class_name Slide
extends Interactable
## 滑降：按 E 沿 path 滑下山，在 stops（path 下标）处停靠——停靠时解锁输入但锁住移动
## （小猫被钉在停靠点上，可以原地施放天气），联动 resume 继续；到终点解锁并发 arrived。
## 原点是路线起点（path[0]，世界坐标点列）。滑行中在小猫脚下画简易冰橇；
## companion 贴图（守望人）跟在小猫后面 COMPANION_GAP 弧长处，到达后停在终点后方。

signal level_event(event: String)

const COMPANION_GAP := 160.0
const COMPANION_HEIGHT := 240.0
const SLED_COLOR := Color(0.55, 0.4, 0.22)
const SLED_EDGE := Color(0.4, 0.28, 0.14)

## 路线（世界坐标），第一个是起点（即原点）
var path: PackedVector2Array = PackedVector2Array()
## 停靠点：path 的下标，按顺序停靠（最多 3 个，对应事件 stop_1~3）
var stops: PackedInt32Array = PackedInt32Array()
@export var speed: float = 900.0
## 跟在小猫后面的守望人贴图
@export var companion: Texture2D:
	set(value):
		companion = value
		queue_redraw()

var _is_sliding: bool = false
var _is_stopped: bool = false
var _next_stop: int = 0
## 当前弧长 / 停靠点位置 / 同伴弧长（<0 不画）
var _distance: float = 0.0
var _stop_position: Vector2 = Vector2.ZERO
var _companion_distance: float = -1.0


func get_action_name() -> String:
	return "滑下山"


func can_interact() -> bool:
	return not _is_sliding


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or not _is_stopped:
		return
	# 停靠期间把小猫钉在停靠点，避免重力把它拉下去
	var player := get_player()
	if player:
		player.global_position = _stop_position
		player.velocity = Vector2.ZERO


## 联动：从停靠点继续滑
func do_resume(_params: Dictionary) -> void:
	if not _is_stopped:
		return
	var player := get_player()
	_is_stopped = false
	if player:
		player.is_move_locked = false
		player.is_input_locked = true
	_advance()


func _interact() -> void:
	var player := get_player()
	_is_sliding = true
	_next_stop = 0
	level_event.emit("departed")
	player.is_input_locked = true
	player.velocity = Vector2.ZERO
	_companion_distance = 0.0
	_advance()


## 滑到下一个停靠点或终点
func _advance() -> void:
	var target_index := stops[_next_stop] if _next_stop < stops.size() else path.size() - 1
	var end_distance := _index_distance(target_index)
	var tween := create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(_set_distance, _distance, end_distance, (end_distance - _distance) / speed)
	await tween.finished
	var player := get_player()
	if _next_stop < stops.size():
		_next_stop += 1
		_is_stopped = true
		_stop_position = _player_position()
		if player:
			player.is_input_locked = false
			player.is_move_locked = true
		level_event.emit("stop_%d" % _next_stop)
		return
	_is_sliding = false
	if player:
		player.is_input_locked = false
		player.is_move_locked = false
		player.velocity = Vector2.ZERO
	level_event.emit("arrived")
	refresh_prompt()


func _set_distance(distance: float) -> void:
	_distance = distance
	var player := get_player()
	if player:
		player.global_position = _player_position()
		player.velocity = Vector2.ZERO
	_companion_distance = maxf(0.0, distance - COMPANION_GAP)
	queue_redraw()


func _player_position() -> Vector2:
	return Polyline.sample(path, _distance)


## path 前 index 段的累计弧长
func _index_distance(index: int) -> float:
	var total := 0.0
	for point in index:
		total += path[point].distance_to(path[point + 1])
	return total


func _draw() -> void:
	var player := get_player() if is_inside_tree() else null
	if _is_sliding and player:
		# 小猫脚下的简易冰橇：座板 + 两端上翘的滑刃
		var foot := player.global_position - global_position
		draw_line(foot + Vector2(-24, -4), foot + Vector2(24, -4), SLED_COLOR, 7.0)
		draw_line(foot + Vector2(-30, 0), foot + Vector2(30, 0), SLED_EDGE, 4.0)
		draw_line(foot + Vector2(30, 0), foot + Vector2(36, -8), SLED_EDGE, 4.0)
	if companion and _companion_distance >= 0.0:
		var at := Polyline.sample(path, _companion_distance) - global_position
		var size := companion.get_size() * COMPANION_HEIGHT / companion.get_height()
		draw_texture_rect(companion, Rect2(at + Vector2(-size.x / 2.0, -size.y), size), false)
