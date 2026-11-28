class_name SandboxView
extends Control
## Draws a SandboxState as glowing vector lines on black: a blue hex grid with
## points up, two ships, a blue-green planet and a gray moon. It only reads the
## state; all game rules live elsewhere.

const GRID_BLUE := Color(0.25, 0.45, 1.0, 0.9)
const PLANET_TEAL := Color(0.1, 0.9, 0.75)
const MOON_GRAY := Color(0.72, 0.72, 0.75)
const ASTEROID_TAN := Color(0.85, 0.65, 0.35)
const RELAY_BLUE := Color(0.45, 0.85, 1.0)
## What an inspected relay station shows: its hidden state, now revealed.
const STATE_COLORS := {"clean": Color(0.3, 1.0, 0.35), "damaged": Color(1.0, 0.75, 0.2), "hijacked": Color(1.0, 0.3, 0.25), "ambush": Color(1.0, 0.3, 0.25)}
# Player, enemy, and neutral hulks waiting to be salvaged.
const TEAM_COLORS := [Color(0.3, 1.0, 0.35), Color(1.0, 0.4, 0.25), Color(1.0, 0.8, 0.25)]
const SALVAGED_GRAY := Color(0.5, 0.5, 0.55)
## Space kept free inside the view, so the edge lines are not cut off.
const PADDING := 8.0

var state: SandboxState:
	set(value):
		state = value
		queue_redraw()

## Zoom and pan. The view clips its drawing to its own rectangle, so a zoomed
## map never spills over the heading, log or buttons around it.
var camera := MapCamera.new()

## Drawn over the map by the screen: hexes to outline ({hex, color}) and the
## recent moves of ships ({hexes: Array[Vector2i], color}).
var marks: Array = []:
	set(value):
		marks = value
		queue_redraw()
var trails: Array = []:
	set(value):
		trails = value
		queue_redraw()

## Where each asteroid due to move this round will be: {body, hex, color}. Drawn
## as a faint copy of the rock.
var ghosts: Array = []:
	set(value):
		ghosts = value
		queue_redraw()

## Relay stations in a mission: {hex, inspected, progress, of, state, awake,
## range}. Each is drawn on its body, with its scan range outlined until it is
## inspected and an arc for how far the scan has got.
var relays: Array = []:
	set(value):
		relays = value
		queue_redraw()

## Wrecks to salvage in a mission: {hex, salvaged, cargo}. One not yet
## salvaged has its neighbors (where you may take the cargo) outlined; a
## salvaged one turns gray and shows a pip for each unit it held.
var salvage: Array = []:
	set(value):
		salvage = value
		queue_redraw()

## What patrols will watch in a smuggling run, or {}: {cones: hexes watched,
## ghosts: {hex, facing, hull} where each patrol will be, dots: {hex, safe}
## where the ship can end unseen (not safe: only with a stunt)}.
var watch: Dictionary = {}:
	set(value):
		watch = value
		queue_redraw()

## Gun ranges to show: {hexes, color}. The hexes are the edge of what a gun can
## hit (exactly at its range, in line of sight); each is outlined faintly.
var range_rings: Array = []:
	set(value):
		range_rings = value
		queue_redraw()

## Ships that have already acted this turn, drawn dimmer.
var dimmed: Array = []:
	set(value):
		dimmed = value
		queue_redraw()

## A ship drawn as if facing `preview_facing`, for planning a turn in place.
var preview_ship: SandboxState.Ship:
	set(value):
		preview_ship = value
		queue_redraw()
var preview_facing := 0:
	set(value):
		preview_facing = value
		queue_redraw()

const SLIDE_SECONDS := 0.5

var _layout: HexLayout
var _slides: Array = []  ## {thing, from, to}: display-only motion in progress
var _slide_t := 1.0


func _init() -> void:
	resized.connect(queue_redraw)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Animate things sliding from one hex to another. The state already holds the
## new positions; this only moves the drawing. Things may start or end off the
## map (rocks entering or leaving) and may no longer be in the state.
func slide(items: Array) -> void:
	_slides = items
	_slide_t = 0.0
	queue_redraw()


## Magnify about a point of this view (pixels), keeping that spot in place.
func zoom_at(focus: Vector2, factor: float) -> void:
	camera.zoom_at(focus, factor)
	queue_redraw()


func pan_by(delta: Vector2) -> void:
	camera.pan_by(delta)
	queue_redraw()


## Back to the whole map in view.
func reset_view() -> void:
	camera.reset()
	queue_redraw()


func is_sliding() -> bool:
	return not _slides.is_empty()


