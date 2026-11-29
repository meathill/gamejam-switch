extends GutTest
## 升降梯：没有 wheel 时供电 = requirements 全部满足，第一次满足时发 powered

const PLAYER_SCENE := "res://scenes/player/player.tscn"


class StubTarget:
	extends Node
	var is_met: bool = false


	func get_unmet_reason(_condition: Dictionary) -> String:
		return "" if is_met else "条件还不满足"


func _make_elevator(met: bool) -> Dictionary:
	var stub := StubTarget.new()
	stub.is_met = met
	add_child_autofree(stub)
	var elevator := Elevator.new()
	elevator.requirements = [Requirement.new(stub, { "is": "running" })]
	add_child_autofree(elevator)
	return { "elevator": elevator, "stub": stub }


func test_requires_gate_power_and_emit_powered() -> void:
	var setup := _make_elevator(false)
	var elevator := setup["elevator"] as Elevator
	var stub := setup["stub"] as StubTarget
	watch_signals(elevator)
	await wait_physics_frames(3)
	assert_false(elevator.is_powered())
	assert_signal_not_emitted(elevator, "level_event")
	stub.is_met = true
	await wait_physics_frames(3)
	assert_true(elevator.is_powered())
	assert_signal_emitted_with_parameters(elevator, "level_event", ["powered"])


func test_ride_bottom_when_powered() -> void:
	var setup := _make_elevator(true)
	var elevator := setup["elevator"] as Elevator
	elevator.travel = 600.0
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	player.global_position = elevator.global_position
	add_child_autofree(player)
	await wait_physics_frames(3)
	elevator._interact()
	await wait_seconds(600.0 / Elevator.RIDE_SPEED + 0.3)
	assert_almost_eq(player.global_position.y, elevator.global_position.y + 600.0 - 1.0, 2.0)
	assert_false(player.is_input_locked)
