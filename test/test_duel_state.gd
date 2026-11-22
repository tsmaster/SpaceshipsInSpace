extends GdUnitTestSuite

var duel: DuelState
var me: SandboxState.Ship
var foe: SandboxState.Ship


func before_test() -> void:
	duel = DuelState.make_default(7, 0)
	me = duel.world.ships[0]
	foe = duel.world.ships[1]


func _straight(ship: SandboxState.Ship, n: int) -> Array:
	var steps := []
	var h := ship.hex
	for i in n:
		h = Hex.neighbor(h, ship.facing)
		steps.append({"hex": h, "facing": ship.facing, "turned": false})
	return steps


func test_the_game_starts_on_the_players_move() -> void:
	assert_int(duel.phase).is_equal(DuelState.Phase.MOVE)
	assert_object(duel.active).is_same(me)


func test_throttle_moves_one_step_and_respects_limits() -> void:
	assert_array(duel.throttle_options(me)).is_equal([2, 3, 4])
	me.strain = 1
	assert_array(duel.throttle_options(me)).is_equal([2, 3])
	me.throttle = 1
	me.strain = 0
	assert_array(duel.throttle_options(me)).is_equal([0, 1, 2])


func test_a_wreck_blocks_its_hex_but_not_the_line_of_fire() -> void:
	var spot := Hex.neighbor(me.hex, me.facing)
	var third := SandboxState.Ship.new("Third", 1, "wedge", spot, 0)
	duel.world.ships.append(third)
	assert_bool(duel.is_blocked(me, spot)).is_true()
	duel._damage(third, 100)
	assert_bool(third.alive).is_false()
	assert_object(duel.world.wreck_at(spot)).is_same(third)
	assert_object(duel.world.ship_at(spot)).is_null()
	assert_bool(duel.is_blocked(me, spot)).is_true()
	assert_bool(duel.world.is_occupied(spot)).is_true()
	for o in duel.step_options(me, me.hex, me.facing):
		assert_bool(o["hex"] == spot).is_false()
	# It does not hide a ship behind it.
	var line := Hex.line_clear(me.hex, Hex.neighbor(spot, me.facing), func(h: Vector2i) -> bool: return duel.world.bodies.any(func(b: SandboxState.Body) -> bool: return b.hex == h))
	assert_bool(line).is_true()


func test_a_ship_can_go_straight_or_turn_one_side() -> void:
	var opts := duel.step_options(me, me.hex, me.facing)
	assert_int(opts.size()).is_equal(3)
	var turned := opts.filter(func(o: Dictionary) -> bool: return o["turned"])
	assert_int(turned.size()).is_equal(2)


func test_planets_and_other_ships_block_movement() -> void:
	var planet := duel.world.bodies[0].hex
	assert_bool(duel.is_blocked(me, planet)).is_true()
	assert_bool(duel.is_blocked(me, foe.hex)).is_true()
	assert_bool(duel.is_blocked(me, Vector2i(-50, -50))).is_true()
	assert_bool(duel.is_blocked(me, me.hex)).is_false()


func test_turns_within_the_budget_are_not_stunts() -> void:
	me.turn_budget = 1
	var steps := [{"turned": true}, {"turned": false}]
	var info := duel.stunt_info(me, steps)
	assert_int(info["turns"]).is_equal(1)
	assert_int(info["extra"]).is_equal(0)
	assert_float(info["fail_chance"]).is_equal(0.0)


func test_extra_turns_are_a_risky_stunt() -> void:
	me.turn_budget = 1
	var info := duel.stunt_info(me, [{"turned": true}, {"turned": true}])
	assert_int(info["extra"]).is_equal(1)
	assert_int(info["difficulty"]).is_equal(7)
	# Skill 3: d10 + 3 must reach 7, so a roll of 1, 2 or 3 fails.
	assert_float(info["fail_chance"]).is_equal_approx(0.3, 0.0001)
	var worse := duel.stunt_info(me, [{"turned": true}, {"turned": true}, {"turned": true}])
	assert_float(worse["fail_chance"]).is_greater(info["fail_chance"])