func _process(delta: float) -> void:
	if _slides.is_empty():
		return
	_slide_t += delta / SLIDE_SECONDS
	if _slide_t >= 1.0:
		_slides = []
	queue_redraw()


## Where to draw `thing`, which the state puts in `hex`: part way along its slide, if any.
func _center(thing: Object, hex: Vector2i) -> Vector2:
	for item in _slides:
		if item["thing"] == thing:
			var t := smoothstep(0.0, 1.0, _slide_t)
			return _layout.to_pixel(item["from"]).lerp(_layout.to_pixel(item["to"]), t)
	return _layout.to_pixel(hex)


## The number a rock's drawn shape comes from: its id, or its hex if it has none.
static func rock_seed(body: SandboxState.Body) -> int:
	return body.id if body.id >= 0 else body.hex.x * 73856093 ^ body.hex.y * 19349663


## The current layout (hex size and position), or null before there is a state.
func layout() -> HexLayout:
	return _layout


func _draw() -> void:
	if state == null:
		return
	var rect := Rect2(Vector2.ZERO, size).grow(-PADDING)
	var fitted := HexLayout.fit(state.map, rect)
	camera.area = rect
	camera.extent = Vector2(sqrt(3.0) * (state.map.cols + 0.5), 1.5 * (state.map.rows - 1) + 2.0) * fitted.size
	_layout = camera.apply(fitted)
	for h in state.map.cells():
		draw_polyline(_closed(_layout.corners(h)), GRID_BLUE, 1.5, true)
	for mark in marks:
		var pts := _closed(_layout.corners(mark["hex"]))
		draw_polyline(pts, Color(mark["color"], 0.25), 7.0, true)
		draw_polyline(pts, mark["color"], 2.5, true)
	for trail in trails:
		_draw_trail(trail)
	for ghost in ghosts:
		var body: SandboxState.Body = ghost["body"]
		_draw_asteroid(_layout.to_pixel(ghost["hex"]), _layout.size * 0.55, rock_seed(body), Color(ghost["color"], 0.4))
	for info in relays:
		if not info["inspected"]:
			for h in Hex.ring(info["hex"], info["range"]):
				draw_polyline(_closed(_layout.corners(h)), Color(RELAY_BLUE, 0.35), 2.0, true)
	for info in salvage:
		if not info["salvaged"]:
			for h in Hex.ring(info["hex"], 1):
				if state.map.contains(h):
					draw_polyline(_closed(_layout.corners(h)), Color(TEAM_COLORS[2], 0.3), 2.0, true)
	for h: Vector2i in watch.get("cones", []):
		var pts := _closed(_inset(h, 0.82))
		draw_polyline(pts, Color(TEAM_COLORS[1], 0.14), 5.0, true)
		draw_polyline(pts, Color(TEAM_COLORS[1], 0.5), 1.2, true)
	for ring in range_rings:
		for h: Vector2i in ring["hexes"]:
			var pts := _closed(_layout.corners(h))
			draw_polyline(pts, Color(ring["color"], 0.12), 5.0, true)
			draw_polyline(pts, Color(ring["color"], 0.45), 1.5, true)
	for body in state.bodies:
		var center := _center(body, body.hex)
		if body.kind == "relay":
			_draw_relay(center, _layout.size * 0.62, _relay_info(body.hex))
		elif body.kind == "planet":
			_draw_planet(center, _layout.size * 0.78)
		elif body.kind == "asteroid":
			_draw_asteroid(center, _layout.size * 0.55, rock_seed(body))
			_draw_heading(center, body)
		else:
			_draw_moon(center, _layout.size * 0.5)
	# Rocks that just left play (flew off, crashed or shattered) finish their slide.
	for item in _slides:
		var gone = item["thing"]
		if gone is SandboxState.Body and not state.bodies.has(gone):
			_draw_asteroid(_center(gone, gone.hex), _layout.size * 0.55, rock_seed(gone), Color(ASTEROID_TAN, 1.0 - _slide_t))
	for ship in state.ships:
		if not ship.alive and ship.hull != "station":
			_draw_wreck(ship)
	for ship in state.ships:
		if ship.alive:
			if ship.hull == "station":
				_draw_station_hull(ship)  # the relay's own icon is its picture
			else:
				_draw_ship(ship)
	for ghost in watch.get("ghosts", []):
		var angle := Hex.facing_angle(ghost["facing"])
		for line in VectorShapes.place(VectorShapes.HULLS[ghost["hull"]], _layout.to_pixel(ghost["hex"]), angle, _layout.size * 0.5):
			_glow(line, Color(TEAM_COLORS[1], 0.45), false)
	for dot in watch.get("dots", []):
		_glow_circle(_layout.to_pixel(dot["hex"]), _layout.size * 0.12, Color(0.4, 0.9, 1.0) if dot["safe"] else TEAM_COLORS[2])


