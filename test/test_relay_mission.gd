extends GdUnitTestSuite
## The relay inspection mission (core/mission/relay_mission.gd, design.md 3.6).

var d: DuelState
var me: SandboxState.Ship
var m: RelayMission


func before_test() -> void:
	d = RelayMission.make(5, 0)
	me = d.world.ships[0]
	m = d.mission as RelayMission


## Put the player this many hexes from a station (on a free hex), then pass the
## turn the way the player would, holding position and fire.
func _near(st: RelayMission.Station, dist: int) -> void:
	for h in Hex.ring(st.hex, dist):
		if d.world.map.contains(h) and not d.world.is_occupied(h):
			me.hex = h
			return
	fail("no free hex")


func _pass_turn() -> void:
	var turn := d.turn
	while d.phase != DuelState.Phase.OVER and d.turn == turn:
		if d.side == 0:
			d.hold_position()
			d.skip_fire()
		else:
			d.ai_move()
			if d.phase == DuelState.Phase.FIRE:
				d.ai_fire()


func _station(state: String) -> RelayMission.Station:
	for st in m.stations:
		if st.state == state:
			return st
	return null


func test_the_mission_starts_with_one_ship_and_four_relays() -> void:
	assert_int(d.world.ships.size()).is_equal(1)
	assert_str(me.name).is_equal("Starling")
	assert_int(m.stations.size()).is_equal(4)
	assert_int(d.world.bodies.filter(func(b: SandboxState.Body) -> bool: return b.kind == "relay").size()).is_equal(4)
	assert_str(d.events[0]["mission"]).is_equal("relay_inspection")
	assert_int(m.inspected_count()).is_equal(0)


func test_a_round_passes_with_no_enemy_ships() -> void:
	_pass_turn()
	assert_int(d.turn).is_equal(2)
	assert_int(d.side).is_equal(0)
	assert_object(d.active).is_same(me)


func test_stations_block_movement() -> void:
	var st := m.stations[0]
	assert_bool(d.is_blocked(me, st.hex)).is_true()


func test_two_turns_in_range_inspect_a_station() -> void:
	var st := _station("damaged")
	_near(st, 2)
	_pass_turn()
	assert_int(st.progress).is_equal(1)
	assert_bool(st.inspected).is_false()
	_pass_turn()
	assert_bool(st.inspected).is_true()
	assert_int(m.inspected_count()).is_equal(1)
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "station_inspected" and e["station"] == st.name)).is_true()


func test_leaving_range_restarts_the_scan() -> void:
	var st := _station("clean")
	_near(st, 2)
	_pass_turn()
	assert_int(st.progress).is_equal(1)
	_near(st, 4)
	_pass_turn()
	assert_int(st.progress).is_equal(0)
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "scan_broken")).is_true()
	_near(st, 2)
	_pass_turn()
	assert_bool(st.inspected).is_false()


func test_out_of_range_does_not_scan() -> void:
	var st := _station("clean")
	_near(st, 3)
	_pass_turn()
	assert_int(st.progress).is_equal(0)


func test_a_hijacked_station_wakes_and_shoots() -> void:
	var st := _station("hijacked")
	_near(st, 2)
	d.hold_position()
	d.skip_fire()  # the first scan turn ends here
	assert_bool(st.awake).is_true()
	var gun: SandboxState.Ship = d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.name == st.name)[0]
	assert_int(gun.team).is_equal(1)
	assert_int(gun.max_speed).is_equal(0)
	assert_int(gun.hp).is_equal(6)
	assert_int(d.side).is_equal(1)  # it acts this same turn
	d.ai_move()
	d.ai_fire()
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "fire" and e["ship"] == st.name)).is_true()


func test_destroying_the_guns_inspects_the_station() -> void:
	var st := _station("hijacked")
	_near(st, 2)
	me.hp = 100
	me.max_hp = 100
	_pass_turn()
	var gun: SandboxState.Ship = d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.name == st.name)[0]
	assert_bool(st.inspected).is_false()
	d._damage(gun, 100)
	assert_bool(gun.alive).is_false()
	assert_bool(st.inspected).is_true()
	assert_str(d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "station_inspected")[-1]["how"]).is_equal("destroyed")


