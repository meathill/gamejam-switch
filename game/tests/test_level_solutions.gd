extends GutTest
## 每一关都要有解法（tests/solutions/<id>.json），并且按解法能通关

const Runner := preload("res://tests/level_script_runner.gd")
const LEVEL_SCENE := preload("res://scenes/levels/level.tscn")
const SOLUTION_DIR := "res://tests/solutions/"


func before_all() -> void:
	# 关卡实例化会写存档，指到测试文件避免覆盖本地真实进度
	SaveGame.path = "user://test_save.cfg"
	SaveGame.clear()


func after_all() -> void:
	SaveGame.clear()
	SaveGame.path = SaveGame.SAVE_PATH
	# 关卡会开始播背景音乐；退出时还在播的 playback 会被报成泄漏
	AudioDirector.music.stop()
	await wait_seconds(MusicDeck.FADE_OUT_SECONDS + 0.2)


func test_every_level_is_solvable() -> void:
	for level_id in LevelCatalog.get_ids():
		var path := SOLUTION_DIR + level_id + ".json"
		assert_true(FileAccess.file_exists(path), "%s 没有解法文件" % level_id)
		if FileAccess.file_exists(path):
			await _play(level_id, JSON.parse_string(FileAccess.get_file_as_string(path)))
		# <id>_*.json 是场景解法（溃泄、浮箱等支线），不要求通关
		for extra in _scenario_paths(level_id):
			await _play(level_id, JSON.parse_string(FileAccess.get_file_as_string(extra)))


func _scenario_paths(level_id: String) -> Array[String]:
	var paths: Array[String] = []
	for file: String in DirAccess.get_files_at(SOLUTION_DIR):
		if file.begins_with(level_id + "_") and file.ends_with(".json"):
			paths.append(SOLUTION_DIR + file)
	paths.sort()
	return paths


func _play(level_id: String, solution: Dictionary) -> void:
	GameState.current_level_id = level_id
	GameState.seen_intros[level_id] = true
	var level: Level = LEVEL_SCENE.instantiate()
	add_child(level)
	await wait_physics_frames(4)
	await Runner.new(self, level).run(solution["steps"])
	if solution.get("complete", true):
		assert_true(GameState.is_level_complete, "%s 按解法没能通关" % level_id)
	level.queue_free()
	await wait_physics_frames(2)
