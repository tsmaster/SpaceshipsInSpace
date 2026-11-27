class_name Skirmish
extends RefCounted
## A fight between crew on a square-tile interior (design.md 3.9): the
## crew-on-grid engine, meant for boarding, interiors and surface missions. Pure
## logic with no nodes and no knowledge of the hex ship engine.
##
## Sides alternate. On its turn a side spends each living crew member's action
## points in any order: moving, working doors, shooting and fighting hand to
## hand. Doors start closed and block both movement and sight. All dice come
## from one GameRng, and everything that happens is recorded in `events`.
##
## A mission may give the defenders an alarm: a console that, once sounded,
## rouses all of them. A badly hurt defender falls back to sound it.
##
## A mission is a subclass that overrides `check_end` and `side_ended`.

signal event_logged(event: Dictionary)

enum Phase { PLAY, OVER }

## Bump when a rules change would make old logs replay differently.
const RULES_VERSION := 2
const AP_PER_TURN := 4
const MOVE_COST := 1  ## per cell
const DOOR_COST := 1
const SHOOT_COST := 2
const MELEE_COST := 2
const ALARM_COST := 1
const ALARM_SIDE := 1  ## the side the alarm calls
const SHOOT_BASE := 5  ## d10 needed at one cell, before skill
const SHOOT_PER_CELL := 0.5  ## how much each further cell adds
const MELEE_BASE := 4  ## d10 needed against an equal


class Unit:
	extends RefCounted
	var name: String
	var side: int  ## 0 is the player's side
	var cell: Vector2i
	var max_hp := 8
	var hp := 8
	var skill := 2
	var gun_range := 6
	var gun_damage := 2
	var melee_damage := 3
	var ap := 0
	var alive := true
	# Computer play.
	var alerted := false  ## knows there is a fight
	var guard := false  ## will not leave the room it starts in
	var flee_at := 0  ## hurt to this health or less, it falls back (0: never)
	var behind: Array[Vector2i] = []  ## a door just come through, to be shut

	func hurt() -> bool:
		return alive and hp > 0 and hp <= flee_at


var layout: ShipLayout
var units: Array[Unit] = []
var open_doors := {}  ## door key -> true
var has_alarm := false
var alarm_cell := Vector2i.ZERO  ## where the alarm console is
var alarm_raised := false
var rng: GameRng
var seed_value := 1
var side := 0
var turn := 1
var phase := Phase.PLAY
var winner := -1
var events: Array[Dictionary] = []
var log_lines: Array[String] = []


## Begin the fight: the first side gets its action points.
func begin(p_seed: int, extra := {}) -> void:
	seed_value = p_seed
	rng = GameRng.new(p_seed)
	var begin_data := {"seed": p_seed, "rules_version": RULES_VERSION, "units": units.map(func(u: Unit) -> Dictionary: return {"name": u.name, "side": u.side, "cell": _c(u.cell), "hp": u.hp, "skill": u.skill})}
	begin_data.merge(extra)
	_event("skirmish_start", begin_data)
	_refresh_ap(0)
	_log("Turn 1. Your move.")


func add_unit(p_name: String, p_side: int, p_cell: Vector2i, stats := {}) -> Unit:
	var u := Unit.new()
	u.name = p_name
	u.side = p_side
	u.cell = p_cell
	u.max_hp = int(stats.get("hp", u.max_hp))
	u.hp = u.max_hp
	u.skill = int(stats.get("skill", u.skill))
	u.gun_range = int(stats.get("gun_range", u.gun_range))
	u.gun_damage = int(stats.get("gun_damage", u.gun_damage))
	u.melee_damage = int(stats.get("melee_damage", u.melee_damage))
	u.guard = bool(stats.get("guard", false))
	u.flee_at = int(stats.get("flee_at", u.flee_at))
	units.append(u)
	return u


func living(p_side: int) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in units:
		if u.alive and u.side == p_side:
			out.append(u)
	return out


## The living crew member in this cell, or null. The fallen do not block.
func unit_at(c: Vector2i) -> Unit:
	for u in units:
		if u.alive and u.cell == c:
			return u
	return null


## True if `unit` may act now.
func can_act(unit: Unit) -> bool:
	return phase == Phase.PLAY and unit != null and unit.alive and unit.side == side


# -- Doors and sight ----------------------------------------------------------


func is_open(a: Vector2i, b: Vector2i) -> bool:
	return open_doors.has(ShipLayout._door_key(a, b))


## True if nothing separates two adjacent cells: the same room, or an open door.
func passable(a: Vector2i, b: Vector2i) -> bool:
	return layout.can_step(a, b) and (layout.room_at(a) == layout.room_at(b) or is_open(a, b))


