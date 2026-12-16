@tool
class_name LevelSchema
extends RefCounted
## 关卡 JSON 的字段约定。LevelData 用它校验，LevelMap / LevelEvents 用它构建和联动。
##
## 每种对象：
##   required：必填字段
##   refs：引用其他对象 id 的字段 → 允许引用的类型
##   layer：默认放进哪一层（对象可以用 "layer" 字段覆盖）；parent：改为挂在这个引用字段指向的对象下面
##   events：会发出的事件，links 的 "when" + "event" 引用它
##   actions：能执行的动作 → 必填参数，links 的 "do" + "target" 引用它
##   conditions：能被 requires 检查的状态 → 允许的取值（"gear" 为数字）
##   requires：是否支持 "requires" 前置条件
##
## links：{ "when": 对象 id, "event": 事件, "do": 动作, "target": 对象 id（全局动作不填）, "delay": 秒, ...参数 }
## requires：[{ "target": 对象 id, 条件名: 取值, "hint": 覆盖自动生成的提示 }]，全部满足才算满足

## 从后往前绘制
const LAYERS: Array[String] = ["background", "terrain", "water", "props", "signs", "checkpoints", "front"]

## 不需要 target 的动作（focus 可写可选的 zoom，默认 1.0）
const GLOBAL_ACTIONS: Dictionary[String, Array] = {
	"message": ["text"],
	"warning": ["text"],
	"dialogue": ["path"],
	"complete_level": [],
	"focus": ["pos", "seconds"],
}

const WATER_STATES: Array[String] = ["deep", "shallow", "dry", "frozen", "liquid", "clean", "polluted"]

