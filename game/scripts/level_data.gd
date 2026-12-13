@tool
class_name LevelData
extends RefCounted
## 一关的数据：元数据 + 对象列表（data/levels/<id>.json）。纯数据，不依赖节点。
## 对象字段约定见 LevelSchema，坐标都是 [x, y] 数组。

const LEVEL_DIR := "res://data/levels/"

var id: String = ""
## 标题卡：“第一关” + “被淹没的城市”
var chapter: String = ""
var title: String = ""
var intro_dialogue: String = ""
var outro_dialogue: String = ""
## 通关文案，{rescued} 会替换为救出的居民数
var complete_text: String = ""
var camera_limits: Rect2i = Rect2i()
var player_start: Vector2 = Vector2.ZERO
## 远景配置，见 Backdrop
var backdrop: Dictionary = {}
## 小猫低于这个高度时视为在地下，不显示雨幕
var underground_y: float = INF
## 平时细雨的雨幕透明度（0~1），0 是阴天不下雨；施法的一阵天气见 AmbientWeather
var ambient_rain: float = 0.0
## 原画图层：{ "manifest": "glacier", "hidden": ["name", ...] }，清单见 data/level_art/
var art: Dictionary = {}
var objects: Array[Dictionary] = []
## 对象间的联动，格式见 LevelSchema
var links: Array[Dictionary] = []
## 首次开场对白后镜头依次看过去的位置：[[x, y, 停留秒], ...]
var intro_focus: Array = []


static func get_path_for(level_id: String) -> String:
	return LEVEL_DIR + level_id + ".json"


static func load_level(level_id: String) -> LevelData:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(get_path_for(level_id)))
	assert(parsed is Dictionary, "关卡数据读取失败：" + level_id)
	return from_dict(level_id, parsed)


static func from_dict(level_id: String, data: Dictionary) -> LevelData:
	var level := LevelData.new()
	level.id = level_id
	level.chapter = data.get("chapter", "")
	level.title = data.get("title", "")
	level.intro_dialogue = data.get("intro_dialogue", "")
	level.outro_dialogue = data.get("outro_dialogue", "")
	level.complete_text = data.get("complete_text", "")
	level.camera_limits = Rect2i(to_rect(data.get("camera_limits", [0, 0, 0, 0])))
	level.player_start = to_vector(data.get("player_start", [0, 0]))
	level.backdrop = data.get("backdrop", {})
	level.underground_y = data.get("underground_y", INF)
	level.ambient_rain = data.get("ambient_rain", 0.0)
	level.art = data.get("art", {})
	level.objects.assign(data.get("objects", []))
	# 原画图层生成的对象插在 JSON objects 前面（同一图层里画在后面），id = 图层名，可被 links 引用
	var art_entries := _art_layers(level.art)
	for index in art_entries.size():
		level.objects.insert(index, art_entries[index])
	level.links.assign(data.get("links", []))
	level.intro_focus.assign(data.get("intro_focus", []))
	return level


## 读 data/level_art/<manifest>.json，把清单里的图层转成 art_layer 对象（顺序 = 从后往前）
static func _art_layers(config: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var manifest_name: String = config.get("manifest", "")
	if manifest_name.is_empty():
		return entries
	var path := "res://data/level_art/%s.json" % manifest_name
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "原画清单读取失败：" + path)
	var hidden: Array = config.get("hidden", [])
	for layer: Dictionary in parsed["layers"]:
		# 清单名保留 NN_ 排序前缀（如 18_lift_g），对象 id 和 art.hidden 用去掉前缀的名字（lift_g）
		var layer_name: String = layer["name"]
		var parts := layer_name.split("_", true, 1)
		var object_id := parts[1] if parts.size() > 1 else layer_name
		var entry := {
			"type": "art_layer",
			"id": object_id,
			"layer": layer["layer"],
			"chunks": layer["chunks"],
		}
		if layer.get("solid", false):
			entry["polygons"] = layer["polygons"]
		if hidden.has(object_id):
			entry["hidden"] = true
		entries.append(entry)
	return entries


static func to_vector(value: Array) -> Vector2:
	return Vector2(value[0], value[1])


static func to_rect(value: Array) -> Rect2:
	return Rect2(value[0], value[1], value[2], value[3])


