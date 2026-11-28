class_name SandboxContext
extends ScreenContext
## The ship combat sandbox, now a duel: you (green) against a computer pilot
## (red-orange). Your turn: pick a speed (Up/Down), click the hexes you fly
## through one at a time, Enter to go; at speed 0 Left/Right or a click turns you
## on the spot instead. Then click the enemy to fire, or Enter to hold fire. Backspace or right-click undoes a step. R restarts, Esc leaves.
## With touch_controls (on Android) a column of buttons does all of that: tap a
## hex or ship on the map, and use the buttons for speed, turning, undo, go.
## The map zooms and pans: pinch and drag with fingers, or wheel and drag with
## the mouse (a drag that moves more than a few pixels is never a click).
## Home or a middle click puts the whole map back in view; on touch a Fit map
## button shows while the map is zoomed.

signal back_requested

const HINT_GREEN := Color(0.3, 1.0, 0.35, 0.75)
const SAFE := Color(0.3, 1.0, 0.35)
const STUNT := Color(1.0, 0.75, 0.2)
const TARGET := Color(1.0, 0.3, 0.25)
const TOUCH_COLUMN_WIDTH := 224
## How far a press may move and still count as a tap (pixels), and the zoom
## for one notch of the mouse wheel.
const DRAG_THRESHOLD := 14.0
const WHEEL_ZOOM := 1.2

## Where battle logs are written (see BattleLogFile); empty turns logging off.
var log_directory := "user://battle_logs"

## Ships on each side: 1 is the duel, 2 is two-on-two (design.md 3.1). In
## two-on-two you choose which of your ships acts next: tap one, or Tab / the
## Next ship button; each ship moves and then fires before the next goes.
var ships_per_side := 1

## Fly a mission (see MissionCatalog) instead of a duel: "relay_inspection"
## (design.md 3.6), "escort" (3.7), "salvage" (3.8) or "smuggling" (3.10).
## Empty is a plain duel.
var mission_id := ""

## Asteroids for the mission; -1 uses the mission's own number (tests set 0).
var mission_asteroids := -1

## How many fixed asteroids to scatter (tests set 0 for open space).
var asteroid_count := 6

## Show the on-screen button column and the touch wording (tests may set it).
var touch_controls := TouchTheme.wanted()
## A frames-per-second readout in the top right corner.
var show_fps := TouchTheme.show_fps()
var _fps_label: Label

## Pause between the computer's move and its shot, so you can follow it.
var enemy_delay := 0.7

## Not called `state`: Context already has a lifecycle `state`.
var sandbox: SandboxState
var duel: DuelState
var view: SandboxView
var plan_speed := 0
var plan_steps: Array = []
## At speed 0 a ship may turn in place to any facing; the one chosen so far.
var plan_facing := 0

var _hud: Label
var _buttons: VBoxContainer
var _slower: Button
var _faster: Button
var _turn_left: Button
var _turn_right: Button
var _fit: Button
var _undo: Button
var _next_ship: Button
var _go: Button
var _log: Label
var _busy := false
var _fingers := {}  ## touch index -> position, for the fingers now down
var _pressed := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _battle_log: BattleLogFile


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)

	view = SandboxView.new()
	# The map's own rectangle: below the heading and HUD, above the log. It
	# clips its drawing, so a zoomed map stays inside it.
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_left = 16
	view.offset_top = 96 if mission_id == "" else 136  # missions say more
	view.offset_right = -16
	view.offset_bottom = -112
	screen.add_child(view)

	var heading := Label.new()
	var title := MissionCatalog.title(mission_id) if mission_id != "" else "Ship Duel"
	heading.text = title if touch_controls else title + "    (Esc: back, R: restart, Home: fit map)"
	heading.position = Vector2(16, 12)
	heading.add_theme_color_override("font_color", TitleContext.GREEN)
	screen.add_child(heading)

	if show_fps:
		_fps_label = Label.new()
		_fps_label.anchor_left = 1.0
		_fps_label.anchor_right = 1.0
		_fps_label.offset_left = -160
		_fps_label.offset_right = -16
		_fps_label.offset_top = 12
		_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_fps_label.add_theme_color_override("font_color", HINT_GREEN)
		screen.add_child(_fps_label)

	_hud = Label.new()
	_hud.position = Vector2(16, 38)
	_hud.add_theme_color_override("font_color", HINT_GREEN)
	screen.add_child(_hud)

	_log = Label.new()
	_log.anchor_top = 1.0
	_log.anchor_bottom = 1.0
	_log.anchor_right = 1.0
	_log.offset_left = 16
	_log.offset_right = -16
	_log.offset_top = -112
	_log.offset_bottom = -8
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log.add_theme_color_override("font_color", Color(0.6, 0.75, 0.6, 0.85))
	screen.add_child(_log)

	if touch_controls:
		_build_touch_controls()

	_start_duel()


