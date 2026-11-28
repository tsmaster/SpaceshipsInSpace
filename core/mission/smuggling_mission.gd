class_name SmugglingMission
extends Mission
## The smuggling run mission (design.md 3.10): the player's Starling has to
## cross a belt of rocks from west to east while patrols fly fixed, repeating
## routes. A patrol watches a cone ahead of it, and rocks block its view. The
## patrols move after each of your turns; being in view at the end of two rounds
## running completes a scan, and so does nothing else: shooting at them gives you
## away at once. Either way the patrols turn hostile and fly as ordinary computer
## ships. The mission is won by ending a turn in the exit column, lost if the
## ship is destroyed.
##
## While quiet the patrols are autopilot ships of the enemy side, moved by this
## mission along their routes, so the enemy side never takes a turn. The rocks
## do not drift, so the cover stays where you can plan around it.

const DATA_PATH := "res://data/missions/smuggling.json"
const MISSION_ID := "smuggling"
const MAP_COLS := 17
const MAP_ROWS := 11
## How many times the deal tries for a start no patrol is about to see.
const DEAL_TRIES := 100


class Patrol:
	extends RefCounted
	var ship: SandboxState.Ship
	var path: Array[Vector2i] = []  ## the loop, one hex a step
	var at := 0  ## where on the loop the ship is

	func facing_at(i: int) -> int:
		return Hex.facing_toward(path[posmod(i - 1, path.size())], path[posmod(i, path.size())])


var patrols: Array[Patrol] = []
var layout_name := ""
var speed := 2  ## hexes a patrol covers each round, quiet
var scan_range := 5
var scan_half_angle := 60.0  ## degrees either side of the patrol's nose
var scan_turns := 2  ## rounds in view, running, to complete a scan
var exit_column := 16
var progress := 0  ## rounds in view so far
var hostile := false
var _scanned := false  ## the scan is complete; the patrols turn next round
var _data: Dictionary = {}


## A new mission battle. `asteroid_count` of -1 uses the mission's own number.
static func make(p_seed := 1, asteroid_count := -1) -> DuelState:
	var m := SmugglingMission.new()
	m._data = load_data_at(DATA_PATH)
	m.title = str(m._data.get("name", "Smuggling Run"))
	m.speed = int(m._data.get("patrol_speed", 2))
	m.scan_range = int(m._data.get("scan_range", 5))
	m.scan_half_angle = float(m._data.get("scan_half_angle", 60.0))
	m.scan_turns = int(m._data.get("scan_turns", 2))
	m.exit_column = int(m._data.get("exit_column", MAP_COLS - 1))
	if asteroid_count < 0:
		asteroid_count = int(m._data.get("asteroids", 16))
	var stats := SandboxState.load_ship_stats()
	var w := SandboxState.new()
	w.map = HexMap.new(MAP_COLS, MAP_ROWS)
	var p: Dictionary = m._data["player"]
	var ship := SandboxState.Ship.new(str(p["ship"]), 0, "arrow" if p["ship"] == "Starling" else "wedge", offset_hex(p["at"]), int(p["facing"]))
	# The data may change the ship's numbers: a loaded hold flies worse.
	var numbers: Dictionary = stats.get(p["ship"], {}).duplicate()
	numbers.merge(p.get("stats", {}), true)
	ship.apply_stats(numbers)
	w.ships.append(ship)
	# The seed picks the routes, where each patrol is on its own, and where the
	# rocks lie (its own RNG, so the battle's dice are untouched).
	var deal := GameRng.new(p_seed + 9011)
	var layouts: Array = m._data["layouts"]
	var chosen: Dictionary = layouts[deal.randi_range(0, layouts.size() - 1)]
	m.layout_name = str(chosen["name"])
	for i in chosen["patrols"].size():
		var spec: Dictionary = chosen["patrols"][i]
		var patrol := Patrol.new()
		patrol.path = route(spec)
		var label := "Patrol" if i == 0 else "Patrol %s" % SandboxState.NUMERALS[i]
		patrol.ship = SandboxState.Ship.new(label, 1, "wedge", patrol.path[0], 0)
		patrol.ship.apply_stats(stats.get(str(m._data["patrol_ship"]), {}))
		patrol.ship.autopilot = true
		patrol.ship.throttle = m.speed
		m.patrols.append(patrol)
		w.ships.append(patrol.ship)
	m._scatter_rocks(w, asteroid_count, deal)
	var d := DuelState.new()
	d.world = w
	for attempt in DEAL_TRIES:
		for patrol in m.patrols:
			m._place(patrol, deal.randi_range(0, patrol.path.size() - 1))
		if not m.sees_hex(d, ship.hex) and not m.seen_after(d, ship.hex):
			break
	var routes := m.patrols.map(func(pt: Patrol) -> Dictionary: return {"ship": pt.ship.name, "at": pt.at, "path": pt.path.map(DuelState._h)})
	# The rocks are already placed, so the duel scatters none of its own.
	return DuelState.start(w, p_seed, 0, m, {"mission": MISSION_ID, "asteroid_count": asteroid_count, "layout": m.layout_name, "routes": routes})


