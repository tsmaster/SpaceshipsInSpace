extends GdUnitTestSuite

const EAST := 0

var duel: DuelState
var me: SandboxState.Ship
var foe: SandboxState.Ship


func before_test() -> void:
	duel = DuelState.make_default(3, 0)
	me = duel.world.ships[0]
	foe = duel.world.ships[1]


func _rock(hex: Vector2i, heading := EAST, period := 1, timer := 1) -> SandboxState.Body:
	var b := SandboxState.Body.new("asteroid", hex)
	b.id = duel.world.asteroids().size() + 100
	b.heading = heading
	b.period = period
	b.timer = timer
	duel.world.bodies.append(b)
	return b


func _side() -> void:
	duel.hold_position()
	duel.skip_fire()


func _round() -> void:
	_side()
	_side()


func _at(col: int, row: int) -> Vector2i:
	return HexMap.offset_to_axial(col, row)


func test_a_rock_moves_after_a_full_round_not_after_one_side() -> void:
	var rock := _rock(_at(8, 8))
	_side()
	assert_vector(rock.hex).is_equal(_at(8, 8))
	_side()
	assert_vector(rock.hex).is_equal(_at(8, 8) + Vector2i(1, 0))


func test_the_forecast_matches_where_the_rock_goes() -> void:
	var rock := _rock(_at(8, 8), 2)
	var forecast := duel.asteroid_forecast()
	assert_int(forecast.size()).is_equal(1)
	assert_vector(forecast[0]["from"]).is_equal(rock.hex)
	assert_bool(forecast[0]["leaves"]).is_false()
	_round()
	assert_vector(rock.hex).is_equal(forecast[0]["to"])


func test_a_slow_rock_moves_every_second_round_and_is_forecast_only_when_due() -> void:
	var rock := _rock(_at(8, 8), EAST, 2, 2)
	var start := rock.hex
	assert_int(duel.asteroid_forecast().size()).is_equal(0)
	_round()
	assert_vector(rock.hex).is_equal(start)
	assert_int(duel.asteroid_forecast().size()).is_equal(1)
	_round()
	assert_vector(rock.hex).is_equal(start + Vector2i(1, 0))
	assert_int(duel.asteroid_forecast().size()).is_equal(0)


func test_a_rock_that_leaves_the_map_is_gone_and_not_wrapped() -> void:
	var rock := _rock(_at(16, 1))
	assert_bool(duel.asteroid_forecast()[0]["leaves"]).is_true()
	_round()
	assert_bool(duel.world.bodies.has(rock)).is_false()
	assert_int(duel.world.asteroids().size()).is_equal(0)


func test_new_rocks_enter_from_an_edge_to_keep_the_count_up() -> void:
	var rock := _rock(_at(16, 1))
	duel.asteroid_target = 1
	_round()
	# The replacement is chosen now and arrives a round later.
	assert_int(duel.world.asteroids().size()).is_equal(0)
	assert_int(duel.incoming.size()).is_equal(1)
	_round()
	var rocks := duel.world.asteroids()
	assert_int(rocks.size()).is_equal(1)
	var fresh := rocks[0]
	assert_bool(fresh == rock).is_false()
	var dir := Hex.DIRECTIONS[fresh.heading]
	assert_bool(duel.world.map.contains(fresh.hex)).is_true()
	assert_bool(duel.world.map.contains(fresh.hex - dir)).is_false()  # it came in from off the map


func test_the_rock_count_holds_through_a_long_battle() -> void:
	var d := DuelState.make_default(11, 6)
	for _i in range(20):
		if d.phase == DuelState.Phase.OVER:
			break
		for _s in range(2):
			d.hold_position()
			d.skip_fire()
		if d.phase != DuelState.Phase.OVER:
			assert_int(d.world.asteroids().size() + d.incoming.size()).is_equal(6)


func test_rocks_pass_through_each_other() -> void:
	var still := _rock(_at(9, 8), -1)
	var mover := _rock(_at(8, 8))
	_round()
	assert_vector(mover.hex).is_equal(still.hex)
	assert_bool(duel.world.bodies.has(still)).is_true()
	assert_bool(duel.world.bodies.has(mover)).is_true()


func test_a_rock_hitting_a_ship_damages_and_shoves_it_along() -> void:
	var start := me.hex
	var hp := me.hp
	var rock := _rock(start - Vector2i(1, 0))
	_round()
	assert_int(me.hp).is_equal(hp - DuelState.ASTEROID_DAMAGE)
	assert_vector(me.hex).is_equal(start + Vector2i(1, 0))
	assert_vector(rock.hex).is_equal(start)
	assert_bool(duel.world.bodies.has(rock)).is_true()


func test_a_ship_with_no_room_to_be_shoved_holds_and_the_rock_shatters() -> void:
	me.hex = _at(16, 2)  # the east edge
	var hp := me.hp
	var rock := _rock(_at(15, 2))
	_round()
	assert_int(me.hp).is_equal(hp - DuelState.ASTEROID_DAMAGE)
	assert_vector(me.hex).is_equal(_at(16, 2))
	assert_bool(duel.world.bodies.has(rock)).is_false()


func test_a_ship_is_not_shoved_into_a_planet() -> void:
	var planet := duel.world.bodies[0]
	me.hex = planet.hex - Vector2i(1, 0)
	var rock := _rock(me.hex - Vector2i(1, 0))
	_round()
	assert_vector(me.hex).is_equal(planet.hex - Vector2i(1, 0))
	assert_bool(duel.world.bodies.has(rock)).is_false()