## A column of big buttons down the right edge; the map and log keep clear of it.
func _build_touch_controls() -> void:
	_buttons = VBoxContainer.new()
	_buttons.anchor_left = 1.0
	_buttons.anchor_right = 1.0
	_buttons.anchor_bottom = 1.0
	_buttons.offset_left = -TOUCH_COLUMN_WIDTH + 12
	_buttons.offset_right = -12
	_buttons.offset_top = 88
	_buttons.offset_bottom = -12
	_buttons.add_theme_constant_override("separation", 8)
	screen.add_child(_buttons)
	_fit = _add_button("Fit map", reset_view)
	_fit.visible = false  # only while zoomed, so it does not crowd the column
	_slower = _add_button("Slower", change_speed.bind(-1))
	_faster = _add_button("Faster", change_speed.bind(1))
	_turn_left = _add_button("Turn left", turn_in_place.bind(1))
	_turn_right = _add_button("Turn right", turn_in_place.bind(-1))
	_undo = _add_button("Undo", undo_step)
	if ships_per_side > 1:
		_next_ship = _add_button("Next ship", cycle_ship)
	_go = _add_button("Go", go)
	_add_button("Back", back_requested.emit)
	view.offset_top = 136
	view.offset_right = -TOUCH_COLUMN_WIDTH - 16
	view.offset_bottom = -132
	_log.offset_right = -TOUCH_COLUMN_WIDTH - 4
	_log.offset_top = -132


func _add_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Enter must not press the last-tapped button
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", SAFE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", SAFE)
	button.add_theme_color_override("font_disabled_color", SAFE.darkened(0.6))
	button.add_theme_stylebox_override("normal", _button_style(SAFE.darkened(0.2), Color.BLACK))
	button.add_theme_stylebox_override("hover", _button_style(SAFE.darkened(0.2), Color.BLACK))
	button.add_theme_stylebox_override("pressed", _button_style(Color.WHITE, Color(0.1, 0.3, 0.12)))
	button.add_theme_stylebox_override("disabled", _button_style(SAFE.darkened(0.7), Color.BLACK))
	button.pressed.connect(action)
	_buttons.add_child(button)
	return button


