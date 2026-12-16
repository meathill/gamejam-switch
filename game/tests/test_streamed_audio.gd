extends GutTest
## Web 版外置音乐的路径约定


func test_only_music_oggs_are_streamed() -> void:
	assert_true(StreamedAudio.is_streamed("res://assets/audio/music/title.ogg"))
	assert_false(StreamedAudio.is_streamed("res://assets/audio/music/title.ogg.import"))
	assert_false(StreamedAudio.is_streamed("res://assets/audio/sfx/jump.ogg"))
	assert_false(StreamedAudio.is_streamed("res://assets/audio/ambience/rain_loop.ogg"))


func test_export_path_is_relative_to_index_html() -> void:
	assert_eq(StreamedAudio.get_export_path("res://assets/audio/music/level_01.ogg"), "audio/music/level_01.ogg")


func test_url_is_built_from_the_page_address() -> void:
	var path := "res://assets/audio/music/title.ogg"
	assert_eq(
		StreamedAudio.get_url("https://meathill.github.io/gamejam-switch/", path, "0.3.0"),
		"https://meathill.github.io/gamejam-switch/audio/music/title.ogg?v=0.3.0")
	assert_eq(
		StreamedAudio.get_url("https://html.itch.zone/html/123/index.html?x=1#top", path, ""),
		"https://html.itch.zone/html/123/audio/music/title.ogg")
	assert_eq(
		StreamedAudio.get_url("http://localhost:8060/index.html", path, "1.0 beta"),
		"http://localhost:8060/audio/music/title.ogg?v=1.0%20beta")
