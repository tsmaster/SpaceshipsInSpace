class_name SalvageMission
extends Mission
## The salvage run mission (design.md 3.8): the player's Starling strips cargo
## from old wrecks and leaves by the west edge while raiders keep arriving. A
## wreck is salvaged by ending a turn next to it at a crawl. How much each one
## holds is hidden until then, dealt out by the seed. The mission is won by
## ending a turn in the exit column carrying the quota, lost if the ship is
## destroyed.
##
## The wrecks are destroyed ships of a neutral team, so they block movement but
## not the line of fire, like any other wreck.

const DATA_PATH := "res://data/missions/salvage.json"
const MISSION_ID := "salvage"
const MAP_COLS := 17
const MAP_ROWS := 11
const WRECK_TEAM := 2


class Wreck:
	extends RefCounted
	var name: String
	var hex: Vector2i
	var cargo: int
	var salvaged := false


var wrecks: Array[Wreck] = []
var quota := 4
var pickup_speed := 1  ## the fastest a ship may be moving to take cargo
var exit_column := 0
var haul := 0
var _data: Dictionary = {}


## A new mission battle. `asteroid_count` of -1 uses the mission's own number.
static func make(p_seed := 1, asteroid_count := -1) -> DuelState:
	var m := SalvageMission.new()
	m._data = load_data_at(DATA_PATH)
	m.title = str(m._data.get("name", "Salvage Run"))
	m.quota = int(m._data.get("quota", 4))
	m.pickup_speed = int(m._data.get("pickup_speed", 1))
	m.exit_column = int(m._data.get("exit_column", 0))
	var stats := SandboxState.load_ship_stats()
	var w := SandboxState.new()
	w.map = HexMap.new(MAP_COLS, MAP_ROWS)
	var p: Dictionary = m._data["player"]
	var ship := SandboxState.Ship.new(str(p["ship"]), 0, "arrow" if p["ship"] == "Starling" else "wedge", offset_hex(p["at"]), int(p["facing"]))
	ship.apply_stats(stats.get(p["ship"], {}))
	w.ships.append(ship)
	w.bodies.append(SandboxState.Body.new("moon", offset_hex(m._data["moon"])))
	# The seed deals the cargo among the wrecks and picks the raiders' edges
	# (its own RNG, so the battle's dice are untouched).
	var deal := GameRng.new(p_seed + 8123)
	var cargo: Array = m._data["cargo"].duplicate()
	for i in range(cargo.size() - 1, 0, -1):
		var j := deal.randi_range(0, i)
		var swap = cargo[i]
		cargo[i] = cargo[j]
		cargo[j] = swap
	for i in m._data["wrecks"].size():
		var wreck := Wreck.new()
		wreck.name = "Wreck %s" % "ABCDEFGH"[i]
		wreck.hex = offset_hex(m._data["wrecks"][i])
		wreck.cargo = int(cargo[i])
		m.wrecks.append(wreck)
		var hulk := SandboxState.Ship.new(wreck.name, WRECK_TEAM, "freighter", wreck.hex, deal.randi_range(0, 5))
		hulk.alive = false
		hulk.hp = 0
		w.ships.append(hulk)
	var planned := m.deal_waves(m._data["waves"], deal)
	if asteroid_count < 0:
		asteroid_count = int(m._data.get("asteroids", 4))
	# The hidden cargo goes in the log, so a battle can be studied afterward.
	var dealt := m.wrecks.map(func(wr: Wreck) -> Dictionary: return {"name": wr.name, "cargo": wr.cargo})
	return DuelState.start(w, p_seed, asteroid_count, m, {"mission": MISSION_ID, "wrecks": dealt, "waves": planned})


func player(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[0]


func wrecks_left() -> int:
	return wrecks.filter(func(w: Wreck) -> bool: return not w.salvaged).size()


func loaded() -> bool:
	return haul >= quota


## The exit column's hexes, for drawing.
func exit_hexes(d: DuelState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in d.world.map.rows:
		out.append(HexMap.offset_to_axial(exit_column, row))
	return out


## The end of the player's turn: take cargo from any wreck alongside, if going
## slowly enough, and see if the ship has got away.
func after_side(d: DuelState) -> void:
	if d.side != 0:
		return
	var ship := player(d)
	if ship.alive and ship.throttle <= pickup_speed:
		for w in wrecks:
			if not w.salvaged and Hex.distance(ship.hex, w.hex) == 1:
				_salvage(d, w)
	check_end(d)


func check_end(d: DuelState) -> void:
	if d.phase == DuelState.Phase.OVER:
		return
	var ship := player(d)
	if not ship.alive:
		d._end_battle(1, "Mission failed: your ship is destroyed.")
	elif loaded() and HexMap.axial_to_offset(ship.hex).x == exit_column:
		d._end_battle(0, "Mission complete: you got away with %d cargo." % haul)


func _salvage(d: DuelState, w: Wreck) -> void:
	w.salvaged = true
	haul += w.cargo
	var found := "nothing" if w.cargo == 0 else "%d cargo" % w.cargo
	d._log("  Salvaged %s: %s (%d of %d)." % [w.name, found, haul, quota])
	d._event("salvage", {"wreck": w.name, "cargo": w.cargo, "haul": haul, "quota": quota})