const TYPES: Dictionary[String, Dictionary] = {
	"block": { "required": ["pos", "size"], "layer": "terrain", "actions": { "reveal": [], "hide": [] } },
	# 原画图层：由 LevelData 从 art.manifest 生成，layer 字段来自清单
	"art_layer": { "required": ["chunks"], "layer": "props", "actions": { "reveal": [], "hide": [] } },
	"decor": { "required": ["pos"], "layer": "background", "actions": { "reveal": [], "hide": [] } },
	"ridge": { "required": ["points"], "layer": "background" },
	"water": {
		"required": ["pos", "size", "name"],
		"layer": "water",
		"events": ["deep", "shallow", "dry", "frozen", "raft_ashore", "rising", "draining", "freezing", "thawing", "rafts_moving"],
		"actions": { "unblock": ["weather"], "block": ["weather", "reason"], "lower": [], "set": [] },
		"conditions": { "is": WATER_STATES },
	},
	"raft": { "required": ["zone"], "refs": { "zone": ["water"] }, "parent": "zone" },
	"lever": { "required": ["pos"], "layer": "props", "events": ["pulled"], "conditions": { "is": ["pulled"] }, "requires": true },
	"drainage_station": { "required": ["pos"], "layer": "props", "events": ["powering", "started"], "conditions": { "is": ["started"] }, "requires": true },
	"pump": {
		"required": ["pos"],
		"refs": { "wheel": ["waterwheel"] },
		"layer": "props",
		"events": ["powering", "started"],
		"conditions": { "is": ["started"] },
		"requires": true,
	},
	"resident": {
		"required": ["pos", "name"],
		"layer": "props",
		"events": ["rescued"],
		"actions": { "rescue": [] },
		"conditions": { "is": ["rescued"] },
	},
	"npc": {
		"required": ["pos", "name"],
		"layer": "props",
		"actions": { "reveal": [], "hide": [], "cheer": [] },
	},
	"planting_spot": { "required": ["pos"], "layer": "props", "events": ["clearing", "cleared", "planted"] },
	"waterwheel": { "required": ["pos"], "layer": "props", "events": ["turning", "gear_1", "gear_2", "gear_3"], "conditions": { "gear": [] } },
	"field": {
		"required": ["pos", "name", "width"],
		"refs": { "wheel": ["waterwheel"] },
		"layer": "props",
		"events": ["restored", "flooded"],
		"actions": { "irrigate": [] },
		"conditions": { "is": ["restored", "dry", "waterlogged"] },
	},
	"elevator": {
		"required": ["pos", "travel"],
		"refs": { "wheel": ["waterwheel"] },
		"layer": "props",
		"events": ["powered", "riding"],
		"actions": { "wobble": [] },
		"requires": true,
	},
	"ladder": { "required": ["pos", "height"], "layer": "props", "actions": { "enable": [] }, "requires": true },
	"fan": { "required": ["pos"], "layer": "props", "events": ["started"], "conditions": { "is": ["running"] } },
	"fog": { "required": ["pos", "size"], "layer": "terrain", "actions": { "clear": [] } },
	"dark_zone": { "required": ["pos", "size"], "layer": "front", "events": ["lit"], "conditions": { "is": ["lit"] } },
	"weather_rule_area": {
		"required": ["pos", "size", "disabled", "reason"],
		"layer": "props",
		"actions": { "enable": [], "disable": [] },
	},
	"seed_cart": { "required": ["pos", "to_x"], "layer": "props", "events": ["departed", "arrived"], "requires": true },
	"gondola": { "required": ["pos", "to"], "layer": "props", "events": ["departed", "returning", "arrived"] },
	"evacuee": {
		"required": ["pos", "name"],
		"layer": "props",
		"events": ["rescued", "arrived"],
		"actions": { "rescue": [], "evacuate": [] },
		"conditions": { "is": ["rescued", "arrived"] },
		"requires": true,
	},
	"passage": {
		"required": ["pos", "path"],
		"layer": "props",
		"actions": { "enable": [], "disable": [] },
		"requires": true,
	},
	"weather_spot": {
		"required": ["pos", "size", "name", "accepts"],
		"layer": "props",
		"events": ["rain", "wind", "snow", "sun", "refused"],
		"actions": { "unblock": ["weather"], "block": ["weather", "reason"] },
		"requires": true,
	},
	"gauge": { "required": ["pos", "source"], "refs": { "source": ["weir", "glacier"] }, "layer": "props" },
	"telescope": { "required": ["pos"], "refs": { "spot": ["weather_spot"] }, "layer": "props" },
	"weir": {
		"required": ["pos", "boards", "safe_points"],
		"layer": "props",
		"events": [
			"stage_1", "stage_2", "stage_3", "pressure_warning", "collapsed", "recovered", "winch_turning", "board_falling",
		],
		"actions": { "add_pressure": [], "recover": [] },
		"conditions": { "stage": [], "is": ["collapsed", "stable"] },
	},
	"glacier": {
		"required": ["pos"],
		"layer": "props",
		"events": ["stage_1", "stage_2", "stage_3", "pressure_warning", "collapsed", "recovered"],
		"actions": { "advance": ["stage"], "add_pressure": [] },
		"conditions": { "stage": [] },
	},
	"floe": { "required": ["pos"], "layer": "props", "events": ["frozen"] },
	"slide": {
		"required": ["pos", "path"],
		"layer": "props",
		"events": ["departed", "stop_1", "stop_2", "stop_3", "arrived"],
		"actions": { "resume": [] },
		"requires": true,
	},
	"goal": { "required": ["pos"], "layer": "props" },
	"sign": { "required": ["pos", "text"], "layer": "signs" },
	"checkpoint": { "required": ["pos"], "layer": "checkpoints", "events": ["reached"] },
}

## 计入通关目标的类型
const OBJECTIVE_TYPES: Array[String] = ["resident", "field", "evacuee"]


static func get_refs(type: String) -> Dictionary:
	return TYPES[type].get("refs", {})


static func get_layer(entry: Dictionary) -> String:
	return entry.get("layer", TYPES[entry["type"]].get("layer", ""))


static func get_parent_field(type: String) -> String:
	return TYPES[type].get("parent", "")


static func get_events(type: String) -> Array:
	return TYPES[type].get("events", [])


static func get_actions(type: String) -> Dictionary:
	return TYPES[type].get("actions", {})


static func get_conditions(type: String) -> Dictionary:
	return TYPES[type].get("conditions", {})


static func supports_requires(type: String) -> bool:
	return TYPES[type].get("requires", false)
