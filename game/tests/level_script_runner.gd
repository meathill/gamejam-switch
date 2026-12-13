extends RefCounted
## 在关卡里执行解法步骤并断言（tests/solutions/<id>.json）。每个步骤只有一个动作：
##   { "teleport": [x, y] }                      传送小猫
##   { "cast": "snow", "facing": 1, "wait": 0.9 } 切换天气并施放，之后等待动画（秒）
##   { "interact": true }                         按一次互动键
##   { "walk": 1, "seconds": 2.0 }                按住方向键走一段
##   { "wait": 1.5 }                              等待
##   { "advance": 8 }                             按若干次对话推进键（每次先补全文字、再翻页）
##   { "expect_water": "id", "level": 2, "frozen": true, "polluted": false, "raft_dock": 1 }
##   { "expect_field": "id", "state": "restored" }
##   { "expect_prop": "id", "gear": 2 }           对象的属性值
##   { "expect_player": [x, y] }                  小猫位置（误差 40px）
##   { "expect_player_x_min": 2650 }              小猫在这个 x 的右边（检查没被卡住）
##   { "expect": { "rescued": 2, "fields": 3, "complete": true } }
##   { "expect_ambient": { "rain": 0.0, "shade": "snow", "light": "sun" } } 平时细雨透明度、色罩对应哪种天气（"none" 为无）

const PHYSICS_FPS := 60
const SETTLE_FRAMES := 8
const DEFAULT_CAST_WAIT := 0.9

var _test: GutTest
var _level: Level
var _player: Player


func _init(test: GutTest, level: Level) -> void:
	_test = test
	_level = level
	_player = level.get_node("Player")


func run(steps: Array) -> void:
	for index in steps.size():
		var step: Dictionary = steps[index]
		await _run_step(step, "步骤 #%d %s" % [index, JSON.stringify(step)])


func _run_step(step: Dictionary, label: String) -> void:
	if step.has("teleport"):
		_player.respawn(LevelData.to_vector(step["teleport"]))
		await _wait_frames(SETTLE_FRAMES)
		for frame in PHYSICS_FPS * 2:
			if _player.is_on_floor():
				break
			await _wait_frames(1)
	elif step.has("cast"):
		GameState.set_weather(Weather.from_key(step["cast"]))
		_player.facing = step.get("facing", _player.facing)
		# 滑降停靠时小猫被钉在半空，is_move_locked 下允许空中施放
		_test.assert_true(_player.is_on_floor() or _player.is_move_locked, "%s：小猫不在地面上，无法施放" % label)
		_player.call("_cast")
		await _wait_seconds(step.get("wait", DEFAULT_CAST_WAIT))
	elif step.has("interact"):
		_press("interact", true)
		await _wait_frames(2)
		_press("interact", false)
		await _wait_frames(2)
	elif step.has("walk"):
		var action := "move_right" if int(step["walk"]) > 0 else "move_left"
		Input.action_press(action)
		await _wait_seconds(step.get("seconds", 1.0))
		Input.action_release(action)
		await _wait_frames(SETTLE_FRAMES)
	elif step.has("wait"):
		await _wait_seconds(step["wait"])
	elif step.has("advance"):
		for press in int(step["advance"]):
			_press("advance", true)
			await _wait_frames(2)
			_press("advance", false)
			await _wait_frames(10)
		await _wait_frames(SETTLE_FRAMES)
	elif step.has("expect_field"):
		var field := _level.map.get_object(step["expect_field"]) as Field
		var expected: FarmRules.FieldState = FarmRules.FieldState[(step["state"] as String).to_upper()]
		_test.assert_eq(FarmRules.FIELD_STATE_NAMES[field.state], FarmRules.FIELD_STATE_NAMES[expected], "%s：田地状态" % label)
	elif step.has("expect_prop"):
		var node := _level.map.get_object(step["expect_prop"])
		for key: String in step:
			if key != "expect_prop":
				var actual: Variant = node.get(key)
				var expected_value: Variant = int(step[key]) if actual is int else step[key]
				_test.assert_eq(actual, expected_value, "%s：%s" % [label, key])
	elif step.has("expect_player_x_min"):
		_test.assert_gt(_player.global_position.x, float(step["expect_player_x_min"]), "%s：小猫被卡在 %s" % [label, _player.global_position])
	elif step.has("expect_player"):
		var expected_position := LevelData.to_vector(step["expect_player"])
		_test.assert_lt(_player.global_position.distance_to(expected_position), 40.0, "%s：小猫在 %s" % [label, _player.global_position])
	elif step.has("expect_water"):
		_expect_water(step, label)
	elif step.has("expect_ambient"):
		_expect_ambient(step["expect_ambient"], label)
	elif step.has("expect"):
		_expect(step["expect"], label)
	else:
		_test.fail_test("%s：未知步骤" % label)


func _expect_water(step: Dictionary, label: String) -> void:
	var zone := _level.map.get_object(step["expect_water"]) as WaterZone
	_test.assert_not_null(zone, "%s：找不到水域" % label)
	if not zone:
		return
	var state := zone.get_state()
	if step.has("level"):
		_test.assert_eq(state.level, int(step["level"]), "%s：水位" % label)
	if step.has("frozen"):
		_test.assert_eq(state.is_frozen, step["frozen"], "%s：结冰" % label)
	if step.has("polluted"):
		_test.assert_eq(state.is_polluted, step["polluted"], "%s：污染" % label)
	if step.has("raft_dock"):
		_test.assert_eq(zone.get_rafts()[0].dock_index, int(step["raft_dock"]), "%s：浮箱停靠点" % label)


func _expect_ambient(expected: Dictionary, label: String) -> void:
	var ambient := _level.ambient
	if expected.has("rain"):
		var alpha := ambient.rain.alpha if ambient.rain else 0.0
		_test.assert_almost_eq(alpha, float(expected["rain"]), 0.02, "%s：细雨透明度" % label)
	if expected.has("shade"):
		_test.assert_eq(ambient.get_shade_color(), _ambient_color(expected["shade"], false), "%s：色罩" % label)
	if expected.has("light"):
		_test.assert_eq(ambient.get_light_color(), _ambient_color(expected["light"], true), "%s：暖光" % label)


func _ambient_color(key: String, is_light: bool) -> Color:
	var weather := Weather.Type.WIND if key == "none" else Weather.from_key(key)
	return AmbientWeatherRules.light_for(weather) if is_light else AmbientWeatherRules.shade_for(weather)


func _expect(expected: Dictionary, label: String) -> void:
	if expected.has("rescued"):
		_test.assert_eq(GameState.get_objective("resident").x, int(expected["rescued"]), "%s：救出人数" % label)
	if expected.has("evacuated"):
		_test.assert_eq(GameState.get_objective("evacuee").x, int(expected["evacuated"]), "%s：撤离人数" % label)
	if expected.has("seeds"):
		_test.assert_eq(GameState.get_objective("seed").x, int(expected["seeds"]), "%s：种下的种子" % label)
	if expected.has("fields"):
		_test.assert_eq(GameState.get_objective("field").x, int(expected["fields"]), "%s：恢复的田" % label)
	if expected.has("complete"):
		_test.assert_eq(GameState.is_level_complete, expected["complete"], "%s：通关" % label)


func _press(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _wait_seconds(seconds: float) -> void:
	await _wait_frames(ceili(seconds * PHYSICS_FPS))


func _wait_frames(count: int) -> void:
	for frame in count:
		await _level.get_tree().physics_frame
