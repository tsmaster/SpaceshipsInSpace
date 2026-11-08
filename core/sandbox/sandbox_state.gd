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

	func _init(p_name: String, p_team: int, p_hull: String, p_hex: Vector2i, p_facing: int) -> void:
		name = p_name
		team = p_team
		hull = p_hull
		hex = p_hex
		facing = p_facing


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
	s.bodies.append(Body.new("planet", HexMap.offset_to_axial(7, 3)))
	s.bodies.append(Body.new("moon", HexMap.offset_to_axial(10, 7)))
	return s


## True if a ship or a body is in this hex.
func is_occupied(h: Vector2i) -> bool:
	for ship in ships:
		if ship.hex == h:
			return true
	for body in bodies:
		if body.hex == h:
			return true
	return false
