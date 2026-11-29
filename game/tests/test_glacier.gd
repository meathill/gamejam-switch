extends GutTest
## 冰川水压节点：按序解锁、涨压冷却、满压溃冲后小猫回检查点、压力回基准、stage 保留

const PLAYER_SCENE := "res://scenes/player/player.tscn"


func _make_player() -> Player:
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	add_child_autofree(player)
	return player


func _make_glacier() -> Glacier:
	var glacier := Glacier.new()
	add_child_autofree(glacier)
	return glacier


func test_advance_emits_stage_event_and_resets_pressure() -> void:
	var glacier := _make_glacier()
	watch_signals(glacier)
	glacier.do_advance({ "stage": 1 })
	assert_signal_emitted_with_parameters(glacier, "level_event", ["stage_1"])
	assert_eq(glacier.stage, 1)
	assert_eq(glacier.pressure, GlacierRules.BASELINE[1])
	assert_eq(GameState.gauge_value, GlacierRules.BASELINE[1])
	assert_eq(GameState.gauge_max, GlacierRules.MAX_PRESSURE)
	assert_eq(GameState.gauge_label, "水压")


func test_advance_too_early_keeps_state() -> void:
	var glacier := _make_glacier()
	watch_signals(glacier)
	glacier.do_advance({ "stage": 3 })
	assert_signal_not_emitted(glacier, "level_event")
	assert_eq(glacier.stage, 0)
	assert_eq(glacier.pressure, 3)


func test_add_pressure_has_cooldown() -> void:
	var glacier := _make_glacier()
	watch_signals(glacier)
	glacier.do_add_pressure({})
	assert_eq(glacier.pressure, 4)
	assert_signal_emitted_with_parameters(glacier, "level_event", ["pressure_warning"])
	# 冷却期间的涨压被丢弃
	glacier.do_add_pressure({})
	assert_eq(glacier.pressure, 4)
	assert_false(glacier.is_collapsed)
	await wait_seconds(Glacier.PRESSURE_COOLDOWN + 0.2)
	glacier.do_add_pressure({})
	assert_eq(glacier.pressure, 5)
	assert_true(glacier.is_collapsed)


func test_collapse_respawns_player_and_recovers() -> void:
	var player := _make_player()
	player.global_position = Vector2(900, 300)
	GameState.checkpoint_position = Vector2(100, 50)
	var glacier := _make_glacier()
	await wait_physics_frames(3)
	watch_signals(glacier)
	watch_signals(GameState)
	glacier.do_advance({ "stage": 1 })
	glacier.do_add_pressure({})
	await wait_seconds(Glacier.PRESSURE_COOLDOWN + 0.2)
	glacier.do_add_pressure({})
	await wait_seconds(Glacier.PRESSURE_COOLDOWN + 0.2)
	glacier.do_add_pressure({})
	assert_signal_emitted_with_parameters(glacier, "level_event", ["collapsed"])
	assert_signal_emitted(GameState, "shake_requested")
	await wait_seconds(Glacier.COLLAPSE_SECONDS + 0.3)
	assert_signal_emitted_with_parameters(glacier, "level_event", ["recovered"])
	# 检查点处没有地面，小猫回检查点后受重力下落，只比 x
	assert_almost_eq(player.global_position.x, 100.0, 1.0)
	assert_false(glacier.is_collapsed)
	assert_eq(glacier.stage, 1, "已解锁的节点保留")
	assert_eq(glacier.pressure, GlacierRules.BASELINE[1])


func test_unmet_reason_follows_current_stage() -> void:
	var glacier := _make_glacier()
	assert_eq(glacier.get_unmet_reason({ "stage": 1 }), "还要先封住下层暗河的裂隙")
	assert_eq(glacier.get_unmet_reason({ "stage": 3 }), "还要先封住下层暗河的裂隙")
	glacier.do_advance({ "stage": 1 })
	assert_eq(glacier.get_unmet_reason({ "stage": 3 }), "还要先在中层引水、稳住冰台")
	assert_eq(glacier.get_unmet_reason({ "stage": 1 }), "")
