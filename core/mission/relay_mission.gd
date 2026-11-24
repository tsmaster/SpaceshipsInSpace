class_name RelayMission
extends Mission
## The relay inspection mission (design.md 3.6): one ship flies to a series of
## relay stations and scans each by ending its moves near it. Stations have an
## authored hidden state; a hijacked one grows guns, an ambush one releases
## raiders, and a patrol arrives on a turn count. This holds the mission's own
## state and rules; DuelState does the flying and shooting and calls the hooks
## below (`after_side`, `round_started`, `check_end`).

const DATA_PATH := "res://data/missions/relay_inspection.json"
const MISSION_ID := "relay_inspection"
const MAP_COLS := 17
const MAP_ROWS := 11


class Station:
	extends RefCounted
	var name: String
	var hex: Vector2i
	var state: String  ## "clean", "damaged", "hijacked" or "ambush"
	var progress := 0  ## consecutive turns ended within scan range
	var inspected := false
	var awake := false  ## a hijacked station's guns are up


var scan_range := 2
var scan_turns := 2
var stations: Array[Station] = []
var patrol_turn := 9
var patrol_arrived := false
## Raiders appear at the start of the next round, so the player
## gets one move before they can fire.
var ambush_delay := false
var _pending_ambush: Station = null
var _data: Dictionary = {}


## A new mission battle. `asteroid_count` of -1 uses the mission's own number.
static func make(p_seed := 1, asteroid_count := -1) -> DuelState:
	var m := RelayMission.new()
	m._data = load_data()
	m.title = str(m._data.get("name", "Relay Inspection"))
	m.scan_range = int(m._data.get("scan_range", 2))
	m.scan_turns = int(m._data.get("scan_turns", 2))
	m.patrol_turn = int(m._data["patrol"]["turn"])
	m.ambush_delay = bool(m._data["ambush"].get("delayed", false))
	var stats := SandboxState.load_ship_stats()
	var w := SandboxState.new()
	w.map = HexMap.new(MAP_COLS, MAP_ROWS)
	var p: Dictionary = m._data["player"]
	var ship := SandboxState.Ship.new(str(p["ship"]), 0, "arrow" if p["ship"] == "Starling" else "wedge", _at(p["at"]), int(p["facing"]))
	ship.apply_stats(stats.get(p["ship"], {}))
	w.ships.append(ship)
	w.bodies.append(SandboxState.Body.new("moon", _at(m._data["moon"])))
	# The authored states are dealt out among the stations by the seed (its own
	# RNG, so the battle's dice are untouched): one of each every game, but not
	# always at the same relay.
	var states: Array = m._data["stations"].map(func(spec: Dictionary) -> String: return str(spec["state"]))
	var deal := GameRng.new(p_seed + 6151)
	for i in range(states.size() - 1, 0, -1):
		var j := deal.randi_range(0, i)
		var swap = states[i]
		states[i] = states[j]
		states[j] = swap
	for i in m._data["stations"].size():
		var spec: Dictionary = m._data["stations"][i]
		var st := Station.new()
		st.name = str(spec["name"])
		st.hex = _at(spec["at"])
		st.state = states[i]
		m.stations.append(st)
		w.bodies.append(SandboxState.Body.new("relay", st.hex))
	if asteroid_count < 0:
		asteroid_count = int(m._data.get("asteroids", 4))
	# The hidden states go in the log, so a battle can be studied afterward.
	var dealt := m.stations.map(func(st: Station) -> Dictionary: return {"name": st.name, "state": st.state})
	return DuelState.start(w, p_seed, asteroid_count, m, {"mission": MISSION_ID, "stations": dealt})


static func load_data() -> Dictionary:
	return load_data_at(DATA_PATH)