func test_an_ambush_station_releases_raiders_on_the_far_side() -> void:
	var st := _station("ambush")
	_near(st, 2)
	_pass_turn()
	assert_int(d.world.ships.size()).is_equal(1)
	d.hold_position()
	d.skip_fire()  # the second turn: scan complete
	assert_bool(st.inspected).is_true()
	var raiders := d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.team == 1)
	# Delayed: with no enemy left to act, the next round starts at once and
	# the raider is there, but it is your move first.
	assert_int(d.turn).is_equal(3)
	assert_int(raiders.size()).is_equal(1)
	assert_str(raiders[0].name).is_equal("Raider")
	assert_int(Hex.distance(raiders[0].hex, st.hex)).is_equal(3)
	assert_int(raiders[0].facing).is_equal(Hex.facing_toward(raiders[0].hex, me.hex))
	assert_int(d.side).is_equal(0)  # you get a move before it acts
	# The farthest option from the player was taken.
	for h in Hex.ring(st.hex, 3):
		if d.world.map.contains(h) and h != raiders[0].hex and not d.world.is_occupied(h):
			assert_int(Hex.distance(h, me.hex)).is_less_equal(Hex.distance(raiders[0].hex, me.hex))


func test_the_patrol_arrives_on_its_turn() -> void:
	assert_int(m.patrol_in(d)).is_equal(8)
	while d.turn < 8:
		_pass_turn()
	assert_int(m.patrol_in(d)).is_equal(1)
	assert_int(d.world.ships.size()).is_equal(1)
	_pass_turn()  # now turn 9 has begun
	assert_int(d.turn).is_equal(9)
	assert_bool(m.patrol_arrived).is_true()
	assert_int(m.patrol_in(d)).is_equal(-1)
	var patrol := d.world.ships[1]
	assert_str(patrol.name).is_equal("Patrol")
	assert_int(patrol.team).is_equal(1)
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "patrol_arrives")).is_true()


func test_inspecting_every_station_wins() -> void:
	for st in m.stations:
		st.inspected = true
	d.hold_position()
	d.skip_fire()
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(0)


func test_losing_your_ship_loses() -> void:
	d.world.ships.append(SandboxState.Ship.new("Raider", 1, "wedge", me.hex + Vector2i(1, 0), 3))
	me.hp = 1
	d._damage(me, 5)
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(1)


func test_shooting_down_the_enemy_does_not_end_the_mission() -> void:
	var raider := SandboxState.Ship.new("Raider", 1, "wedge", me.hex + Vector2i(2, 0), 3)
	d.world.ships.append(raider)
	d._damage(raider, 100)
	assert_int(d.phase).is_equal(DuelState.Phase.MOVE)
	assert_int(d.winner).is_equal(-1)


func test_a_plain_duel_is_unchanged_by_the_hooks() -> void:
	var duel := DuelState.make_default(3, 0)
	assert_object(duel.mission).is_null()
	assert_int(duel.world.ships.size()).is_equal(2)


func test_a_mission_replays_exactly() -> void:
	for seed_value in [1, 2, 3]:
		var g := RelayMission.make(seed_value)
		var guard := 0
		while g.phase != DuelState.Phase.OVER and g.turn <= 12 and guard < 200:
			g.ai_move()
			if g.phase == DuelState.Phase.FIRE:
				g.ai_fire()
			guard += 1
		var replayed := BattleReplay.run(g.events)
		assert_object(replayed).is_not_null()
		assert_array(replayed.events).is_equal(g.events)
		assert_int(replayed.turn).is_equal(g.turn)


func test_each_game_deals_one_of_each_state() -> void:
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var g := RelayMission.make(seed_value, 0)
		var states := (g.mission as RelayMission).stations.map(func(st: RelayMission.Station) -> String: return st.state)
		states.sort()
		assert_array(states).is_equal(["ambush", "clean", "damaged", "hijacked"])


func test_the_deal_follows_the_seed_and_varies_with_it() -> void:
	var seen := {}
	for seed_value in range(1, 21):
		var g := RelayMission.make(seed_value, 0)
		var key := ",".join((g.mission as RelayMission).stations.map(func(st: RelayMission.Station) -> String: return st.state))
		seen[key] = true
		var again := RelayMission.make(seed_value, 0)
		assert_array((again.mission as RelayMission).stations.map(func(st: RelayMission.Station) -> String: return st.state)).is_equal((g.mission as RelayMission).stations.map(func(st: RelayMission.Station) -> String: return st.state))
	assert_int(seen.size()).is_greater(4)


func test_the_log_records_the_hidden_states() -> void:
	var start := d.events[0]
	assert_int(start["stations"].size()).is_equal(4)
	assert_str(start["stations"][0]["state"]).is_equal(m.stations[0].state)
