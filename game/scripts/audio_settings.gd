class_name AudioSettings
extends RefCounted
## 音量设置：总音量 / 音乐 / 音效，各 0～1。存在 user://settings.cfg，和通关存档分开
## （打完最后一关会清掉通关存档，不能把设置一起清掉）。Web 版的 user:// 在 IndexedDB。

const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "audio"
const MASTER := &"master"
const MUSIC := &"music"
const SFX := &"sfx"
const DEFAULTS: Dictionary[StringName, float] = { MASTER: 1.0, MUSIC: 1.0, SFX: 1.0 }
const LABELS: Dictionary[StringName, String] = { MASTER: "总音量", MUSIC: "音乐", SFX: "音效" }
## 每个设置项控制哪些总线：音效包括界面音和雨声
const GROUP_BUSES: Dictionary[StringName, Array] = {
	MASTER: [&"Master"],
	MUSIC: [AudioCues.BUS_MUSIC],
	SFX: [AudioCues.BUS_SFX, AudioCues.BUS_UI, AudioCues.BUS_AMBIENCE],
}
## 低于这个值直接静音（linear_to_db(0) 是 -inf）
const SILENT := 0.001

## 测试可改成别的路径，不碰真实设置
static var path: String = SETTINGS_PATH


## 读取设置；没有文件、文件损坏或缺项时用默认值
static func load_volumes() -> Dictionary[StringName, float]:
	var volumes := DEFAULTS.duplicate()
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return volumes
	for key: StringName in DEFAULTS:
		var value: Variant = config.get_value(SECTION, key, DEFAULTS[key])
		if value is float or value is int:
			volumes[key] = clampf(float(value), 0.0, 1.0)
	return volumes


static func save_volumes(volumes: Dictionary[StringName, float]) -> void:
	var config := ConfigFile.new()
	config.load(path)
	for key: StringName in volumes:
		config.set_value(SECTION, key, volumes[key])
	config.save(path)


## 总线属于哪个设置项
static func get_group(bus_name: StringName) -> StringName:
	for group: StringName in GROUP_BUSES:
		if GROUP_BUSES[group].has(bus_name):
			return group
	return &""


static func is_silent(value: float) -> bool:
	return value < SILENT
