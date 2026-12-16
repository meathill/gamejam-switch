extends GutTest
## 音量设置：存取、换算到总线、设置面板

const TEST_PATH := "user://test_settings.cfg"

var _saved_volumes: Dictionary[StringName, float] = {}


func before_each() -> void:
	AudioSettings.path = TEST_PATH
	DirAccess.remove_absolute(TEST_PATH)
	for group: StringName in AudioSettings.DEFAULTS:
		_saved_volumes[group] = AudioDirector.get_volume(group)


func after_each() -> void:
	for group: StringName in _saved_volumes:
		AudioDirector.set_volume(group, _saved_volumes[group])
	DirAccess.remove_absolute(TEST_PATH)
	AudioSettings.path = AudioSettings.SETTINGS_PATH


func test_defaults_without_file() -> void:
	assert_eq(AudioSettings.load_volumes(), AudioSettings.DEFAULTS)


func test_round_trip_and_clamp() -> void:
	AudioSettings.save_volumes({ AudioSettings.MASTER: 0.5, AudioSettings.MUSIC: 0.0, AudioSettings.SFX: 0.8 })
	var volumes := AudioSettings.load_volumes()
	assert_almost_eq(volumes[AudioSettings.MASTER], 0.5, 0.001)
	assert_eq(volumes[AudioSettings.MUSIC], 0.0)
	var config := ConfigFile.new()
	config.load(TEST_PATH)
	config.set_value(AudioSettings.SECTION, AudioSettings.SFX, 3.0)
	config.set_value(AudioSettings.SECTION, AudioSettings.MASTER, "loud")
	config.save(TEST_PATH)
	volumes = AudioSettings.load_volumes()
	assert_eq(volumes[AudioSettings.SFX], 1.0, "超出范围的值被限制")
	assert_eq(volumes[AudioSettings.MASTER], 1.0, "坏值回到默认")


func test_every_bus_belongs_to_a_setting() -> void:
	assert_eq(AudioSettings.get_group(&"Master"), AudioSettings.MASTER)
	for bus_name: StringName in AudioCues.BUS_VOLUMES:
		assert_ne(AudioSettings.get_group(bus_name), &"", bus_name)


func test_volume_maps_to_bus_and_mutes_at_zero() -> void:
	var bus := AudioServer.get_bus_index(AudioCues.BUS_SFX)
	AudioDirector.set_volume(AudioSettings.SFX, 0.5)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), AudioCues.BUS_VOLUMES[AudioCues.BUS_SFX] - 6.02, 0.01)
	assert_false(AudioServer.is_bus_mute(bus))
	AudioDirector.set_volume(AudioSettings.SFX, 0.0)
	assert_true(AudioServer.is_bus_mute(bus))
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioCues.BUS_UI)), "界面音跟着音效")
	AudioDirector.set_volume(AudioSettings.MASTER, 0.25)
	assert_almost_eq(AudioServer.get_bus_volume_db(0), -12.04, 0.01)


func test_settings_menu_applies_and_saves() -> void:
	var menu := SettingsMenu.new()
	add_child(menu)
	var sliders := menu.find_children("*", "HSlider", true, false)
	assert_eq(sliders.size(), AudioSettings.DEFAULTS.size())
	(sliders[1] as HSlider).value = 0.4
	assert_almost_eq(AudioDirector.get_volume(AudioSettings.MUSIC), 0.4, 0.001)
	watch_signals(menu)
	menu.call("_close")
	assert_signal_emitted(menu, "closed")
	assert_almost_eq(AudioSettings.load_volumes()[AudioSettings.MUSIC], 0.4, 0.001)
	await wait_physics_frames(1)


## 回归：Godot 4.7 Web 版的 add_bus() 会把新总线插到 JS 那边的 Master 前面，再设 send 就成环，
## 整个游戏没有声音（headless 测不到 JS 层，只能禁止这种写法）
func test_project_never_calls_add_bus() -> void:
	for path in _find_scripts("res://"):
		assert_false(FileAccess.get_file_as_string(path).contains("AudioServer.add_bus("), path)


func _find_scripts(dir: String) -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_directories_at(dir):
		if name != "addons" and not name.begins_with("."):
			found.append_array(_find_scripts(dir.path_join(name)))
	for name in DirAccess.get_files_at(dir):
		if name.get_extension() == "gd" and name != "test_audio_settings.gd":
			found.append(dir.path_join(name))
	return found
