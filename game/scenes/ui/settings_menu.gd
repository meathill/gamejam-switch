class_name SettingsMenu
extends MenuOverlay
## 设置弹层：总音量 / 音乐 / 音效三条滑条，拖动立即生效，松手和关闭时写盘。
## 键盘：上下切换、左右调节；触屏直接拖。

signal closed

const STEP := 0.05
const ROW_SIZE := Vector2(720, 72)
const TRACK_COLOR := Color(1, 1, 1, 0.25)
const FILL_COLOR := Color(1.0, 0.82, 0.35)

var _sliders: Array[HSlider] = []


func _init() -> void:
	super("设置", 20)
	for group: StringName in AudioSettings.DEFAULTS:
		add_control(_make_row(group))
	add_button("返回", _close)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_close()
		get_viewport().set_input_as_handled()


func focus_first() -> void:
	_sliders[0].grab_focus.call_deferred()


func _make_row(group: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = ROW_SIZE
	row.add_theme_constant_override("separation", 24)
	var name_label := _make_label(AudioSettings.LABELS[group], 150)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = STEP
	slider.value = AudioDirector.get_volume(group)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_slider(slider)
	row.add_child(slider)
	_sliders.append(slider)
	var value_label := _make_label(_format(slider.value), 110)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		AudioDirector.set_volume(group, value)
		value_label.text = _format(value)
		# 调音效时用点击声试听；音乐本身就在播
		if group != AudioSettings.MUSIC:
			AudioDirector.play_sfx("ui_click")
	)
	slider.drag_ended.connect(func(_changed: bool) -> void: AudioDirector.save_settings())
	return row


func _make_label(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.add_theme_font_size_override("font_size", 34)
	return label


## 默认滑条只有 4px 粗，触屏不好拖：加粗轨道
func _style_slider(slider: HSlider) -> void:
	slider.custom_minimum_size = Vector2(0, 48)
	slider.add_theme_stylebox_override("slider", _make_track(TRACK_COLOR))
	slider.add_theme_stylebox_override("grabber_area", _make_track(FILL_COLOR))
	slider.add_theme_stylebox_override("grabber_area_highlight", _make_track(FILL_COLOR.lightened(0.2)))


func _make_track(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _format(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _close() -> void:
	AudioDirector.save_settings()
	closed.emit()
	queue_free()
