extends GutTest
## 折线弧长：length / sample


func test_length_sums_segments() -> void:
	var path := PackedVector2Array([Vector2(0, 0), Vector2(300, 0), Vector2(300, 400)])
	assert_almost_eq(Polyline.length(path), 700.0, 0.01)
	assert_eq(Polyline.length(PackedVector2Array()), 0.0)
	assert_eq(Polyline.length(PackedVector2Array([Vector2(1, 1)])), 0.0)


func test_sample_within_segment() -> void:
	var path := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100)])
	assert_eq(Polyline.sample(path, 0.0), Vector2(0, 0))
	assert_eq(Polyline.sample(path, 150.0), Vector2(100, 50))
	assert_eq(Polyline.sample(path, 200.0), Vector2(100, 100))


func test_sample_clamps_to_ends() -> void:
	var path := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	assert_eq(Polyline.sample(path, -10.0), Vector2(0, 0))
	assert_eq(Polyline.sample(path, 999.0), Vector2(100, 0))


func test_sample_empty() -> void:
	assert_eq(Polyline.sample(PackedVector2Array(), 5.0), Vector2.ZERO)
