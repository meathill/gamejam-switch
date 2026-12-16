class_name AudioCues
extends RefCounted
## 声音的约定与映射：事件 → 音效 id、文件路径、总线、雨量曲线。AudioDirector 只负责播放。
## 文件由 tools 的 `pnpm run audio` 生成：assets/audio/<目录>/<id>.ogg，目录决定播放方式
## （music / ambience 循环，sfx 单次），Web 版的 music 目录在导出时外置、按需下载（见 StreamedAudio）。

const AUDIO_DIR := "res://assets/audio/"
const MUSIC_DIR := AUDIO_DIR + "music/"
const SFX_DIR := AUDIO_DIR + "sfx/"
const AMBIENCE_DIR := AUDIO_DIR + "ambience/"

const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_AMBIENCE := &"Ambience"
const BUS_UI := &"UI"
## 总线 → 默认音量（dB）。素材已按类别归一化响度（music -18 / ambience -22 / sfx -16 LUFS），这里只做整体平衡
const BUS_VOLUMES: Dictionary[StringName, float] = {
	BUS_MUSIC: -3.0,
	BUS_SFX: 0.0,
	BUS_AMBIENCE: 0.0,
	BUS_UI: -2.0,
}

const TITLE_MUSIC := "title"
const CLEAR_JINGLE := "level_clear"
const RAIN_LOOP := "rain_loop"
## 雨幕完全不透明时雨声的音量（dB）
const RAIN_FULL_DB := 0.0

## 关卡对象的 level_event（"<LevelSchema 类型>:<事件>"）→ 音效。没列出的事件不出声
const OBJECT_CUES: Dictionary[String, String] = {
	"water:rising": "water_rise",
	"water:draining": "water_drain",
	"water:freezing": "ice_freeze",
	"water:thawing": "ice_thaw",
	"water:rafts_moving": "raft_move",
	"water:raft_ashore": "raft_dock",
	"floe:frozen": "ice_freeze",
	"lever:pulled": "lever_pull",
	"drainage_station:powering": "machine_start",
	"pump:powering": "machine_start",
	"waterwheel:turning": "waterwheel_turn",
	"elevator:riding": "elevator_move",
	"weir:winch_turning": "winch_turn",
	"weir:board_falling": "weir_board_fall",
	"weir:pressure_warning": "warning",
	"weir:collapsed": "flood_breach",
	"glacier:pressure_warning": "warning",
	"glacier:collapsed": "glacier_collapse",
	"gondola:departed": "gondola_move",
	"gondola:returning": "gondola_move",
	"slide:departed": "slide_move",
	"fan:started": "fan_start",
	"dark_zone:lit": "light_on",
	"planting_spot:clearing": "debris_clear",
	"planting_spot:planted": "sprout",
	"field:restored": "sprout",
	"resident:rescued": "rescue",
	"evacuee:arrived": "rescue",
	"checkpoint:reached": "checkpoint",
	"weather_spot:refused": "cast_fail",
}

## 对白里的演出事件（序章）→ 音效
const DIALOGUE_CUES: Dictionary[String, String] = {
	"ilda_appear": "ilda_appear",
	"weather_rain": "cast_rain",
	"weather_wind": "cast_wind",
	"weather_snow": "cast_snow",
	"weather_sun": "cast_sun",
	"accept_power": "cast_sun",
	"seed_drop": "sprout",
}

## 频繁触发的音效每次随机一点音高，听起来不那么机械
const PITCH_JITTER: Dictionary[String, float] = {
	"footstep": 0.08,
	"jump": 0.05,
	"land": 0.05,
	"ui_click": 0.04,
	"dialogue_next": 0.06,
}


static func get_cast_sfx(weather: Weather.Type) -> String:
	return "cast_" + Weather.get_key(weather)


static func get_object_sfx(type: String, event: String) -> String:
	return OBJECT_CUES.get("%s:%s" % [type, event], "")


static func get_dialogue_sfx(event_name: String) -> String:
	return DIALOGUE_CUES.get(event_name, "")


static func get_sfx_path(id: String) -> String:
	return SFX_DIR + id + ".ogg"


static func get_music_path(id: String) -> String:
	return MUSIC_DIR + id + ".ogg"


static func get_ambience_path(id: String) -> String:
	return AMBIENCE_DIR + id + ".ogg"


## 雨声跟随画面上的雨幕透明度：振幅与透明度成正比（0.25 的细雨约 -12dB），0 时静音
static func get_rain_volume_db(rain_alpha: float) -> float:
	if rain_alpha <= 0.0:
		return -80.0
	return RAIN_FULL_DB + linear_to_db(clampf(rain_alpha, 0.0, 1.0))


## 每首曲子对应的场景：标题/序章用 title，关卡用关卡 id
static func get_all_music_ids() -> Array[String]:
	var ids: Array[String] = [TITLE_MUSIC]
	ids.append_array(LevelCatalog.get_ids())
	return ids
