extends GutTest
## 声音映射表要和关卡 schema、对白数据、实际文件对得上，拼错就在这里报出来

const PROLOGUE := "res://data/dialogue/prologue.json"


func test_every_weather_has_a_cast_sound() -> void:
	for weather: Weather.Type in Weather.Type.values():
		var path := AudioCues.get_sfx_path(AudioCues.get_cast_sfx(weather))
		assert_true(ResourceLoader.exists(path), path)


func test_object_cues_match_level_schema_and_files() -> void:
	for key: String in AudioCues.OBJECT_CUES:
		var type := key.get_slice(":", 0)
		var event := key.get_slice(":", 1)
		assert_true(LevelSchema.TYPES.has(type), "未知类型 %s" % key)
		if LevelSchema.TYPES.has(type):
			assert_has(LevelSchema.get_events(type), event, "%s 不是 %s 的事件" % [event, type])
		assert_true(ResourceLoader.exists(AudioCues.get_sfx_path(AudioCues.OBJECT_CUES[key])), key)


func test_dialogue_cues_match_prologue_events_and_files() -> void:
	var events: Array[String] = []
	for line in DialogueBox.load_lines(PROLOGUE):
		if line.get("type") == "event":
			events.append(line["name"])
	for event_name: String in AudioCues.DIALOGUE_CUES:
		assert_has(events, event_name)
		assert_true(ResourceLoader.exists(AudioCues.get_sfx_path(AudioCues.DIALOGUE_CUES[event_name])), event_name)


func test_fixed_cues_exist() -> void:
	var ids: Array[String] = [AudioCues.CLEAR_JINGLE, "weather_switch", "cast_fail", "jump", "land", "footstep", "splash"]
	ids.append_array(["ui_click", "dialogue_next", "title_whoosh"])
	ids.append_array(AudioCues.PITCH_JITTER.keys())
	for id in ids:
		assert_true(ResourceLoader.exists(AudioCues.get_sfx_path(id)), id)
	assert_true(ResourceLoader.exists(AudioCues.get_ambience_path(AudioCues.RAIN_LOOP)))


func test_every_scene_has_music() -> void:
	var ids := AudioCues.get_all_music_ids()
	assert_has(ids, "title")
	assert_has(ids, LevelCatalog.first())
	for id in ids:
		assert_true(ResourceLoader.exists(AudioCues.get_music_path(id)), id)


func test_rain_volume_follows_alpha() -> void:
	assert_eq(AudioCues.get_rain_volume_db(0.0), -80.0)
	assert_almost_eq(AudioCues.get_rain_volume_db(1.0), AudioCues.RAIN_FULL_DB, 0.001)
	assert_almost_eq(AudioCues.get_rain_volume_db(0.25), -12.04, 0.01)
	var previous := -INF
	for step in range(1, 11):
		var volume := AudioCues.get_rain_volume_db(step / 10.0)
		assert_gt(volume, previous)
		previous = volume
