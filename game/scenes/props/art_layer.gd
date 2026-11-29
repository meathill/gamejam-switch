@tool
class_name ArtLayer
extends Node2D
## 原画图层：原图直接是关卡——构建管线把整幅原画按图层裁切切块，
## 这里把每块贴图按世界坐标 rect 拉伸绘制（原点在关卡 (0,0)，rect 即世界坐标）。
## solid 的层按清单里的多边形生成 StaticBody2D 碰撞（物理层同地形 world 层）；
## hidden 的层初始隐藏、没有碰撞，由联动 reveal/hide 控制。

## 贴图块：[{ "texture": Texture2D, "rect": Rect2 }]，rect 是世界坐标
var chunks: Array[Dictionary] = []
## 碰撞多边形（世界坐标），非空时生成碰撞体
var polygons: Array[PackedVector2Array] = []
## 初始隐藏：运行时不显示、没有碰撞，直到联动 reveal（编辑器里仍显示，方便预览）
@export var is_hidden: bool = false

var _collisions: Array[CollisionPolygon2D] = []


func do_reveal(_params: Dictionary) -> void:
	visible = true
	for collision in _collisions:
		collision.set_deferred("disabled", false)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.6)


func do_hide(_params: Dictionary) -> void:
	for collision in _collisions:
		collision.set_deferred("disabled", true)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func() -> void: visible = false)


func _ready() -> void:
	if not polygons.is_empty():
		var body := StaticBody2D.new()
		body.name = "Body"
		add_child(body)
		for polygon in polygons:
			var collision := CollisionPolygon2D.new()
			collision.polygon = polygon
			body.add_child(collision)
			_collisions.append(collision)
	if is_hidden and not Engine.is_editor_hint():
		visible = false
		for collision in _collisions:
			collision.disabled = true


func _draw() -> void:
	for chunk in chunks:
		draw_texture_rect(chunk["texture"], chunk["rect"], false)
