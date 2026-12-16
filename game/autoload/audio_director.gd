extends Node
## 全局声音：总线、音效、雨声、背景音乐（MusicDeck）。
## 只监听信号，不被玩法依赖：GameState 的天气 / 关卡对象事件 / 通关，以及进场景树的
## Player、DialogueBox、TitleCard、RainOverlay、按钮（node_added 自动发现）。场景只需要调用 play_music。
## 映射表和路径约定在 AudioCues。

## 同一个音效最多同时几个声部（脚步、连续施放会叠）
const SFX_POLYPHONY := 4
## 同一帧多个水域一起变化时只响一次
const MIN_REPEAT_MSEC := 80
## 界面音效在暂停时也要响
const UI_SFX: Array[String] = ["ui_click", "dialogue_next"]
const PAUSE_DUCK_DB := -8.0
## 通关短曲播放时压低关卡音乐，播完回到稍低的音量，直到下一首
const CLEAR_DUCK_DB := -14.0
const AFTER_CLEAR_DUCK_DB := -6.0
const DUCK_SPEED_DB := 24.0
## 雨声跟随雨幕的速度（线性振幅 / 秒）：换场景时两层雨幕交替的那一帧不会断
const RAIN_FOLLOW_SPEED := 1.5

var music: MusicDeck
var _sfx_players: Dictionary[String, AudioStreamPlayer] = {}
var _last_played: Dictionary[String, int] = {}
var _rain_player: AudioStreamPlayer
var _rain_overlays: Array[RainOverlay] = []
var _rain_level: float = 0.0
var _duck_db: float = 0.0
var _applied_duck_db: float = 0.0
var _clear_duck_until_msec: int = 0
## 玩家设置的音量（AudioSettings 的 master / music / sfx，0～1）
var _volumes: Dictionary[StringName, float] = AudioSettings.DEFAULTS.duplicate()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_volumes = AudioSettings.load_volumes()
	_ensure_buses()
	music = MusicDeck.new()
	add_child(music)
	_rain_player = AudioStreamPlayer.new()
	_rain_player.bus = AudioCues.BUS_AMBIENCE
	add_child(_rain_player)
	GameState.weather_changed.connect(func(_weather: Weather.Type) -> void: play_sfx("weather_switch"))
	GameState.weather_cast.connect(func(_target: WeatherTarget, weather: Weather.Type) -> void:
		play_sfx(AudioCues.get_cast_sfx(weather))
	)
	GameState.weather_cast_failed.connect(play_sfx.bind("cast_fail"))
	GameState.object_event.connect(_on_object_event)
	GameState.level_completed.connect(_on_level_completed)
	get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
	if _duck_db == CLEAR_DUCK_DB and Time.get_ticks_msec() >= _clear_duck_until_msec:
		_duck_db = AFTER_CLEAR_DUCK_DB
	var target := _duck_db + (PAUSE_DUCK_DB if get_tree().paused else 0.0)
	var duck := move_toward(_applied_duck_db, target, DUCK_SPEED_DB * delta)
	# Web 上每次改总线音量都要调一次 JS，只在变化时更新
	if duck != _applied_duck_db:
		_applied_duck_db = duck
		_apply_bus(AudioServer.get_bus_index(AudioCues.BUS_MUSIC))
	_update_rain(delta)


func get_volume(group: StringName) -> float:
	return _volumes[group]


## 设置面板拖动时调用，立即生效；save_settings() 才写盘
func set_volume(group: StringName, value: float) -> void:
	_volumes[group] = clampf(value, 0.0, 1.0)
	_apply_volumes()


func save_settings() -> void:
	AudioSettings.save_volumes(_volumes)


## 切到某个场景的音乐（"title" 或关卡 id），同一首不重启
func play_music(id: String) -> void:
	_duck_db = 0.0
	music.play(id)


func prefetch_music(id: String) -> void:
	music.prefetch(id)