## What is left of a destroyed ship: its hull outline broken into separate
## shards, each shorter, turned and pushed outward, with a few specks between.
## Bright enough to read as metal, not as a faded ship. It blocks the hex, so it
## stays on the map. The scatter comes from the hex, so it is steady every frame.
func _draw_wreck(ship: SandboxState.Ship) -> void:
	var color: Color = TEAM_COLORS[ship.team % TEAM_COLORS.size()].darkened(0.25)
	var emptied := _salvaged_at(ship.hex)
	if not emptied.is_empty():
		color = SALVAGED_GRAY
	var center := _center(ship, ship.hex)
	var scale := _layout.size * 0.62
	var rng := RandomNumberGenerator.new()
	rng.seed = ship.hex.x * 73856093 ^ ship.hex.y * 19349663
	var angle := Hex.facing_angle(ship.facing)
	for line in VectorShapes.place(VectorShapes.HULLS[ship.hull], center, angle, scale):
		for i in range(line.size() - 1):
			var mid := (line[i] + line[i + 1]) * 0.5
			var half := (line[i + 1] - line[i]) * 0.5 * rng.randf_range(0.5, 0.9)
			half = half.rotated(rng.randf_range(-0.9, 0.9))
			var out := mid - center
			var push := (out.normalized() if out.length() > 0.5 else Vector2.from_angle(rng.randf() * TAU)) * _layout.size * rng.randf_range(0.15, 0.4)
			var at := mid + push
			_glow(PackedVector2Array([at - half, at + half]), color)
	for i in 4:
		var spot := center + Vector2.from_angle(rng.randf() * TAU) * _layout.size * rng.randf_range(0.25, 0.7)
		_glow_circle(spot, _layout.size * 0.04, color)
	for i in int(emptied.get("cargo", 0)):
		var x := (i - (int(emptied["cargo"]) - 1) * 0.5) * _layout.size * 0.28
		_glow_circle(center + Vector2(x, _layout.size * 0.8), _layout.size * 0.08, TEAM_COLORS[2])


## The salvage entry for a wreck in this hex that has been emptied, or {}.
func _salvaged_at(h: Vector2i) -> Dictionary:
	for info in salvage:
		if info["hex"] == h and info["salvaged"]:
			return info
	return {}


func _draw_ship(ship: SandboxState.Ship) -> void:
	var color: Color = TEAM_COLORS[ship.team % TEAM_COLORS.size()]
	if dimmed.has(ship):
		color = color.darkened(0.55)
	var center := _center(ship, ship.hex)
	var angle := Hex.facing_angle(preview_facing if ship == preview_ship else ship.facing)
	var scale := _layout.size * 0.62
	for line in VectorShapes.place(VectorShapes.HULLS[ship.hull], center, angle, scale):
		_glow(line, color)
	for line in VectorShapes.place(VectorShapes.FLAMES[ship.hull], center, angle, scale):
		_glow(line, color.darkened(0.35))
	# Hull bar under the ship.
	var half := _layout.size * 0.55
	var y := _layout.size * 0.95
	var frac := float(ship.hp) / maxf(1.0, ship.max_hp)
	_glow(PackedVector2Array([center + Vector2(-half, y), center + Vector2(-half + 2.0 * half * frac, y)]), color)


func _draw_trail(trail: Dictionary) -> void:
	var pts := PackedVector2Array()
	for h: Vector2i in trail["hexes"]:
		pts.append(_layout.to_pixel(h))
	if pts.size() < 2:
		return
	draw_polyline(pts, Color(trail["color"], 0.5), 2.0, true)


func _draw_planet(center: Vector2, radius: float) -> void:
	_glow_circle(center, radius, PLANET_TEAL)
	# Latitude lines: shallow arcs bowing toward the south pole.
	for lat in [-0.5, 0.0, 0.5]:
		var pts := PackedVector2Array()
		var half_width := sqrt(1.0 - lat * lat)
		for i in range(17):
			var t := -1.0 + 2.0 * i / 16.0
			pts.append(center + Vector2(t * half_width, lat + 0.1 * (1.0 - t * t)) * radius)
		_glow(pts, PLANET_TEAL.darkened(0.45), false)
	for land in VectorShapes.CONTINENTS:
		var pts := PackedVector2Array()
		for p: Vector2 in land:
			pts.append(center + p * radius)
		_glow(pts, PLANET_TEAL.lightened(0.35))


