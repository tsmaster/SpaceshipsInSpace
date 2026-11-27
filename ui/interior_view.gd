class_name InteriorView
extends Control
## Draws a Skirmish as a vector-style deck plan: room walls with doors, crew as
## line shapes, and what the selected crew member can reach and attack. Drawing
## and hit testing only; the context decides what a click does.

const WALL_BLUE := Color(0.25, 0.45, 1.0)
const DOOR_AMBER := Color(1.0, 0.75, 0.2)
const FRIEND := Color(0.3, 1.0, 0.35)
const ENEMY := Color(1.0, 0.4, 0.25)
const ALARM_RED := Color(1.0, 0.15, 0.15)
const PADDING := 8.0
## How close to a door's middle a click counts as the door, in cells.
const DOOR_REACH := 0.3

var fight: Skirmish:
	set(value):
		fight = value
		queue_redraw()
var selected: Skirmish.Unit:
	set(value):
		selected = value
		queue_redraw()
## Cells the selected crew member can walk to, as cell -> path.
var reach := {}:
	set(value):
		reach = value
		queue_redraw()
## Enemies it can attack: {unit, text}.
var targets: Array = []:
	set(value):
		targets = value
		queue_redraw()
## Doors it can work now: [a, b] cell pairs.
var usable_doors: Array = []:
	set(value):
		usable_doors = value
		queue_redraw()
var objective_room := ""


func _init() -> void:
	resized.connect(queue_redraw)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The cells every room covers.
func bounds() -> Rect2i:
	var out := Rect2i()
	var first := true
	for room: ShipLayout.Room in fight.layout.rooms.values():
		out = room.rect if first else out.merge(room.rect)
		first = false
	return out


func cell_size() -> float:
	var b := bounds()
	return maxf(1.0, minf((size.x - 2.0 * PADDING) / b.size.x, (size.y - 2.0 * PADDING) / b.size.y))


## The pixel at the top left of a cell.
func corner(c: Vector2i) -> Vector2:
	var b := bounds()
	var s := cell_size()
	var origin := (size - Vector2(b.size) * s) / 2.0
	return origin + Vector2(c - b.position) * s


func center(c: Vector2i) -> Vector2:
	return corner(c) + Vector2.ONE * cell_size() / 2.0


func cell_at(pixel: Vector2) -> Vector2i:
	var p := (pixel - corner(Vector2i.ZERO)) / cell_size()
	return Vector2i(floori(p.x), floori(p.y))


## The usable door a click at this pixel means, as [a, b], or [] for none.
func door_at(pixel: Vector2) -> Array:
	for door in usable_doors:
		var middle := (center(door[0]) + center(door[1])) / 2.0
		if pixel.distance_to(middle) <= cell_size() * DOOR_REACH:
			return door
	return []


func _draw() -> void:
	if fight == null:
		return
	var s := cell_size()
	for room: ShipLayout.Room in fight.layout.rooms.values():
		_draw_room(room, s)
	for c: Vector2i in reach:
		var box := Rect2(corner(c), Vector2.ONE * s).grow(-s * 0.12)
		draw_rect(box, Color(FRIEND, 0.5), false, 1.5)
		_text(corner(c) + Vector2(s * 0.18, s * 0.36), str(reach[c].size() * Skirmish.MOVE_COST), s * 0.2, Color(FRIEND, 0.7))
	for door in usable_doors:
		var middle := (center(door[0]) + center(door[1])) / 2.0
		draw_arc(middle, s * 0.16, 0.0, TAU, 24, Color(Color.WHITE, 0.8), 1.5, true)
	if fight.has_alarm:
		_draw_alarm(s)
	for u in fight.units:
		if not u.alive:
			_draw_fallen(u, s)
	for u in fight.units:
		if u.alive:
			_draw_unit(u, s)
	for t in targets:
		var u: Skirmish.Unit = t["unit"]
		draw_arc(center(u.cell), s * 0.44, 0.0, TAU, 32, Color(ENEMY, 0.9), 1.5, true)
		_text(corner(u.cell) + Vector2(s * 0.06, s * 0.2), t["text"], s * 0.2, Color.WHITE)


