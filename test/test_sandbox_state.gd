extends GdUnitTestSuite

var state: SandboxState


func before_test() -> void:
	state = SandboxState.make_default()


func test_default_has_two_ships_a_planet_and_a_moon() -> void:
	assert_int(state.ships.size()).is_equal(2)
	assert_int(state.bodies.size()).is_equal(2)
	var kinds: Array[String] = []
	for b in state.bodies:
		kinds.append(b.kind)
	kinds.sort()
	assert_array(kinds).is_equal(["moon", "planet"])


func test_ships_are_on_opposite_teams() -> void:
	assert_int(state.ships[0].team).is_not_equal(state.ships[1].team)


func test_everything_is_on_the_map_in_its_own_hex() -> void:
	var seen := {}
	var hexes: Array[Vector2i] = []
	for s in state.ships:
		hexes.append(s.hex)
	for b in state.bodies:
		hexes.append(b.hex)
	for h in hexes:
		assert_bool(state.map.contains(h)).is_true()
		assert_bool(seen.has(h)).is_false()
		seen[h] = true
		assert_bool(state.is_occupied(h)).is_true()


func test_empty_hex_is_not_occupied() -> void:
	assert_bool(state.is_occupied(HexMap.offset_to_axial(0, 0))).is_false()


func test_ships_face_each_other() -> void:
	var a := state.ships[0]
	var b := state.ships[1]
	assert_int(a.facing).is_equal(Hex.facing_toward(a.hex, b.hex))
	assert_int(b.facing).is_equal(Hex.facing_toward(b.hex, a.hex))


func test_every_ship_hull_has_a_drawing() -> void:
	for s in state.ships:
		assert_bool(VectorShapes.HULLS.has(s.hull)).is_true()
		assert_bool(VectorShapes.FLAMES.has(s.hull)).is_true()


func test_vector_place_rotates_and_scales() -> void:
	var lines := VectorShapes.place([[Vector2(1, 0)]], Vector2(10, 10), PI / 2.0, 2.0)
	assert_vector(lines[0][0]).is_equal_approx(Vector2(10, 12), Vector2(0.001, 0.001))
