@tool
class_name Npc
extends Interactable
## 只对话、不计入通关目标的人物。原点在脚底。
## hidden 初始隐藏（不可互动），联动 reveal/hide 淡入淡出；cheer 原地小跳循环。

const DISPLAY_HEIGHT := 240.0
const CHEER_HOP := 30.0
const CHEER_SECONDS := 0.28

@export var npc_name: String = "路人"
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
@export_file("*.json") var dialogue: String = ""
@export var is_flipped: bool = false
## 初始隐藏，直到联动 reveal
var is_hidden: bool = false

var _hop: float = 0.0:
	set(value):
		_hop = value
		queue_redraw()
var _cheer_tween: Tween


func _init() -> void:
	prompt_height = DISPLAY_HEIGHT + 50.0


func _ready() -> void:
	super()
	if is_hidden and not Engine.is_editor_hint():
		visible = false


func get_action_name() -> String:
	return "对话"


func can_interact() -> bool:
	return not is_hidden and not dialogue.is_empty()


func _interact() -> void:
	await GameState.play_dialogue(dialogue)


## 联动：原地小跳循环
func do_cheer(_params: Dictionary) -> void:
	if _cheer_tween:
		_cheer_tween.kill()
	_cheer_tween = create_tween().set_loops()
	_cheer_tween.tween_property(self, "_hop", CHEER_HOP, CHEER_SECONDS).set_trans(Tween.TRANS_SINE)
	_cheer_tween.tween_property(self, "_hop", 0.0, CHEER_SECONDS).set_trans(Tween.TRANS_SINE)


func do_reveal(_params: Dictionary) -> void:
	is_hidden = false
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.6)
	refresh_prompt()


func do_hide(_params: Dictionary) -> void:
	is_hidden = true
	if _cheer_tween:
		_cheer_tween.kill()
		_cheer_tween = null
		_hop = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func() -> void: visible = false)
	refresh_prompt()


func _draw() -> void:
	if not texture:
		draw_rect(Rect2(-40, -DISPLAY_HEIGHT - _hop, 80, DISPLAY_HEIGHT), Color(0.6, 0.6, 0.55))
		return
	var display_size := texture.get_size() * DISPLAY_HEIGHT / texture.get_height()
	var rect := Rect2(Vector2(-display_size.x / 2.0, -display_size.y - _hop), display_size)
	if is_flipped:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
	draw_texture_rect(texture, rect, false)
