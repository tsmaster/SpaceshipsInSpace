extends GdUnitTestSuite
## The smuggling run mission (core/mission/smuggling_mission.gd, design.md 3.10).

var d: DuelState
var m: SmugglingMission
var me: SandboxState.Ship


func before_test() -> void:
	d = SmugglingMission.make(5, 0)
	m = d.mission as SmugglingMission
	me = m.player(d)


## Put the first patrol on the first hex of its route, and the others far from
## mattering (dead), so a test controls what can be seen.
func _one_patrol() -> SmugglingMission.Patrol:
	for p in m.patrols.slice(1):
		p.ship.alive = false
		p.ship.hex = Vector2i(-50, -50)
	var first: SmugglingMission.Patrol = m.patrols[0]
	m._place(first, 0)
	return first


## End the turn with the player on this hex.
func _end_turn_at(h: Vector2i) -> void:
	me.hex = h
	d.hold_position()
	d.skip_fire()


## A hex the patrols will see after moving, if the player ends there.
func _seen_hex() -> Vector2i:
	for h in d.world.map.cells():
		if not d.is_blocked(me, h) and m.seen_after(d, h) and HexMap.axial_to_offset(h).x < m.exit_column:
			return h
	fail("nothing is seen")
	return me.hex


## A hex that stays unseen.
func _hidden_hex() -> Vector2i:
	for h in d.world.map.cells():
		if not d.is_blocked(me, h) and not m.seen_after(d, h) and HexMap.axial_to_offset(h).x < 3:
			return h
	fail("nowhere to hide")
	return me.hex


func test_every_route_is_a_loop_on_the_map_with_gentle_turns() -> void:
	var data := Mission.load_data_at(SmugglingMission.DATA_PATH)
	var map := HexMap.new(SmugglingMission.MAP_COLS, SmugglingMission.MAP_ROWS)
	for layout: Dictionary in data["layouts"]:
		for spec: Dictionary in layout["patrols"]:
			var path := SmugglingMission.route(spec)
			var p := SmugglingMission.Patrol.new()
			p.path = path
			for i in path.size():
				assert_bool(map.contains(path[i])).is_true()
				assert_int(Hex.distance(path[i - 1], path[i])).is_equal(1)
				assert_int(Hex.facing_delta(p.facing_at(i), p.facing_at(i + 1))).is_less_equal(1)


func test_rocks_stay_off_the_routes_and_do_not_drift() -> void:
	var g := SmugglingMission.make(3)
	var run := g.mission as SmugglingMission
	assert_int(g.world.asteroids().size()).is_equal(int(g.events[0]["asteroid_count"]))
	assert_int(g.world.asteroids().size()).is_greater(0)
	for rock in g.world.asteroids():
		assert_int(rock.heading).is_equal(-1)
		for p in run.patrols:
			assert_bool(p.path.has(rock.hex)).is_false()


func test_no_patrol_sees_the_start() -> void:
	for seed_value in range(1, 31):
		var g := SmugglingMission.make(seed_value)
		var run := g.mission as SmugglingMission
		assert_bool(run.sees_hex(g, run.player(g).hex)).is_false()
		assert_bool(run.seen_after(g, run.player(g).hex)).is_false()


func test_a_patrol_watches_ahead_but_not_behind_or_through_rock() -> void:
	var from := HexMap.offset_to_axial(5, 5)
	var ahead := from + Hex.DIRECTIONS[0] * 3
	assert_bool(m.watches(d, from, 0, ahead)).is_true()
	assert_bool(m.watches(d, from, 3, ahead)).is_false()
	assert_bool(m.watches(d, from, 0, from + Hex.DIRECTIONS[0] * (m.scan_range + 1))).is_false()
	d.world.bodies.append(SandboxState.Body.new("asteroid", from + Hex.DIRECTIONS[0]))
	assert_bool(m.watches(d, from, 0, ahead)).is_false()


func test_the_patrols_move_as_forecast_and_the_player_keeps_the_turn() -> void:
	var at := _hidden_hex()
	me.hex = at
	var poses := m.next_poses(d, at)
	_end_turn_at(at)
	for pose in poses:
		assert_bool(pose["patrol"].ship.hex == pose["hex"]).is_true()
		assert_int(pose["patrol"].ship.facing).is_equal(pose["facing"])
	assert_int(d.turn).is_equal(2)
	assert_object(d.active).is_same(me)


func test_a_patrol_stops_short_of_the_player() -> void:
	var p := _one_patrol()
	var poses := m.next_poses(d, p.path[2])
	assert_bool(poses[0]["hex"] == p.path[1]).is_true()


func test_one_sighting_starts_a_scan_and_getting_away_clears_it() -> void:
	_end_turn_at(_seen_hex())
	assert_int(m.progress).is_equal(1)
	assert_bool(m.hostile).is_false()
	_end_turn_at(_hidden_hex())
	assert_int(m.progress).is_equal(0)


func test_two_sightings_running_turn_the_patrols_after_your_next_chance() -> void:
	_end_turn_at(_seen_hex())
	_end_turn_at(_seen_hex())
	assert_bool(m.hostile).is_true()
	assert_object(d.active).is_same(me)  # you move first
	for p in m.patrols:
		assert_bool(p.ship.autopilot).is_false()
	d.hold_position()
	d.skip_fire()
	assert_int(d.active.team).is_equal(1)


func test_firing_turns_the_patrols_at_once() -> void:
	var p := _one_patrol()
	me.hex = p.ship.hex + Hex.DIRECTIONS[3] * 2
	d.world.bodies.clear()
	d.hold_position()
	assert_bool(d.fire(p.ship)).is_true()
	assert_bool(m.hostile).is_true()
	assert_object(d.active).is_same(p.ship)


func test_reaching_the_east_edge_wins_unseen_or_not() -> void:
	_end_turn_at(HexMap.offset_to_axial(m.exit_column, 0))
	assert_int(d.winner).is_equal(0)
	assert_str(d.log_lines[-1]).contains("unseen")


func test_losing_your_ship_loses() -> void:
	d._damage(me, 99)
	assert_int(d.winner).is_equal(1)


func test_reach_marks_the_stunt_hexes() -> void:
	var ends := m.reach(d, [], 3)
	assert_bool(ends.values().has(true)).is_true()
	assert_bool(ends.values().has(false)).is_true()


func test_a_smuggling_battle_replays_exactly() -> void:
	var scanned := 0
	for seed_value in range(1, 7):
		var g := SmugglingMission.make(seed_value)
		var run := g.mission as SmugglingMission
		var guard := 0
		while g.phase != DuelState.Phase.OVER and guard < 80:
			g.ai_move()
			g.ai_fire()
			guard += 1
		scanned += 1 if run.hostile else 0
		var replayed := BattleReplay.run(g.events)
		assert_object(replayed).is_not_null()
		assert_int(replayed.turn).is_equal(g.turn)
		for i in g.world.ships.size():
			assert_int(replayed.world.ships[i].hp).is_equal(g.world.ships[i].hp)
			assert_bool(replayed.world.ships[i].hex == g.world.ships[i].hex).is_true()
	assert_int(scanned).is_greater(0)
