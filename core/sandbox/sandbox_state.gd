class_name SandboxState
extends RefCounted
## What is on the ship combat sandbox map: two ships, a planet and a moon.
## Plain data with no nodes, so it can be tested and later saved.

class Ship:
	extends RefCounted
	var name: String
	var team: int  ## 0 is the player's side
	var hull: String  ## key into VectorShapes
	var hex: Vector2i
	var facing: int  ## 0..5, see Hex.DIRECTIONS
	# Combat stats (data/ships/duel_ships.json; see DuelState for the rules).
	var max_speed := 3  ## top of the throttle, in hexes per move
	var min_speed := 0  ## 0 lets the ship hold its position
	var throttle := 2  ## hexes moved last turn; the next speed is within 1 of it
	var turn_budget := 1  ## facing changes per move that are safe
	var skill := 2  ## pilot and gunner skill
	var hp := 10  ## hit points left
	var max_hp := 10
	var gun_range := 6
	var gun_damage := 3
	var alive := true
	# Short-lived effects of risky maneuvers.
	var strain := 0  ## top speed lost on the next move
	var jammed := false  ## cannot fire this turn

	func _init(p_name: String, p_team: int, p_hull: String, p_hex: Vector2i, p_facing: int) -> void:
		name = p_name
		team = p_team
		hull = p_hull
		hex = p_hex
		facing = p_facing

	func apply_stats(d: Dictionary) -> void:
		max_speed = int(d.get("max_speed", max_speed))
		min_speed = int(d.get("min_speed", min_speed))
		throttle = int(d.get("start_speed", throttle))
		turn_budget = int(d.get("turn_budget", turn_budget))
		skill = int(d.get("skill", skill))
		max_hp = int(d.get("hull", max_hp))
		hp = max_hp
		gun_range = int(d.get("gun_range", gun_range))
		gun_damage = int(d.get("gun_damage", gun_damage))


class Body:
	extends RefCounted
	var kind: String  ## "planet" or "moon"
	var hex: Vector2i

	func _init(p_kind: String, p_hex: Vector2i) -> void:
		kind = p_kind
		hex = p_hex


var map: HexMap
var ships: Array[Ship] = []
var bodies: Array[Body] = []


static func make_default() -> SandboxState:
	var s := SandboxState.new()
	s.map = HexMap.new(17, 11)
	s.ships.append(Ship.new("Starling", 0, "arrow", HexMap.offset_to_axial(2, 5), 0))
	s.ships.append(Ship.new("Corsair", 1, "wedge", HexMap.offset_to_axial(14, 5), 3))
	var stats := load_ship_stats()
	for ship in s.ships:
		ship.apply_stats(stats.get(ship.name, {}))
	s.bodies.append(Body.new("planet", HexMap.offset_to_axial(7, 3)))
	s.bodies.append(Body.new("moon", HexMap.offset_to_axial(10, 7)))
	return s


## Scatter `count` asteroids over empty hexes, keeping `keep_clear` hexes free
## around every ship. Uses the given RNG, so a seed gives the same field.
func scatter_asteroids(count: int, rng: GameRng, keep_clear: int) -> void:
	var candidates: Array[Vector2i] = []
	for h in map.cells():
		var ok := not is_occupied(h)
		for ship in ships:
			if Hex.distance(h, ship.hex) <= keep_clear:
				ok = false
		if ok:
			candidates.append(h)
	for i in mini(count, candidates.size()):
		var pick := rng.randi_range(0, candidates.size() - 1)
		bodies.append(Body.new("asteroid", candidates[pick]))
		candidates.remove_at(pick)


## Ship stats by ship name, from the data file (empty if it cannot be read).
static func load_ship_stats() -> Dictionary:
	var text := FileAccess.get_file_as_string("res://data/ships/duel_ships.json")
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


## The living ship in this hex, or null.
func ship_at(h: Vector2i) -> Ship:
	for ship in ships:
		if ship.alive and ship.hex == h:
			return ship
	return null


## True if a ship or a body is in this hex.
func is_occupied(h: Vector2i) -> bool:
	for ship in ships:
		if ship.alive and ship.hex == h:
			return true
	for body in bodies:
		if body.hex == h:
			return true
	return false
