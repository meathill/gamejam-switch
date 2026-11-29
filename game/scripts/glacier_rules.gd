@tool
class_name GlacierRules
extends RefCounted
## 冰川水压节点的规则。纯逻辑，不依赖节点。
## 节点只能按序解锁（stage 1→2→3），每次解锁把压力重置到该 stage 的安全基准；
## 压力涨到 4 格 WARNING、5 格溃冲；溃冲恢复后压力回到当前 stage 的基准，已解锁的节点保留。

const MAX_STAGE := 3
const MAX_PRESSURE := 5
const WARNING_PRESSURE := 4
## 每个 stage 的安全基准压力（解锁后/溃冲恢复后回到它）
const BASELINE: Array[int] = [3, 2, 1, 0]

enum Outcome { ADVANCED, ALREADY, TOO_EARLY, RAISED, WARNING, COLLAPSE, IGNORED }


class GlacierState:
	extends RefCounted

	var stage: int = 0
	var pressure: int = BASELINE[0]
	var is_collapsed: bool = false


	func copy() -> GlacierState:
		var state := GlacierState.new()
		state.stage = stage
		state.pressure = pressure
		state.is_collapsed = is_collapsed
		return state


class Result:
	extends RefCounted

	var outcome: Outcome
	var state: GlacierState


	func _init(result_outcome: Outcome, next_state: GlacierState) -> void:
		outcome = result_outcome
		state = next_state


## 解锁第 target_stage 个节点；只能解锁紧接着的下一个
static func advance(state: GlacierState, target_stage: int) -> Result:
	if state.is_collapsed:
		return Result.new(Outcome.IGNORED, state.copy())
	if target_stage <= state.stage:
		return Result.new(Outcome.ALREADY, state.copy())
	if target_stage > state.stage + 1 or target_stage > MAX_STAGE:
		return Result.new(Outcome.TOO_EARLY, state.copy())
	var next := state.copy()
	next.stage = target_stage
	next.pressure = BASELINE[target_stage]
	return Result.new(Outcome.ADVANCED, next)


## 上游来水，压力 +1；到 4 格 WARNING，到 5 格 COLLAPSE
static func add_pressure(state: GlacierState) -> Result:
	if state.is_collapsed or state.stage == MAX_STAGE:
		return Result.new(Outcome.IGNORED, state.copy())
	var next := state.copy()
	next.pressure += 1
	if next.pressure >= MAX_PRESSURE:
		next.is_collapsed = true
		return Result.new(Outcome.COLLAPSE, next)
	if next.pressure == WARNING_PRESSURE:
		return Result.new(Outcome.WARNING, next)
	return Result.new(Outcome.RAISED, next)


## 溃冲后恢复：压力回到当前 stage 的基准，已解锁的节点保留
static func recover(state: GlacierState) -> GlacierState:
	var next := state.copy()
	next.is_collapsed = false
	next.pressure = BASELINE[next.stage]
	return next