## A lumpy outline, like the arcade rocks. The shape comes from the hex, so it
## is the same every frame (display only; no game rules depend on it).
func _draw_asteroid(center: Vector2, radius: float, shape_seed: int, color := ASTEROID_TAN) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	var points := PackedVector2Array()
	var count := rng.randi_range(8, 11)
	var spin := rng.randf() * TAU
	for i in count:
		var angle := spin + TAU * i / count
		points.append(center + Vector2.from_angle(angle) * radius * rng.randf_range(0.65, 1.1))
	_glow(_closed(points), color)


## A small arrow out from a drifting rock along its heading: bright if it moves
## this round, dim if it rests.
func _draw_heading(center: Vector2, body: SandboxState.Body) -> void:
	if body.heading < 0:
		return
	var dir := Hex.to_pixel(Hex.DIRECTIONS[body.heading], 1.0).normalized()
	var side := dir.orthogonal()
	var tail := center + dir * _layout.size * 0.62
	var tip := center + dir * _layout.size * 0.92
	var color := Color(ASTEROID_TAN, 0.95 if body.timer <= 1 else 0.35)
	_glow(PackedVector2Array([tail, tip]), color)
	_glow(PackedVector2Array([tip - dir * _layout.size * 0.14 + side * _layout.size * 0.1, tip, tip - dir * _layout.size * 0.14 - side * _layout.size * 0.1]), color)


func _relay_info(h: Vector2i) -> Dictionary:
	for info in relays:
		if info["hex"] == h:
			return info
	return {}


## A relay station: a hexagonal hub with three antennas. Blue until inspected,
## then colored by what was found; red once its guns are up.
func _draw_relay(center: Vector2, radius: float, info: Dictionary) -> void:
	var color := RELAY_BLUE
	if info.get("inspected", false):
		color = STATE_COLORS.get(info["state"], RELAY_BLUE)
	elif info.get("awake", false):
		color = STATE_COLORS["hijacked"]
	var hub := PackedVector2Array()
	for i in 6:
		hub.append(center + Vector2.from_angle(TAU * i / 6.0 + TAU / 12.0) * radius * 0.6)
	_glow(_closed(hub), color)
	for i in 3:
		var dir := Vector2.from_angle(TAU * i / 3.0 - PI / 2.0)
		var side := dir.orthogonal()
		var base := center + dir * radius * 0.6
		var tip := center + dir * radius * 1.0
		_glow(PackedVector2Array([base, tip]), color)
		_glow(PackedVector2Array([tip - side * radius * 0.16, tip + side * radius * 0.16]), color)
	_glow_circle(center, radius * 0.14, color)
	var progress: int = info.get("progress", 0)
	if progress > 0 and not info.get("inspected", false):
		var sweep := TAU * progress / maxf(1.0, info["of"])
		draw_arc(center, radius * 1.3, -PI / 2.0, -PI / 2.0 + sweep, 32, Color(RELAY_BLUE, 0.9), 3.0, true)


## Only a hull bar for a station's guns, under the relay icon.
func _draw_station_hull(ship: SandboxState.Ship) -> void:
	var center := _center(ship, ship.hex)
	var half := _layout.size * 0.55
	var y := _layout.size * 0.95
	var frac := float(ship.hp) / maxf(1.0, ship.max_hp)
	_glow(PackedVector2Array([center + Vector2(-half, y), center + Vector2(-half + 2.0 * half * frac, y)]), TEAM_COLORS[1])


func _draw_moon(center: Vector2, radius: float) -> void:
	_glow_circle(center, radius, MOON_GRAY)
	for crater in VectorShapes.CRATERS:
		_glow_circle(center + (crater[0] as Vector2) * radius, crater[1] * radius, MOON_GRAY.darkened(0.3))


## A line with a wide faint copy under it, like a phosphor trace.
func _glow(points: PackedVector2Array, color: Color, bright := true) -> void:
	draw_polyline(points, Color(color, 0.22), 6.0, true)
	draw_polyline(points, color, 1.6 if bright else 1.2, true)


func _glow_circle(center: Vector2, radius: float, color: Color) -> void:
	draw_arc(center, radius, 0.0, TAU, 48, Color(color, 0.22), 6.0, true)
	draw_arc(center, radius, 0.0, TAU, 48, color, 1.6, true)


## A hex's corners drawn in toward its middle.
func _inset(h: Vector2i, by: float) -> PackedVector2Array:
	var center := _layout.to_pixel(h)
	var out := PackedVector2Array()
	for p in _layout.corners(h):
		out.append(center.lerp(p, by))
	return out


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out