## True if a straight line between the two cells' centers crosses no wall or
## closed door. A line through a corner needs one of the two ways round it to be
## clear. Crew do not block sight.
func line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	var delta := b - a
	var nx := absi(delta.x)
	var ny := absi(delta.y)
	var sx := Vector2i(signi(delta.x), 0)
	var sy := Vector2i(0, signi(delta.y))
	var at := a
	var ix := 0
	var iy := 0
	while ix < nx or iy < ny:
		var lean := (1 + 2 * ix) * ny - (1 + 2 * iy) * nx
		if lean == 0:
			var by_x := passable(at, at + sx) and passable(at + sx, at + sx + sy)
			var by_y := passable(at, at + sy) and passable(at + sy, at + sy + sx)
			if not (by_x or by_y):
				return false
			at += sx + sy
			ix += 1
			iy += 1
		else:
			var step := sx if lean < 0 else sy
			if not passable(at, at + step):
				return false
			at += step
			if lean < 0:
				ix += 1
			else:
				iy += 1
	return true


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# -- Moving and doors ---------------------------------------------------------


## The cells `unit` can walk to with its action points, as cell -> path (the
## cells entered, in order). Closed doors and other crew block the way.
func reachable(unit: Unit) -> Dictionary:
	var paths := {unit.cell: [] as Array[Vector2i]}
	var frontier: Array[Vector2i] = [unit.cell]
	while not frontier.is_empty():
		var at: Vector2i = frontier.pop_front()
		if paths[at].size() * MOVE_COST + MOVE_COST > unit.ap:
			continue
		for d in ShipLayout.ORTHO:
			var n := at + d
			if not paths.has(n) and passable(at, n) and unit_at(n) == null:
				var path: Array[Vector2i] = paths[at].duplicate()
				path.append(n)
				paths[n] = path
				frontier.append(n)
	paths.erase(unit.cell)
	return paths


func move(unit: Unit, to: Vector2i) -> bool:
	if not can_act(unit):
		return false
	var paths := reachable(unit)
	if not paths.has(to):
		return false
	var path: Array = paths[to]
	var from := unit.cell
	unit.cell = to
	unit.ap -= path.size() * MOVE_COST
	_log("%s moves %d." % [unit.name, path.size()])
	_event("move", {"unit": unit.name, "from": _c(from), "to": _c(to), "path": path.map(_c), "ap": unit.ap})
	_notice()
	return true


## Open or close the door between two cells. The crew member must stand in one
## of them.
func can_use_door(unit: Unit, a: Vector2i, b: Vector2i) -> bool:
	return can_act(unit) and unit.ap >= DOOR_COST and layout.has_door(a, b) and (unit.cell == a or unit.cell == b)


func use_door(unit: Unit, a: Vector2i, b: Vector2i) -> bool:
	if not can_use_door(unit, a, b):
		return false
	var key := ShipLayout._door_key(a, b)
	var opening := not open_doors.has(key)
	if opening:
		open_doors[key] = true
	else:
		open_doors.erase(key)
	unit.ap -= DOOR_COST
	_log("%s %s a door." % [unit.name, "opens" if opening else "closes"])
	_event("door", {"unit": unit.name, "a": _c(a), "b": _c(b), "open": opening, "ap": unit.ap})
	if opening:
		# The noise rouses whoever is in either room.
		for u in units:
			if u.alive and u.side != unit.side and (layout.room_at(u.cell) == layout.room_at(a) or layout.room_at(u.cell) == layout.room_at(b)):
				_alert(u)
	_notice()
	return true


# -- The alarm ----------------------------------------------------------------


## True if `unit` stands at the console, or beside it with nothing between.
func at_alarm(c: Vector2i) -> bool:
	return has_alarm and (c == alarm_cell or passable(c, alarm_cell))


func can_sound_alarm(unit: Unit) -> bool:
	return can_act(unit) and not alarm_raised and unit.side == ALARM_SIDE and unit.ap >= ALARM_COST and at_alarm(unit.cell)


## Rouse everyone on the alarm's side. Those it wakes start moving on their next
## turn, so the other side gets a turn's warning.
func sound_alarm(unit: Unit) -> bool:
	if not can_sound_alarm(unit):
		return false
	unit.ap -= ALARM_COST
	alarm_raised = true
	_log("%s sounds the alarm!" % unit.name)
	_event("alarm", {"unit": unit.name, "ap": unit.ap})
	for u in living(ALARM_SIDE):
		if not u.alerted:
			_alert(u)
			u.ap = 0
	return true


# -- Fighting -----------------------------------------------------------------


func can_shoot(unit: Unit, target: Unit) -> bool:
	return can_act(unit) and unit.ap >= SHOOT_COST and target.alive and target.side != unit.side and distance(unit.cell, target.cell) <= unit.gun_range and line_of_sight(unit.cell, target.cell)


