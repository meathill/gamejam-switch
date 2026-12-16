@tool
class_name StreamedAudio
extends RefCounted
## Web 版按需下载的音乐：导出时 addons/build_flags 把 music 目录从 index.pck 里拿掉，
## 原样写到导出目录的 audio/music/<id>.ogg；运行时进场景才用 HTTPRequest 下载。
## 桌面版和编辑器里照常打包 / 直接 load()。

const SOURCE_DIR := "res://assets/audio/music/"
## 相对导出目录（index.html 所在目录）
const EXPORT_DIR := "audio/music/"


## 这个资源在 Web 导出时是否外置
static func is_streamed(path: String) -> bool:
	return path.begins_with(SOURCE_DIR) and path.get_extension() == "ogg"


## res://assets/audio/music/title.ogg → audio/music/title.ogg
static func get_export_path(path: String) -> String:
	return EXPORT_DIR + path.trim_prefix(SOURCE_DIR)


## 以页面地址为基准拼出下载地址；version 防止发版后浏览器还用旧缓存
static func get_url(page_href: String, path: String, version: String) -> String:
	var base := page_href.get_slice("#", 0).get_slice("?", 0)
	base = base.substr(0, base.rfind("/") + 1)
	var url := base + get_export_path(path)
	return url + "?v=" + version.uri_encode() if version else url
