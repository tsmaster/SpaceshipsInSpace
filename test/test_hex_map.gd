extends GdUnitTestSuite


func test_offset_axial_round_trip() -> void:
	for row in range(8):
		for col in range(8):
			var h := HexMap.offset_to_axial(col, row)
			assert_vector(HexMap.axial_to_offset(h)).is_equal(Vector2i(col, row))


func test_odd_rows_are_shifted_right_by_half_a_hex() -> void:
	var a := Hex.to_pixel(HexMap.offset_to_axial(3, 2), 10.0)
	var b := Hex.to_pixel(HexMap.offset_to_axial(3, 3), 10.0)
	assert_float(b.x - a.x).is_equal_approx(sqrt(3.0) * 10.0 / 2.0, 0.001)


func test_cells_and_contains() -> void:
	var map := HexMap.new(5, 3)
	assert_int(map.cells().size()).is_equal(15)
	for h in map.cells():
		assert_bool(map.contains(h)).is_true()
	assert_bool(map.contains(HexMap.offset_to_axial(5, 0))).is_false()
	assert_bool(map.contains(HexMap.offset_to_axial(-1, 0))).is_false()
	assert_bool(map.contains(HexMap.offset_to_axial(0, 3))).is_false()


func test_cells_are_unique() -> void:
	var seen := {}
	for h in HexMap.new(6, 5).cells():
		seen[h] = true
	assert_int(seen.size()).is_equal(30)


func test_layout_fit_keeps_every_corner_inside_the_rect() -> void:
	var map := HexMap.new(17, 11)
	for rect in [Rect2(16, 64, 1248, 640), Rect2(0, 0, 400, 800), Rect2(10, 10, 900, 200)]:
		var layout := HexLayout.fit(map, rect)
		for h in map.cells():
			for corner in layout.corners(h):
				assert_bool(rect.grow(0.01).has_point(corner)).is_true()


func test_layout_fit_uses_the_limiting_dimension() -> void:
	var map := HexMap.new(17, 11)
	var layout := HexLayout.fit(map, Rect2(0, 0, 1000, 1000))
	# Width is the limit for a wide map in a square: the map's left and right
	# edges touch the rect.
	var left := layout.to_pixel(HexMap.offset_to_axial(0, 0)).x - sqrt(3.0) / 2.0 * layout.size
	assert_float(left).is_equal_approx(0.0, 0.01)


func test_layout_pixel_round_trip() -> void:
	var layout := HexLayout.fit(HexMap.new(17, 11), Rect2(16, 64, 1248, 640))
	for h in HexMap.new(17, 11).cells():
		assert_vector(layout.from_pixel(layout.to_pixel(h))).is_equal(h)


func test_layout_corners_are_pointy_top() -> void:
	var layout := HexLayout.new(10.0, Vector2(100, 100))
	var h := Vector2i.ZERO
	var ys := []
	for c in layout.corners(h):
		ys.append(c.y)
	# A pointy-top hex has one corner straight above and one straight below.
	assert_float(ys.min()).is_equal_approx(90.0, 0.001)
	assert_float(ys.max()).is_equal_approx(110.0, 0.001)
	var top: Vector2
	for c in layout.corners(h):
		if is_equal_approx(c.y, 90.0):
			top = c
	assert_float(top.x).is_equal_approx(100.0, 0.001)
