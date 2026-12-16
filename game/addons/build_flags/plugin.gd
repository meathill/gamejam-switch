@tool
extends EditorPlugin
## 导出插件装载器：
## - 按环境变量给导出包注入 custom feature。运行时读不到环境变量（尤其 Web），所以开关在导出这一刻定死。
## - Web 导出时把背景音乐移出 index.pck，放到 index.html 旁边按需下载（见 StreamedAudio）。

var _export_plugins: Array[EditorExportPlugin] = [LevelSelectExportPlugin.new(), StreamedAudioExportPlugin.new()]


func _enter_tree() -> void:
	for plugin in _export_plugins:
		add_export_plugin(plugin)


func _exit_tree() -> void:
	for plugin in _export_plugins:
		remove_export_plugin(plugin)


class LevelSelectExportPlugin extends EditorExportPlugin:
	## WEATHER_SHIFT_LEVEL_SELECT 显式设成 "0"/"false" 时不带 level_select feature，否则默认带上
	func _get_name() -> String:
		return "BuildFlagsExportPlugin"


	func _get_export_features(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		var flag := OS.get_environment("WEATHER_SHIFT_LEVEL_SELECT").to_lower()
		if flag == "0" or flag == "false":
			return PackedStringArray()
		return PackedStringArray(["level_select"])


class StreamedAudioExportPlugin extends EditorExportPlugin:
	## 只在 Web 导出时生效；桌面包照常把音乐打进 pck
	var _export_dir: String = ""
	var _is_web: bool = false


	func _get_name() -> String:
		return "StreamedAudioExportPlugin"


	func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		_is_web = features.has("web")
		var absolute := ProjectSettings.globalize_path("res://").path_join(path) if path.is_relative_path() else path
		_export_dir = absolute.simplify_path().get_base_dir()


	func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
		if not _is_web or not StreamedAudio.is_streamed(path):
			return
		skip()
		var target := _export_dir.path_join(StreamedAudio.get_export_path(path))
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var file := FileAccess.open(target, FileAccess.WRITE)
		if not file:
			push_error("StreamedAudio: 无法写入 %s（%s）" % [target, error_string(FileAccess.get_open_error())])
			return
		file.store_buffer(FileAccess.get_file_as_bytes(path))