func test_a_straight_move_updates_ship_and_throttle() -> void:
	var start := me.hex
	var steps := _straight(me, 3)
	assert_bool(duel.execute_move(steps, 3)).is_true()
	assert_int(Hex.distance(start, me.hex)).is_equal(3)
	assert_int(me.throttle).is_equal(3)
	assert_int(duel.phase).is_equal(DuelState.Phase.FIRE)


func test_illegal_moves_are_refused() -> void:
	assert_bool(duel.execute_move(_straight(me, 3), 4)).is_false()  # wrong length
	assert_bool(duel.execute_move(_straight(me, 5), 5)).is_false()  # speed jump
	var bad := _straight(me, 3)
	bad[1]["hex"] = bad[1]["hex"] + Vector2i(3, 0)  # teleport
	assert_bool(duel.execute_move(bad, 3)).is_false()
	assert_int(duel.phase).is_equal(DuelState.Phase.MOVE)


func test_the_move_is_logged_and_leaves_a_trail() -> void:
	var start := me.hex
	duel.execute_move(_straight(me, 2), 2)
	assert_int(duel.trails[me].size()).is_equal(3)
	assert_object(duel.trails[me][0]).is_equal(start)


func test_stunt_hazards_follow_the_pilot_check() -> void:
	# Force a stunt with no safe pilot: skill 0 and two extra turns.
	me.skill = 0
	me.turn_budget = 0
	me.hp = 100
	var failures := 0
	for seed_value in range(1, 40):
		var d := DuelState.make_default(seed_value, 0)
		var s := d.world.ships[0]
		s.skill = 0
		s.turn_budget = 0
		var f := Hex.rotate_facing(s.facing, 1)
		var steps := [{"hex": Hex.neighbor(s.hex, f), "facing": f, "turned": true}, {"hex": Hex.neighbor(Hex.neighbor(s.hex, f), f), "facing": f, "turned": false}]
		assert_bool(d.execute_move(steps, 2)).is_true()
		if d.log_lines.any(func(l: String) -> bool: return l.contains("hazard")):
			failures += 1
	# Difficulty 7, skill 0: fails on rolls 1..6 (60%), so both outcomes occur.
	assert_int(failures).is_greater(5)
	assert_int(failures).is_less(39)


func test_planets_block_line_of_sight() -> void:
	var planet := duel.world.bodies[0].hex
	var a := planet + Vector2i(-2, 0)
	var b := planet + Vector2i(2, 0)
	assert_bool(duel.has_line_of_sight(a, b)).is_false()
	assert_bool(duel.has_line_of_sight(a, a + Vector2i(0, 2))).is_true()


func test_close_and_skilled_shots_are_easier() -> void:
	foe.hex = me.hex + Vector2i(2, 0)
	var near := duel.hit_need(me, foe)
	foe.hex = me.hex + Vector2i(5, 0)
	assert_int(duel.hit_need(me, foe)).is_greater(near)
	var before := duel.hit_need(me, foe)
	me.skill += 1
	assert_int(duel.hit_need(me, foe)).is_equal(before - 1)


func test_targets_need_range() -> void:
	assert_array(duel.targets_for(me)).is_empty()  # 12 hexes apart
	foe.hex = me.hex + Vector2i(0, 3)
	assert_array(duel.targets_for(me)).contains_exactly([foe])
	me.jammed = true
	assert_array(duel.targets_for(me)).is_empty()


func test_firing_ends_the_turn_and_passes_to_the_other_side() -> void:
	foe.hex = me.hex + Vector2i(0, 3)
	duel.execute_move(_straight(me, 2), 2)
	foe.hex = me.hex + Vector2i(0, 3)
	assert_bool(duel.fire(foe)).is_true()
	assert_object(duel.active).is_same(foe)
	assert_int(duel.phase).is_equal(DuelState.Phase.MOVE)


func test_holding_fire_also_passes_the_turn() -> void:
	duel.execute_move(_straight(me, 2), 2)
	assert_bool(duel.skip_fire()).is_true()
	assert_object(duel.active).is_same(foe)


