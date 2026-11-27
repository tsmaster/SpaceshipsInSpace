extends GdUnitTestSuite
## The boarding mission (core/crew/boarding_action.gd, design.md 3.9).

var b: BoardingAction


func before_test() -> void:
	b = BoardingAction.make(5)


func test_the_party_starts_in_the_airlock() -> void:
	assert_int(b.living(0).size()).is_equal(3)
	assert_int(b.living(1).size()).is_equal(5)
	for u in b.living(0):
		assert_str(b.layout.room_at(u.cell).id).is_equal("airlock")


func test_every_crew_member_starts_on_their_own_cell_aboard() -> void:
	var seen := {}
	for u in b.units:
		assert_bool(b.layout.is_walkable(u.cell)).is_true()
		assert_bool(seen.has(u.cell)).is_false()
		seen[u.cell] = true


func test_holding_the_bridge_at_the_end_of_your_turn_wins() -> void:
	for u in b.living(1):
		if b.layout.room_at(u.cell).id == "bridge":
			u.alive = false
	b.living(0)[0].cell = Vector2i(8, 2)
	b.end_turn()
	assert_int(b.winner).is_equal(0)


func test_a_defender_on_the_bridge_contests_it() -> void:
	b.living(0)[0].cell = Vector2i(8, 2)
	b.end_turn()
	assert_int(b.phase).is_equal(Skirmish.Phase.PLAY)


func test_taking_too_long_fails() -> void:
	var guard := 0
	while b.phase == Skirmish.Phase.PLAY and guard < 60:
		b.end_turn()
		guard += 1
	assert_int(b.winner).is_equal(1)
	assert_int(b.turn).is_equal(b.turn_limit + 1)


func test_computer_battles_finish_and_repeat_with_the_seed() -> void:
	for seed_value in range(1, 11):
		var runs: Array = []
		for i in 2:
			var g := BoardingAction.make(seed_value)
			var guard := 0
			while g.phase == Skirmish.Phase.PLAY and guard < 60:
				g.ai_turn()
				guard += 1
			assert_int(g.phase).is_equal(Skirmish.Phase.OVER)
			runs.append(g.events)
		assert_str(str(runs[0])).is_equal(str(runs[1]))


func test_a_logged_fight_replays_exactly() -> void:
	var alarms := 0
	for seed_value in range(1, 13):
		var g := BoardingAction.make(seed_value)
		var guard := 0
		while g.phase == Skirmish.Phase.PLAY and guard < 60:
			g.ai_turn()
			guard += 1
		var log_file := BattleLogFile.open_new("user://test_logs", seed_value, "boarding")
		for e in g.events:
			log_file.write_event(e)
		log_file.close()
		var replayed := BoardingAction.replay(BattleLogFile.read_events(log_file.path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(log_file.path))
		assert_object(replayed).is_not_null()
		alarms += 1 if g.alarm_raised else 0
		assert_bool(replayed.alarm_raised == g.alarm_raised).is_true()
		assert_int(replayed.winner).is_equal(g.winner)
		for i in g.units.size():
			assert_int(replayed.units[i].hp).is_equal(g.units[i].hp)
			assert_bool(replayed.units[i].cell == g.units[i].cell).is_true()
	assert_int(alarms).is_greater(0)  # so replaying one has been tried


func test_the_raiders_have_an_alarm_on_the_bridge() -> void:
	assert_bool(b.has_alarm).is_true()
	assert_str(b.layout.room_at(b.alarm_cell).id).is_equal("bridge")
	for u in b.living(1):
		assert_int(u.flee_at).is_equal(2)
	for u in b.living(0):
		assert_int(u.flee_at).is_equal(0)


func test_leaving_a_fight_unfinished_is_logged_once() -> void:
	b.abandon("left")
	assert_str(b.events[-1]["type"]).is_equal("skirmish_abandoned")
	b.finish(1, "Over.")
	var count := b.events.size()
	b.abandon("left")
	assert_int(b.events.size()).is_equal(count)
