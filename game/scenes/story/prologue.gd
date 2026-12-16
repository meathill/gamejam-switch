extends Node2D
## 序章文游：屋顶上的小猫遇见伊尔妲。对白数据在 data/dialogue/prologue.json。

const DIALOGUE_PATH := "res://data/dialogue/prologue.json"
const CAT_PORTRAIT := preload("res://assets/portraits/cat.png")
const CAT_POSITION := Vector2(480, 520)
const ILDA_PORTRAIT := preload("res://assets/portraits/ilda.png")
const ILDA_POSITION := Vector2(1180, 400)
const ILDA_HEIGHT := 560.0
const ILDA_GLOW := Color(0.75, 1.0, 0.8, 0.05)
## 立绘里伊尔妲伸向小猫那只手（相对立绘中心），种子从这里落下
const ILDA_HAND_OFFSET := Vector2(-100, 45)
const ILDA_FLOAT := 8.0
const SPROUT_MARK := preload("res://assets/ui/sprout_mark.png")
const SEED := preload("res://assets/ui/seed.png")
const MARK_HEIGHT := 46.0
const MARK_OFFSET := Vector2(0, -72)
const SEED_HEIGHT := 56.0

var _backdrop: StoryBackdrop
var _ilda: Node2D
var _weather: AmbientWeather
var _cat: Sprite2D
var _mark: Node2D
var _tint: ColorRect


func _ready() -> void:
	_backdrop = StoryBackdrop.new()
	add_child(_backdrop)
	_cat = Sprite2D.new()
	_cat.texture = CAT_PORTRAIT
	_cat.scale = Vector2.ONE * StoryBackdrop.CAT_HEIGHT / CAT_PORTRAIT.get_height()
	_cat.position = CAT_POSITION
	add_child(_cat)
	_ilda = _make_glowing_sprite(ILDA_PORTRAIT, ILDA_HEIGHT, ILDA_GLOW, ILDA_HEIGHT * 0.45)
	_ilda.position = ILDA_POSITION
	_ilda.modulate.a = 0.0
	add_child(_ilda)
	var tint_layer := CanvasLayer.new()
	tint_layer.layer = 4
	add_child(tint_layer)
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = Color(1, 1, 1, 0)
	tint_layer.add_child(_tint)
	# 序章是雨夜：平时就是大雨，伊尔妲演示雪/日照时停一阵
	_weather = AmbientWeather.new(1.0)
	add_child(_weather)
	AudioDirector.play_music(AudioCues.TITLE_MUSIC)
	AudioDirector.prefetch_music(LevelCatalog.first())

	var dialogue := DialogueBox.new()
	add_child(dialogue)
	dialogue.event_triggered.connect(_on_event)
	await get_tree().create_timer(0.6).timeout
	await dialogue.play(DialogueBox.load_lines(DIALOGUE_PATH))
	var level_id := LevelCatalog.first()
	var card := TitleCard.new(LevelData.load_level(level_id))
	add_child(card)
	await card.play(false)
	SceneRouter.go_to_level(level_id)


func _on_event(event_name: String) -> void:
	match event_name:
		"flashlight":
			_backdrop.is_flashlight_on = true
		"ilda_appear":
			_flash(Color(1, 1, 1, 0.8), 0.9)
			create_tween().tween_property(_ilda, "modulate:a", 1.0, 1.2)
			_float_ilda()
		"weather_rain":
			_demo_weather(Weather.Type.RAIN)
		"weather_wind":
			_demo_weather(Weather.Type.WIND)
		"weather_snow":
			_demo_weather(Weather.Type.SNOW)
		"weather_sun":
			_demo_weather(Weather.Type.SUN)
		"accept_power":
			_glow_ilda()
			_flash(Color(1.0, 0.85, 0.4, 0.6), 1.0)
			_show_mark()
		"seed_drop":
			_drop_seed()


func _demo_weather(weather: Weather.Type) -> void:
	_flash(Color(Weather.get_color(weather), 0.28), 1.2)
	var area := Rect2(200, StoryBackdrop.WATER_TOP, 1500, 1)
	if AmbientWeatherRules.is_lasting(weather):
		WeatherEffect.spawn(self, weather, area, 1, 2.0, AmbientWeatherRules.BURST_SECONDS, AmbientWeatherRules.FALL_HEIGHT)
	else:
		WeatherEffect.spawn(self, weather, area, 1, 2.0)
	_weather.play_burst(weather)


## 立绘出现后缓缓上下浮动
func _float_ilda() -> void:
	var sprite := _ilda.get_child(0) as Sprite2D
	var tween := sprite.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(sprite, "position:y", -ILDA_FLOAT, 1.6)
	tween.tween_property(sprite, "position:y", ILDA_FLOAT, 1.6)


## 接受力量：伊尔妲金光一闪
func _glow_ilda() -> void:
	_ilda.modulate.a = 1.0
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_ilda, "modulate", Color(1.5, 1.3, 0.8), 0.4)
	tween.tween_property(_ilda, "modulate", Color.WHITE, 1.2)


func _flash(color: Color, seconds: float) -> void:
	_tint.color = color
	create_tween().tween_property(_tint, "color:a", 0.0, seconds)


func _show_mark() -> void:
	_mark = _make_glowing_sprite(SPROUT_MARK, MARK_HEIGHT, Color(1.0, 0.82, 0.35, 0.3))
	_mark.position = CAT_POSITION + MARK_OFFSET
	add_child(_mark)
	_mark.modulate.a = 0.0
	create_tween().tween_property(_mark, "modulate:a", 1.0, 1.0)


func _drop_seed() -> void:
	var seed_node := _make_glowing_sprite(SEED, SEED_HEIGHT, Color(0.75, 1.0, 0.6, 0.3))
	seed_node.position = ILDA_POSITION + ILDA_HAND_OFFSET
	add_child(seed_node)
	var landing := Vector2(CAT_POSITION.x + 150, StoryBackdrop.ROOF_RECT.position.y - 30)
	create_tween().tween_property(seed_node, "position", landing, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 带一圈柔光的贴图节点，按高度缩放；glow_radius 默认是高度的 0.75
func _make_glowing_sprite(texture: Texture2D, height: float, glow: Color, glow_radius: float = -1.0) -> Node2D:
	var node := Node2D.new()
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = Vector2.ONE * height / texture.get_height()
	var radius := glow_radius if glow_radius > 0.0 else height * 0.75
	node.draw.connect(func() -> void: node.draw_circle(Vector2.ZERO, radius, glow))
	node.add_child(sprite)
	return node
