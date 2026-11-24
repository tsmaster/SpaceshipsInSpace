class_name BattleReplay
extends RefCounted
## Rebuilds a battle from its logged events, to check a log is complete and to
## step through what happened. It re-applies each recorded move, shot and held
## fire to a fresh DuelState with the same seed, so the dice come out the same.
## It rebuilds the default setup with as many ships a side as the start event
## lists.


## Returns the replayed DuelState, or null if the log cannot be replayed (no
## start event, a different rules version, or an event that is not legal).
static func run(events: Array[Dictionary]) -> DuelState:
	var d: DuelState = null
	for e in events:
		match e["type"]:
			"battle_start":
				if int(e["rules_version"]) != DuelState.RULES_VERSION:
					return null
				if e.has("mission"):
					d = MissionCatalog.make(str(e["mission"]), int(e["seed"]), int(e.get("asteroid_count", -1)))
					if d == null:
						return null
					continue
				var per_side := 0
				for s in e["ships"]:
					if int(s["team"]) == 0:
						per_side += 1
				d = DuelState.make_default(int(e["seed"]), int(e.get("asteroid_count", 6)), maxi(1, per_side))
			"move":
				if d != null and _autopilot(d, e):
					continue  # flown by the game itself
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
				if d != null and _autopilot(d, e):
					continue
				if d == null or d.phase != DuelState.Phase.MOVE:
					return null
				d.hold_position()
	return d


## True if the event is about a ship the game flies by itself.
static func _autopilot(d: DuelState, e: Dictionary) -> bool:
	var s := _ship(d, str(e.get("ship", "")))
	return s != null and s.autopilot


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