static func load_data_at(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _at(pair: Array) -> Vector2i:
	return HexMap.offset_to_axial(int(pair[0]), int(pair[1]))


## The player's ship.
func player(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[0]


func station_at(h: Vector2i) -> Station:
	for st in stations:
		if st.hex == h:
			return st
	return null


func inspected_count() -> int:
	return stations.filter(func(st: Station) -> bool: return st.inspected).size()


## Turns until the patrol arrives at the start of a turn (1 means it comes at
## the start of the next one), or -1 once it is here.
func patrol_in(d: DuelState) -> int:
	return -1 if patrol_arrived else patrol_turn - d.turn


# -- Hooks called by DuelState -----------------------------------------------


## The end of a side's turn. After the player's turn each station is scanned.
func after_side(d: DuelState) -> void:
	if d.side != 0:
		return
	var ship := player(d)
	if ship.alive:
		for st in stations:
			if not st.inspected:
				_scan(d, st, ship)
	check_end(d)


## The start of a new round: the patrol comes in on its turn.
func round_started(d: DuelState) -> void:
	if _pending_ambush != null:
		var st := _pending_ambush
		_pending_ambush = null
		_ambush(d, st)
	if not patrol_arrived and d.turn >= patrol_turn:
		_patrol_arrives(d)


## Called when a ship is destroyed and after each scan. Ends the mission if
## the player is gone (lost) or every station is inspected (won).
func check_end(d: DuelState) -> void:
	if d.phase == DuelState.Phase.OVER:
		return
	if not player(d).alive:
		d._end_battle(1, "Mission failed: your ship is destroyed.")
		return
	for st in stations:
		if st.awake and not st.inspected and not _turret(d, st).alive:
			_inspect(d, st, "destroyed")
	if d.phase != DuelState.Phase.OVER and inspected_count() == stations.size():
		d._end_battle(0, "Mission complete: every relay is inspected.")


# -- Scanning ------------------------------------------------------------------


func _scan(d: DuelState, st: Station, ship: SandboxState.Ship) -> void:
	if Hex.distance(ship.hex, st.hex) > scan_range:
		if st.progress > 0:
			st.progress = 0
			d._log("  The scan of %s is broken." % st.name)
			d._event("scan_broken", {"station": st.name})
		return
	st.progress += 1
	d._log("  Scanning %s: %d of %d." % [st.name, st.progress, scan_turns])
	d._event("scan", {"station": st.name, "progress": st.progress, "of": scan_turns})
	if st.state == "hijacked" and not st.awake:
		_wake(d, st, ship)
	if st.progress >= scan_turns:
		_inspect(d, st, "scan")


func _inspect(d: DuelState, st: Station, how: String) -> void:
	st.inspected = true
	d._log("  %s inspected: %s." % [st.name, st.state])
	d._event("station_inspected", {"station": st.name, "state": st.state, "how": how})
	if st.state == "ambush":
		if ambush_delay:
			d._log("  %s was a trap: raiders are closing in." % st.name)
			_pending_ambush = st
		else:
			_ambush(d, st)


## A hijacked station's guns come up: a ship that cannot move, in its hex.
func _wake(d: DuelState, st: Station, target: SandboxState.Ship) -> void:
	st.awake = true
	var gun := SandboxState.Ship.new(st.name, 1, "station", st.hex, Hex.facing_toward(st.hex, target.hex))
	gun.apply_stats(_data.get("turret", {}))
	d.world.ships.append(gun)
	d._log("  %s has been hijacked: its guns come up!" % st.name)
	d._event("station_wakes", {"station": st.name, "hex": DuelState._h(st.hex)})


func _turret(d: DuelState, st: Station) -> SandboxState.Ship:
	for s in d.world.ships:
		if s.team == 1 and s.name == st.name:
			return s
	return null


## Raiders appear around the station, on the side away from the player.
func _ambush(d: DuelState, st: Station) -> void:
	var spec: Dictionary = _data["ambush"]
	var me := player(d)
	var ring := Hex.ring(st.hex, int(spec["distance"]))
	var options: Array[Dictionary] = []
	for i in ring.size():
		var h := ring[i]
		if d.world.map.contains(h) and not d.world.is_occupied(h):
			options.append({"hex": h, "far": Hex.distance(h, me.hex), "order": i})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["far"] > b["far"] or (a["far"] == b["far"] and a["order"] < b["order"]))
	var stats := SandboxState.load_ship_stats()
	var names: Array = []
	for i in mini(int(spec["count"]), options.size()):
		var h: Vector2i = options[i]["hex"]
		var raider := SandboxState.Ship.new("Raider" if i == 0 else "Raider %s" % SandboxState.NUMERALS[i], 1, "wedge", h, Hex.facing_toward(h, me.hex))
		raider.apply_stats(stats.get(str(spec["ship"]), {}))
		d.world.ships.append(raider)
		names.append(raider.name)
	d._log("  Ambush! %s drop out of hiding." % ", ".join(names))
	d._event("ambush", {"station": st.name, "ships": names})


func _patrol_arrives(d: DuelState) -> void:
	patrol_arrived = true
	var spec: Dictionary = _data["patrol"]
	var want := _at(spec["at"])
	var hex := want
	for r in range(0, 4):
		var found := false
		for h in (Hex.ring(want, r) if r > 0 else [want] as Array[Vector2i]):
			if d.world.map.contains(h) and not d.world.is_occupied(h):
				hex = h
				found = true
				break
		if found:
			break
	var stats := SandboxState.load_ship_stats()
	var ship := SandboxState.Ship.new("Patrol", 1, "wedge", hex, int(spec["facing"]))
	ship.apply_stats(stats.get(str(spec["ship"]), {}))
	d.world.ships.append(ship)
	d._log("  A patrol arrives from the east.")
	d._event("patrol_arrives", {"ship": ship.name, "hex": DuelState._h(hex)})