func _draw_room(room: ShipLayout.Room, s: float) -> void:
	var rect := Rect2(corner(room.rect.position), Vector2(room.rect.size) * s)
	for x in range(1, room.rect.size.x):
		draw_line(rect.position + Vector2(x * s, 0), rect.position + Vector2(x * s, rect.size.y), Color(WALL_BLUE, 0.18), 1.0)
	for y in range(1, room.rect.size.y):
		draw_line(rect.position + Vector2(0, y * s), rect.position + Vector2(rect.size.x, y * s), Color(WALL_BLUE, 0.18), 1.0)
	var is_objective := room.id == objective_room
	var wall := FRIEND.darkened(0.25) if is_objective else WALL_BLUE
	# Walls cell by cell, leaving the doorways to be drawn as doors.
	for c in room.cells():
		for d in ShipLayout.ORTHO:
			var n := c + d
			if room.contains(n):
				continue
			var mid := center(c) + Vector2(d) * s / 2.0
			var along := Vector2(d).orthogonal() * s / 2.0
			if fight.layout.has_door(c, n):
				_glow(mid - along, mid - along * 0.55, wall)
				_glow(mid + along * 0.55, mid + along, wall)
				if fight.is_open(c, n):
					# Open: the leaves drawn back into the frame.
					for side in [-1.0, 1.0]:
						var at: Vector2 = mid + along * 0.55 * side
						_glow(at - Vector2(d) * s * 0.08, at + Vector2(d) * s * 0.08, DOOR_AMBER)
				else:
					_glow(mid - along * 0.55, mid + along * 0.55, DOOR_AMBER)
			else:
				_glow(mid - along, mid + along, wall)
	# The name sits in the middle of the room: rooms are an even number of cells
	# tall, so it falls in the gap between two rows of crew.
	var font_size := maxi(8, roundi(s * 0.14))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y / 2.0 + font_size * 0.36), room.id.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, wall)


## Boarders are circles, defenders diamonds (the guard a double one), each with
## its initial, a hull bar and, for your own, a pip per action point left.
func _draw_unit(u: Skirmish.Unit, s: float) -> void:
	var color := FRIEND if u.side == 0 else ENEMY
	if u.side == fight.side and u.ap == 0:
		color = color.darkened(0.5)
	var at := center(u.cell)
	var r := s * 0.28
	if u.side == 0:
		draw_arc(at, r, 0.0, TAU, 32, Color(color, 0.22), 6.0, true)
		draw_arc(at, r, 0.0, TAU, 32, color, 1.6, true)
	else:
		_diamond(at, r * 1.15, color)
		if u.guard:
			_diamond(at, r * 1.4, color)
	_text(at + Vector2(-s * 0.08, s * 0.09), u.name.left(1), s * 0.27, color)
	if u.hurt() and not u.guard:
		_text(at + Vector2(-s * 0.2, -s * 0.34), "FLEE", s * 0.18, Color.WHITE)
	var half := s * 0.3
	var y := s * 0.41
	var frac := float(u.hp) / maxf(1.0, u.max_hp)
	_glow(at + Vector2(-half, y), at + Vector2(-half + 2.0 * half * frac, y), color)
	if u.side == 0:
		for i in u.ap:
			draw_circle(at + Vector2((i - (u.ap - 1) / 2.0) * s * 0.12, -s * 0.41), s * 0.03, color)
	if u == selected:
		draw_arc(at, s * 0.42, 0.0, TAU, 32, Color.WHITE, 2.0, true)


## The alarm console, in a corner of its cell so crew do not hide it: amber and
## quiet, or red with a burst around it once sounded.
func _draw_alarm(s: float) -> void:
	var color := ALARM_RED if fight.alarm_raised else DOOR_AMBER
	var at := corner(fight.alarm_cell) + Vector2(s * 0.8, s * 0.2)
	var r := s * 0.1
	var box := PackedVector2Array([at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r), at + Vector2(-r, -r)])
	draw_polyline(box, Color(color, 0.22), 6.0, true)
	draw_polyline(box, color, 1.6, true)
	_text(at + Vector2(-s * 0.025, s * 0.06), "!", s * 0.18, color)
	if fight.alarm_raised:
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0)
			_glow(at + d * r * 1.6, at + d * r * 2.2, color)


func _draw_fallen(u: Skirmish.Unit, s: float) -> void:
	var color := Color(FRIEND if u.side == 0 else ENEMY, 0.35)
	var at := center(u.cell)
	var r := s * 0.14
	draw_line(at + Vector2(-r, -r), at + Vector2(r, r), color, 1.5, true)
	draw_line(at + Vector2(-r, r), at + Vector2(r, -r), color, 1.5, true)


func _diamond(at: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array([at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r), at + Vector2(r, 0)])
	draw_polyline(points, Color(color, 0.22), 6.0, true)
	draw_polyline(points, color, 1.6, true)


func _glow(a: Vector2, b: Vector2, color: Color) -> void:
	draw_line(a, b, Color(color, 0.22), 6.0, true)
	draw_line(a, b, color, 1.6, true)


func _text(at: Vector2, text: String, height: float, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(height)), color)
