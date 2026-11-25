extends GdUnitTestSuite
## The salvage run mission (core/mission/salvage_mission.gd, design.md 3.8).

var d: DuelState
var m: SalvageMission
var me: SandboxState.Ship


func before_test() -> void:
	d = SalvageMission.make(5, 0)
	m = d.mission as SalvageMission
	me = m.player(d)


## Put the player on this hex at the given speed, then end the turn.
func _end_turn_at(h: Vector2i, speed: int) -> void:
	me.hex = h
	d.hold_position()
	me.throttle = speed
	d.skip_fire()


func _beside(w: SalvageMission.Wreck) -> Vector2i:
	return Hex.neighbor(w.hex, 3)


func _wreck_holding(cargo: int) -> SalvageMission.Wreck:
	return m.wrecks.filter(func(w: SalvageMission.Wreck) -> bool: return w.cargo == cargo)[0]


func test_the_mission_starts_with_one_ship_and_five_hulks() -> void:
	assert_str(d.events[0]["mission"]).is_equal("salvage")
	assert_int(m.wrecks.size()).is_equal(5)
	assert_int(d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.alive).size()).is_equal(1)
	assert_int(d.events[0]["wrecks"].size()).is_equal(5)


func test_hulks_block_movement_but_not_the_line_of_fire() -> void:
	var w := m.wrecks[0]
	assert_bool(d.is_blocked(me, w.hex)).is_true()
	assert_bool(d.has_line_of_sight(Hex.neighbor(w.hex, 0), Hex.neighbor(w.hex, 3))).is_true()


func test_a_slow_ship_alongside_takes_the_cargo_once() -> void:
	var w := _wreck_holding(2)
	_end_turn_at(_beside(w), 1)
	assert_bool(w.salvaged).is_true()
	assert_int(m.haul).is_equal(2)
	_end_turn_at(_beside(w), 0)
	assert_int(m.haul).is_equal(2)


func test_a_fast_ship_alongside_takes_nothing() -> void:
	var w := _wreck_holding(2)
	_end_turn_at(_beside(w), 2)
	assert_bool(w.salvaged).is_false()
	assert_int(m.haul).is_equal(0)


func test_a_ship_two_hexes_off_takes_nothing() -> void:
	var w := _wreck_holding(2)
	_end_turn_at(Hex.neighbor(_beside(w), 3), 0)
	assert_bool(w.salvaged).is_false()


func test_leaving_with_the_quota_wins() -> void:
	m.haul = m.quota
	_end_turn_at(HexMap.offset_to_axial(0, 5), 1)
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(0)


func test_leaving_short_of_the_quota_goes_on() -> void:
	m.haul = m.quota - 1
	_end_turn_at(HexMap.offset_to_axial(0, 5), 1)
	assert_bool(d.phase == DuelState.Phase.OVER).is_false()


func test_losing_your_ship_loses() -> void:
	d._damage(me, 99)
	assert_int(d.winner).is_equal(1)


func test_raiders_arrive_on_their_turn() -> void:
	var first := m.waves[0].turn
	while d.turn < first:
		_end_turn_at(me.hex, 0)
	assert_int(d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.team == 1).size()).is_equal(1)
	assert_object(d.active).is_same(me)


func test_the_cargo_deal_follows_the_seed() -> void:
	var seen := {}
	for seed_value in range(1, 21):
		var run := SalvageMission.make(seed_value, 0).mission as SalvageMission
		var cargo: Array = run.wrecks.map(func(w: SalvageMission.Wreck) -> int: return w.cargo)
		seen[str(cargo)] = true
		cargo.sort()
		assert_array(cargo).is_equal([0, 1, 1, 2, 3])
	assert_int(seen.size()).is_greater(1)


func test_a_salvage_battle_replays_exactly() -> void:
	var g := SalvageMission.make(9, 0)
	var guard := 0
	while g.phase != DuelState.Phase.OVER and guard < 60:
		g.ai_move()
		g.ai_fire()
		guard += 1
	var replayed := BattleReplay.run(g.events)
	assert_object(replayed).is_not_null()
	assert_int(replayed.turn).is_equal(g.turn)
	for i in g.world.ships.size():
		assert_int(replayed.world.ships[i].hp).is_equal(g.world.ships[i].hp)
		assert_bool(replayed.world.ships[i].hex == g.world.ships[i].hex).is_true()
