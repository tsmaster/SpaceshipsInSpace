extends GdUnitTestSuite
## The crew-on-grid engine (core/crew/skirmish.gd, design.md 3.9), on the raider
## layout with hand-placed crew.

var s: Skirmish
var me: Skirmish.Unit
var foe: Skirmish.Unit

## The door from the airlock (left) to the hold (right).
const A := Vector2i(1, 2)
const B := Vector2i(2, 2)


func before_test() -> void:
	s = Skirmish.new()
	s.layout = ShipLayout.load_file("res://data/ships/raider_interior.json")
	me = s.add_unit("Me", 0, A)
	foe = s.add_unit("Foe", 1, Vector2i(4, 2))
	s.begin(1)


func test_the_first_side_has_action_points() -> void:
	assert_int(me.ap).is_equal(Skirmish.AP_PER_TURN)
	assert_int(foe.ap).is_equal(0)
	assert_bool(s.can_act(foe)).is_false()


func test_a_closed_door_blocks_movement_and_sight() -> void:
	assert_bool(s.passable(A, B)).is_false()
	assert_bool(s.reachable(me).has(B)).is_false()
	assert_bool(s.line_of_sight(me.cell, foe.cell)).is_false()
	assert_bool(s.can_shoot(me, foe)).is_false()


func test_opening_a_door_costs_a_point_and_lets_you_see_through() -> void:
	assert_bool(s.use_door(me, A, B)).is_true()
	assert_int(me.ap).is_equal(Skirmish.AP_PER_TURN - Skirmish.DOOR_COST)
	assert_bool(s.line_of_sight(me.cell, foe.cell)).is_true()
	assert_bool(s.reachable(me).has(B)).is_true()
	assert_bool(foe.alerted).is_true()
	assert_bool(s.use_door(me, A, B)).is_true()  # and shut it again
	assert_bool(s.line_of_sight(me.cell, foe.cell)).is_false()


func test_a_door_can_only_be_worked_from_beside_it() -> void:
	me.cell = Vector2i(0, 2)
	assert_bool(s.use_door(me, A, B)).is_false()


func test_walls_block_sight_between_rooms() -> void:
	assert_bool(s.line_of_sight(Vector2i(5, 0), Vector2i(5, 3))).is_false()
	assert_bool(s.line_of_sight(Vector2i(2, 1), Vector2i(4, 4))).is_true()  # across the hold


func test_sight_is_the_same_both_ways() -> void:
	s.use_door(me, A, B)
	var cells: Array[Vector2i] = []
	for room: ShipLayout.Room in s.layout.rooms.values():
		cells.append_array(room.cells())
	for a in cells:
		for b in cells:
			assert_bool(s.line_of_sight(a, b) == s.line_of_sight(b, a)).is_true()


func test_moving_costs_a_point_a_cell_and_crew_block_the_way() -> void:
	s.use_door(me, A, B)
	var friend := s.add_unit("Friend", 0, B)
	assert_bool(s.reachable(me).has(B)).is_false()
	friend.cell = Vector2i(0, 2)
	assert_bool(s.move(me, Vector2i(3, 2))).is_true()
	assert_int(me.ap).is_equal(Skirmish.AP_PER_TURN - 1 - 2)
	assert_bool(s.move(me, Vector2i(2, 4))).is_false()  # too far for what is left


func test_shooting_spends_points_and_logs_the_roll() -> void:
	s.use_door(me, A, B)
	var need := s.shot_need(me, foe)
	assert_bool(s.shoot(me, foe)).is_true()
	assert_int(me.ap).is_equal(1)
	var shot: Dictionary = s.events.filter(func(e: Dictionary) -> bool: return e["type"] == "shot")[0]
	assert_int(shot["need"]).is_equal(need)
	assert_int(foe.hp).is_equal(foe.max_hp - (me.gun_damage if shot["hit"] else 0))
	assert_bool(s.shoot(me, foe)).is_false()  # one point left


func test_farther_shots_are_harder() -> void:
	var near := s.shot_need(me, foe)
	foe.cell = Vector2i(9, 2)
	assert_int(s.shot_need(me, foe)).is_greater(near)


func test_melee_needs_an_open_way_between_neighbors() -> void:
	foe.cell = B
	assert_bool(s.can_melee(me, foe)).is_false()
	s.use_door(me, A, B)
	assert_bool(s.can_melee(me, foe)).is_true()


func test_the_fallen_do_not_block_and_the_last_side_standing_wins() -> void:
	s._damage(foe, 99)
	assert_object(s.unit_at(foe.cell)).is_null()
	assert_int(s.phase).is_equal(Skirmish.Phase.OVER)
	assert_int(s.winner).is_equal(0)


