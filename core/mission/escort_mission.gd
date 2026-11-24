class_name EscortMission
extends Mission
## The convoy escort mission (design.md 3.7): a slow freighter flies itself
## across the map toward the east edge, and the player's Starling has to keep
## raiders off it. The freighter is an autopilot ship on the player's side (see
## DuelState._fly_autopilots); raiders go after it first. Raiders arrive in
## waves on turn counts, at the start of a round so the player moves first.
## The mission is won when the freighter reaches the exit column, lost when it
## or the player's ship is destroyed.

const DATA_PATH := "res://data/missions/escort.json"
const MISSION_ID := "escort"
const MAP_COLS := 17
const MAP_ROWS := 11

class Wave:
	extends RefCounted
	var turn: int
	var ship: String
	var count: int
	var at: Vector2i
	var arrived := false

var exit_column := 16
var waves: Array[Wave] = []
var _data: Dictionary = {}
var _raiders := 0


## A new mission battle. `asteroid_count` of -1 uses the mission's own number.
static func make(p_seed := 1, asteroid_count := -1) -> DuelState:
	var m := EscortMission.new()
	m._data = RelayMission.load_data_at(DATA_PATH)
	m.title = str(m._data.get("name", "Convoy Escort"))
	m.exit_column = int(m._data.get("exit_column", MAP_COLS - 1))
	var stats := SandboxState.load_ship_stats()
	var w := SandboxState.new()
	w.map = HexMap.new(MAP_COLS, MAP_ROWS)
	var p: Dictionary = m._data["player"]
	var ship := SandboxState.Ship.new(str(p["ship"]), 0, "arrow" if p["ship"] == "Starling" else "wedge", _at(p["at"]), int(p["facing"]))
	ship.apply_stats(stats.get(p["ship"], {}))
	w.ships.append(ship)
	var f: Dictionary = m._data["freighter"]
	var freighter := SandboxState.Ship.new(str(f["name"]), 0, "freighter", _at(f["at"]), int(f["facing"]))
	freighter.apply_stats(f["stats"])
	freighter.autopilot = true
	freighter.vip = true
	freighter.goal = HexMap.offset_to_axial(m.exit_column, HexMap.axial_to_offset(freighter.hex).y)
	w.ships.append(freighter)
	w.bodies.append(SandboxState.Body.new("moon", _at(m._data["moon"])))
	# Which edge each wave comes from is dealt by the seed (its own RNG, so the
	# battle's dice are untouched) and written to the start event.
	var deal := GameRng.new(p_seed + 7001)
	var planned: Array = []
	for spec: Dictionary in m._data["waves"]:
		var wave := Wave.new()
		wave.turn = int(spec["turn"])
		wave.ship = str(spec["ship"])
		wave.count = int(spec["count"])
		var at: Array = spec["at"]
		if at[0] is Array:
			at = at[deal.randi_range(0, at.size() - 1)]
		wave.at = _at(at)
		m.waves.append(wave)
		planned.append({"turn": wave.turn, "hex": DuelState._h(wave.at)})
	if asteroid_count < 0:
		asteroid_count = int(m._data.get("asteroids", 4))
	return DuelState.start(w, p_seed, asteroid_count, m, {"mission": MISSION_ID, "waves": planned})


static func _at(pair: Array) -> Vector2i:
	return HexMap.offset_to_axial(int(pair[0]), int(pair[1]))


func player(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[0]


func freighter(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[1]


## Turns until the next wave arrives at the start of a turn (1 means the next
## one), or -1 when none are left.
func next_wave_in(d: DuelState) -> int:
	var best := -1
	for w in waves:
		if not w.arrived and (best < 0 or w.turn - d.turn < best):
			best = w.turn - d.turn
	return best


## The exit column's hexes, for drawing.
func exit_hexes(d: DuelState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in d.world.map.rows:
		out.append(HexMap.offset_to_axial(exit_column, row))
	return out


## Hexes the freighter still has to cover to reach the exit column.
func hexes_to_exit(d: DuelState) -> int:
	return maxi(0, exit_column - HexMap.axial_to_offset(freighter(d).hex).x)


func round_started(d: DuelState) -> void:
	for w in waves:
		if not w.arrived and d.turn >= w.turn:
			_arrive(d, w)


func after_side(d: DuelState) -> void:
	if d.side == 0:
		check_end(d)


func check_end(d: DuelState) -> void:
	if d.phase == DuelState.Phase.OVER:
		return
	if not player(d).alive:
		d._end_battle(1, "Mission failed: your escort is destroyed.")
	elif not freighter(d).alive:
		d._end_battle(1, "Mission failed: the freighter is destroyed.")
	elif hexes_to_exit(d) == 0:
		d._end_battle(0, "Mission complete: the freighter is through.")


## A wave drops in at the nearest free hex to its spot, facing the freighter.
func _arrive(d: DuelState, w: Wave) -> void:
	w.arrived = true
	var stats := SandboxState.load_ship_stats()
	var target := freighter(d)
	var names: Array = []
	var used: Array[Vector2i] = []
	for i in w.count:
		var h := _free_near(d, w.at, used)
		used.append(h)
		var label := "Raider" if _raiders == 0 else "Raider %s" % (SandboxState.NUMERALS[_raiders] if _raiders < SandboxState.NUMERALS.size() else str(_raiders + 1))
		_raiders += 1
		var raider := SandboxState.Ship.new(label, 1, "wedge", h, Hex.facing_toward(h, target.hex))
		raider.apply_stats(stats.get(w.ship, {}))
		d.world.ships.append(raider)
		names.append(label)
	d._log("  Raiders! %s drop out of hiding." % ", ".join(names))
	d._event("raiders_arrive", {"ships": names, "hex": DuelState._h(w.at)})


func _free_near(d: DuelState, want: Vector2i, used: Array[Vector2i]) -> Vector2i:
	for r in range(0, 5):
		for h in (Hex.ring(want, r) if r > 0 else [want] as Array[Vector2i]):
			if d.world.map.contains(h) and not d.world.is_occupied(h) and not used.has(h):
				return h
	return want