## The d10 roll a shot needs.
func shot_need(unit: Unit, target: Unit) -> int:
	var far := roundi((distance(unit.cell, target.cell) - 1) * SHOOT_PER_CELL)
	return clampi(SHOOT_BASE + far - unit.skill, 2, 10)


func can_melee(unit: Unit, target: Unit) -> bool:
	return can_act(unit) and unit.ap >= MELEE_COST and target.alive and target.side != unit.side and passable(unit.cell, target.cell)


## The d10 roll a blow needs: the better fighter has the edge.
func melee_need(unit: Unit, target: Unit) -> int:
	return clampi(MELEE_BASE + target.skill - unit.skill, 2, 10)


## Chance (0..1) of rolling at least `need` on a d10.
static func chance(need: int) -> float:
	return (11 - need) / 10.0


func shoot(unit: Unit, target: Unit) -> bool:
	if not can_shoot(unit, target):
		return false
	unit.ap -= SHOOT_COST
	_attack("shot", unit, target, shot_need(unit, target), unit.gun_damage)
	return true


func melee(unit: Unit, target: Unit) -> bool:
	if not can_melee(unit, target):
		return false
	unit.ap -= MELEE_COST
	_attack("melee", unit, target, melee_need(unit, target), unit.melee_damage)
	return true


func _attack(kind: String, unit: Unit, target: Unit, need: int, damage: int) -> void:
	var roll := rng.randi_range(1, 10)
	var hit := roll >= need
	var data := {"unit": unit.name, "target": target.name, "need": need, "roll": roll, "hit": hit, "ap": unit.ap}
	if hit:
		data["damage"] = damage
		data["target_hp_after"] = maxi(0, target.hp - damage)
	_event(kind, data)
	var verb := "shoots at" if kind == "shot" else "strikes at"
	_log("%s %s %s: rolled %d (needed %d): %s." % [unit.name, verb, target.name, roll, need, "hit for %d" % damage if hit else "miss"])
	_alert(target)
	if hit:
		_damage(target, damage)


func _damage(unit: Unit, amount: int) -> void:
	var was_hurt := unit.hurt()
	unit.hp = maxi(0, unit.hp - amount)
	if unit.hurt() and not was_hurt and not unit.guard:
		_log("  %s falls back!" % unit.name)
		_event("falls_back", {"unit": unit.name})
	if unit.hp == 0 and unit.alive:
		unit.alive = false
		_log("  %s is down!" % unit.name)
		_event("down", {"unit": unit.name})
		check_end()


# -- Turns --------------------------------------------------------------------


func end_turn() -> bool:
	if phase != Phase.PLAY:
		return false
	_event("end_turn", {})
	side_ended()
	if phase == Phase.OVER:
		return true
	side = 1 - side
	if side == 0:
		turn += 1
		_log("Turn %d." % turn)
		round_started()
		if phase == Phase.OVER:
			return true
	_refresh_ap(side)
	return true


func _refresh_ap(p_side: int) -> void:
	for u in units:
		u.ap = AP_PER_TURN if u.alive and u.side == p_side else 0


## Mission hook: the active side has finished its turn.
func side_ended() -> void:
	pass


## Mission hook: a new round has begun.
func round_started() -> void:
	pass


## Mission hook, called when someone falls: by default the last side standing
## wins.
func check_end() -> void:
	if phase == Phase.OVER:
		return
	if living(0).is_empty():
		finish(1, "Your boarding party is down.")
	elif living(1).is_empty():
		finish(0, "No one is left to resist.")


func finish(p_winner: int, text: String) -> void:
	phase = Phase.OVER
	winner = p_winner
	_log(text)
	_event("skirmish_end", {"winner": winner})


## Record that the fight was left unfinished (the screen closed or restarted).
func abandon(reason: String) -> void:
	if phase == Phase.PLAY:
		_event("skirmish_abandoned", {"reason": reason})


## The crew member of this name, or null.
func unit_named(p_name: String) -> Unit:
	for u in units:
		if u.name == p_name:
			return u
	return null


# -- Computer play ------------------------------------------------------------


## Crew who can see an enemy, or share a room with one, know there is a fight.
func _notice() -> void:
	for u in units:
		if u.alive and not u.alerted:
			for foe in living(1 - u.side):
				if layout.room_at(foe.cell) == layout.room_at(u.cell) or (distance(u.cell, foe.cell) <= u.gun_range and line_of_sight(u.cell, foe.cell)):
					_alert(u)
					break


func _alert(unit: Unit) -> void:
	if unit.alive and not unit.alerted:
		unit.alerted = true
		_event("alert", {"unit": unit.name})


