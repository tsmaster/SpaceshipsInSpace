extends GdUnitTestSuite


func test_distance() -> void:
	assert_int(Hex.distance(Vector2i(0, 0), Vector2i(2, -1))).is_equal(2)
	assert_int(Hex.distance(Vector2i(0, 0), Vector2i(-3, 3))).is_equal(3)


func test_neighbors_and_shapes() -> void:
	assert_int(Hex.neighbors(Vector2i.ZERO).size()).is_equal(6)
	assert_int(Hex.ring(Vector2i.ZERO, 2).size()).is_equal(12)
	assert_int(Hex.within(Vector2i.ZERO, 2).size()).is_equal(19)


func test_ring_cells_are_unique_and_at_radius() -> void:
	var center := Vector2i(2, -1)
	for radius in range(1, 5):
		var seen := {}
		for h in Hex.ring(center, radius):
			assert_int(Hex.distance(center, h)).is_equal(radius)
			seen[h] = true
		assert_int(seen.size()).is_equal(radius * 6)


func test_pixel_round_trip() -> void:
	for h in Hex.within(Vector2i.ZERO, 4):
		assert_vector(Hex.from_pixel(Hex.to_pixel(h, 32.0), 32.0)).is_equal(h)


func test_facing_toward_each_neighbor() -> void:
	for f in range(6):
		var n := Hex.neighbor(Vector2i.ZERO, f)
		assert_int(Hex.facing_toward(Vector2i.ZERO, n)).is_equal(f)


func test_facing_delta() -> void:
	assert_int(Hex.facing_delta(0, 5)).is_equal(1)
	assert_int(Hex.facing_delta(0, 3)).is_equal(3)


func test_arcs() -> void:
	assert_bool(Hex.in_arc(Vector2i.ZERO, 0, Vector2i(3, 0), 0)).is_true()
	assert_bool(Hex.in_arc(Vector2i.ZERO, 0, Vector2i(-3, 0), 1)).is_false()
	assert_bool(Hex.in_arc(Vector2i.ZERO, 0, Vector2i(-3, 0), 3)).is_true()
	assert_bool(Hex.in_arc(Vector2i.ZERO, 0, Vector2i.ZERO, 3)).is_false()


func test_line() -> void:
	var ln := Hex.line(Vector2i.ZERO, Vector2i(3, 0))
	assert_int(ln.size()).is_equal(4)
	assert_vector(ln[3]).is_equal(Vector2i(3, 0))


func test_facings_run_counterclockwise_from_east() -> void:
	# Facing 1 is up and to the right on screen (NE); y points down on screen.
	var p := Hex.to_pixel(Hex.neighbor(Vector2i.ZERO, 1), 1.0)
	assert_bool(p.x > 0.0 and p.y < 0.0).is_true()
	assert_int(Hex.turn_left(0)).is_equal(1)
	assert_int(Hex.turn_right(0)).is_equal(5)
	for f in range(6):
		var n := Hex.to_pixel(Hex.neighbor(Vector2i.ZERO, f), 1.0)
		assert_float(angle_difference(Hex.facing_angle(f), n.angle())).is_equal_approx(0.0, 0.0001)
