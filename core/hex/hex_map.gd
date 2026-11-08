class_name HexMap
extends RefCounted
## A rectangular patch of pointy-top hexes, `cols` wide and `rows` tall, in the
## "odd-r" layout (odd rows are shifted half a hex to the right). Cells are
## addressed by axial coordinates (see Hex); use the offset functions to talk
## about columns and rows. Odd-r conversions follow Red Blob Games.

var cols: int
var rows: int


func _init(p_cols: int = 1, p_rows: int = 1) -> void:
	cols = p_cols
	rows = p_rows


## Axial (q, r) of the hex in column `col`, row `row`.
static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - (row - (row & 1)) / 2, row)


## Column (x) and row (y) of an axial hex.
static func axial_to_offset(h: Vector2i) -> Vector2i:
	return Vector2i(h.x + (h.y - (h.y & 1)) / 2, h.y)


func contains(h: Vector2i) -> bool:
	var o := axial_to_offset(h)
	return o.x >= 0 and o.x < cols and o.y >= 0 and o.y < rows


## Every hex, row by row.
func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in range(rows):
		for col in range(cols):
			out.append(offset_to_axial(col, row))
	return out