func play_sfx(id: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_played.get(id, -MIN_REPEAT_MSEC) < MIN_REPEAT_MSEC:
		return
	_last_played[id] = now
	var player := _get_sfx_player(id)
	if not player:
		return
	var jitter: float = AudioCues.PITCH_JITTER.get(id, 0.0)
	player.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	player.play()


func get_rain_level() -> float:
	return _rain_level


func is_playing(id: String) -> bool:
	return _sfx_players.has(id) and _sfx_players[id].playing


func _get_sfx_player(id: String) -> AudioStreamPlayer:
	if _sfx_players.has(id):
		return _sfx_players[id]
	var path := AudioCues.get_sfx_path(id)
	if not ResourceLoader.exists(path):
		push_error("AudioDirector: 没有音效 %s" % path)
		return null
	var player := AudioStreamPlayer.new()
	player.stream = load(path)
	player.max_polyphony = SFX_POLYPHONY
	var is_ui := UI_SFX.has(id)
	player.bus = AudioCues.BUS_UI if is_ui else AudioCues.BUS_SFX
	player.process_mode = Node.PROCESS_MODE_ALWAYS if is_ui else Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	_sfx_players[id] = player
	return player


func _update_rain(delta: float) -> void:
	var alpha := 0.0
	for overlay in _rain_overlays:
		if overlay.visible:
			alpha = maxf(alpha, overlay.alpha)
	_rain_level = move_toward(_rain_level, alpha, RAIN_FOLLOW_SPEED * delta)
	if _rain_level <= 0.0:
		if _rain_player.playing:
			_rain_player.stop()
		return
	if not _rain_player.playing:
		if not _rain_player.stream:
			var stream := load(AudioCues.get_ambience_path(AudioCues.RAIN_LOOP)) as AudioStreamOggVorbis
			stream.loop = true
			_rain_player.stream = stream
		_rain_player.play()
	_rain_player.volume_db = AudioCues.get_rain_volume_db(_rain_level)


func _on_object_event(type: String, event: String) -> void:
	var id := AudioCues.get_object_sfx(type, event)
	if id:
		play_sfx(id)


func _on_level_completed() -> void:
	play_sfx(AudioCues.CLEAR_JINGLE)
	_duck_db = CLEAR_DUCK_DB
	var jingle := _get_sfx_player(AudioCues.CLEAR_JINGLE)
	var seconds := jingle.stream.get_length() if jingle else 1.0
	_clear_duck_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)


func _on_node_added(node: Node) -> void:
	if node is Player:
		var player := node as Player
		player.jumped.connect(play_sfx.bind("jump"))
		player.landed.connect(play_sfx.bind("land"))
		player.stepped.connect(play_sfx.bind("footstep"))
		player.drowning.connect(play_sfx.bind("splash"))
	elif node is DialogueBox:
		var dialogue := node as DialogueBox
		dialogue.line_shown.connect(play_sfx.bind("dialogue_next"))
		dialogue.event_triggered.connect(func(event_name: String) -> void:
			var id := AudioCues.get_dialogue_sfx(event_name)
			if id:
				play_sfx(id)
		)
	elif node is TitleCard:
		play_sfx("title_whoosh")
	elif node is RainOverlay:
		var overlay := node as RainOverlay
		_rain_overlays.append(overlay)
		overlay.tree_exiting.connect(func() -> void: _rain_overlays.erase(overlay))
	elif node is BaseButton:
		(node as BaseButton).pressed.connect(play_sfx.bind("ui_click"))


## 总线写在代码里（和输入映射一样便于 review），不用 default_bus_layout.tres。
## 不能用 add_bus()：Godot 4.7 Web 版把它转成 JS 的 Bus.addAt(-1)，新总线被插到 Master 前面，
## 再 set_bus_send 就和 Master 互相发送成环，Web 上完全没有声音。改 bus_count 走的是正确追加的路径。
func _ensure_buses() -> void:
	for bus_name: StringName in AudioCues.BUS_VOLUMES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.bus_count += 1
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	_apply_volumes()


func _apply_volumes() -> void:
	for index in AudioServer.bus_count:
		_apply_bus(index)


## 总线音量 = 混音平衡（BUS_VOLUMES）+ 玩家设置 + 音乐的压低；设置为 0 时直接静音
func _apply_bus(index: int) -> void:
	var bus_name := AudioServer.get_bus_name(index)
	var value: float = _volumes.get(AudioSettings.get_group(bus_name), 1.0)
	var volume_db: float = AudioCues.BUS_VOLUMES.get(bus_name, 0.0)
	volume_db += linear_to_db(maxf(value, AudioSettings.SILENT))
	if bus_name == AudioCues.BUS_MUSIC:
		volume_db += _applied_duck_db
	AudioServer.set_bus_volume_db(index, volume_db)
	AudioServer.set_bus_mute(index, AudioSettings.is_silent(value))