func test_a_destroyed_ship_ends_the_battle() -> void:
	foe.hp = 1
	duel.execute_move(_straight(me, 2), 2)
	foe.hex = me.hex + Vector2i(0, 1)
	me.skill = 10  # needs 2: try seeds until one hits
	var hit := false
	for i in 30:
		if duel.phase != DuelState.Phase.FIRE:
			break
		duel.fire(foe)
		hit = not foe.alive
		if not hit:
			# the miss passed the turn; hand it back to the player to try again
			duel.skip_fire()
			duel.execute_move(duel.ai_plan(me)["steps"], duel.ai_plan(me)["speed"])
	assert_bool(foe.alive).is_false()
	assert_int(duel.phase).is_equal(DuelState.Phase.OVER)
	assert_int(duel.winner).is_equal(0)


func test_the_computer_plans_a_legal_safe_move() -> void:
	duel.execute_move(_straight(me, 2), 2)
	duel.skip_fire()
	var plan := duel.ai_plan(foe)
	assert_bool(duel.is_valid_move(foe, plan["steps"], plan["speed"])).is_true()
	assert_int(duel.stunt_info(foe, plan["steps"])["extra"]).is_equal(0)


func test_the_computer_closes_the_distance() -> void:
	duel.execute_move(_straight(me, 2), 2)
	duel.skip_fire()
	var before := Hex.distance(foe.hex, me.hex)
	duel.ai_move()
	assert_int(Hex.distance(foe.hex, me.hex)).is_less(before)


func test_two_computer_pilots_finish_a_battle() -> void:
	for seed_value in [1, 2, 3]:
		var d := DuelState.make_default(seed_value)
		var guard := 0
		while d.phase != DuelState.Phase.OVER and guard < 200:
			d.ai_move()
			d.ai_fire()
			guard += 1
		assert_int(d.phase).is_equal(DuelState.Phase.OVER)


func test_shooting_from_behind_is_easier() -> void:
	foe.hex = me.hex + Vector2i(0, 4)
	foe.facing = 0
	# Straight behind a ship facing east is due west of it.
	me.hex = foe.hex + Vector2i(-3, 0)
	var astern := duel.hit_need(me, foe)
	me.hex = foe.hex + Vector2i(3, 0)  # in front of it
	var ahead := duel.hit_need(me, foe)
	assert_int(ahead - astern).is_equal(DuelState.TAIL_BONUS_ASTERN)


func test_tail_bonus_is_smaller_off_to_the_quarter_and_zero_beside() -> void:
	var at := Vector2i(0, 0)
	assert_int(duel.tail_bonus(Vector2i(-3, 0), at, 0)).is_equal(DuelState.TAIL_BONUS_ASTERN)
	assert_int(duel.tail_bonus(Vector2i(-3, 3), at, 0)).is_equal(DuelState.TAIL_BONUS_QUARTER)
	assert_int(duel.tail_bonus(Vector2i(-1, 2), at, 0)).is_equal(0)  # square abeam
	assert_int(duel.tail_bonus(Vector2i(0, 3), at, 0)).is_equal(0)  # forward of the beam
	assert_int(duel.tail_bonus(Vector2i(3, 0), at, 0)).is_equal(0)  # head on


func test_asteroids_are_scattered_on_empty_hexes_away_from_ships() -> void:
	var d := DuelState.make_default(5, 8)
	var rocks := d.world.bodies.filter(func(b: SandboxState.Body) -> bool: return b.kind == "asteroid")
	assert_int(rocks.size()).is_equal(8)
	var seen := {}
	for r in rocks:
		assert_bool(d.world.map.contains(r.hex)).is_true()
		assert_bool(seen.has(r.hex)).is_false()
		seen[r.hex] = true
		for b in d.world.bodies:
			if b.kind != "asteroid":
				assert_bool(b.hex == r.hex).is_false()
		for ship in d.world.ships:
			assert_int(Hex.distance(r.hex, ship.hex)).is_greater(DuelState.ASTEROID_KEEP_CLEAR)


