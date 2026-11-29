@tool
class_name Glacier
extends Node2D
## 冰川水压节点（不可见）：联动 advance 按序解锁 stage_1~3（每次解锁压力回落到该 stage 基准），
## 联动 add_pressure 涨压——4 格警告、5 格溃冲，溃冲后小猫回检查点、压力回基准、已解锁的保留。
## 原点只用于挂进关卡树；水压同步到 HUD 水尺（标签「水压」）和场景 Gauge（pressure_changed）。

signal level_event(event: String)
signal pressure_changed(value: int)

## 涨压冷却，期间 do_add_pressure 直接丢弃
const PRESSURE_COOLDOWN := 3.0
## 溃冲到小猫送回检查点的时长（也是镜头震动时长）
const COLLAPSE_SECONDS := 2.0
## requires { "stage": n } 未满足时的提示，按当前 stage 取
const STAGE_HINTS: Array[String] = [
	"还要先封住下层暗河的裂隙",
	"还要先在中层引水、稳住冰台",
	"还要先打开山顶源池",
]

var state := GlacierRules.GlacierState.new()
var pressure: int:
	get:
		return state.pressure
var stage: int:
	get:
		return state.stage
var is_collapsed: bool:
	get:
		return state.is_collapsed

var _pressure_cooldown: float = 0.0
var _collapse_left: float = -1.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_update_gauge()


func _physics_process(delta: float) -> void:
	if _pressure_cooldown > 0.0:
		_pressure_cooldown -= delta
	if _collapse_left >= 0.0:
		_collapse_left -= delta
		if _collapse_left < 0.0:
			_end_collapse()


## 条件 { "stage": n }；没满足时按当前 stage 给提示
func get_unmet_reason(condition: Dictionary) -> String:
	if condition.has("stage"):
		var target := int(condition["stage"])
		return "" if state.stage >= target else STAGE_HINTS[mini(state.stage, STAGE_HINTS.size() - 1)]
	return ""


## 联动：解锁第 stage 个节点
func do_advance(params: Dictionary) -> void:
	var target := int(params["stage"])
	var result := GlacierRules.advance(state, target)
	match result.outcome:
		GlacierRules.Outcome.ADVANCED:
			state = result.state
			level_event.emit("stage_%d" % state.stage)
			_update_gauge()
		GlacierRules.Outcome.TOO_EARLY:
			GameState.post_warning(get_unmet_reason({ "stage": target }))
		_:
			pass


## 联动：水压 +1（3 秒冷却）；4 格警告，5 格溃冲
func do_add_pressure(_params: Dictionary) -> void:
	if _pressure_cooldown > 0.0:
		return
	_pressure_cooldown = PRESSURE_COOLDOWN
	var result := GlacierRules.add_pressure(state)
	match result.outcome:
		GlacierRules.Outcome.RAISED:
			state = result.state
			GameState.post_message("水压涨到 %d 格" % state.pressure)
		GlacierRules.Outcome.WARNING:
			state = result.state
			GameState.post_warning("水压过载！先稳固下层节点")
			level_event.emit("pressure_warning")
		GlacierRules.Outcome.COLLAPSE:
			state = result.state
			_start_collapse()
		_:
			return
	_update_gauge()


func _start_collapse() -> void:
	level_event.emit("collapsed")
	GameState.post_warning("冰川溃冲！冰水涌了出来……")
	GameState.request_shake(COLLAPSE_SECONDS)
	_update_gauge()
	_collapse_left = COLLAPSE_SECONDS


## 溃冲结束：小猫回检查点，压力回落到当前 stage 基准，已解锁的节点保留
func _end_collapse() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player.respawn(GameState.checkpoint_position)
	state = GlacierRules.recover(state)
	_update_gauge()
	level_event.emit("recovered")
	GameState.post_message("水压回落到 %d 格，已完成的节点都还在" % state.pressure)


func _update_gauge() -> void:
	GameState.set_gauge(state.pressure, GlacierRules.MAX_PRESSURE, "水压")
	pressure_changed.emit(state.pressure)
