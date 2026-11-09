# BDG Hex

Pointy-top hex grid math for Godot 4, in plain `RefCounted` classes with no
scene-tree dependency (so it tests headless). Based on the Red Blob Games
guide: <https://www.redblobgames.com/grids/hexagons/>.

| Class | What it is |
|---|---|
| `Hex` | Static functions on axial coordinates stored in a `Vector2i` (x = q, y = r): neighbors, distance, line, ring, within, facings, arcs, pixel conversion. |
| `HexMap` | A rectangular patch of hexes in the "odd-r" layout, with offset/axial conversion, `contains` and `cells`. |
| `HexLayout` | Maps hexes to screen pixels (size and origin), picks the hex under a pixel, gives corners, and `fit()`s a map into a rectangle. |

## Facing convention

A facing is an `int` 0..5, **counterclockwise on screen starting at East**,
like the angle on a polar graph: `facing * 60` degrees.

| Facing | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| Direction | E | NE | NW | W | SW | SE |

`Hex.DIRECTIONS[f]` is the axial step for facing `f`. This differs from the
neighbor order on the Red Blob page, so do not paste its direction-indexed
snippets without checking.

Screen y points down, so the on-screen angle of a facing is negative. Use
`Hex.facing_angle(f)` (radians, for `Vector2.angle()` comparisons and node
rotation) instead of computing it by hand. `Hex.turn_left(f)` and
`Hex.turn_right(f)` avoid depending on the sign: `rotate_facing(f, +1)` turns
left.

## Examples

```gdscript
var ahead := Hex.neighbor(Vector2i(2, 3), 0)          # one hex East
var d := Hex.distance(a, b)                           # in hexes
var face := Hex.facing_toward(a, b)                   # best of the 6 facings
var left := Hex.turn_left(face)
var in_front := Hex.in_arc(a, face, b, 1)             # within 180 degrees ahead
var off := Hex.angle_off_facing(target, target_facing, shooter)   # 0..180 degrees

var clear := Hex.line_clear(a, b, func(h: Vector2i) -> bool: return rocks.has(h))

var map := HexMap.new(16, 10)
var layout := HexLayout.fit(map, Rect2(Vector2.ZERO, size))
var pixel := layout.to_pixel(hex)
var hex_under_mouse := layout.from_pixel(get_local_mouse_position())
```

## Notes

- `HexMap.offset_to_axial(col, row)` and `axial_to_offset(h)` convert between
  the odd-r columns and rows and axial coordinates.
- `Hex.line` nudges its endpoints slightly so ties on hex edges resolve the
  same way every time.
- `Hex.angle_off_facing` uses true pixel angles, so it can tell a shot from
  dead astern from one 30 degrees off, which whole facings cannot.

## Tests

`test/test_hex.gd` and `test/test_hex_map.gd` (gdUnit4) cover the math,
including the facing order and pixel round trips.