func test_the_same_seed_gives_the_same_asteroid_field() -> void:
	var a := DuelState.make_default(9, 6)
	var b := DuelState.make_default(9, 6)
	var c := DuelState.make_default(10, 6)
	var hexes := func(d: DuelState) -> Array:
		return d.world.bodies.map(func(x: SandboxState.Body) -> Vector2i: return x.hex)
	assert_array(hexes.call(a)).is_equal(hexes.call(b))
	assert_array(hexes.call(a)).is_not_equal(hexes.call(c))


func test_asteroids_block_movement_and_the_line_of_fire() -> void:
	var d := DuelState.make_default(1, 0)
	var rock := Vector2i(0, 0)
	d.world.bodies.append(SandboxState.Body.new("asteroid", rock))
	assert_bool(d.is_blocked(d.world.ships[0], rock)).is_true()
	assert_bool(d.has_line_of_sight(Vector2i(-2, 0), Vector2i(2, 0))).is_false()


func test_asteroids_are_in_the_battle_log() -> void:
	var d := DuelState.make_default(5, 4)
	var rocks: Array = d.events[0]["bodies"].filter(func(b: Dictionary) -> bool: return b["kind"] == "asteroid")
	assert_int(rocks.size()).is_equal(4)
	assert_int(d.events[0]["asteroid_count"]).is_equal(4)


func test_a_ship_can_drop_to_speed_zero_and_hold_position() -> void:
	me.throttle = 1
	assert_array(duel.throttle_options(me)).contains(0)
	var start := me.hex
	var facing := me.facing
	assert_bool(duel.execute_move([], 0)).is_true()
	assert_object(me.hex).is_equal(start)
	assert_int(me.facing).is_equal(facing)
	assert_int(me.throttle).is_equal(0)
	assert_int(duel.phase).is_equal(DuelState.Phase.FIRE)


func test_from_speed_zero_the_next_speed_is_zero_or_one() -> void:
	me.throttle = 0
	assert_array(duel.throttle_options(me)).is_equal([0, 1])


func test_speed_zero_needs_no_steps_and_a_step_is_not_allowed() -> void:
	me.throttle = 1
	assert_bool(duel.is_valid_move(me, [], 0)).is_true()
	assert_bool(duel.is_valid_move(me, _straight(me, 1), 0)).is_false()
	assert_bool(duel.is_valid_move(me, [], 1)).is_false()


func test_the_computer_sometimes_holds_position() -> void:
	# It holds when rocks leave it no good move, so this needs the default rocks.
	var holds := 0
	for seed_value in range(1, 201):
		var d := DuelState.make_default(seed_value)
		var guard := 0
		while d.phase != DuelState.Phase.OVER and guard < 200:
			d.ai_move()
			d.ai_fire()
			guard += 1
		holds += d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "move" and e["speed"] == 0).size()
	assert_int(holds).is_greater(0)


func test_a_stopped_ship_can_turn_in_place_to_any_facing() -> void:
	me.throttle = 1
	for f in range(6):
		var d := DuelState.make_default(7, 0)
		d.active.throttle = 1
		assert_bool(d.execute_move([], 0, f)).is_true()
		assert_int(d.active.facing).is_equal(f)
		assert_int(d.active.throttle).is_equal(0)
		assert_int(d.phase).is_equal(DuelState.Phase.FIRE)


func test_turning_in_place_is_free() -> void:
	me.throttle = 0
	var start := me.hex
	assert_bool(duel.execute_move([], 0, 3)).is_true()
	assert_vector(me.hex).is_equal(start)
	assert_int(me.strain).is_equal(0)
	var kinds := duel.events.map(func(e: Dictionary) -> String: return e["type"])
	assert_bool(kinds.has("stunt_check")).is_false()
	assert_bool(kinds.has("hazard")).is_false()


func test_turning_in_place_needs_speed_zero_and_a_real_facing() -> void:
	me.throttle = 2
	assert_bool(duel.execute_move(_straight(me, 2), 2, 3)).is_false()
	assert_int(me.facing).is_equal(0)
	me.throttle = 1
	assert_bool(duel.execute_move([], 0, 6)).is_false()
	assert_bool(duel.execute_move([], 0, -2)).is_false()
	assert_int(duel.phase).is_equal(DuelState.Phase.MOVE)


