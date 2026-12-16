class_name Level
extends Node2D
## 关卡根节点：按 GameState.current_level_id 读取关卡数据，初始化状态、HUD、虚拟按键、开场对白、重开、暂停、通关

const TITLE_SCENE := "res://scenes/story/title.tscn"
const COMPLETE_DELAY := 1.2
## 镜头短看别处时补间过去的时长；远程天气目标的特效延迟引用这个值
const FOCUS_PAN_SECONDS := 0.4
## 镜头震动的最大幅度（像素），随剩余时间线性衰减
const SHAKE_PIXELS := 16.0

@onready var map: LevelMap = $LevelMap
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D

var data: LevelData
## 平时天气和施法的一阵天气（测试读它检查画面状态）
var ambient: AmbientWeather
var _touch_controls: TouchControls
var _focus_queue: Array = []
var _is_focusing: bool = false
## focus 停留期间锁定的世界坐标；小猫在此期间被传送（如溃泄送安全点）时 offset 跟着补偿，镜头不跳
var _focus_world: Vector2 = Vector2.ZERO
var _focus_held: bool = false
## 补间出的基准 offset（focus/lookout 的目标值）；实际 offset 还要叠震动，不能补间 _camera.offset 本身
var _pan_offset: Vector2 = Vector2.ZERO
var _shake_offset: Vector2 = Vector2.ZERO
var _shake_left: float = 0.0
var _shake_total: float = 0.0


func _enter_tree() -> void:
	# 在子节点 _ready（居民注册、地图生成）之前重置并读取数据
	GameState.reset_level()
	if GameState.current_level_id.is_empty():
		GameState.current_level_id = LevelCatalog.first()
	data = LevelData.load_level(GameState.current_level_id)
	GameState.underground_y = data.underground_y
	($LevelMap as LevelMap).data = data


func _ready() -> void:
	SaveGame.save_level_id(data.id)
	AudioDirector.play_music(data.id)
	AudioDirector.prefetch_music(LevelCatalog.get_next(data.id))
	_player.global_position = data.player_start
	GameState.checkpoint_position = _player.global_position
	_camera.limit_left = data.camera_limits.position.x
	_camera.limit_top = data.camera_limits.position.y
	_camera.limit_right = data.camera_limits.end.x
	_camera.limit_bottom = data.camera_limits.end.y
	_camera.reset_smoothing()
	ambient = AmbientWeather.new(data.ambient_rain)
	add_child(ambient)
	ambient.connect_casts()
	add_child(Hud.new())
	_touch_controls = TouchControls.new()
	add_child(_touch_controls)
	add_child(PauseMenu.new())
	GameState.level_completed.connect(_on_level_completed)
	GameState.dialogue_requested.connect(_on_dialogue_requested)
	GameState.focus_requested.connect(_on_focus_requested)
	GameState.lookout_started.connect(_on_lookout_started)
	GameState.lookout_ended.connect(_on_lookout_ended)
	GameState.shake_requested.connect(_on_shake_requested)
	if GameState.seen_intros.get(data.id, false):
		return
	GameState.seen_intros[data.id] = true
	_set_gameplay_active(false)
	# 第一关的标题卡在序章结尾播放过
	if data.id != LevelCatalog.first():
		var card := TitleCard.new(data)
		add_child(card)
		await card.play(true)
	if data.intro_dialogue:
		await _play_dialogue(data.intro_dialogue)
	for entry: Array in data.intro_focus:
		_focus_queue.append([Vector2(entry[0], entry[1]), entry[2], entry[3] if entry.size() > 3 else 1.0])
	if not _focus_queue.is_empty():
		await _play_queued_focus()
	_set_gameplay_active(true)


func _physics_process(delta: float) -> void:
	if _focus_held:
		_pan_offset = (_focus_world - _camera_base()) * _camera.zoom.x
	if _shake_left > 0.0:
		_shake_left -= delta
		var strength := SHAKE_PIXELS * clampf(_shake_left / _shake_total, 0.0, 1.0)
		_shake_offset = Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
	elif _shake_offset != Vector2.ZERO:
		_shake_offset = Vector2.ZERO
	_camera.offset = _pan_offset + _shake_offset
	ambient.set_active(_player.global_position.y < data.underground_y)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		SceneRouter.reload()