## The hexes of a loop from mission data: a `start` [col, row] pair and `legs`
## of [facing, hexes]. The start is the first hex.
static func route(spec: Dictionary) -> Array[Vector2i]:
	var h := offset_hex(spec["start"])
	var out: Array[Vector2i] = []
	for leg: Array in spec["legs"]:
		for i in int(leg[1]):
			out.append(h)
			h = Hex.neighbor(h, int(leg[0]))
	return out


func player(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[0]


## The exit column's hexes, for drawing.
func exit_hexes(d: DuelState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in d.world.map.rows:
		out.append(HexMap.offset_to_axial(exit_column, row))
	return out


## Hexes still to cover to reach the exit column.
func hexes_to_exit(d: DuelState) -> int:
	return maxi(0, exit_column - HexMap.axial_to_offset(player(d).hex).x)


# -- Watching -----------------------------------------------------------------


## True if a patrol at `from` facing `facing` can see the hex `target`.
func watches(d: DuelState, from: Vector2i, facing: int, target: Vector2i) -> bool:
	var far := Hex.distance(from, target)
	return far > 0 and far <= scan_range and Hex.angle_off_facing(from, facing, target) <= scan_half_angle + 0.1 and d.has_line_of_sight(from, target)


## True if any patrol sees this hex from where it is now.
func sees_hex(d: DuelState, h: Vector2i) -> bool:
	return patrols.any(func(p: Patrol) -> bool: return p.ship.alive and watches(d, p.ship.hex, p.ship.facing, h))


## Where each patrol will be after its next move, if the player ends the turn on
## `player_hex`, as {patrol, at, hex, facing}. A patrol stops short of a hex the
## player or another patrol is in. This is exactly how they then move.
func next_poses(d: DuelState, player_hex: Vector2i) -> Array[Dictionary]:
	var taken := {player_hex: true}
	for p in patrols:
		if p.ship.alive:
			taken[p.ship.hex] = true
	for s in d.world.ships:
		if not s.alive:
			taken[s.hex] = true
	var out: Array[Dictionary] = []
	for p in patrols:
		if not p.ship.alive:
			continue
		var i := p.at
		var hex := p.ship.hex
		var facing := p.ship.facing
		for n in speed:
			var next := (i + 1) % p.path.size()
			if taken.has(p.path[next]):
				break
			taken.erase(hex)
			i = next
			hex = p.path[i]
			facing = p.facing_at(i)
			taken[hex] = true
		out.append({"patrol": p, "at": i, "hex": hex, "facing": facing})
	return out


## True if a player ending the turn on `h` would be in view once the patrols have
## moved.
func seen_after(d: DuelState, h: Vector2i) -> bool:
	return next_poses(d, h).any(func(pose: Dictionary) -> bool: return watches(d, pose["hex"], pose["facing"], h))


## The hexes the patrols will be watching after their next move.
func watched_next(d: DuelState, player_hex: Vector2i) -> Array[Vector2i]:
	var poses := next_poses(d, player_hex)
	var solid := {}
	for b in d.world.bodies:
		solid[b.hex] = true
	var out: Array[Vector2i] = []
	for h in d.world.map.cells():
		if not solid.has(h) and poses.any(func(pose: Dictionary) -> bool: return watches(d, pose["hex"], pose["facing"], h)):
			out.append(h)
	return out


## Where the player's ship can end this move, going on from `steps` already
## chosen at `at_speed`: hex -> true if it can get there without a stunt.
func reach(d: DuelState, steps: Array, at_speed: int) -> Dictionary:
	var ship := player(d)
	var hex: Vector2i = ship.hex if steps.is_empty() else steps[-1]["hex"]
	var facing: int = ship.facing if steps.is_empty() else steps[-1]["facing"]
	var out := {}
	for path: Array in d._paths(ship, hex, facing, maxi(0, at_speed - steps.size()), []):
		var end: Vector2i = hex if path.is_empty() else path[-1]["hex"]
		var safe := d.count_turns(steps + path) <= ship.turn_budget
		out[end] = safe or out.get(end, false)
	return out


# -- Rules --------------------------------------------------------------------


## The end of the player's turn: get away, or the patrols move and look.
func after_side(d: DuelState) -> void:
	if d.side != 0:
		return
	check_end(d)
	if d.phase == DuelState.Phase.OVER or hostile:
		return
	var me := player(d)
	var moved: Array = []
	for pose in next_poses(d, me.hex):
		var p: Patrol = pose["patrol"]
		p.at = pose["at"]
		p.ship.hex = pose["hex"]
		p.ship.facing = pose["facing"]
		moved.append({"ship": p.ship.name, "hex": DuelState._h(p.ship.hex), "facing": p.ship.facing})
	d._event("patrol_move", {"ships": moved})
	var spotters: Array = patrols.filter(func(p: Patrol) -> bool: return p.ship.alive and watches(d, p.ship.hex, p.ship.facing, me.hex)).map(func(p: Patrol) -> String: return p.ship.name)
	if spotters.is_empty():
		if progress > 0:
			progress = 0
			d._log("  You slip out of view.")
			d._event("scan_lost")
		return
	progress += 1
	d._event("spotted", {"ships": spotters, "progress": progress, "of": scan_turns})
	if progress >= scan_turns:
		_scanned = true
		d._log("  Scan complete: they know what you carry.")
	else:
		d._log("  %s has you in view (%d of %d)." % [spotters[0], progress, scan_turns])


## A completed scan turns the patrols at the start of the next round, so you get
## one move before they can fire.
func round_started(d: DuelState) -> void:
	if _scanned and not hostile:
		_turn_hostile(d, "scan")


## Shooting at a patrol gives you away at once.
func shot_fired(d: DuelState, shooter: SandboxState.Ship) -> void:
	if shooter.team == 0 and not hostile:
		_turn_hostile(d, "fired")


func check_end(d: DuelState) -> void:
	if d.phase == DuelState.Phase.OVER:
		return
	var me := player(d)
	if not me.alive:
		d._end_battle(1, "Mission failed: your ship is destroyed.")
	elif d.side == 0 and HexMap.axial_to_offset(me.hex).x == exit_column:
		d._end_battle(0, "Mission complete: you got through, but they saw you." if hostile or _scanned else "Mission complete: you slipped through unseen.")


func _turn_hostile(d: DuelState, why: String) -> void:
	hostile = true
	for p in patrols:
		p.ship.autopilot = false
	d._log("  The patrols are hunting you!")
	d._event("patrols_hostile", {"why": why})


func _place(p: Patrol, i: int) -> void:
	p.at = i
	p.ship.hex = p.path[i]
	p.ship.facing = p.facing_at(i)


## Rocks that stay put, clear of every route, the exit and the start.
func _scatter_rocks(w: SandboxState, count: int, deal: GameRng) -> void:
	var routed := {}
	for p in patrols:
		for h in p.path:
			routed[h] = true
	var start := w.ships[0].hex
	var candidates: Array[Vector2i] = []
	for h in w.map.cells():
		if not routed.has(h) and Hex.distance(h, start) > 2 and HexMap.axial_to_offset(h).x < exit_column:
			candidates.append(h)
	for i in mini(count, candidates.size()):
		var pick := deal.randi_range(0, candidates.size() - 1)
		var rock := SandboxState.Body.new("asteroid", candidates[pick])
		rock.id = i
		w.bodies.append(rock)
		candidates.remove_at(pick)