func test_not_turning_keeps_the_facing() -> void:
	me.throttle = 1
	me.facing = 4
	assert_bool(duel.execute_move([], 0)).is_true()
	assert_int(me.facing).is_equal(4)


func test_a_turn_in_place_is_logged_and_replays() -> void:
	# Slow down through legal moves (3 -> 2 -> 1 -> 0), the computer holding.
	for speed in [2, 1]:
		assert_bool(duel.execute_move(_straight(me, speed), speed)).is_true()
		duel.skip_fire()
		duel.hold_position()
		duel.skip_fire()
	assert_bool(duel.execute_move([], 0, 2)).is_true()
	var move: Dictionary = duel.events.filter(func(e: Dictionary) -> bool: return e["type"] == "move").back()
	assert_int(move["turn_to"]).is_equal(2)
	duel.skip_fire()
	var replayed := BattleReplay.run(duel.events)
	assert_object(replayed).is_not_null()
	assert_int(replayed.world.ships[0].facing).is_equal(2)
	assert_array(replayed.events).is_equal(duel.events)


func test_the_computer_turns_in_place_to_face_you() -> void:
	foe.max_speed = 0
	foe.min_speed = 0
	foe.throttle = 0
	foe.facing = 0
	me.hex = foe.hex + Vector2i(-3, 3)  # southwest of the computer's ship
	var plan := duel.ai_plan(foe)
	assert_int(plan["speed"]).is_equal(0)
	assert_int(plan["turn_to"]).is_equal(Hex.facing_toward(foe.hex, me.hex))


# -- Two-on-two: choosing who acts ------------------------------------------


## The two-on-two setup. Ships: 0 and 2 are the player's, 1 and 3 the computer's.
func _four_ships() -> DuelState:
	return DuelState.make_default(11, 0, 2)


func _fly_and_hold(d: DuelState) -> void:
	var ship := d.active
	var speed := d.throttle_options(ship)[0]
	assert_bool(d.execute_move(_straight(ship, speed), speed)).is_true()
	assert_bool(d.skip_fire()).is_true()


func test_a_side_starts_with_all_its_living_ships_waiting() -> void:
	var d := _four_ships()
	assert_array(d.unacted()).is_equal([d.world.ships[0], d.world.ships[2]])
	assert_object(d.active).is_same(d.world.ships[0])
	assert_bool(d.has_acted(d.world.ships[0])).is_false()


func test_the_player_may_choose_the_other_ship_first() -> void:
	var d := _four_ships()
	var second: SandboxState.Ship = d.world.ships[2]
	assert_bool(d.can_activate(second)).is_true()
	assert_bool(d.activate(second)).is_true()
	assert_object(d.active).is_same(second)
	assert_str(d.events[-1]["type"]).is_equal("activate")
	assert_str(d.events[-1]["ship"]).is_equal("Corsair II")


func test_choosing_the_active_ship_again_changes_nothing() -> void:
	var d := _four_ships()
	var count := d.events.size()
	assert_bool(d.activate(d.active)).is_true()
	assert_int(d.events.size()).is_equal(count)


func test_you_may_change_your_mind_before_moving() -> void:
	var d := _four_ships()
	d.activate(d.world.ships[2])
	assert_bool(d.activate(d.world.ships[0])).is_true()
	assert_object(d.active).is_same(d.world.ships[0])


func test_the_chosen_ship_acts_and_then_the_other_follows() -> void:
	var d := _four_ships()
	var first: SandboxState.Ship = d.world.ships[2]
	var other: SandboxState.Ship = d.world.ships[0]
	d.activate(first)
	_fly_and_hold(d)
	assert_bool(d.has_acted(first)).is_true()
	assert_bool(d.has_acted(other)).is_false()
	assert_object(d.active).is_same(other)
	assert_int(d.phase).is_equal(DuelState.Phase.MOVE)
	assert_int(d.side).is_equal(0)