## 支持 "#rrggbb" 和 [r, g, b(, a)]（0~1）
static func to_color(value: Variant) -> Color:
	if value is String:
		return Color.html(value)
	var array: Array = value
	return Color(array[0], array[1], array[2], array[3] if array.size() > 3 else 1.0)


## 引用字段可以是单个 id，也可以是 id 数组
static func to_ids(value: Variant) -> Array[String]:
	var ids: Array[String] = []
	if value is Array:
		ids.assign(value)
	elif value is String:
		ids.append(value)
	return ids


func find_object(object_id: String) -> Dictionary:
	for entry in objects:
		if entry.get("id", "") == object_id:
			return entry
	return {}


func count_type(type: String) -> int:
	return objects.filter(func(entry: Dictionary) -> bool: return entry.get("type", "") == type).size()


## 返回所有问题；为空表示数据有效
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var types_by_id: Dictionary[String, String] = {}
	for index in objects.size():
		var entry := objects[index]
		var type: String = entry.get("type", "")
		if not LevelSchema.TYPES.has(type):
			errors.append("%s：未知类型 \"%s\"" % [_label(entry, index), type])
			continue
		for field: String in LevelSchema.TYPES[type]["required"]:
			if not entry.has(field):
				errors.append("%s：缺少字段 %s" % [_label(entry, index), field])
		var object_id: String = entry.get("id", "")
		if object_id.is_empty():
			continue
		if types_by_id.has(object_id):
			errors.append("%s：id 重复" % _label(entry, index))
		types_by_id[object_id] = type
	for index in objects.size():
		var entry := objects[index]
		if LevelSchema.TYPES.has(entry.get("type", "")):
			_validate_object(entry, _label(entry, index), types_by_id, errors)
	for index in links.size():
		_validate_link(links[index], "links #%d" % index, types_by_id, errors)
	var has_cart_ending := links.any(func(link: Dictionary) -> bool: return link.get("do") == "complete_level")
	if count_type("goal") + (1 if has_cart_ending else 0) != 1:
		errors.append("通关方式必须恰好一种：一个终点 goal，或一条 do = complete_level 的联动")
	var objective_count := 0
	for type in LevelSchema.OBJECTIVE_TYPES:
		objective_count += count_type(type)
	# 剧情通关关（如 level_04）没有救援类目标：只要通关方式是 complete_level 联动就允许
	if objective_count == 0 and not has_cart_ending:
		errors.append("没有任何通关目标（%s）" % ", ".join(LevelSchema.OBJECTIVE_TYPES))
	if ambient_rain < 0.0 or ambient_rain > 1.0:
		errors.append("ambient_rain 必须在 0~1")
	if not Rect2(camera_limits).has_point(player_start):
		errors.append("player_start 超出镜头范围")
	return errors


func _validate_object(entry: Dictionary, label: String, types_by_id: Dictionary[String, String], errors: PackedStringArray) -> void:
	var type: String = entry["type"]
	var refs := LevelSchema.get_refs(type)
	for field: String in refs:
		for ref_id in to_ids(entry.get(field)):
			if not types_by_id.has(ref_id):
				errors.append("%s：%s 引用的 \"%s\" 不存在" % [label, field, ref_id])
			elif not (refs[field] as Array).has(types_by_id[ref_id]):
				errors.append("%s：%s 只能引用 %s，\"%s\" 是 %s" % [label, field, refs[field], ref_id, types_by_id[ref_id]])
	if entry.has("requires"):
		if not LevelSchema.supports_requires(type):
			errors.append("%s：%s 不支持 requires" % [label, type])
		for condition: Dictionary in entry["requires"]:
			_validate_condition(condition, label, types_by_id, errors)
	if entry.has("pos") and not _is_in_camera(entry):
		errors.append("%s：超出镜头范围" % label)
	match type:
		"water":
			_validate_water(entry, label, errors)
		"raft":
			_validate_raft(entry, label, errors)
		"field":
			if not FarmRules.FieldState.has((entry.get("state", "dry") as String).to_upper()):
				errors.append("%s：未知的田地状态 %s" % [label, entry["state"]])
			if not entry.get("pump_only", false) and not entry.has("wheel"):
				errors.append("%s：不是 pump_only 的田必须连接水车 wheel" % label)
			_validate_gear(entry, label, errors)
		"elevator", "pump":
			_validate_gear(entry, label, errors)
		"weather_rule_area":
			for key: String in entry["disabled"]:
				if not Weather.Type.has(key.to_upper()):
					errors.append("%s：disabled 里的 \"%s\" 不是天气" % [label, key])
		"passage":
			if (entry.get("path", []) as Array).size() < 2:
				errors.append("%s：path 至少要 2 个点" % label)
		"slide":
			_validate_slide(entry, label, errors)
		"weather_spot":
			for key: String in entry.get("accepts", []):
				if not Weather.Type.has(key.to_upper()):
					errors.append("%s：accepts 里的 \"%s\" 不是天气" % [label, key])
		"telescope":
			_validate_telescope(entry, label, errors)
		"weir":
			_validate_weir(entry, label, types_by_id, errors)