func test_a_rock_drifting_into_a_planet_crashes() -> void:
	var planet := duel.world.bodies[0]
	var rock := _rock(planet.hex - Vector2i(1, 0))
	_round()
	assert_bool(duel.world.bodies.has(rock)).is_false()
	assert_bool(duel.world.bodies.has(planet)).is_true()


func test_a_rock_can_destroy_a_ship() -> void:
	me.hp = DuelState.ASTEROID_DAMAGE
	_rock(me.hex - Vector2i(1, 0))
	_round()
	assert_bool(me.alive).is_false()
	assert_int(duel.phase).is_equal(DuelState.Phase.OVER)
	assert_int(duel.winner).is_equal(1)


func test_drift_is_logged_and_replays_exactly() -> void:
	var d := DuelState.make_default(21, 6)
	for _i in range(12):
		if d.phase == DuelState.Phase.OVER:
			break
		for _s in range(2):
			d.hold_position()
			d.skip_fire()
	var drifts := d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "asteroid_drift")
	assert_int(drifts.size()).is_greater(0)
	var replayed := BattleReplay.run(d.events)
	assert_object(replayed).is_not_null()
	assert_array(replayed.events).is_equal(d.events)


func test_the_same_seed_drifts_the_same_way() -> void:
	var hexes := func() -> Array:
		var d := DuelState.make_default(4, 6)
		for _i in range(6):
			if d.phase == DuelState.Phase.OVER:
				break
			for _s in range(2):
				d.hold_position()
				d.skip_fire()
		return d.world.asteroids().map(func(b: SandboxState.Body) -> Vector2i: return b.hex)
	assert_array(hexes.call()).is_equal(hexes.call())


func test_the_view_slides_things_for_a_moment() -> void:
	var view := auto_free(SandboxView.new()) as SandboxView
	assert_bool(view.is_sliding()).is_false()
	view.slide([{"thing": me, "from": Vector2i.ZERO, "to": Vector2i(1, 0)}])
	assert_bool(view.is_sliding()).is_true()
	view._process(SandboxView.SLIDE_SECONDS + 0.1)
	assert_bool(view.is_sliding()).is_false()


func test_rocks_get_all_three_speeds_and_random_starting_points() -> void:
	var d := DuelState.make_default(8, 40)
	var periods := {}
	var timers := {}
	for rock in d.world.asteroids():
		periods[rock.period] = true
		timers[rock.timer] = true
		assert_int(rock.period).is_between(1, DuelState.ASTEROID_MAX_PERIOD)
		assert_int(rock.timer).is_between(1, rock.period)
	assert_array(periods.keys()).contains_exactly_in_any_order([1, 2, 3])
	assert_array(timers.keys()).contains_exactly_in_any_order([1, 2, 3])


func test_the_field_does_not_all_move_on_the_same_round() -> void:
	var d := DuelState.make_default(8, 20)
	var due := d.asteroid_forecast().size()
	assert_int(due).is_greater(0)
	assert_int(due).is_less(20)


func test_each_rock_moves_once_per_its_own_period() -> void:
	var rocks := [_rock(_at(2, 8), EAST, 1, 1), _rock(_at(2, 9), EAST, 2, 2), _rock(_at(2, 10), EAST, 3, 3)]
	var starts := rocks.map(func(r: SandboxState.Body) -> Vector2i: return r.hex)
	for _i in range(6):
		_round()
	# Six rounds: 6 moves for period 1, 3 for period 2, 2 for period 3.
	assert_vector(rocks[0].hex).is_equal(starts[0] + Vector2i(6, 0))
	assert_vector(rocks[1].hex).is_equal(starts[1] + Vector2i(3, 0))
	assert_vector(rocks[2].hex).is_equal(starts[2] + Vector2i(2, 0))


func test_entering_rocks_get_a_random_speed_and_starting_point() -> void:
	var d := DuelState.make_default(2, 0)
	d.asteroid_target = 30
	d._drift_asteroids()  # chooses them
	d._drift_asteroids()  # they arrive
	var periods := {}
	for rock in d.world.asteroids():
		periods[rock.period] = true
		assert_int(rock.timer).is_between(1, rock.period)
	assert_int(periods.size()).is_greater(1)


func test_an_incoming_rock_is_forecast_a_round_before_it_arrives() -> void:
	_rock(_at(16, 1))
	duel.asteroid_target = 1
	_round()
	assert_int(duel.incoming.size()).is_equal(1)
	var coming := duel.incoming[0]
	var seen := duel.asteroid_forecast().filter(func(f: Dictionary) -> bool: return f["entering"])
	assert_int(seen.size()).is_equal(1)
	assert_vector(seen[0]["to"]).is_equal(coming.hex)
	assert_bool(duel.world.bodies.has(coming)).is_false()  # not on the map yet
	_round()
	assert_bool(duel.world.bodies.has(coming)).is_true()
	assert_vector(coming.hex).is_equal(seen[0]["to"])
	assert_int(duel.incoming.size()).is_equal(0)


func test_an_incoming_rock_hits_a_ship_in_its_entry_hex() -> void:
	var rock := SandboxState.Body.new("asteroid", me.hex)
	rock.id = 900
	rock.heading = EAST
	duel.incoming.append(rock)
	var hp := me.hp
	_round()
	assert_int(me.hp).is_equal(hp - DuelState.ASTEROID_DAMAGE)
	assert_bool(duel.world.bodies.has(rock)).is_true()
	assert_vector(me.hex).is_not_equal(rock.hex)
