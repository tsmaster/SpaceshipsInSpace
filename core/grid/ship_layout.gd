class_name ShipLayout
extends RefCounted
## Square-tile ship interior. Pure logic, no nodes. Loaded from data/ships/*.json.
## Rooms are rectangles of cells; movement between cells in different rooms
## requires a door (an edge between two adjacent cells).

class Room:
	var id: String
	var type: String          # bridge, weapons, shields, engines, ...
	var rect: Rect2i
	func contains(c: Vector2i) -> bool:
		return rect.has_point(c)
	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				out.append(Vector2i(x, y))
		return out

const ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var name: String = ""
var rooms: Dictionary = {}      # id -> Room
var _doors: Dictionary = {}     # "x,y|x,y" (sorted) -> true
var _room_at: Dictionary = {}   # Vector2i -> Room

static func from_dict(d: Dictionary) -> ShipLayout:
	var s := ShipLayout.new()
	s.name = d.get("name", "")
	for rd in d.get("rooms", []):
		var r := Room.new()
		r.id = rd["id"]
		r.type = rd["type"]
		var rc: Array = rd["rect"]  # [x, y, w, h]
		r.rect = Rect2i(int(rc[0]), int(rc[1]), int(rc[2]), int(rc[3]))
		s.rooms[r.id] = r
		for c in r.cells():
			s._room_at[c] = r
	for dr in d.get("doors", []):  # [[x1,y1],[x2,y2]]
		s._doors[_door_key(Vector2i(dr[0][0], dr[0][1]), Vector2i(dr[1][0], dr[1][1]))] = true
	return s

static func load_file(path: String) -> ShipLayout:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Bad ship JSON: %s" % path)
		return null
	return from_dict(parsed)

static func _door_key(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var t := a
		a = b
		b = t
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]

## True if there is a door between these two adjacent cells.
func has_door(a: Vector2i, b: Vector2i) -> bool:
	return _doors.has(_door_key(a, b))

func is_walkable(c: Vector2i) -> bool:
	return _room_at.has(c)

func room_at(c: Vector2i) -> Room:
	return _room_at.get(c)

func can_step(a: Vector2i, b: Vector2i) -> bool:
	if not is_walkable(a) or not is_walkable(b):
		return false
	if (a - b).abs() != Vector2i(1, 0) and (a - b).abs() != Vector2i(0, 1):
		return false
	return _room_at[a] == _room_at[b] or _doors.has(_door_key(a, b))

## BFS path from a to b inclusive; empty if unreachable. Each step costs 1 AP.
func find_path(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_walkable(a) or not is_walkable(b):
		return out
	var came := {a: a}
	var frontier: Array[Vector2i] = [a]
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_front()
		if cur == b:
			break
		for d in ORTHO:
			var n := cur + d
			if not came.has(n) and can_step(cur, n):
				came[n] = cur
				frontier.append(n)
	if not came.has(b):
		return out
	var c := b
	while c != a:
		out.push_front(c)
		c = came[c]
	out.push_front(a)
	return out
