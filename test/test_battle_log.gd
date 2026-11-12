extends GdUnitTestSuite

const DIR := "user://test_battle_logs"


func after_test() -> void:
	var abs_dir := ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir + "/" + f)


## Plays a whole computer-versus-computer battle and returns the duel.
func _battle(seed_value: int) -> DuelState:
	var d := DuelState.make_default(seed_value)
	var guard := 0
	while d.phase != DuelState.Phase.OVER and guard < 200:
		d.ai_move()
		d.ai_fire()
		guard += 1
	return d


## Round-trip through JSON so numbers compare the same as a file's would.
func _normal(events: Array) -> Array:
	var out := []
	for e in events:
		var copy: Dictionary = JSON.parse_string(JSON.stringify(e))
		copy.erase("ms")
		out.append(copy)
	return out


func test_a_battle_starts_with_its_seed_and_setup() -> void:
	var d := DuelState.make_default(42)
	var e := d.events[0]
	assert_str(e["type"]).is_equal("battle_start")
	assert_int(e["seed"]).is_equal(42)
	assert_int(e["ships"].size()).is_equal(2)
	assert_int(e["bodies"].size()).is_equal(8)  # planet, moon, 6 asteroids
	assert_str(d.events[1]["type"]).is_equal("side_start")


func test_events_are_numbered_in_order() -> void:
	var d := _battle(3)
	for i in d.events.size():
		assert_int(d.events[i]["seq"]).is_equal(i)


func test_moves_shots_and_the_end_are_recorded() -> void:
	var d := _battle(3)
	var kinds := {}
	for e in d.events:
		kinds[e["type"]] = true
	for k in ["battle_start", "side_start", "move", "move_result", "fire", "battle_end"]:
		assert_bool(kinds.has(k)).is_true()


func test_a_shot_records_the_dice_and_positions() -> void:
	var d := _battle(3)
	var shots := d.events.filter(func(e: Dictionary) -> bool: return e["type"] == "fire")
	assert_bool(shots.is_empty()).is_false()
	for s in shots:
		for key in ["ship", "target", "distance", "ship_hex", "target_hex", "ship_facing", "target_facing", "need", "roll", "hit", "tail_bonus"]:
			assert_bool(s.has(key)).is_true()
		assert_bool(s["roll"] >= 1 and s["roll"] <= 10).is_true()
		assert_bool(s["hit"]).is_equal(s["roll"] >= s["need"])


func test_a_stunt_records_its_check_and_hazards() -> void:
	var found := false
	for seed_value in range(1, 40):
		var d := DuelState.make_default(seed_value, 0)
		var s := d.world.ships[0]
		s.skill = 0
		s.turn_budget = 0
		var f := Hex.rotate_facing(s.facing, 1)
		var h1 := Hex.neighbor(s.hex, f)
		var steps := [{"hex": h1, "facing": f, "turned": true}, {"hex": Hex.neighbor(h1, f), "facing": f, "turned": false}]
		d.execute_move(steps, 2)
		for e in d.events:
			if e["type"] == "stunt_check":
				found = true
				assert_int(e["total"]).is_equal(e["roll"] + e["skill"])
	assert_bool(found).is_true()


func test_replay_reproduces_a_battle_exactly() -> void:
	for seed_value in [1, 2, 3, 4, 5]:
		var original := _battle(seed_value)
		var replayed := BattleReplay.run(original.events)
		assert_object(replayed).is_not_null()
		assert_array(replayed.events).is_equal(original.events)
		assert_array(replayed.log_lines).is_equal(original.log_lines)
		assert_int(replayed.winner).is_equal(original.winner)


func test_replay_reproduces_a_battle_with_stunts() -> void:
	# A move with two turns (the stock Starling's budget is two) is a stunt.
	var d := DuelState.make_default(11, 0)
	var s := d.world.ships[0]
	var f1 := Hex.rotate_facing(s.facing, 1)
	var f2 := Hex.rotate_facing(s.facing, 2)
	var f3 := Hex.rotate_facing(s.facing, 3)
	var a := Hex.neighbor(s.hex, f1)
	var b := Hex.neighbor(a, f2)
	var c := Hex.neighbor(b, f3)
	var steps := [{"hex": a, "facing": f1, "turned": true}, {"hex": b, "facing": f2, "turned": true}, {"hex": c, "facing": f3, "turned": true}]
	assert_bool(d.execute_move(steps, 3)).is_true()
	assert_bool(d.events.any(func(e: Dictionary) -> bool: return e["type"] == "stunt_check")).is_true()
	var replayed := BattleReplay.run(d.events)
	assert_object(replayed).is_not_null()
	assert_array(replayed.events).is_equal(d.events)


func test_a_log_survives_the_trip_through_a_file() -> void:
	var recorded := DuelState.make_default(9)
	var file := BattleLogFile.open_new(DIR, 9)
	assert_object(file).is_not_null()
	for e in recorded.events:
		file.write_event(e)
	recorded.event_logged.connect(file.write_event)
	var guard := 0
	while recorded.phase != DuelState.Phase.OVER and guard < 200:
		recorded.ai_move()
		recorded.ai_fire()
		guard += 1
	file.close()
	var read := BattleLogFile.read_events(file.path)
	assert_int(read.size()).is_equal(recorded.events.size())
	assert_bool(read[0].has("ms")).is_true()
	var replayed := BattleReplay.run(read)
	assert_object(replayed).is_not_null()
	assert_array(_normal(replayed.events)).is_equal(_normal(recorded.events))


func test_the_file_name_has_the_seed_and_no_directory_means_no_log() -> void:
	var file := BattleLogFile.open_new(DIR, 1234)
	assert_str(file.path).contains("seed1234")
	assert_str(file.path).ends_with(".jsonl")
	assert_object(BattleLogFile.open_new("", 1)).is_null()


func test_replay_refuses_a_log_from_other_rules() -> void:
	var d := DuelState.make_default(1)
	var events: Array[Dictionary] = [d.events[0].duplicate()]
	events[0]["rules_version"] = 999
	assert_object(BattleReplay.run(events)).is_null()


func test_an_unfinished_battle_can_be_marked_abandoned() -> void:
	var d := DuelState.make_default(1)
	d.abandon("left")
	assert_str(d.events[-1]["type"]).is_equal("battle_abandoned")
	assert_str(d.events[-1]["reason"]).is_equal("left")
	var over := _battle(2)
	var count := over.events.size()
	over.abandon("left")
	assert_int(over.events.size()).is_equal(count)  # finished battles are not marked
