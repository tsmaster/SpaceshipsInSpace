extends GdUnitTestSuite

var ship: ShipLayout


func before_test() -> void:
	ship = ShipLayout.load_file("res://data/ships/corvette.json")


func test_loads_rooms() -> void:
	assert_object(ship).is_not_null()
	assert_int(ship.rooms.size()).is_equal(6)
	assert_str(ship.room_at(Vector2i(3, 0)).id).is_equal("bridge")


func test_void_is_not_walkable() -> void:
	assert_bool(ship.is_walkable(Vector2i(0, 0))).is_false()


func test_doors_and_walls() -> void:
	assert_bool(ship.can_step(Vector2i(3, 1), Vector2i(3, 2))).is_true()
	assert_bool(ship.can_step(Vector2i(4, 1), Vector2i(4, 2))).is_false()


func test_path_is_valid() -> void:
	var p := ship.find_path(Vector2i(3, 0), Vector2i(7, 5))
	assert_bool(p.is_empty()).is_false()
	assert_vector(p[0]).is_equal(Vector2i(3, 0))
	assert_vector(p[-1]).is_equal(Vector2i(7, 5))
	for i in range(p.size() - 1):
		assert_bool(ship.can_step(p[i], p[i + 1])).is_true()


func test_unreachable_target_gives_empty_path() -> void:
	assert_bool(ship.find_path(Vector2i(3, 0), Vector2i(0, 0)).is_empty()) \
		.is_true()
