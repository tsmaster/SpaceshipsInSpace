class_name BattleReplay
extends RefCounted
## Rebuilds a battle from its logged events, to check a log is complete and to
## step through what happened. It re-applies each recorded move, shot and held
## fire to a fresh DuelState with the same seed, so the dice come out the same.
## It starts from the default one-on-one setup, so battles with more ships cannot
## be replayed until the setup is rebuilt from the log's start event (two-on-two,
## step 3 of the build order in design.md).


## Returns the replayed DuelState, or null if the log cannot be replayed (no
## start event, a different rules version, or an event that is not legal).
static func run(events: Array[Dictionary]) -> DuelState:
	var d: DuelState = null
	for e in events:
		match e["type"]:
			"battle_start":
				if int(e["rules_version"]) != DuelState.RULES_VERSION:
					return null
				d = DuelState.make_default(int(e["seed"]), int(e.get("asteroid_count", 6)))
			"move":
				if d == null or not d.execute_move(_steps(e), int(e["speed"]), int(e.get("turn_to", -1))):
					return null
			"fire":
				var target := _ship(d, e["target"])
				if target == null or not d.fire(target):
					return null
			"hold_fire":
				if d == null or not d.skip_fire():
					return null
			"activate":
				if d == null or not d.activate(_ship(d, e["ship"])):
					return null
			"hold_position":
				if d == null or d.phase != DuelState.Phase.MOVE:
					return null
				d.hold_position()
	return d


static func _ship(d: DuelState, ship_name: String) -> SandboxState.Ship:
	if d == null:
		return null
	for s in d.world.ships:
		if s.name == ship_name:
			return s
	return null


## The steps of a logged move: hex and facing for each, and whether it turned.
static func _steps(e: Dictionary) -> Array:
	var steps := []
	var facing := int(e["from_facing"])
	for p in e["path"]:
		var f := int(p[2])
		steps.append({"hex": Vector2i(int(p[0]), int(p[1])), "facing": f, "turned": f != facing})
		facing = f
	return steps
