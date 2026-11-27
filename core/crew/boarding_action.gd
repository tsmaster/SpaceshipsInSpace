class_name BoardingAction
extends Skirmish
## The boarding mission (design.md 3.9): the player's party starts in the
## airlock of an enemy ship and has to take its bridge. It is won by ending a
## turn with a boarder on the bridge and no defender there, or by dropping every
## defender; lost if the party falls or takes too long.

const DATA_PATH := "res://data/missions/boarding.json"
const MISSION_ID := "boarding"

var title := ""
var objective_room := "bridge"
var turn_limit := 14


static func make(p_seed := 1) -> BoardingAction:
	var data := Mission.load_data_at(DATA_PATH)
	var b := BoardingAction.new()
	b.title = str(data.get("name", "Boarding Action"))
	b.objective_room = str(data.get("objective_room", "bridge"))
	b.turn_limit = int(data.get("turn_limit", 14))
	b.layout = ShipLayout.load_file(str(data["layout"]))
	if data.has("alarm"):
		b.has_alarm = true
		b.alarm_cell = _cell(data["alarm"])
	for pair in [["attackers", 0], ["defenders", 1]]:
		for spec: Dictionary in data[pair[0]]:
			b.add_unit(str(spec["name"]), pair[1], Vector2i(int(spec["at"][0]), int(spec["at"][1])), spec)
	b.begin(p_seed, {"mission": MISSION_ID})
	return b


## Rebuilds a fight from its logged events by re-applying each action to a
## fresh mission with the same seed, so the dice come out the same. Returns null
## if the log cannot be replayed.
static func replay(log: Array[Dictionary]) -> BoardingAction:
	var b: BoardingAction = null
	for e in log:
		var type: String = e["type"]
		if type == "skirmish_start":
			if int(e["rules_version"]) != RULES_VERSION:
				return null
			b = make(int(e["seed"]))
			continue
		if not type in ["move", "door", "shot", "melee", "alarm", "end_turn"]:
			continue  # results of the actions, which happen again by themselves
		if b == null:
			return null
		var ok := false
		match type:
			"move":
				ok = b.move(b.unit_named(e["unit"]), _cell(e["to"]))
			"door":
				ok = b.use_door(b.unit_named(e["unit"]), _cell(e["a"]), _cell(e["b"]))
			"shot":
				ok = b.shoot(b.unit_named(e["unit"]), b.unit_named(e["target"]))
			"melee":
				ok = b.melee(b.unit_named(e["unit"]), b.unit_named(e["target"]))
			"alarm":
				ok = b.sound_alarm(b.unit_named(e["unit"]))
			"end_turn":
				ok = b.end_turn()
		if not ok:
			return null
	return b


static func _cell(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


## True if a boarder holds the objective: one is in it and no defender is.
func objective_held() -> bool:
	var in_room := func(u: Unit) -> bool: return layout.room_at(u.cell).id == objective_room
	return living(0).any(in_room) and not living(1).any(in_room)


## Turns left, counting this one.
func turns_left() -> int:
	return turn_limit - turn + 1


func side_ended() -> void:
	if side == 0 and objective_held():
		finish(0, "Mission complete: the %s is yours." % objective_room)


func round_started() -> void:
	if turn > turn_limit:
		finish(1, "Mission failed: help arrives for the enemy.")