## Run the whole of the active side's turn by computer, then end it.
func ai_turn() -> void:
	var mine := side
	for u in living(mine):
		while phase == Phase.PLAY and ai_action(u):
			pass
	if phase == Phase.PLAY and side == mine:
		end_turn()


## One computer action for a crew member: fight if it can, else close in on the
## nearest enemy (a guard stays in its room). The badly hurt sound the alarm and
## fall back instead of closing in. Returns false when it is done. The unwary do
## nothing.
func ai_action(unit: Unit) -> bool:
	if not can_act(unit):
		return false
	if unit.side == 1 and not unit.alerted:
		return false
	if unit.hurt():
		if sound_alarm(unit):
			return true
		if not unit.guard and _ai_fall_back(unit):
			return true
	var foes := living(1 - unit.side)
	# The weakest first, then the nearest.
	foes.sort_custom(func(a: Unit, b: Unit) -> bool:
		return a.hp < b.hp or (a.hp == b.hp and distance(unit.cell, a.cell) < distance(unit.cell, b.cell)))
	for foe in foes:
		if can_melee(unit, foe):
			return melee(unit, foe)
	for foe in foes:
		if can_shoot(unit, foe):
			return shoot(unit, foe)
	if unit.hurt():
		return false
	return _ai_advance(unit, foes)


## One step of a retreat: shut the door just come through, or head on toward
## the alarm console (once it has sounded, toward the console's room). Returns
## false if there is nowhere further to go, or no way there.
func _ai_fall_back(unit: Unit) -> bool:
	if not unit.behind.is_empty():
		var a := unit.behind[0]
		var b := unit.behind[1]
		if is_open(a, b) and can_use_door(unit, a, b):
			unit.behind = []
			return use_door(unit, a, b)
		if not is_open(a, b) or (unit.cell != a and unit.cell != b):
			unit.behind = []
	if not has_alarm:
		return false
	var arrived := func(c: Vector2i) -> bool:
		if alarm_raised:
			return layout.room_at(c) == layout.room_at(alarm_cell)
		return c == alarm_cell or (layout.can_step(c, alarm_cell) and layout.room_at(c) == layout.room_at(alarm_cell))
	if arrived.call(unit.cell):
		return false
	var step := _first_step(unit, arrived)
	if step == unit.cell:
		return false
	var from := unit.cell
	if not passable(from, step):
		return use_door(unit, from, step)
	if not move(unit, step):
		return false
	if layout.has_door(from, step):
		unit.behind = [from, step]
	return true


## The first cell on the shortest clear way (through doors, around crew) to a
## cell `arrived` accepts, or the unit's own cell if there is none.
func _first_step(unit: Unit, arrived: Callable) -> Vector2i:
	var came := {unit.cell: unit.cell}
	var frontier: Array[Vector2i] = [unit.cell]
	while not frontier.is_empty():
		var at: Vector2i = frontier.pop_front()
		if at != unit.cell and arrived.call(at):
			while came[at] != unit.cell:
				at = came[at]
			return at
		for d in ShipLayout.ORTHO:
			var n := at + d
			if not came.has(n) and layout.can_step(at, n) and unit_at(n) == null:
				came[n] = at
				frontier.append(n)
	return unit.cell


## One step along the shortest way to the nearest enemy, opening the door in
## the way if there is one (including a door with the enemy right behind it).
func _ai_advance(unit: Unit, foes: Array[Unit]) -> bool:
	var came := {unit.cell: unit.cell}
	var frontier: Array[Vector2i] = [unit.cell]
	var goal := unit.cell  # the enemy's cell, once found
	while not frontier.is_empty() and goal == unit.cell:
		var at: Vector2i = frontier.pop_front()
		for d in ShipLayout.ORTHO:
			var n := at + d
			if came.has(n) or not layout.can_step(at, n):
				continue
			var there := unit_at(n)
			if there != null:
				if there in foes:
					goal = n
					came[n] = at
					break
				continue  # a friend in the way
			if unit.guard and layout.room_at(n) != layout.room_at(unit.cell):
				continue
			came[n] = at
			frontier.append(n)
	if goal == unit.cell:
		return false
	var step := goal
	while came[step] != unit.cell:
		step = came[step]
	if unit.guard and layout.room_at(step) != layout.room_at(unit.cell):
		return false
	if not passable(unit.cell, step):
		return use_door(unit, unit.cell, step)
	return move(unit, step)


# -- Records ------------------------------------------------------------------


static func _c(c: Vector2i) -> Array:
	return [c.x, c.y]


func _log(text: String) -> void:
	log_lines.append(text)


func _event(kind: String, data := {}) -> void:
	var e := {"seq": events.size(), "type": kind, "turn": turn, "side": side}
	e.merge(data)
	events.append(e)
	event_logged.emit(e)
