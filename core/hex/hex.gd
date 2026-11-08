class_name Hex
extends RefCounted
## Pointy-top hex math using axial coordinates (q, r), stored in a Vector2i (x=q, y=r).
## Facing is 0..5, clockwise on screen, starting at East (0=E, 1=SE, 2=SW, 3=W, 4=NW, 5=NE).
## Reference: redblobgames.com/grids/hexagons

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0),   # 0 E
	Vector2i(0, 1),   # 1 SE
	Vector2i(-1, 1),  # 2 SW
	Vector2i(-1, 0),  # 3 W
	Vector2i(0, -1),  # 4 NW
	Vector2i(1, -1),  # 5 NE
]

static func neighbor(h: Vector2i, facing: int) -> Vector2i:
	return h + DIRECTIONS[posmod(facing, 6)]

static func neighbors(h: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRECTIONS:
		out.append(h + d)
	return out

static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2

static func rotate_facing(facing: int, steps: int) -> int:
	return posmod(facing + steps, 6)

## Facing (0..5) whose direction best points from `from` toward `to`.
static func facing_toward(from: Vector2i, to: Vector2i) -> int:
	var a := to_pixel(from, 1.0)
	var b := to_pixel(to, 1.0)
	var ang := (b - a).angle()  # radians, 0 = East, positive = clockwise (y down)
	return posmod(roundi(ang / (PI / 3.0)), 6)

## Smallest number of 60-degree turns (0..3) between two facings.
static func facing_delta(a: int, b: int) -> int:
	var d := posmod(a - b, 6)
	return mini(d, 6 - d)

## True if `target` lies within a firing arc from `origin`.
## `arc_half_width` is in facing steps: 0 = straight line only (~60-degree wedge),
## 1 = forward plus the two adjacent wedges (180 degrees), 3 = all around.
static func in_arc(origin: Vector2i, facing: int, target: Vector2i, arc_half_width: int) -> bool:
	if origin == target:
		return false
	return facing_delta(facing, facing_toward(origin, target)) <= arc_half_width

## Hexes on the straight line from a to b inclusive (for line of sight).
static func line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var n := distance(a, b)
	var out: Array[Vector2i] = []
	if n == 0:
		out.append(a)
		return out
	# nudge to avoid ties landing exactly on hex edges
	var ac := Vector3(a.x, a.y, -a.x - a.y) + Vector3(1e-6, 2e-6, -3e-6)
	var bc := Vector3(b.x, b.y, -b.x - b.y) + Vector3(1e-6, 2e-6, -3e-6)
	for i in range(n + 1):
		out.append(_cube_round(ac.lerp(bc, float(i) / n)))
	return out

static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius == 0:
		out.append(center)
		return out
	var h := center + DIRECTIONS[4] * radius
	for side in range(6):
		for _i in range(radius):
			out.append(h)
			h = neighbor(h, side)
	return out

static func within(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for q in range(-radius, radius + 1):
		for r in range(maxi(-radius, -q - radius), mini(radius, -q + radius) + 1):
			out.append(center + Vector2i(q, r))
	return out

## Pixel center of a hex. `size` is the hex's center-to-corner radius.
static func to_pixel(h: Vector2i, size: float) -> Vector2:
	var s3 := sqrt(3.0)
	return Vector2(size * (s3 * h.x + s3 / 2.0 * h.y), size * 1.5 * h.y)

static func from_pixel(p: Vector2, size: float) -> Vector2i:
	var s3 := sqrt(3.0)
	var q := (s3 / 3.0 * p.x - 1.0 / 3.0 * p.y) / size
	var r := (2.0 / 3.0 * p.y) / size
	return _cube_round(Vector3(q, r, -q - r))

static func _cube_round(c: Vector3) -> Vector2i:
	var rq := roundf(c.x)
	var rr := roundf(c.y)
	var rs := roundf(c.z)
	var dq := absf(rq - c.x)
	var dr := absf(rr - c.y)
	var ds := absf(rs - c.z)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))