## Vector look: a thin bright outline on black, no fill to speak of.
func _button_style(edge: Color, fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style


## The Go button (or Enter): carry out the move, hold fire, or fight again.
func go() -> void:
	if duel.phase == DuelState.Phase.OVER:
		_start_duel()
	elif duel.phase == DuelState.Phase.MOVE:
		confirm_move()
	elif duel.phase == DuelState.Phase.FIRE:
		hold_fire()


func _start_duel() -> void:
	_close_battle_log("restarted")
	if mission_id != "":
		duel = MissionCatalog.make(mission_id, randi(), mission_asteroids)
	else:
		duel = DuelState.make_default(randi(), asteroid_count, ships_per_side)
	_open_battle_log()
	sandbox = duel.world
	view.state = sandbox
	duel.drifted.connect(view.slide)
	_busy = false
	_begin_plan()


# -- Battle log -------------------------------------------------------------


func _open_battle_log() -> void:
	_battle_log = BattleLogFile.open_new(log_directory, duel.seed_value)
	if _battle_log == null:
		return
	for e in duel.events:
		_battle_log.write_event(e)
	duel.event_logged.connect(_battle_log.write_event)
	print("Battle log: ", ProjectSettings.globalize_path(_battle_log.path))


## Finish the current log; if the battle was not over, note why it stopped.
func _close_battle_log(reason: String) -> void:
	if duel != null:
		duel.abandon(reason)
	if _battle_log != null:
		_battle_log.close()
		_battle_log = null


func _exit_tree() -> void:
	_close_battle_log("left")


# -- Player turn ------------------------------------------------------------


func _begin_plan() -> void:
	plan_steps = []
	plan_speed = duel.active.throttle if duel.active != null else 0
	plan_facing = duel.active.facing if duel.active != null else 0
	var options := duel.throttle_options(duel.active)
	plan_speed = clampi(plan_speed, options[0], options[-1])
	_refresh()


## Make `ship` (one of yours that has not acted) the one that moves next. Your
## plan starts over for it. Returns false if that is not allowed now.
func select_ship(ship: SandboxState.Ship) -> bool:
	if not _can_plan() or not duel.can_activate(ship):
		return false
	if ship != duel.active:
		duel.activate(ship)
		_begin_plan()
	return true


## Switch to the next ship still waiting to act (the previous one if `step` is -1).
func cycle_ship(step := 1) -> void:
	var waiting := duel.unacted()
	if not _can_plan() or waiting.size() < 2:
		return
	select_ship(waiting[posmod(waiting.find(duel.active) + step, waiting.size())])


## Change the planned speed by one step (only before the first hex is chosen).
func change_speed(delta: int) -> void:
	if not _can_plan() or not plan_steps.is_empty():
		return
	var options := duel.throttle_options(duel.active)
	plan_speed = clampi(plan_speed + delta, options[0], options[-1])
	_refresh()


## Choose the facing for a turn in place (only at speed 0): 0..5.
func set_plan_facing(facing: int) -> void:
	if not _can_plan() or plan_speed != 0:
		return
	plan_facing = posmod(facing, 6)
	_refresh()


## Swing the planned facing: positive steps turn left, negative turn right.
func turn_in_place(steps: int) -> void:
	set_plan_facing(plan_facing + steps)


## Where the plan currently ends: hex and facing.
func plan_end() -> Dictionary:
	if plan_steps.is_empty():
		return {"hex": duel.active.hex, "facing": duel.active.facing}
	return plan_steps[-1]


## Choose the next hex of the move. Returns true if it was a legal next step.
func add_step(hex: Vector2i) -> bool:
	if not _can_plan() or plan_steps.size() >= plan_speed:
		return false
	var end := plan_end()
	for opt in duel.step_options(duel.active, end["hex"], end["facing"]):
		if opt["hex"] == hex:
			plan_steps.append(opt)
			_refresh()
			return true
	return false


func undo_step() -> void:
	if _can_plan() and not plan_steps.is_empty():
		plan_steps.pop_back()
		_refresh()


## Carry out the planned move, if it is complete.
func confirm_move() -> bool:
	if not _can_plan() or plan_steps.size() != plan_speed:
		return false
	var ok := duel.execute_move(plan_steps, plan_speed, plan_facing if plan_speed == 0 else -1)
	plan_steps = []
	_refresh()
	return ok


func fire_at(target: SandboxState.Ship) -> bool:
	if _busy or duel.phase != DuelState.Phase.FIRE or duel.active.team != 0:
		return false
	var ok := duel.fire(target)
	if ok:
		_after_player()
	return ok


func hold_fire() -> void:
	if _busy or duel.phase != DuelState.Phase.FIRE or duel.active.team != 0:
		return
	duel.skip_fire()
	_after_player()


func _can_plan() -> bool:
	return not _busy and duel.phase == DuelState.Phase.MOVE and duel.active != null and duel.active.team == 0


func _after_player() -> void:
	_refresh()
	if duel.phase == DuelState.Phase.OVER:
		return
	if duel.active != null and duel.active.team == 1:
		await _run_enemy_side()
	_begin_plan()


# -- Computer turn ----------------------------------------------------------


func _run_enemy_side() -> void:
	_busy = true
	while duel.phase != DuelState.Phase.OVER and duel.active != null and duel.active.team == 1:
		await _pause()
		duel.ai_move()
		_refresh()
		await _pause()
		if duel.phase == DuelState.Phase.FIRE:
			duel.ai_fire()
		_refresh()
	_busy = false


func _pause() -> void:
	if enemy_delay > 0.0 and is_inside_tree():
		await get_tree().create_timer(enemy_delay).timeout


# -- Input ------------------------------------------------------------------


## Taps, drags and pinches on the map. A finger (or the left mouse button) that
## stays put and lifts is a click; one that moves pans the map; two fingers
## pinch to zoom and drag to pan. The wheel zooms. Godot also turns the first
## finger into mouse events, which is what the one-finger path reads.
func _input(event: InputEvent) -> void:
	if view.layout() == null:
		return
	if event is InputEventScreenTouch:
		_touch_changed(event)
	elif event is InputEventScreenDrag:
		_finger_dragged(event)
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion and _pressed and _fingers.size() < 2:
		if not _dragged and event.position.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragged = true
		if _dragged:
			view.pan_by(event.relative)


func _over_map(position: Vector2) -> bool:
	if _buttons != null and _buttons.get_global_rect().has_point(position):
		return false  # a button tap is not a tap on the map
	return view.get_global_rect().has_point(position)


func _mouse_button(event: InputEventMouseButton) -> void:
	if not _over_map(event.position):
		return
	var local := event.position - view.global_position
	if event.pressed:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				undo_step()
			MOUSE_BUTTON_MIDDLE:
				reset_view()
			MOUSE_BUTTON_WHEEL_UP:
				view.zoom_at(local, WHEEL_ZOOM)
			MOUSE_BUTTON_WHEEL_DOWN:
				view.zoom_at(local, 1.0 / WHEEL_ZOOM)
			MOUSE_BUTTON_LEFT:
				_pressed = true
				_dragged = _fingers.size() >= 2
				_press_pos = event.position
	elif event.button_index == MOUSE_BUTTON_LEFT and _pressed:
		_pressed = false
		if not _dragged:
			click_hex(view.layout().from_pixel(local))


func _touch_changed(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_fingers[event.index] = event.position
		if _fingers.size() >= 2:
			_dragged = true  # it was a pinch, not a tap
	else:
		_fingers.erase(event.index)


func _finger_dragged(event: InputEventScreenDrag) -> void:
	if not _fingers.has(event.index):
		return
	var before := _finger_gap()
	_fingers[event.index] = event.position
	if _fingers.size() < 2:
		return
	var after := _finger_gap()
	var middle := _finger_middle() - view.global_position
	if before > 1.0:
		view.zoom_at(middle, after / before)
	view.pan_by(event.relative / _fingers.size())


## Distance between the first two fingers down, and the point halfway between.
func _finger_gap() -> float:
	var points := _fingers.values()
	return (points[0] as Vector2).distance_to(points[1]) if points.size() >= 2 else 0.0


func _finger_middle() -> Vector2:
	var points := _fingers.values()
	return ((points[0] as Vector2) + (points[1] as Vector2)) / 2.0


## A left click on a hex: fly there, or shoot the ship in it.
func click_hex(hex: Vector2i) -> void:
	var tapped := sandbox.ship_at(hex)
	if duel.phase == DuelState.Phase.FIRE:
		if tapped != null:
			fire_at(tapped)
	elif tapped != null and tapped != duel.active and tapped.team == 0 and select_ship(tapped):
		return  # tapping another of your ships picks it
	elif plan_speed == 0 and _can_plan() and hex != duel.active.hex:
		set_plan_facing(Hex.facing_toward(duel.active.hex, hex))
	else:
		add_step(hex)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
	elif event.is_action_pressed(&"ui_up"):
		change_speed(1)
	elif event.is_action_pressed(&"ui_down"):
		change_speed(-1)
	elif event.is_action_pressed(&"ui_left"):
		turn_in_place(1)
	elif event.is_action_pressed(&"ui_right"):
		turn_in_place(-1)
	elif event.is_action_pressed(&"ui_accept"):
		if duel.phase != DuelState.Phase.OVER:
			go()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_BACKSPACE:
			undo_step()
		elif event.keycode == KEY_R:
			_start_duel()
		elif event.keycode == KEY_TAB:
			cycle_ship(-1 if event.shift_pressed else 1)
		elif event.keycode == KEY_HOME:
			reset_view()


# -- Display ----------------------------------------------------------------


## Whole map in view again (zoom 1, centered).
func reset_view() -> void:
	view.reset_view()


func _process(_delta: float) -> void:
	if _fit != null:
		_fit.visible = view.camera.zoom > 1.001 or view.camera.pan.length() > 1.0
	if _fps_label != null:
		_fps_label.text = "%d fps" % Engine.get_frames_per_second()


func _refresh() -> void:
	var marks := []
	var enemy_trails := []
	if duel.phase == DuelState.Phase.MOVE and _can_plan():
		var end := plan_end()
		var turns := duel.count_turns(plan_steps)
		if plan_speed == 0:  # a turn in place: outline the six facings
			for f in range(6):
				marks.append({"hex": Hex.neighbor(duel.active.hex, f), "color": Color.WHITE if f == plan_facing else SAFE.darkened(0.35)})
		if plan_steps.size() < plan_speed:
			for opt in duel.step_options(duel.active, end["hex"], end["facing"]):
				var over: bool = turns + (1 if opt["turned"] else 0) > duel.active.turn_budget
				marks.append({"hex": opt["hex"], "color": STUNT if over else SAFE})
	if _can_plan() and duel.unacted().size() > 1:  # show which ship is chosen and which wait
		for s in duel.unacted():
			marks.append({"hex": s.hex, "color": Color.WHITE if s == duel.active else SAFE.darkened(0.35)})
	if duel.phase == DuelState.Phase.FIRE and duel.active != null and duel.active.team == 0:
		for t in duel.targets_for(duel.active):
			marks.append({"hex": t.hex, "color": TARGET})
	view.marks = marks
	# Slipping past patrols, your gun's reach is only clutter.
	var smuggle := duel.mission as SmugglingMission
	var sneaking := smuggle != null and not smuggle.hostile and duel.phase == DuelState.Phase.MOVE
	view.range_rings = ([] if sneaking else _range_rings()) + _exit_rings()
	view.relays = _relay_marks()
	view.salvage = _salvage_marks()
	view.watch = _watch_marks()
	view.dimmed = sandbox.ships.filter(func(s: SandboxState.Ship) -> bool: return duel.has_acted(s))
	view.preview_ship = duel.active if _can_plan() and plan_speed == 0 else null
	view.preview_facing = plan_facing
	var ghosts := []
	for f in duel.asteroid_forecast():
		if not f["leaves"]:
			var struck := sandbox.ship_at(f["to"]) != null
			ghosts.append({"body": f["body"], "hex": f["to"], "color": TARGET if struck else SandboxView.ASTEROID_TAN})
	view.ghosts = ghosts
	var trails := []
	if _can_plan() and not plan_steps.is_empty():
		var pts: Array[Vector2i] = [duel.active.hex]
		for st in plan_steps:
			pts.append(st["hex"])
		trails.append({"hexes": pts, "color": SAFE})
	for ship in duel.trails:
		if ship.alive and not (_can_plan() and ship == duel.active):
			trails.append({"hexes": duel.trails[ship], "color": SandboxView.TEAM_COLORS[ship.team % 2].darkened(0.2)})
	view.trails = trails
	_hud.text = _hud_text()
	_refresh_buttons()
	_log.text = "\n".join(duel.log_lines.slice(-5))


func _refresh_buttons() -> void:
	if _buttons == null:
		return
	var planning := _can_plan()
	var can_slow := false
	var can_speed := false
	if planning and plan_steps.is_empty():
		var options := duel.throttle_options(duel.active)
		can_slow = plan_speed > options[0]
		can_speed = plan_speed < options[-1]
	_slower.disabled = not can_slow
	_faster.disabled = not can_speed
	_turn_left.disabled = not planning or plan_speed != 0
	_turn_right.disabled = _turn_left.disabled
	_undo.disabled = not planning or plan_steps.is_empty()
	if _next_ship != null:
		_next_ship.disabled = not planning or duel.unacted().size() < 2
	if duel.phase == DuelState.Phase.OVER:
		_go.text = "Again"
		_go.disabled = false
	elif duel.phase == DuelState.Phase.FIRE and not _busy and duel.active.team == 0:
		_go.text = "Hold fire"
		_go.disabled = false
	else:
		_go.text = "Go"
		_go.disabled = not planning or plan_steps.size() != plan_speed


## What the view draws for each relay station.
## The edge of your active ship's gun range, minus the hexes a rock, planet or
## station hides from it: from where the planned move ends while you plan, from
## where it stands while you choose a shot.
func _range_rings() -> Array:
	var ship := duel.active
	if ship == null or ship.team != 0 or not ship.alive or duel.phase == DuelState.Phase.OVER:
		return []
	var origin := ship.hex
	if _can_plan():
		origin = plan_end()["hex"]
	elif duel.phase != DuelState.Phase.FIRE:
		return []
	var hexes: Array[Vector2i] = []
	for h in Hex.ring(origin, ship.gun_range):
		if sandbox.map.contains(h) and not sandbox.bodies.any(func(b: SandboxState.Body) -> bool: return b.hex == h) and duel.has_line_of_sight(origin, h):
			hexes.append(h)
	return [{"hexes": hexes, "color": SAFE}]


func _relay_marks() -> Array:
	var out := []
	var relay := duel.mission as RelayMission
	if relay == null:
		return out
	for st in relay.stations:
		out.append({"hex": st.hex, "inspected": st.inspected, "progress": st.progress, "of": relay.scan_turns, "state": st.state, "awake": st.awake, "range": relay.scan_range})
	return out


## A mission's exit column, outlined like a range ring: always for the
## escort, and for a salvage run once the quota is aboard.
func _exit_rings() -> Array:
	var hexes: Array[Vector2i] = []
	var escort := duel.mission as EscortMission
	if escort != null:
		hexes = escort.exit_hexes(duel)
	var run := duel.mission as SalvageMission
	if run != null and run.loaded():
		hexes = run.exit_hexes(duel)
	var smuggle := duel.mission as SmugglingMission
	if smuggle != null:
		hexes = smuggle.exit_hexes(duel)
	return [] if hexes.is_empty() else [{"hexes": hexes, "color": TitleContext.GREEN}]


func _salvage_marks() -> Array:
	var run := duel.mission as SalvageMission
	if run == null:
		return []
	return run.wrecks.map(func(w: SalvageMission.Wreck) -> Dictionary: return {"hex": w.hex, "salvaged": w.salvaged, "cargo": w.cargo if w.salvaged else 0})


## While the patrols are quiet and you plan a move: what they will watch after
## it, where they will be, and where you can end unseen. Empty otherwise.
func _watch_marks() -> Dictionary:
	var m := duel.mission as SmugglingMission
	if m == null or m.hostile or duel.phase == DuelState.Phase.OVER or not _can_plan():
		return {}
	var me := m.player(duel)
	var end: Vector2i = plan_end()["hex"] if plan_steps.size() == plan_speed else me.hex
	var ghosts: Array = m.next_poses(duel, end).map(func(pose: Dictionary) -> Dictionary: return {"hex": pose["hex"], "facing": pose["facing"], "hull": pose["patrol"].ship.hull})
	var dots: Array = []
	var ends := m.reach(duel, plan_steps, plan_speed)
	for h: Vector2i in ends:
		if not m.seen_after(duel, h):
			dots.append({"hex": h, "safe": ends[h]})
	return {"cones": m.watched_next(duel, end), "ghosts": ghosts, "dots": dots}


## The mission's status lines: stations done, enemies, the patrol warning, and
## the scan under way.
func _mission_status() -> String:
	var escort := duel.mission as EscortMission
	if escort != null:
		return _escort_status(escort)
	var run := duel.mission as SalvageMission
	if run != null:
		return _salvage_status(run)
	var smuggle := duel.mission as SmugglingMission
	if smuggle != null:
		return _smuggling_status(smuggle)
	var m := duel.mission as RelayMission
	var line := "%s   Relays inspected %d/%d" % [_fleet_text(0), m.inspected_count(), m.stations.size()]
	var foes := _fleet_text(1)
	if foes != "":
		line += "   Enemy: " + foes
	line += "   turn %d\n" % duel.turn
	var notes: Array[String] = []
	var due := m.patrol_in(duel)
	if due == 1:
		notes.append("PATROL ARRIVES NEXT TURN")
	elif due > 1:
		notes.append("Patrol due in %d turns" % due)
	var me := m.player(duel)
	for st in m.stations:
		if not st.inspected and me.alive and Hex.distance(me.hex, st.hex) <= m.scan_range:
			notes.append("%s in scan range: end your move here (%d of %d)" % [st.name, st.progress + 1, m.scan_turns])
	if not notes.is_empty():
		line += "   ".join(notes) + "\n"
	return line


func _escort_status(m: EscortMission) -> String:
	var line := "%s" % _fleet_text(0)
	var foes := _fleet_text(1)
	if foes != "":
		line += "   Enemy: " + foes
	line += "   turn %d\n" % duel.turn
	var left := m.hexes_to_exit(duel)
	var notes: Array[String] = ["%s is %d hexes from the exit (east edge)" % [m.freighter(duel).name, left]]
	notes.append_array(_wave_notes(m))
	return line + "   ".join(notes) + "\n"


func _salvage_status(m: SalvageMission) -> String:
	var line := "%s   Cargo %d/%d   Wrecks left %d" % [_fleet_text(0), m.haul, m.quota, m.wrecks_left()]
	var foes := _fleet_text(1)
	if foes != "":
		line += "   Enemy: " + foes
	line += "   turn %d\n" % duel.turn
	var notes: Array[String] = []
	if m.loaded():
		notes.append("HOLD FULL ENOUGH: end a turn on the west edge")
	else:
		notes.append("Salvage: end a turn next to a wreck at speed %d or less" % m.pickup_speed)
	notes.append_array(_wave_notes(m))
	return line + "   ".join(notes) + "\n"


func _smuggling_status(m: SmugglingMission) -> String:
	var line := "%s   turn %d   %d hexes to the east edge\n" % [_fleet_text(0), duel.turn, m.hexes_to_exit(duel)]
	if m.hostile:
		return line + "THE PATROLS ARE HUNTING YOU: %s\n" % _fleet_text(1)
	if m._scanned:
		return line + "SCANNED: the patrols turn on you next turn\n"
	var notes: Array[String] = ["Scan %d of %d" % [m.progress, m.scan_turns]]
	if _can_plan() and plan_steps.size() == plan_speed:
		if m.seen_after(duel, plan_end()["hex"]):
			notes.append("THIS MOVE ENDS IN VIEW (%d of %d)" % [m.progress + 1, m.scan_turns])
		else:
			notes.append("this move ends unseen")
	notes.append("red: watched after your move   dots: where you can end unseen")
	return line + "   ".join(notes) + "\n"


func _wave_notes(m: Mission) -> Array[String]:
	var due := m.next_wave_in(duel)
	if due == 1:
		return ["RAIDERS ARRIVE NEXT TURN"]
	if due > 1:
		return ["Raiders due in %d turns" % due]
	return []


## One side's ships with their hull, as "Starling hull 9/9, Starling II hull 9/9".
func _fleet_text(team: int) -> String:
	var parts: Array[String] = []
	for s in sandbox.ships:
		if s.team == team:
			parts.append("%s hull %d/%d" % [s.name, s.hp, s.max_hp])
	return ", ".join(parts)


func _hud_text() -> String:
	if duel.phase == DuelState.Phase.OVER:
		var verdict := "VICTORY" if duel.winner == 0 else ("DEFEAT" if duel.winner == 1 else "DRAW")
		if duel.mission != null:
			verdict = "MISSION COMPLETE" if duel.winner == 0 else "MISSION FAILED"
		return "%s.  %s" % [verdict, _hint("Press R to fight again, Esc to leave.", "Tap Again to fight again, Back to leave.")]
	var status := _mission_status() if duel.mission != null else "%s   %s   turn %d\n" % [_fleet_text(0), _fleet_text(1), duel.turn]
	for f in duel.asteroid_forecast():
		for s in sandbox.ships:
			if s.team == 0 and s.alive and f["to"] == s.hex:
				var where := "your hex" if ships_per_side == 1 else "%s's hex" % s.name
				status += "ASTEROID INBOUND at %s: fly clear or take %d damage and a shove\n" % [where, DuelState.ASTEROID_DAMAGE]
	if _busy or duel.active == null or duel.active.team != 0:
		return status + "Enemy move..."
	# With several ships, say whose turn it is.
	var who := "%s: " % duel.active.name if ships_per_side > 1 else ""
	if duel.phase == DuelState.Phase.FIRE:
		var parts: Array[String] = []
		for t in duel.targets_for(duel.active):
			var tail := duel.tail_bonus(duel.active.hex, t.hex, t.facing)
			parts.append("%s %d%%%s" % [t.name, roundi(duel.hit_chance(duel.active, t) * 100.0), " (tail +%d)" % tail if tail > 0 else ""])
		if duel.active.jammed:
			return status + who + "Guns knocked out: no fire this turn. " + _hint("Enter: end turn", "Tap Hold fire to end the turn")
		if parts.is_empty():
			return status + who + "No target in range. " + _hint("Enter: end turn", "Tap Hold fire to end the turn")
		if duel.mission is SmugglingMission and not duel.mission.hostile:
			who += "Firing will turn the patrols on you. "
		return status + who + _hint("Click to fire (", "Tap a target to fire (") + ", ".join(parts) + ").  " + _hint("Enter: hold fire", "Or tap Hold fire")
	var info := duel.stunt_info(duel.active, plan_steps)
	var text := status + who + "Speed %d%s (%s%d to %d)   hexes chosen %d/%d   turns %d/%d safe" % [plan_speed, " = hold position, facing %s (%s)" % [DuelState.FACING_NAMES[plan_facing], _hint("Left/Right or click a side to turn", "Turn left/right or tap a side")] if plan_speed == 0 else "", _hint("Up/Down, ", ""), duel.throttle_options(duel.active)[0], duel.throttle_options(duel.active)[-1], plan_steps.size(), plan_speed, info["turns"], duel.active.turn_budget]
	if duel.unacted().size() > 1:
		text += _hint("   Tab or click another ship to switch", "   Tap another ship to switch")
	if info["extra"] > 0:
		text += "\nSTUNT: pilot check d10+%d vs %d, %d%% chance of trouble" % [duel.active.skill, info["difficulty"], roundi(info["fail_chance"] * 100.0)]
	elif plan_steps.size() == plan_speed:
		text += "\n" + _hint("Enter: go", "Tap Go")
	return text


## Wording for the keyboard and mouse, or for the touch screen.
func _hint(desktop: String, touch: String) -> String:
	return touch if touch_controls else desktop
