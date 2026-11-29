extends GutTest
## 冰川水压规则：按序解锁、压力涨到警告/溃冲、溃冲恢复回基准


func _state(stage: int = 0, pressure: int = 3) -> GlacierRules.GlacierState:
	var state := GlacierRules.GlacierState.new()
	state.stage = stage
	state.pressure = pressure
	return state


func test_advance_in_order_sets_stage_and_baseline() -> void:
	var result := GlacierRules.advance(_state(), 1)
	assert_eq(result.outcome, GlacierRules.Outcome.ADVANCED)
	assert_eq(result.state.stage, 1)
	assert_eq(result.state.pressure, GlacierRules.BASELINE[1])
	result = GlacierRules.advance(result.state, 2)
	assert_eq(result.state.stage, 2)
	assert_eq(result.state.pressure, GlacierRules.BASELINE[2])
	result = GlacierRules.advance(result.state, 3)
	assert_eq(result.state.stage, 3)
	assert_eq(result.state.pressure, 0)


func test_advance_already_reached() -> void:
	var result := GlacierRules.advance(_state(2, 1), 2)
	assert_eq(result.outcome, GlacierRules.Outcome.ALREADY)
	result = GlacierRules.advance(_state(2, 1), 1)
	assert_eq(result.outcome, GlacierRules.Outcome.ALREADY)


func test_advance_too_early_keeps_state() -> void:
	var result := GlacierRules.advance(_state(0, 3), 3)
	assert_eq(result.outcome, GlacierRules.Outcome.TOO_EARLY)
	assert_eq(result.state.stage, 0)
	assert_eq(result.state.pressure, 3)
	result = GlacierRules.advance(_state(1, 2), 3)
	assert_eq(result.outcome, GlacierRules.Outcome.TOO_EARLY)


func test_advance_beyond_max_stage_is_too_early() -> void:
	var result := GlacierRules.advance(_state(3, 0), 4)
	assert_eq(result.outcome, GlacierRules.Outcome.TOO_EARLY)


func test_advance_ignored_while_collapsed() -> void:
	var state := _state(1, 5)
	state.is_collapsed = true
	assert_eq(GlacierRules.advance(state, 2).outcome, GlacierRules.Outcome.IGNORED)


func test_add_pressure_raised_warning_collapse() -> void:
	var result := GlacierRules.add_pressure(_state(1, 2))
	assert_eq(result.outcome, GlacierRules.Outcome.RAISED)
	assert_eq(result.state.pressure, 3)
	result = GlacierRules.add_pressure(result.state)
	assert_eq(result.outcome, GlacierRules.Outcome.WARNING)
	assert_eq(result.state.pressure, 4)
	assert_false(result.state.is_collapsed)
	result = GlacierRules.add_pressure(result.state)
	assert_eq(result.outcome, GlacierRules.Outcome.COLLAPSE)
	assert_eq(result.state.pressure, 5)
	assert_true(result.state.is_collapsed)


func test_add_pressure_ignored_when_collapsed_or_finished() -> void:
	var collapsed := _state(1, 5)
	collapsed.is_collapsed = true
	assert_eq(GlacierRules.add_pressure(collapsed).state.pressure, 5)
	assert_eq(GlacierRules.add_pressure(_state(3, 0)).outcome, GlacierRules.Outcome.IGNORED)


func test_recover_restores_baseline_and_keeps_stage() -> void:
	var state := _state(2, 5)
	state.is_collapsed = true
	var next := GlacierRules.recover(state)
	assert_false(next.is_collapsed)
	assert_eq(next.stage, 2)
	assert_eq(next.pressure, GlacierRules.BASELINE[2])


func test_results_do_not_mutate_input() -> void:
	var state := _state(0, 3)
	GlacierRules.advance(state, 1)
	GlacierRules.add_pressure(state)
	assert_eq(state.stage, 0)
	assert_eq(state.pressure, 3)
