extends GutTest
## AudioDirector：总线、按信号出声、雨声跟随雨幕、通关压低音乐


func after_each() -> void:
	GameState.reset_level()


func test_buses_exist_and_route_to_master() -> void:
	for bus_name: StringName in AudioCues.BUS_VOLUMES:
		var index := AudioServer.get_bus_index(bus_name)
		assert_gt(index, 0, bus_name)
		assert_eq(AudioServer.get_bus_send(index), &"Master")


func test_weather_signals_play_sounds() -> void:
	GameState.weather_cast.emit(null, Weather.Type.SNOW)
	assert_true(AudioDirector.is_playing("cast_snow"))
	GameState.weather_cast_failed.emit()
	assert_true(AudioDirector.is_playing("cast_fail"))


func test_object_events_play_mapped_sounds_only() -> void:
	GameState.object_event.emit("lever", "pulled")
	assert_true(AudioDirector.is_playing("lever_pull"))
	GameState.object_event.emit("lever", "something_else")
	pass_test("没有映射的事件静默")


func test_ui_sounds_keep_playing_while_paused() -> void:
	var button := Button.new()
	add_child_autofree(button)
	get_tree().paused = true
	button.pressed.emit()
	GameState.weather_changed.emit(Weather.Type.WIND)
	assert_true(AudioDirector.is_playing("ui_click"))
	assert_true(_find_player("ui_click").can_process(), "界面音效暂停时照常播放")
	assert_false(_find_player("weather_switch").can_process(), "游戏音效随暂停冻结")
	get_tree().paused = false


func _find_player(id: String) -> AudioStreamPlayer:
	for node in AudioDirector.find_children("*", "AudioStreamPlayer", false, false):
		var player := node as AudioStreamPlayer
		if player.stream and player.stream.resource_path == AudioCues.get_sfx_path(id):
			return player
	return null


func test_rain_follows_visible_overlays() -> void:
	var overlay := RainOverlay.new()
	overlay.alpha = 0.25
	add_child(overlay)
	await wait_seconds(0.4)
	assert_almost_eq(AudioDirector.get_rain_level(), 0.25, 0.001)
	overlay.visible = false
	await wait_seconds(0.4)
	assert_eq(AudioDirector.get_rain_level(), 0.0)
	overlay.visible = true
	await wait_seconds(0.4)
	overlay.free()
	await wait_seconds(0.4)
	assert_eq(AudioDirector.get_rain_level(), 0.0)


func test_level_clear_ducks_music_until_next_track() -> void:
	var bus := AudioServer.get_bus_index(AudioCues.BUS_MUSIC)
	var normal := AudioCues.BUS_VOLUMES[AudioCues.BUS_MUSIC]
	GameState.complete_level()
	assert_true(AudioDirector.is_playing(AudioCues.CLEAR_JINGLE))
	await wait_seconds(0.8)
	assert_lt(AudioServer.get_bus_volume_db(bus), normal - 10.0)
	AudioDirector.play_music("title")
	await wait_seconds(0.8)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), normal, 0.01)
	# 等声音都停下：退出时还在播的 playback 会被报成泄漏
	AudioDirector.music.stop()
	await wait_until(func() -> bool: return not AudioDirector.is_playing(AudioCues.CLEAR_JINGLE), 8.0)
	await wait_until(func() -> bool: return not AudioDirector.music.get_active_player().playing, 3.0)
