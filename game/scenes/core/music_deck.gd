class_name MusicDeck
extends Node
## 背景音乐：两个播放器交叉淡化切歌；同一首再次 play 不重启（重开关卡音乐不断）。
## 曲目来源：包里有就 load()；Web 版的 music 目录不在包里（见 StreamedAudio），用 HTTPRequest 下载后
## load_from_buffer。缓存只保留当前曲目和预取的下一首。

const FADE_IN_SECONDS := 1.5
const FADE_OUT_SECONDS := 1.2

var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _current_id: String = ""
var _prefetch_id: String = ""
var _cache: Dictionary[String, AudioStream] = {}
var _downloads: Dictionary[String, HTTPRequest] = {}
var _tweens: Array[Tween] = [null, null]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index in 2:
		var player := AudioStreamPlayer.new()
		player.bus = AudioCues.BUS_MUSIC
		player.volume_linear = 0.0
		add_child(player)
		_players.append(player)


func get_current_id() -> String:
	return _current_id


func get_active_player() -> AudioStreamPlayer:
	return _players[_active]


func is_cached(id: String) -> bool:
	return _cache.has(id)


func play(id: String) -> void:
	if id == _current_id:
		return
	_current_id = id
	_trim_cache()
	var stream := _request(id)
	if stream:
		_start(stream)


## 提前把下一首准备好（Web 上就是提前下载），进场景时直接播
func prefetch(id: String) -> void:
	if id.is_empty():
		return
	_prefetch_id = id
	_trim_cache()
	_request(id)


func stop() -> void:
	_current_id = ""
	_fade(_active, 0.0, FADE_OUT_SECONDS, true)


## 已缓存或包里有时立即返回；需要下载时返回 null，下载完成后如果还是当前曲目再开始播放
func _request(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var path := AudioCues.get_music_path(id)
	if ResourceLoader.exists(path):
		return _store(id, load(path) as AudioStream)
	if OS.has_feature("web"):
		_download(id, path)
	else:
		push_warning("MusicDeck: 找不到音乐 %s" % path)
	return null


func _store(id: String, stream: AudioStream) -> AudioStream:
	var ogg := stream as AudioStreamOggVorbis
	if ogg:
		ogg.loop = true
	_cache[id] = stream
	return stream


func _download(id: String, path: String) -> void:
	if _downloads.has(id):
		return
	var href := str(JavaScriptBridge.eval("location.href", true))
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	var request := HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_on_downloaded.bind(id, request))
	_downloads[id] = request
	var error := request.request(StreamedAudio.get_url(href, path, version))
	if error != OK:
		_finish_download(id, request)
		push_warning("MusicDeck: 无法下载 %s（%s）" % [id, error_string(error)])


func _on_downloaded(
	result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, id: String, request: HTTPRequest
) -> void:
	_finish_download(id, request)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("MusicDeck: 下载 %s 失败（result %d，HTTP %d）" % [id, result, code])
		return
	if id != _current_id and id != _prefetch_id:
		return
	var stream := _store(id, AudioStreamOggVorbis.load_from_buffer(body))
	if id == _current_id:
		_start(stream)


func _finish_download(id: String, request: HTTPRequest) -> void:
	_downloads.erase(id)
	request.queue_free()


func _start(stream: AudioStream) -> void:
	var outgoing := _active
	_active = 1 - _active
	var player := _players[_active]
	player.stream = stream
	player.volume_linear = 0.0
	player.play()
	_fade(_active, 1.0, FADE_IN_SECONDS, false)
	_fade(outgoing, 0.0, FADE_OUT_SECONDS, true)


func _fade(index: int, target: float, seconds: float, is_stopping: bool) -> void:
	if _tweens[index]:
		_tweens[index].kill()
	var player := _players[index]
	var tween := create_tween()
	tween.tween_property(player, "volume_linear", target, seconds)
	if is_stopping:
		tween.tween_callback(player.stop)
	_tweens[index] = tween


func _trim_cache() -> void:
	for id: String in _cache.keys():
		if id != _current_id and id != _prefetch_id:
			_cache.erase(id)