func _set_gameplay_active(active: bool) -> void:
	_player.is_input_locked = not active
	_touch_controls.is_active = active


func _on_focus_requested(focus_position: Vector2, seconds: float, zoom: float) -> void:
	_focus_queue.append([focus_position, seconds, zoom])
	if not _is_focusing:
		_play_queued_focus()


## 镜头短看某些位置：排队的请求依次补间过去并停留，全部看完才补回小猫并把 zoom 拉回 1
func _play_queued_focus() -> void:
	_is_focusing = true
	_set_gameplay_active(false)
	while not _focus_queue.is_empty():
		var request: Array = _focus_queue.pop_front()
		var focus_position: Vector2 = request[0]
		var zoom: float = request[2]
		_focus_world = focus_position
		await _pan_camera((focus_position - _camera_base()) * zoom, zoom)
		_focus_held = true
		await get_tree().create_timer(request[1]).timeout
		_focus_held = false
	await _pan_camera(Vector2.ZERO)
	_is_focusing = false
	_set_gameplay_active(true)


## 望远镜：不走定时 focus 队列，镜头锁在目标世界坐标直到 lookout_ended；触屏控件保持激活以便按互动键退出
func _on_lookout_started(focus_position: Vector2, _hint: String, zoom: float) -> void:
	_player.is_input_locked = true
	_focus_world = focus_position
	await _pan_camera((focus_position - _camera_base()) * zoom, zoom)
	_focus_held = true


func _on_lookout_ended() -> void:
	_focus_held = false
	await _pan_camera(Vector2.ZERO)
	_player.is_input_locked = false


func _on_shake_requested(seconds: float) -> void:
	_shake_total = seconds
	_shake_left = seconds


## 不含 offset 的镜头锚点：被关卡边界限住时（如 A 靠左边界）和小猫位置不同，focus 的 offset 要按它算。
## Camera2D 的屏幕中心 = 锚点 + offset / zoom，所以换算要除以 zoom
func _camera_base() -> Vector2:
	return _camera.get_screen_center_position() - _camera.offset / _camera.zoom


## 镜头补间：基准 offset 和 zoom 并行；实际 offset = _pan_offset + 震动，由 _physics_process 写入
func _pan_camera(offset: Vector2, zoom := 1.0) -> void:
	var tween := create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.set_parallel()
	tween.tween_property(self, "_pan_offset", offset, FOCUS_PAN_SECONDS).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_camera, "zoom", Vector2.ONE * zoom, FOCUS_PAN_SECONDS).set_trans(Tween.TRANS_SINE)
	await tween.finished


func _on_dialogue_requested(path: String) -> void:
	_set_gameplay_active(false)
	await _play_dialogue(path)
	_set_gameplay_active(true)
	GameState.dialogue_finished.emit()


func _play_dialogue(path: String) -> void:
	var dialogue := DialogueBox.new()
	add_child(dialogue)
	await dialogue.play(DialogueBox.load_lines(path))
	dialogue.queue_free()


func _on_level_completed() -> void:
	# 通关后存档指向下一关；打完最后一关清掉存档，标题页不再显示「继续游戏」
	var next_id := LevelCatalog.get_next(data.id)
	if next_id:
		SaveGame.save_level_id(next_id)
	else:
		SaveGame.clear()
	_set_gameplay_active(false)
	ambient.fade_out()
	await get_tree().create_timer(COMPLETE_DELAY).timeout
	if data.outro_dialogue:
		await _play_dialogue(data.outro_dialogue)
	var menu := MenuOverlay.new(data.complete_text.format({
		"rescued": GameState.get_objective("resident").x,
		"fields": GameState.get_objective("field").x,
	}), 30)
	if next_id:
		menu.add_button("下一关", SceneRouter.go_to_level.bind(next_id))
	menu.add_button("再玩一次", SceneRouter.reload)
	menu.add_button("返回标题", SceneRouter.go_to.bind(TITLE_SCENE))
	add_child(menu)
	menu.focus_first()
