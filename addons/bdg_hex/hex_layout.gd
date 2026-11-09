class_name HexLayout
extends RefCounted
## Maps pointy-top hexes to screen pixels: where each hex is, and its corners.
## `size` is the center-to-corner distance. Pure math, no nodes.

var size: float
## Pixel center of axial hex (0, 0), which is column 0, row 0.
var origin: Vector2


func _init(p_size: float = 32.0, p_origin: Vector2 = Vector2.ZERO) -> void:
	size = p_size
	origin = p_origin


## The largest layout that fits all of `map` inside `rect`, centered in it.
static func fit(map: HexMap, rect: Rect2) -> HexLayout:
	var root3 := sqrt(3.0)
	# In units of `size`: odd rows stick out half a hex, and the rows are
	# 1.5 apart with a corner (1.0) above the first and below the last.
	var width := root3 * (map.cols + 0.5)
	var height := 1.5 * (map.rows - 1) + 2.0
	var s := minf(rect.size.x / width, rect.size.y / height)
	var top_left := (
		rect.position + (rect.size - Vector2(width, height) * s) / 2.0
	)
	return HexLayout.new(s, top_left + Vector2(root3 / 2.0, 1.0) * s)


func to_pixel(h: Vector2i) -> Vector2:
	return origin + Hex.to_pixel(h, size)


func from_pixel(p: Vector2) -> Vector2i:
	return Hex.from_pixel(p - origin, size)


## The six corners of a hex, starting at the lower right and going clockwise.
func corners(h: Vector2i) -> PackedVector2Array:
	var center := to_pixel(h)
	var out := PackedVector2Array()
	for i in range(6):
		var angle := deg_to_rad(30.0 + 60.0 * i)
		out.append(center + Vector2(cos(angle), sin(angle)) * size)
	return out
