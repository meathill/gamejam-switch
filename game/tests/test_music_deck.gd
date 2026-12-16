extends GutTest
## MusicDeck：交叉淡化切歌、同一首不重启、只缓存当前和下一首

var _deck: MusicDeck


func before_each() -> void:
	_deck = MusicDeck.new()
	add_child_autofree(_deck)


func test_play_starts_a_looping_track() -> void:
	_deck.play("title")
	var player := _deck.get_active_player()
	assert_eq(_deck.get_current_id(), "title")
	assert_true(player.playing)
	assert_eq(player.bus, AudioCues.BUS_MUSIC)
	assert_true((player.stream as AudioStreamOggVorbis).loop)


func test_same_track_does_not_restart() -> void:
	_deck.play("level_01")
	var player := _deck.get_active_player()
	await wait_seconds(0.3)
	_deck.play("level_01")
	assert_eq(_deck.get_active_player(), player)
	assert_gt(player.get_playback_position(), 0.1)


func test_switching_crossfades_and_stops_the_old_track() -> void:
	_deck.play("title")
	var old_player := _deck.get_active_player()
	_deck.play("level_01")
	var new_player := _deck.get_active_player()
	assert_ne(new_player, old_player)
	await wait_seconds(MusicDeck.FADE_IN_SECONDS + 0.2)
	assert_almost_eq(new_player.volume_linear, 1.0, 0.001)
	assert_false(old_player.playing)


func test_cache_keeps_current_and_prefetched_only() -> void:
	_deck.play("title")
	_deck.prefetch("level_01")
	assert_true(_deck.is_cached("title"))
	assert_true(_deck.is_cached("level_01"))
	_deck.play("level_01")
	_deck.prefetch("level_02")
	assert_false(_deck.is_cached("title"))
	assert_true(_deck.is_cached("level_01"))
	assert_true(_deck.is_cached("level_02"))


func test_prefetch_ignores_empty_id_after_last_level() -> void:
	_deck.prefetch("")
	assert_false(_deck.is_cached(""))
