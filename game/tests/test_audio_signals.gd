extends GutTest
## 给音效用的信号：关卡对象事件转发、小猫跳跃 / 落地 / 落水

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


func after_each() -> void:
	Input.action_release("jump")
	GameState.reset_level()


func test_level_events_are_forwarded_with_type() -> void:
	var checkpoint := Checkpoint.new()
	add_child_autofree(checkpoint)
	var nodes: Array[Node2D] = [checkpoint]
	var objects: Array[Dictionary] = [{ "type": "checkpoint" }]
	LevelEvents.forward_object_events(nodes, objects)
	watch_signals(GameState)
	checkpoint.level_event.emit("reached")
	assert_signal_emitted_with_parameters(GameState, "object_event", ["checkpoint", "reached"])


func test_water_emits_change_events_when_transition_starts() -> void:
	var zone := WaterZone.new()
	zone.size = Vector2(400, 200)
	zone.level = 0
	add_child_autofree(zone)
	watch_signals(zone)
	zone.transition_to(WaterState.new(2, false, false))
	assert_signal_emitted_with_parameters(zone, "level_event", ["rising"])
	await wait_seconds(WaterZone.TWEEN_SECONDS + 0.1)
	zone.transition_to(WaterState.new(2, true, false))
	assert_signal_emitted_with_parameters(zone, "level_event", ["freezing"])


func test_player_jumps_lands_and_drowns() -> void:
	var floor_body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(2000, 40)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = Vector2(0, 20)
	add_child_autofree(floor_body)
	var player: Player = PLAYER_SCENE.instantiate()
	player.position = Vector2(0, -1)
	add_child_autofree(player)
	watch_signals(player)
	await wait_physics_frames(10)
	Input.action_press("jump")
	await wait_physics_frames(3)
	Input.action_release("jump")
	assert_signal_emitted(player, "jumped")
	await wait_seconds(1.5)
	assert_signal_emitted(player, "landed")
	player.drown("测试")
	assert_signal_emitted(player, "drowning")
	await wait_for_signal(player.drowned, Player.DROWN_SECONDS + 1.0)