func test_after_both_have_acted_the_other_side_goes() -> void:
	var d := _four_ships()
	d.activate(d.world.ships[2])
	_fly_and_hold(d)
	_fly_and_hold(d)
	assert_int(d.side).is_equal(1)
	assert_array(d.unacted()).is_equal([d.world.ships[1], d.world.ships[3]])
	assert_bool(d.has_acted(d.world.ships[0])).is_false()  # not their turn now


func test_no_switching_once_the_active_ship_has_moved() -> void:
	var d := _four_ships()
	var ship := d.active
	var speed := d.throttle_options(ship)[0]
	d.execute_move(_straight(ship, speed), speed)
	assert_int(d.phase).is_equal(DuelState.Phase.FIRE)
	assert_bool(d.can_activate(d.world.ships[2])).is_false()
	assert_bool(d.activate(d.world.ships[2])).is_false()
	assert_object(d.active).is_same(ship)


func test_you_cannot_pick_a_ship_that_has_acted_or_belongs_to_the_enemy() -> void:
	var d := _four_ships()
	var first := d.active
	_fly_and_hold(d)
	assert_bool(d.can_activate(first)).is_false()  # already acted
	assert_bool(d.can_activate(d.world.ships[1])).is_false()  # enemy ship
	assert_bool(d.activate(d.world.ships[1])).is_false()


func test_a_destroyed_ship_cannot_be_chosen_and_does_not_act() -> void:
	var d := _four_ships()
	var lost: SandboxState.Ship = d.world.ships[2]
	lost.alive = false
	lost.hp = 0
	assert_bool(d.can_activate(lost)).is_false()
	_fly_and_hold(d)
	assert_int(d.side).is_equal(1)  # the only living ship has acted


func test_a_ship_lost_before_its_turn_is_skipped_for_the_rest_of_the_side() -> void:
	var d := _four_ships()
	d.activate(d.world.ships[0])
	var ship := d.active
	var speed := d.throttle_options(ship)[0]
	d.execute_move(_straight(ship, speed), speed)
	d.world.ships[2].alive = false  # shot down by the enemy's reply elsewhere
	d.skip_fire()
	assert_int(d.side).is_equal(1)


func test_a_duel_with_one_ship_each_is_unchanged() -> void:
	assert_array(duel.unacted()).is_equal([me])
	assert_bool(duel.activate(me)).is_true()
	assert_bool(duel.activate(foe)).is_false()


# -- Two-on-two: setup and the computer's choices ---------------------------


func _put(ship: SandboxState.Ship, col: int, row: int, facing: int) -> void:
	ship.hex = HexMap.offset_to_axial(col, row)
	ship.facing = facing


func test_the_roll_needed_grows_by_three_quarters_of_a_point_per_hex() -> void:
	# Starling (skill 3) shooting a target facing away from the shot (no tail
	# bonus): need = 2 + round(0.75 * (distance - 1)).
	var shooter := SandboxState.Ship.new("A", 0, "arrow", HexMap.offset_to_axial(0, 5), 0)
	shooter.skill = 3
	var target := SandboxState.Ship.new("B", 1, "wedge", HexMap.offset_to_axial(0, 5), 0)
	var expected := {1: 2, 2: 3, 3: 4, 4: 4, 5: 5, 6: 6, 7: 7, 8: 7}
	for d in expected:
		target.hex = shooter.hex + Vector2i(d, 0)
		target.facing = 3  # nose toward the shooter: no tail bonus
		assert_int(duel.hit_need(shooter, target)).is_equal(expected[d])


func test_two_on_two_gives_each_side_one_of_each_ship() -> void:
	var d := _four_ships()
	var names := d.world.ships.map(func(sh: SandboxState.Ship) -> String: return sh.name)
	assert_array(names).is_equal(["Starling", "Corsair", "Corsair II", "Starling II"])
	var teams := d.world.ships.map(func(sh: SandboxState.Ship) -> int: return sh.team)
	assert_array(teams).is_equal([0, 1, 0, 1])
	var hexes := {}
	for sh in d.world.ships:
		assert_bool(d.world.map.contains(sh.hex)).is_true()
		hexes[sh.hex] = true
	assert_int(hexes.size()).is_equal(4)
	# Each side fields a Starling and a Corsair.
	assert_int(d.world.ships[3].max_speed).is_equal(d.world.ships[0].max_speed)
	assert_int(d.world.ships[2].hp).is_equal(d.world.ships[1].hp)