func _validate_water(entry: Dictionary, label: String, errors: PackedStringArray) -> void:
	var level: int = entry.get("level", 2)
	if level < 0 or level > WaterRules.MAX_LEVEL:
		errors.append("%s：水位必须在 0~%d" % [label, WaterRules.MAX_LEVEL])
	for key: String in entry.get("blocked_weathers", {}):
		if not Weather.Type.has(key.to_upper()):
			errors.append("%s：blocked_weathers 里的 \"%s\" 不是天气" % [label, key])
	var width: float = to_vector(entry["size"]).x
	var previous := -INF
	for dock: float in entry.get("docks", []):
		if dock < 0.0 or dock > width:
			errors.append("%s：停靠点 %s 超出水域宽度" % [label, dock])
		if dock <= previous:
			errors.append("%s：停靠点必须从左到右递增" % label)
		previous = dock


func _validate_raft(entry: Dictionary, label: String, errors: PackedStringArray) -> void:
	var zone := find_object(entry.get("zone", ""))
	if zone.is_empty():
		return
	var dock: int = entry.get("dock", 0)
	if dock < 0 or dock >= (zone.get("docks", []) as Array).size():
		errors.append("%s：停靠点序号 %d 不存在" % [label, dock])
	var same_dock := objects.filter(func(other: Dictionary) -> bool:
		return other.get("type") == "raft" and other.get("zone") == entry["zone"] and other.get("dock", 0) == dock
	)
	if same_dock.size() > 1:
		errors.append("%s：和其他浮箱停在同一个停靠点" % label)


func _validate_slide(entry: Dictionary, label: String, errors: PackedStringArray) -> void:
	var path := entry.get("path", []) as Array
	if path.size() < 2:
		errors.append("%s：path 至少要 2 个点" % label)
	for stop: Variant in entry.get("stops", []):
		if int(stop) <= 0 or int(stop) >= path.size():
			errors.append("%s：stops 里的 %s 不是 path 的下标" % [label, stop])
	if (entry.get("stops", []) as Array).size() > 3:
		errors.append("%s：stops 最多 3 个（事件 stop_1~3）" % label)


## telescope：spot 和 view 二选一；引用的 weather_spot 必须带 view
func _validate_telescope(entry: Dictionary, label: String, errors: PackedStringArray) -> void:
	if entry.has("spot") == entry.has("view"):
		errors.append("%s：spot 和 view 必须二选一" % label)
	elif entry.has("spot"):
		var spot := find_object(entry["spot"])
		if not spot.is_empty() and not spot.has("view"):
			errors.append("%s：引用的 weather_spot 没有 view" % label)


func _validate_weir(entry: Dictionary, label: String, types_by_id: Dictionary[String, String], errors: PackedStringArray) -> void:
	if (entry.get("boards", []) as Array).size() != WeirRules.BOARD_COUNT:
		errors.append("%s：boards 必须恰好 %d 个点" % [label, WeirRules.BOARD_COUNT])
	var safe_points: Array = entry.get("safe_points", [])
	if safe_points.size() != WeirRules.BOARD_COUNT:
		errors.append("%s：safe_points 必须恰好 %d 项" % [label, WeirRules.BOARD_COUNT])
	for point: Variant in safe_points:
		if not point is Dictionary or not (point as Dictionary).has("from_x"):
			errors.append("%s：safe_points 每项要有 from_x" % label)
			continue
		var route: String = point.get("route", "")
		if not types_by_id.has(route):
			errors.append("%s：safe_points 的 route \"%s\" 不存在" % [label, route])
		elif types_by_id[route] != "passage":
			errors.append("%s：safe_points 的 route \"%s\" 必须是 passage" % [label, route])
	if entry.has("pressure"):
		var pressure := int(entry["pressure"])
		if pressure < 0 or pressure > WeirRules.MAX_PRESSURE:
			errors.append("%s：pressure 必须在 0~%d" % [label, WeirRules.MAX_PRESSURE])