func test_ending_the_turn_passes_the_points_across() -> void:
	s.end_turn()
	assert_int(s.side).is_equal(1)
	assert_int(foe.ap).is_equal(Skirmish.AP_PER_TURN)
	s.end_turn()
	assert_int(s.turn).is_equal(2)
	assert_int(me.ap).is_equal(Skirmish.AP_PER_TURN)


func test_an_unwary_defender_stays_put() -> void:
	s.end_turn()
	var at := foe.cell
	s.ai_turn()
	assert_bool(foe.cell == at).is_true()


func test_the_computer_opens_a_door_with_an_enemy_right_behind_it() -> void:
	foe.cell = B
	foe.alerted = true
	s.end_turn()
	assert_bool(s.ai_action(foe)).is_true()
	assert_bool(s.is_open(A, B)).is_true()


func test_a_guard_stays_in_its_room() -> void:
	foe.guard = true
	foe.alerted = true
	foe.gun_range = 0
	s.use_door(me, A, B)
	s.end_turn()
	s.ai_turn()
	assert_str(s.layout.room_at(foe.cell).id).is_equal("hold")


## Hurt the foe to its flee point, with the alarm in the far corner of the bridge.
func _hurt_runner() -> void:
	s.has_alarm = true
	s.alarm_cell = Vector2i(9, 2)
	foe.flee_at = 2
	foe.alerted = true
	s._damage(foe, foe.max_hp - 2)


func test_a_badly_hurt_crew_member_falls_back() -> void:
	_hurt_runner()
	assert_bool(foe.hurt()).is_true()
	assert_str(s.events[-1]["type"]).is_equal("falls_back")


func test_the_alarm_wakes_everyone_who_then_waits_a_turn() -> void:
	_hurt_runner()
	var sleeper := s.add_unit("Sleeper", 1, Vector2i(5, 0))
	foe.cell = Vector2i(8, 2)
	s.use_door(me, A, B)
	s.end_turn()
	assert_bool(s.sound_alarm(foe)).is_true()
	assert_bool(sleeper.alerted).is_true()
	assert_int(sleeper.ap).is_equal(0)
	assert_int(foe.ap).is_equal(Skirmish.AP_PER_TURN - Skirmish.ALARM_COST)
	assert_bool(s.sound_alarm(foe)).is_false()  # only once


func test_the_alarm_is_out_of_reach_through_a_wall_or_for_boarders() -> void:
	_hurt_runner()
	foe.cell = Vector2i(9, 1)  # the weapons room, wall between
	me.cell = Vector2i(8, 2)
	assert_bool(s.can_sound_alarm(me)).is_false()
	s.end_turn()
	assert_bool(s.can_sound_alarm(foe)).is_false()


func test_a_runner_shuts_doors_behind_and_reaches_the_alarm() -> void:
	_hurt_runner()
	var door_a := Vector2i(4, 2)
	var door_b := Vector2i(5, 2)
	for i in 4:
		if s.alarm_raised:
			break
		s.end_turn()
		s.ai_turn()
	assert_bool(s.alarm_raised).is_true()
	assert_str(s.layout.room_at(foe.cell).id).is_equal("bridge")
	assert_bool(s.is_open(door_a, door_b)).is_false()
	var shut := s.events.filter(func(e: Dictionary) -> bool: return e["type"] == "door" and not e["open"])
	assert_int(shut.size()).is_greater_equal(1)


func test_a_cornered_runner_fights_where_it_stands() -> void:
	_hurt_runner()
	foe.cell = Vector2i(2, 2)
	me.cell = Vector2i(3, 2)
	var others := [Vector2i(2, 1), Vector2i(2, 3)]
	for i in others.size():
		s.add_unit("Block %d" % i, 0, others[i])
	s.end_turn()
	var at := foe.cell
	assert_bool(s.ai_action(foe)).is_true()
	assert_bool(foe.cell == at).is_true()
	assert_str(s.events.filter(func(e: Dictionary) -> bool: return e.has("target"))[-1]["unit"]).is_equal("Foe")


func test_a_hurt_guard_stays_but_sounds_an_alarm_beside_it() -> void:
	s.has_alarm = true
	s.alarm_cell = Vector2i(9, 2)
	foe.cell = Vector2i(9, 3)
	foe.guard = true
	foe.flee_at = 2
	foe.alerted = true
	s._damage(foe, foe.max_hp - 1)
	s.end_turn()
	s.ai_turn()
	assert_bool(s.alarm_raised).is_true()
	assert_bool(foe.cell == Vector2i(9, 3)).is_true()


func test_the_dying_do_not_fall_back() -> void:
	s.add_unit("Other", 1, Vector2i(5, 0))
	foe.flee_at = 2
	s._damage(foe, 99)
	assert_bool(s.events.any(func(e: Dictionary) -> bool: return e["type"] == "falls_back")).is_false()