func test_the_one_on_one_ships_start_in_columns_1_and_15() -> void:
	assert_int(duel.world.ships.size()).is_equal(2)
	assert_vector(duel.world.ships[0].hex).is_equal(HexMap.offset_to_axial(1, 5))
	assert_vector(duel.world.ships[1].hex).is_equal(HexMap.offset_to_axial(15, 5))


## Our two ships close in on two enemies, all in range and in the clear.
func _skirmish() -> DuelState:
	var d := _four_ships()
	_put(d.world.ships[0], 5, 5, 0)  # Starling
	_put(d.world.ships[2], 5, 8, 0)  # Corsair II (yours)
	_put(d.world.ships[1], 8, 5, 3)  # Corsair, 3 hexes from Starling
	_put(d.world.ships[3], 9, 6, 3)  # Starling II
	return d


func test_focus_goes_to_the_enemy_with_the_least_hull() -> void:
	var d := _skirmish()
	d.world.ships[1].hp = 8
	d.world.ships[3].hp = 4
	assert_object(d.focus_target(d.world.ships[0])).is_same(d.world.ships[3])
	assert_object(d.focus_target(d.world.ships[2])).is_same(d.world.ships[3])


func test_equal_hull_falls_back_to_the_nearer_enemy() -> void:
	var d := _skirmish()
	d.world.ships[3].hp = d.world.ships[1].hp  # the hulls differ by type
	assert_object(d.focus_target(d.world.ships[0])).is_same(d.world.ships[1])


func test_an_enemy_on_our_tail_comes_before_a_weaker_one() -> void:
	var d := _skirmish()
	_put(d.world.ships[0], 8, 5, 0)  # facing east
	_put(d.world.ships[1], 6, 5, 0)  # Corsair directly astern, 2 hexes behind
	_put(d.world.ships[3], 11, 5, 3)  # Starling II ahead, nearly dead
	d.world.ships[3].hp = 2
	assert_int(d.tail_bonus(d.world.ships[1].hex, d.world.ships[0].hex, d.world.ships[0].facing)).is_greater(0)
	assert_object(d.focus_target(d.world.ships[0])).is_same(d.world.ships[1])


func test_a_wingman_too_far_off_to_help_does_not_chase_the_tailer() -> void:
	var d := _skirmish()
	_put(d.world.ships[1], 6, 5, 0)  # Corsair flying east
	_put(d.world.ships[0], 4, 5, 0)  # Starling right behind it: tailing
	_put(d.world.ships[3], 16, 9, 3)  # Starling II, far from the tailer
	_put(d.world.ships[2], 14, 9, 0)  # Corsair II (yours), in Starling II's range and nearly dead
	d.world.ships[2].hp = 2
	var wingman := d.world.ships[3]
	var reach := d.throttle_options(wingman)[-1] + wingman.gun_range
	assert_int(d.tail_bonus(d.world.ships[0].hex, d.world.ships[1].hex, d.world.ships[1].facing)).is_greater(0)
	assert_int(Hex.distance(wingman.hex, d.world.ships[0].hex)).is_greater(reach)
	assert_object(d.focus_target(d.world.ships[1])).is_same(d.world.ships[0])  # the tailed ship turns on it
	assert_object(d.focus_target(wingman)).is_same(d.world.ships[2])  # the wingman cannot help


