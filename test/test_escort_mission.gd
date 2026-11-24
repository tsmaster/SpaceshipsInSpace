extends GdUnitTestSuite
## The convoy escort mission (core/mission/escort_mission.gd, design.md 3.7).

var d: DuelState
var m: EscortMission
var me: SandboxState.Ship
var freighter: SandboxState.Ship


func before_test() -> void:
	d = EscortMission.make(5, 0)
	m = d.mission as EscortMission
	me = m.player(d)
	freighter = m.freighter(d)


## The player's turn: hold position and fire, so the freighter flies.
func _pass_turn() -> void:
	d.hold_position()
	d.skip_fire()


func test_the_mission_starts_with_an_escort_and_a_freighter() -> void:
	assert_str(d.events[0]["mission"]).is_equal("escort")
	assert_int(d.world.ships.size()).is_equal(2)
	assert_bool(freighter.autopilot).is_true()
	assert_bool(freighter.vip).is_true()
	assert_int(freighter.team).is_equal(0)
	assert_object(d.active).is_same(me)


func test_the_player_never_gets_to_choose_the_freighter() -> void:
	assert_int(d.unacted().size()).is_equal(1)
	assert_bool(d.can_activate(freighter)).is_false()


func test_the_freighter_flies_east_after_the_player_acts() -> void:
	var start := freighter.hex
	_pass_turn()
	assert_bool(freighter.hex != start).is_true()
	assert_int(HexMap.axial_to_offset(freighter.hex).x).is_greater(HexMap.axial_to_offset(start).x)
	assert_int(d.turn).is_equal(2)
	assert_object(d.active).is_same(me)


func test_the_freighter_does_not_fire() -> void:
	_pass_turn()
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "fire" and e["ship"] == "Freighter")).is_false()


func test_raiders_arrive_at_the_start_of_their_round() -> void:
	var first := m.waves[0]
	while d.turn < first.turn - 1:
		_pass_turn()
	assert_int(d.world.ships.size()).is_equal(2)
	assert_int(m.next_wave_in(d)).is_equal(1)
	_pass_turn()
	assert_int(d.turn).is_equal(first.turn)
	var raiders := d.world.ships.filter(func(s: SandboxState.Ship) -> bool: return s.team == 1)
	assert_int(raiders.size()).is_equal(1)
	assert_object(d.active).is_same(me)  # the player moves before they can fire


func test_raiders_go_after_the_freighter_first() -> void:
	me.hex = HexMap.offset_to_axial(2, 1)
	freighter.hex = HexMap.offset_to_axial(8, 6)
	var raider := SandboxState.Ship.new("Raider", 1, "wedge", HexMap.offset_to_axial(11, 6), 3)
	raider.apply_stats(SandboxState.load_ship_stats()["Corsair"])
	d.world.ships.append(raider)
	assert_object(d.focus_target(raider)).is_same(freighter)


func test_reaching_the_exit_column_wins() -> void:
	freighter.hex = HexMap.offset_to_axial(15, 6)
	freighter.facing = 0
	freighter.throttle = 1
	_pass_turn()
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(0)


func test_losing_the_freighter_loses() -> void:
	d._damage(freighter, 99)
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(1)


func test_losing_your_ship_loses() -> void:
	d._damage(me, 99)
	assert_int(d.phase).is_equal(DuelState.Phase.OVER)
	assert_int(d.winner).is_equal(1)


func test_a_boxed_in_freighter_holds_instead_of_crashing() -> void:
	# Wrecks in all three hexes ahead of it.
	for f in [0, 1, 5]:
		var wreck := SandboxState.Ship.new("Wreck %d" % f, 1, "wedge", Hex.neighbor(freighter.hex, f), 0)
		wreck.alive = false
		wreck.hp = 0
		d.world.ships.append(wreck)
	var start := freighter.hex
	_pass_turn()
	assert_bool(freighter.hex == start).is_true()
	assert_int(d.turn).is_equal(2)


func test_an_escort_battle_replays_exactly() -> void:
	var g := EscortMission.make(9, 0)
	var guard := 0
	while g.phase != DuelState.Phase.OVER and guard < 200:
		g.ai_move()
		g.ai_fire()
		guard += 1
	var replayed := BattleReplay.run(g.events)
	assert_object(replayed).is_not_null()
	assert_int(replayed.turn).is_equal(g.turn)
	assert_int(replayed.winner).is_equal(g.winner)
	for i in g.world.ships.size():
		assert_int(replayed.world.ships[i].hp).is_equal(g.world.ships[i].hp)
		assert_bool(replayed.world.ships[i].hex == g.world.ships[i].hex).is_true()


func test_the_start_event_records_where_the_waves_come_from() -> void:
	assert_int(d.events[0]["waves"].size()).is_equal(3)


func test_a_plain_duel_ignores_autopilots() -> void:
	var g := DuelState.make_default(1, 0, 2)
	assert_bool(g.world.ships.any(func(s: SandboxState.Ship) -> bool: return s.autopilot or s.vip)).is_false()
