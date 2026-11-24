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
	# Escort missions: a ship the computer flies for the player's side.
	var autopilot := false  ## flown by DuelState at the end of its side's turn
	var goal := Vector2i.ZERO  ## the hex an autopilot ship heads for
	var vip := false  ## enemy ships go after this one first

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
	var kind: String  ## "planet", "moon" or "asteroid"
	var hex: Vector2i
	# Drifting asteroids only (see DuelState). heading -1 means it stays put.
	var id := -1  ## stable identity, also seeds the rock's drawn shape
	var heading := -1  ## 0..5, see Hex.DIRECTIONS; fixed for the rock's life
	var period := 1  ## it moves one hex every this many full rounds
	var timer := 1  ## drifts count down; at 1 or less it moves at the next one

	func _init(p_kind: String, p_hex: Vector2i) -> void:
		kind = p_kind
		hex = p_hex


const NUMERALS := ["", "II", "III", "IV", "V", "VI"]

var map: HexMap
var ships: Array[Ship] = []
var bodies: Array[Body] = []


## `per_side` ships to a side (1 is the duel; 2 is two-on-two). The first pair
## is Starling (side 0) against Corsair (side 1); in two-on-two each side's
## second ship is the other type, so every side fields one of each: side 0 gets
## "Corsair II" and side 1 gets "Starling II". Each side sits in a column on its
## edge of the map, centered on the middle row and two rows apart.
static func make_default(per_side := 1) -> SandboxState:
	var s := SandboxState.new()
	s.map = HexMap.new(17, 11)
	var stats := load_ship_stats()
	for i in per_side:
		var row := 5 + 2 * i - (per_side - 1)
		var specs := [["Starling", 0, "arrow", 1, 0], ["Corsair", 1, "wedge", 15, 3]]
		if i % 2 == 1:
			specs = [["Corsair", 0, "wedge", 1, 0], ["Starling", 1, "arrow", 15, 3]]
		for spec in specs:
			var base: String = spec[0]
			var ship := Ship.new(base if i == 0 else "%s %s" % [base, NUMERALS[i]], spec[1], spec[2], HexMap.offset_to_axial(spec[3], row), spec[4])
			ship.apply_stats(stats.get(base, {}))
			s.ships.append(ship)
	s.bodies.append(Body.new("planet", HexMap.offset_to_axial(7, 3)))
	s.bodies.append(Body.new("moon", HexMap.offset_to_axial(10, 7)))
	return s


## Scatter `count` asteroids over empty hexes, keeping `keep_clear` hexes free
## around every ship. Uses the given RNG, so a seed gives the same field. Each
## rock gets a fixed heading and a drift period (see DuelState); the headings
## are drawn after the positions, so a seed's layout does not depend on them.
## Each rock's period is random from 1 to `max_period` (how many full rounds it
## takes to move one hex), and so is where it starts in that cycle, so the rocks
## do not all move on the same round.
func scatter_asteroids(count: int, rng: GameRng, keep_clear: int, max_period := 1) -> void:
	var candidates: Array[Vector2i] = []
	for h in map.cells():
		var ok := not is_occupied(h)
		for ship in ships:
			if Hex.distance(h, ship.hex) <= keep_clear:
				ok = false
		if ok:
			candidates.append(h)
	var added: Array[Body] = []
	for i in mini(count, candidates.size()):
		var pick := rng.randi_range(0, candidates.size() - 1)
		var rock := Body.new("asteroid", candidates[pick])
		rock.id = i
		added.append(rock)
		bodies.append(rock)
		candidates.remove_at(pick)
	for rock in added:
		rock.heading = rng.randi_range(0, 5)
		rock.period = rng.randi_range(1, max_period)
		rock.timer = rng.randi_range(1, rock.period)


## The asteroids still in play.
func asteroids() -> Array[Body]:
	var out: Array[Body] = []
	for b in bodies:
		if b.kind == "asteroid":
			out.append(b)
	return out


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


## The wreck of a destroyed ship in this hex, or null. A wreck blocks the hex
## (no one flies through it) but not the line of fire.
func wreck_at(h: Vector2i) -> Ship:
	for ship in ships:
		if not ship.alive and ship.hex == h:
			return ship
	return null


## True if a ship, a wreck or a body is in this hex.
func is_occupied(h: Vector2i) -> bool:
	for ship in ships:
		if ship.hex == h:
			return true
	for body in bodies:
		if body.hex == h:
			return true
	return false