func test_a_wingman_in_reach_peels_off_to_the_tailer() -> void:
	var d := _skirmish()
	_put(d.world.ships[1], 8, 5, 0)
	_put(d.world.ships[0], 6, 5, 0)
	_put(d.world.ships[3], 11, 8, 3)  # within a move and a shot of the tailer
	_put(d.world.ships[2], 9, 8, 0)  # ahead of the wingman, not behind it
	d.world.ships[2].hp = 2  # a weaker target is also in sight
	var wingman := d.world.ships[3]
	assert_int(Hex.distance(wingman.hex, d.world.ships[0].hex)).is_less_equal(d.throttle_options(wingman)[-1] + wingman.gun_range)
	assert_bool(d.can_see(wingman, d.world.ships[2])).is_true()
	assert_int(d.tail_bonus(d.world.ships[2].hex, wingman.hex, wingman.facing)).is_equal(0)
	assert_object(d.focus_target(wingman)).is_same(d.world.ships[0])


func test_with_no_enemy_in_sight_the_weakest_overall_is_the_focus() -> void:
	var d := _four_ships()
	d.world.ships[3].hp = 3
	assert_object(d.focus_target(d.world.ships[0])).is_same(d.world.ships[3])


func test_focus_with_one_enemy_is_that_enemy() -> void:
	assert_object(duel.focus_target(me)).is_same(foe)
	assert_object(duel.focus_target(foe)).is_same(me)


func test_the_computer_sends_its_most_exposed_ship_first() -> void:
	var d := _skirmish()
	d._begin_side(1)
	# Corsair is 3 from Starling; Starling II is 3 from Starling too but farther
	# from the other ship. Pull Starling II back so Corsair is clearly nearest.
	_put(d.world.ships[3], 12, 6, 3)
	assert_object(d.ai_pick_next()).is_same(d.world.ships[1])
	_put(d.world.ships[1], 13, 4, 3)
	_put(d.world.ships[3], 7, 5, 3)  # now Starling II is the one in the thick of it
	assert_object(d.ai_pick_next()).is_same(d.world.ships[3])


func test_ai_move_takes_the_picked_ship_and_logs_the_choice() -> void:
	var d := _skirmish()
	d._begin_side(1)
	_put(d.world.ships[1], 13, 4, 3)
	_put(d.world.ships[3], 7, 5, 3)
	d.ai_move()
	assert_str(d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "move")[-1]["ship"]).is_equal("Starling II")
	assert_str(d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "activate")[-1]["ship"]).is_equal("Starling II")


func test_ai_fires_at_the_focus_target_when_it_can() -> void:
	var d := _skirmish()
	d.world.ships[1].hp = 8
	d.world.ships[3].hp = 4  # Starling II is the weaker, and farther, target
	d.phase = DuelState.Phase.FIRE
	d.ai_fire()
	assert_str(d.events[-1]["target"]).is_equal("Starling II")


func test_ai_shoots_what_it_can_when_the_focus_is_out_of_its_reach() -> void:
	var d := _skirmish()
	_put(d.world.ships[3], 15, 8, 3)  # Starling II out of range of everyone
	d.world.ships[3].hp = 1
	_put(d.world.ships[0], 9, 3, 0)
	_put(d.world.ships[2], 8, 5, 0)
	_put(d.world.ships[1], 12, 5, 3)
	d.world.ships[0].jammed = false
	d._begin_side(0)
	d.phase = DuelState.Phase.FIRE
	d.ai_fire()
	assert_str(d.events[-1]["type"]).is_not_equal("hold_fire")


func test_two_on_two_computer_battles_finish_and_replay_exactly() -> void:
	for seed_value in range(1, 16):
		var d := DuelState.make_default(seed_value, 6, 2)
		var guard := 0
		while d.phase != DuelState.Phase.OVER and guard < 600:
			d.ai_move()
			if d.phase == DuelState.Phase.FIRE:
				d.ai_fire()
			guard += 1
		assert_int(d.phase).is_equal(DuelState.Phase.OVER)
		var replayed := BattleReplay.run(d.events)
		assert_object(replayed).is_not_null()
		for i in d.world.ships.size():
			assert_vector(replayed.world.ships[i].hex).is_equal(d.world.ships[i].hex)
			assert_int(replayed.world.ships[i].hp).is_equal(d.world.ships[i].hp)
		assert_int(replayed.winner).is_equal(d.winner)
