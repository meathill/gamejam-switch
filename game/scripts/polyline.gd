@tool
class_name Polyline
extends RefCounted
## 折线路线的弧长工具。纯函数，不依赖节点。


static func length(points: PackedVector2Array) -> float:
	var total := 0.0
	for index in points.size() - 1:
		total += points[index].distance_to(points[index + 1])
	return total


## 沿路线走 distance 弧长处的位置；超出两端时钳到端点
static func sample(points: PackedVector2Array, distance: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	if distance <= 0.0:
		return points[0]
	var remaining := distance
	for index in points.size() - 1:
		var a := points[index]
		var b := points[index + 1]
		var segment := a.distance_to(b)
		if remaining <= segment:
			return a.lerp(b, remaining / segment) if segment > 0.0 else a
		remaining -= segment
	return points[points.size() - 1]