func _validate_link(link: Dictionary, label: String, types_by_id: Dictionary[String, String], errors: PackedStringArray) -> void:
	var source: String = link.get("when", "")
	if not types_by_id.has(source):
		errors.append("%s：when 引用的 \"%s\" 不存在" % [label, source])
	elif not LevelSchema.get_events(types_by_id[source]).has(link.get("event", "")):
		errors.append("%s：%s 没有事件 \"%s\"，可用：%s" % [
			label, types_by_id[source], link.get("event", ""), LevelSchema.get_events(types_by_id[source])])
	var action: String = link.get("do", "")
	var params: Array = []
	if link.has("target"):
		var target: String = link["target"]
		if not types_by_id.has(target):
			errors.append("%s：target 引用的 \"%s\" 不存在" % [label, target])
			return
		var actions := LevelSchema.get_actions(types_by_id[target])
		if not actions.has(action):
			errors.append("%s：%s 没有动作 \"%s\"，可用：%s" % [label, types_by_id[target], action, actions.keys()])
			return
		params = actions[action]
	elif LevelSchema.GLOBAL_ACTIONS.has(action):
		params = LevelSchema.GLOBAL_ACTIONS[action]
	else:
		errors.append("%s：没有 target 时只能用全局动作 %s" % [label, LevelSchema.GLOBAL_ACTIONS.keys()])
		return
	for param: String in params:
		if not link.has(param):
			errors.append("%s：动作 %s 缺少参数 %s" % [label, action, param])
	if link.has("weather") and not Weather.Type.has((link["weather"] as String).to_upper()):
		errors.append("%s：\"%s\" 不是天气" % [label, link["weather"]])


func _validate_condition(condition: Dictionary, label: String, types_by_id: Dictionary[String, String], errors: PackedStringArray) -> void:
	var target: String = condition.get("target", "")
	if not types_by_id.has(target):
		errors.append("%s：requires 引用的 \"%s\" 不存在" % [label, target])
		return
	var conditions := LevelSchema.get_conditions(types_by_id[target])
	var keys := condition.keys().filter(func(key: String) -> bool: return key != "target" and key != "hint")
	if keys.size() != 1 or not conditions.has(keys[0]):
		errors.append("%s：requires 里 %s 能检查的是 %s" % [label, types_by_id[target], conditions.keys()])
		return
	var allowed: Array = conditions[keys[0]]
	var value: Variant = condition[keys[0]]
	if keys[0] == "gear":
		if int(value) < 1 or int(value) > FarmRules.GEAR_COUNT:
			errors.append("%s：档位必须在 1~%d" % [label, FarmRules.GEAR_COUNT])
	elif keys[0] == "stage":
		var is_weir := types_by_id[target] == "weir"
		var max_stage := WeirRules.BOARD_COUNT if is_weir else GlacierRules.MAX_STAGE
		if int(value) < 1 or int(value) > max_stage:
			errors.append("%s：%s必须在 1~%d" % [label, "堰板段数" if is_weir else "节点段数", max_stage])
	elif not allowed.has(value):
		errors.append("%s：requires 里 %s 只能是 %s" % [label, keys[0], allowed])


func _validate_gear(entry: Dictionary, label: String, errors: PackedStringArray) -> void:
	var gear: int = entry.get("gear", 1)
	if gear < 1 or gear > FarmRules.GEAR_COUNT:
		errors.append("%s：档位必须在 1~%d" % [label, FarmRules.GEAR_COUNT])


## 有 size 的对象只要和镜头范围相交即可（左右边界墙在镜头外）
func _is_in_camera(entry: Dictionary) -> bool:
	var camera := Rect2(camera_limits)
	var position := to_vector(entry["pos"])
	if entry.has("size"):
		return camera.intersects(Rect2(position, to_vector(entry["size"])), true)
	return camera.grow(1.0).has_point(position)


func _label(entry: Dictionary, index: int) -> String:
	return "#%d %s%s" % [index, entry.get("type", "?"), " \"%s\"" % entry["id"] if entry.has("id") else ""]
