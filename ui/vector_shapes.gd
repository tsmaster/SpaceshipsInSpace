class_name VectorShapes
extends RefCounted
## Line drawings of ships, in the style of 1970s and early 1980s vector arcade
## games (Asteroids, Space Wars). Each shape is a list of polylines in unit
## space: the nose points along +x and the hull is about 1 unit from the center
## to the nose. Scale and rotate them when drawing.

const HULLS := {
	# Asteroids-style arrow with a notched tail.
	"arrow": [
		[Vector2(1, 0), Vector2(-0.8, 0.65), Vector2(-0.5, 0), Vector2(-0.8, -0.65), Vector2(1, 0)],
	],
	# A swept-wing fighter with a cockpit line.
	"wedge": [
		[
			Vector2(0.95, 0),
			Vector2(0.1, 0.25),
			Vector2(-0.7, 0.9),
			Vector2(-0.45, 0.2),
			Vector2(-0.8, 0),
			Vector2(-0.45, -0.2),
			Vector2(-0.7, -0.9),
			Vector2(0.1, -0.25),
			Vector2(0.95, 0),
		],
		[Vector2(0.45, 0), Vector2(0.05, 0)],
	],
	# A boxy freighter: a long hull with a blunt nose and two cargo bays.
	"freighter": [
		[Vector2(1, 0), Vector2(0.7, 0.45), Vector2(-0.8, 0.45), Vector2(-0.8, -0.45), Vector2(0.7, -0.45), Vector2(1, 0)],
		[Vector2(0.2, 0.45), Vector2(0.2, -0.45)],
		[Vector2(-0.3, 0.45), Vector2(-0.3, -0.45)],
	],
}

## Engine flame lines, drawn behind a ship that is thrusting (or just for show).
const FLAMES := {
	"arrow": [[Vector2(-0.55, 0.2), Vector2(-1.0, 0), Vector2(-0.55, -0.2)]],
	"wedge": [
		[Vector2(-0.55, 0.12), Vector2(-0.95, 0.05)],
		[Vector2(-0.55, -0.12), Vector2(-0.95, -0.05)],
	],
	"freighter": [
		[Vector2(-0.8, 0.25), Vector2(-1.15, 0.25)],
		[Vector2(-0.8, -0.25), Vector2(-1.15, -0.25)],
	],
}

## Rough continents for the planet, in a unit circle.
const CONTINENTS := [
	[Vector2(-0.55, -0.2), Vector2(-0.35, -0.45), Vector2(-0.1, -0.4), Vector2(0.05, -0.15), Vector2(-0.2, 0.0), Vector2(-0.4, 0.1), Vector2(-0.55, -0.2)],
	[Vector2(0.2, 0.2), Vector2(0.45, 0.1), Vector2(0.6, 0.3), Vector2(0.4, 0.55), Vector2(0.15, 0.45), Vector2(0.2, 0.2)],
]

## Craters for the moon: [center, radius] in a unit circle.
const CRATERS := [
	[Vector2(-0.3, -0.25), 0.24],
	[Vector2(0.28, 0.1), 0.17],
	[Vector2(-0.05, 0.42), 0.12],
]


## The hull's polylines, each point rotated by `angle` (radians), scaled by
## `scale` and moved to `center`.
static func place(lines: Array, center: Vector2, angle: float, scale: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for line in lines:
		var pts := PackedVector2Array()
		for p: Vector2 in line:
			pts.append(center + p.rotated(angle) * scale)
		out.append(pts)
	return out
