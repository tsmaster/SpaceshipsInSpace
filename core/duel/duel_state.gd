class_name DuelState
extends RefCounted
## The rules of the ship duel, on top of a SandboxState (the map and ships).
## Plain logic with no nodes. Decisions it follows are in design.md 3.1:
##  - sides alternate; each ship moves, then fires
##  - speed is a throttle that moves at most 1 per turn
##  - a ship may change facing by one hexside per hex it enters, at most once
##    per hex; a flat turn budget is the safe number of such turns, and extra
##    turns are a risky stunt that the pilot's skill must carry (hazard table)
##  - free fire at any visible enemy in range; planets and moons block the view

enum Phase { MOVE, FIRE, OVER }

## Emitted for every structured event (see `events`).
signal event_logged(event: Dictionary)

## Emitted after the asteroids drift, so a display can animate it: a list of
## {thing: Body or Ship, from: Vector2i, to: Vector2i}. Rocks that left the map,
## crashed or shattered are in it too (and are no longer in `world.bodies`).
signal drifted(moves: Array)

## Bump when a rules change would make old battle logs replay differently.
const RULES_VERSION := 11

const HAZARDS := [
	"hull stress (1 damage)",
	"engine strain (top speed -1 next move)",
	"wobble (ends the move one side off)",
	"guns knocked out (no fire this turn)",
]
## Pilot check: d10 + skill must reach BASE + PER_EXTRA_TURN * extra turns.
## Compass names of the six facings, in facing order (see Hex.DIRECTIONS).
const FACING_NAMES := ["East", "Northeast", "Northwest", "West", "Southwest", "Southeast"]

const CHECK_BASE := 5
const CHECK_PER_EXTRA_TURN := 2
## One hazard per this many points of shortfall (rounded up).
const SHORTFALL_PER_HAZARD := 3

## Shot bonus (reduces the d10 roll needed) for firing from behind the target:
## directly astern, and one wedge to either side of that. Tailing, design.md 3.1.
const TAIL_BONUS_ASTERN := 2
const TAIL_BONUS_QUARTER := 1

var world: SandboxState
var rng: GameRng
var seed_value := 1
var side := 0
var phase := Phase.MOVE
var turn := 1
var active: SandboxState.Ship
var winner := -1
var log_lines: Array[String] = []
## Everything that happened, as data: positions, dice rolls and choices, enough
## to replay the battle (BattleReplay). Hexes are [q, r] pairs.
var events: Array[Dictionary] = []
## Last move of each ship, as the hexes it entered (for drawing a trail).
var trails := {}

var _queue: Array[SandboxState.Ship] = []

## Extra rules for a mission (stations, scans, arrivals; see RelayMission), or
## null for a plain duel. It is asked about the end of each side's turn, the
## start of each round, and whether the battle is over.
var mission: Mission = null

## Rocks that leave the map are gone; new ones enter from its edges to keep this
## many in play (counting those on their way). They come from their own RNG, so
## the dice are not disturbed.
var asteroid_target := 0
## Rocks already chosen to enter at the end of this round, each at its edge hex
## (not yet in `world.bodies`). Chosen a round ahead so the display can show a
## ghost where they will appear.
var incoming: Array[SandboxState.Body] = []
var _drift_rng: GameRng
var _next_rock_id := 0


## Asteroids are scattered at least this far from each ship.
const ASTEROID_KEEP_CLEAR := 3

## Each rock drifts one hex along its fixed heading every 1, 2 or 3 full rounds
## (chosen at random per rock), starting at a random point in that cycle.
const ASTEROID_MAX_PERIOD := 3
## Hull damage when a rock drifts into a ship (the ship is also shoved along).
const ASTEROID_DAMAGE := 2


## A new duel. `asteroid_count` drifting asteroids are scattered from the seed
## (they block movement and the line of fire, like planets).
static func make_default(p_seed := 1, asteroid_count := 6, per_side := 1) -> DuelState:
	return start(SandboxState.make_default(per_side), p_seed, asteroid_count)


## A new battle on a prepared world: scatters the asteroids, seeds the dice and
## logs the start. `p_mission` adds mission rules, and `extra` is merged into the
## start event (a mission names itself there so a replay can rebuild it).
static func start(p_world: SandboxState, p_seed: int, asteroid_count: int, p_mission: Mission = null, extra := {}) -> DuelState:
	var d := DuelState.new()
	d.world = p_world
	d.mission = p_mission
	d.world.scatter_asteroids(asteroid_count, GameRng.new(p_seed + 7919), ASTEROID_KEEP_CLEAR, ASTEROID_MAX_PERIOD)
	d.asteroid_target = d.world.asteroids().size()
	d._next_rock_id = d.asteroid_target
	d._drift_rng = GameRng.new(p_seed + 104729)
	d.seed_value = p_seed
	d.rng = GameRng.new(p_seed)
	var begin := {"seed": p_seed, "rules_version": RULES_VERSION, "asteroid_count": asteroid_count, "map": [d.world.map.cols, d.world.map.rows], "bodies": d.world.bodies.map(func(b: SandboxState.Body) -> Dictionary: return {"kind": b.kind, "hex": _h(b.hex), "id": b.id, "heading": b.heading, "period": b.period, "timer": b.timer}), "ships": d.world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return d._ship_data(sh, true))}
	begin.merge(extra, true)
	d._event("battle_start", begin)
	d._begin_side(0)
	d._log("Turn 1. Your move.")
	return d


# -- Choosing who acts ------------------------------------------------------
#
# On its side's turn every living ship acts once, move then fire, one ship at a
# time (design.md 3.1, two-on-two). The side's player picks the order; until a
# choice is made the first ship that has not yet acted is the active one.


## The active side's living ships that have not yet acted this turn, in the
## order they would go by default. The active ship is among them.
func unacted() -> Array[SandboxState.Ship]:
	return _queue.duplicate()


## True if `ship` is on the active side and has already finished its activation.
func has_acted(ship: SandboxState.Ship) -> bool:
	return ship.alive and ship.team == side and not _queue.has(ship) and phase != Phase.OVER


## True if `ship` may be made the active one: it is on the active side, has not
## acted, and the active ship has not yet moved (once it has, its fire step comes
## before anyone else can be chosen).
func can_activate(ship: SandboxState.Ship) -> bool:
	return phase == Phase.MOVE and ship != null and ship.alive and _queue.has(ship)


## Make `ship` the one that acts next. Returns false if that is not allowed.
## Choosing the ship that is already active changes nothing and logs nothing.
func activate(ship: SandboxState.Ship) -> bool:
	if not can_activate(ship):
		return false
	if ship != active:
		active = ship
		_event("activate", {"ship": ship.name})
	return true


# -- Movement ---------------------------------------------------------------


## Speeds the ship may choose this move.
func throttle_options(ship: SandboxState.Ship) -> Array[int]:
	var hi := maxi(ship.min_speed, mini(ship.max_speed - ship.strain, ship.throttle + 1))
	var lo := mini(hi, maxi(ship.min_speed, ship.throttle - 1))
	var out: Array[int] = []
	for v in range(lo, hi + 1):
		out.append(v)
	return out


## True if the ship cannot enter this hex (off the map, a body, a wreck,
## another ship).
func is_blocked(ship: SandboxState.Ship, h: Vector2i) -> bool:
	if not world.map.contains(h):
		return true
	for body in world.bodies:
		if body.hex == h:
			return true
	if world.wreck_at(h) != null:
		return true
	var other := world.ship_at(h)
	return other != null and other != ship


## The hexes a ship at `hex`, facing `facing`, may enter next: straight ahead,
## or after a turn of one hexside either way. Each is {hex, facing, turned}.
func step_options(ship: SandboxState.Ship, hex: Vector2i, facing: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for delta in [0, -1, 1]:
		var f := Hex.rotate_facing(facing, delta)
		var h := Hex.neighbor(hex, f)
		if not is_blocked(ship, h):
			out.append({"hex": h, "facing": f, "turned": delta != 0})
	return out


## Number of facing changes in a list of steps.
func count_turns(steps: Array) -> int:
	var n := 0
	for st in steps:
		if st["turned"]:
			n += 1
	return n


## What a planned move costs. Keys: turns, extra (turns over the budget),
## difficulty (what d10 + skill must reach; 0 if no stunt), fail_chance (0..1).
func stunt_info(ship: SandboxState.Ship, steps: Array) -> Dictionary:
	var turns := count_turns(steps)
	var extra := maxi(0, turns - ship.turn_budget)
	var difficulty := 0
	var fail := 0.0
	if extra > 0:
		difficulty = CHECK_BASE + CHECK_PER_EXTRA_TURN * extra
		fail = clampf((difficulty - ship.skill - 1) / 10.0, 0.0, 1.0)
	return {"turns": turns, "extra": extra, "difficulty": difficulty, "fail_chance": fail}


## True if `steps` is a legal move of exactly `speed` hexes for this ship.
func is_valid_move(ship: SandboxState.Ship, steps: Array, speed: int) -> bool:
	if steps.size() != speed or not (speed in throttle_options(ship)):
		return false
	var hex := ship.hex
	var facing := ship.facing
	for st in steps:
		var ok := false
		for opt in step_options(ship, hex, facing):
			if opt["hex"] == st["hex"] and opt["facing"] == st["facing"]:
				ok = true
		if not ok:
			return false
		hex = st["hex"]
		facing = st["facing"]
	return true


## Carries out a move (see is_valid_move). Returns false if it was not legal.
## Rolls the pilot check for stunts and applies hazards. Moves to FIRE.
## A ship at speed 0 may also turn in place to any facing (`turn_to`, 0..5; -1
## keeps its facing). That is free: no turn budget, no pilot check.
func execute_move(steps: Array, speed: int, turn_to := -1) -> bool:
	if phase != Phase.MOVE or not is_valid_move(active, steps, speed):
		return false
	if turn_to != -1 and (speed != 0 or turn_to < 0 or turn_to > 5):
		return false
	var ship := active
	var info := stunt_info(ship, steps)
	ship.strain = 0
	var start_facing := ship.facing
	var trail: Array[Vector2i] = [ship.hex]
	for st in steps:
		trail.append(st["hex"])
	trails[ship] = trail
	if not steps.is_empty():  # speed 0: the ship holds its hex
		ship.hex = steps[steps.size() - 1]["hex"]
		ship.facing = steps[steps.size() - 1]["facing"]
	elif turn_to >= 0:
		ship.facing = turn_to
	ship.throttle = speed
	if speed == 0 and turn_to >= 0 and turn_to != start_facing:
		_log("%s holds position and swings to face %s." % [ship.name, FACING_NAMES[turn_to]])
	elif speed == 0:
		_log("%s holds position at speed 0." % ship.name)
	else:
		_log("%s moves %d, %d turn(s)." % [ship.name, speed, info["turns"]])
	var path := []
	for st in steps:
		path.append([st["hex"].x, st["hex"].y, st["facing"]])
	_event("move", {"ship": ship.name, "from": _h(trail[0]), "from_facing": start_facing, "speed": speed, "turn_to": turn_to, "path": path, "turns": info["turns"], "budget": ship.turn_budget, "extra": info["extra"]})
	if info["extra"] > 0:
		_resolve_stunt(ship, info)
	_event("move_result", {"ship": ship.name, "hex": _h(ship.hex), "facing": ship.facing, "hp": ship.hp, "strain": ship.strain, "jammed": ship.jammed})
	if phase != Phase.OVER:
		phase = Phase.FIRE
	return true


func _resolve_stunt(ship: SandboxState.Ship, info: Dictionary) -> void:
	var roll := rng.randi_range(1, 10)
	var total: int = roll + ship.skill
	var shortfall: int = info["difficulty"] - total
	var hazard_count := 0 if shortfall <= 0 else ceili(shortfall / float(SHORTFALL_PER_HAZARD))
	_event("stunt_check", {"ship": ship.name, "skill": ship.skill, "roll": roll, "total": total, "difficulty": info["difficulty"], "shortfall": maxi(0, shortfall), "hazards": hazard_count})
	if shortfall <= 0:
		_log("  Stunt! Pilot check %d+%d=%d vs %d: clean." % [roll, ship.skill, total, info["difficulty"]])
		return
	var hazards := ceili(shortfall / float(SHORTFALL_PER_HAZARD))
	_log("  Stunt! Pilot check %d+%d=%d vs %d: %d hazard(s)." % [roll, ship.skill, total, info["difficulty"], hazards])
	for i in range(hazards):
		var kind := rng.randi_range(0, HAZARDS.size() - 1)
		_log("    Hazard: %s." % HAZARDS[kind])
		_event("hazard", {"ship": ship.name, "kind": kind, "name": HAZARDS[kind]})
		match kind:
			0:
				_damage(ship, 1)
			1:
				ship.strain += 1
			2:
				var turn_by: int = rng.pick([-1, 1])
				ship.facing = Hex.rotate_facing(ship.facing, turn_by)
				_event("wobble", {"ship": ship.name, "turn_by": turn_by})
			3:
				ship.jammed = true


# -- Firing -----------------------------------------------------------------


## True if nothing (no planet or moon) sits on the line between the two hexes.
func has_line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	return Hex.line_clear(a, b, func(h: Vector2i) -> bool: return world.bodies.any(func(body: SandboxState.Body) -> bool: return body.hex == h))


## Living enemy ships this ship could shoot right now.
func targets_for(ship: SandboxState.Ship) -> Array[SandboxState.Ship]:
	var out: Array[SandboxState.Ship] = []
	if ship.jammed:
		return out
	for other in world.ships:
		if other.alive and other.team != ship.team and can_see(ship, other):
			out.append(other)
	return out


func can_see(ship: SandboxState.Ship, target: SandboxState.Ship) -> bool:
	return Hex.distance(ship.hex, target.hex) <= ship.gun_range and has_line_of_sight(ship.hex, target.hex)


## How much each hex of distance beyond the first adds to the roll needed (1.0
## is a point per hex; lower makes long shots easier).
static var distance_slope := 0.75


## The d10 roll needed to hit: closer and more skilled is easier.
func hit_need(ship: SandboxState.Ship, target: SandboxState.Ship) -> int:
	var far := roundi((Hex.distance(ship.hex, target.hex) - 1) * distance_slope)
	var need := 5 + far - ship.skill
	return clampi(need - tail_bonus(ship.hex, target.hex, target.facing), 2, 10)


## Bonus for a shooter at `from` against a target at `at` facing `facing`.
## Measured by the true angle off the target's nose: within 30 degrees of
## straight astern is the full bonus, 30 to 60 degrees off astern the smaller
## one, and anything forward of that (including abeam) none.
func tail_bonus(from: Vector2i, at: Vector2i, facing: int) -> int:
	if from == at:
		return 0
	var off_nose := Hex.angle_off_facing(at, facing, from)
	if off_nose >= 149.9:
		return TAIL_BONUS_ASTERN
	if off_nose >= 119.9:
		return TAIL_BONUS_QUARTER
	return 0


## Chance (0..1) that a shot from `ship` hits `target`.
func hit_chance(ship: SandboxState.Ship, target: SandboxState.Ship) -> float:
	return (11 - hit_need(ship, target)) / 10.0


## Fire the active ship's gun at a target. Returns false if not allowed.
func fire(target: SandboxState.Ship) -> bool:
	if phase != Phase.FIRE or not (target in targets_for(active)):
		return false
	var need := hit_need(active, target)
	var tail := tail_bonus(active.hex, target.hex, target.facing)
	var roll := rng.randi_range(1, 10)
	var hit := roll >= need
	var shot := {"ship": active.name, "target": target.name, "distance": Hex.distance(active.hex, target.hex), "ship_hex": _h(active.hex), "ship_facing": active.facing, "target_hex": _h(target.hex), "target_facing": target.facing, "skill": active.skill, "need": need, "tail_bonus": tail, "roll": roll, "hit": hit}
	if hit:
		shot["damage"] = active.gun_damage
		shot["target_hp_after"] = maxi(0, target.hp - active.gun_damage)
	_event("fire", shot)
	if mission != null:
		mission.shot_fired(self, active)
	if hit:
		_log("%s fires at %s: rolled %d (needed %d)%s: hit for %d." % [active.name, target.name, roll, need, " from behind" if tail == TAIL_BONUS_ASTERN else (" from the quarter" if tail > 0 else ""), active.gun_damage])
		_damage(target, active.gun_damage)
		_log("  %s hull %d/%d." % [target.name, target.hp, target.max_hp])
	else:
		_log("%s fires at %s: rolled %d (needed %d): miss." % [active.name, target.name, roll, need])
	_finish_active()
	return true


## End the active ship's turn without firing.
func skip_fire() -> bool:
	if phase != Phase.FIRE:
		return false
	_event("hold_fire", {"ship": active.name, "had_targets": not targets_for(active).is_empty()})
	_finish_active()
	return true


func _damage(ship: SandboxState.Ship, amount: int) -> void:
	ship.hp -= amount
	if ship.hp <= 0:
		ship.hp = 0
		ship.alive = false
		_log("  %s is destroyed!" % ship.name)
		_event("destroyed", {"ship": ship.name})
		_check_winner()


func _check_winner() -> void:
	if mission != null:
		mission.check_end(self)
		return
	var teams := {}
	for s in world.ships:
		if s.alive:
			teams[s.team] = true
	if teams.size() <= 1:
		_end_battle(teams.keys()[0] if teams.size() == 1 else -1, "Battle over." if teams.size() == 1 else "Battle over: no survivors.")


## Finish the battle with `p_winner` (-1 for none).
func _end_battle(p_winner: int, text: String) -> void:
	phase = Phase.OVER
	winner = p_winner
	_log(text)
	_event("battle_end", {"winner": winner, "ships": world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return _ship_data(sh, false))})


# -- Drifting asteroids -----------------------------------------------------


## The rocks that will move at the end of this round, as {body, from, to,
## leaves, entering}: `to` is the hex they enter (off the map if `leaves`).
## Rocks about to enter from an edge are included (`entering`, with `to` their
## edge hex). This is exact: where a rock goes depends only on its own heading.
func asteroid_forecast() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in world.asteroids():
		if b.heading >= 0 and b.timer <= 1:
			var to := Hex.neighbor(b.hex, b.heading)
			out.append({"body": b, "from": b.hex, "to": to, "leaves": not world.map.contains(to), "entering": false})
	for b in incoming:
		out.append({"body": b, "from": b.hex - Hex.DIRECTIONS[b.heading], "to": b.hex, "leaves": false, "entering": true})
	return out


## Run once both sides have acted. Each rock that is due moves one hex along its
## heading. Rocks pass through each other. A rock leaving the map is out of play;
## one entering a planet or moon crashes; one entering a ship hits it for
## ASTEROID_DAMAGE and shoves it one hex further along (if something is in the
## way, the ship holds its place and the rock shatters). Then the rocks that were
## already on their way enter from the edges (hitting a ship there like any
## other rock), and replacements for the rocks lost are chosen to enter at the
## end of the next round.
func _drift_asteroids() -> void:
	var moves: Array = []
	var records: Array = []
	for b in world.asteroids():
		if b.heading < 0:
			continue
		b.timer -= 1
		if b.timer > 0:
			continue
		b.timer = b.period
		var from := b.hex
		var to := Hex.neighbor(from, b.heading)
		var rec := {"id": b.id, "from": _h(from), "to": _h(to)}
		moves.append({"thing": b, "from": from, "to": to})
		if not world.map.contains(to):
			world.bodies.erase(b)
			rec["result"] = "left"
		elif _solid_body_at(to):
			world.bodies.erase(b)
			rec["result"] = "crashed"
			_log("An asteroid crashes into the %s." % _solid_body_at(to).kind)
		elif world.ship_at(to) != null:
			_rock_hits_ship(b, world.ship_at(to), to, rec, moves)
		else:
			b.hex = to
			rec["result"] = "moved"
		records.append(rec)
		if phase == Phase.OVER:
			break
	var entered := _admit_incoming(moves)
	while phase != Phase.OVER and world.asteroids().size() + incoming.size() < asteroid_target:
		if _schedule_asteroid() == null:
			break
	var on_the_way := incoming.map(func(r: SandboxState.Body) -> Dictionary: return {"id": r.id, "hex": _h(r.hex), "heading": r.heading, "period": r.period, "timer": r.timer})
	_event("asteroid_drift", {"moves": records, "entered": entered, "incoming": on_the_way})
	drifted.emit(moves)


func _rock_hits_ship(rock: SandboxState.Body, ship: SandboxState.Ship, to: Vector2i, rec: Dictionary, moves: Array) -> void:
	_damage(ship, ASTEROID_DAMAGE)
	rec["ship"] = ship.name
	rec["damage"] = ASTEROID_DAMAGE
	rec["ship_hp"] = ship.hp
	if not ship.alive:
		rock.hex = to
		rec["result"] = "hit"
		return
	var push_to := to + Hex.DIRECTIONS[rock.heading]
	if _push_blocked(push_to):
		world.bodies.erase(rock)
		rec["result"] = "shattered"
		_log("An asteroid hits %s (hull %d) and shatters." % [ship.name, ship.hp])
		return
	moves.append({"thing": ship, "from": to, "to": push_to})
	ship.hex = push_to
	rock.hex = to
	rec["result"] = "pushed"
	rec["pushed_to"] = _h(push_to)
	_log("An asteroid hits %s (hull %d) and shoves it aside." % [ship.name, ship.hp])


func _solid_body_at(h: Vector2i) -> SandboxState.Body:
	for b in world.bodies:
		if b.hex == h and b.kind != "asteroid":
			return b
	return null


## True if a ship pushed into this hex would have nowhere to go.
func _push_blocked(h: Vector2i) -> bool:
	if not world.map.contains(h) or world.ship_at(h) != null or world.wreck_at(h) != null:
		return true
	for b in world.bodies:
		if b.hex == h:
			return true
	return false


## The rocks chosen last round arrive now, sliding in from just off the map.
## One arriving where a ship is hits it, like any other rock.
func _admit_incoming(moves: Array) -> Array:
	var entered: Array = []
	var arriving := incoming
	incoming = []
	for rock in arriving:
		moves.append({"thing": rock, "from": rock.hex - Hex.DIRECTIONS[rock.heading], "to": rock.hex})
		var rec := {"id": rock.id, "hex": _h(rock.hex), "heading": rock.heading}
		if _solid_body_at(rock.hex) != null:
			rec["result"] = "crashed"
		else:
			world.bodies.append(rock)
			var ship := world.ship_at(rock.hex)
			if ship != null:
				_rock_hits_ship(rock, ship, rock.hex, rec, moves)
			else:
				rec["result"] = "entered"
		entered.append(rec)
		if phase == Phase.OVER:
			break
	return entered


## Choose a new rock at a random free edge hex, heading inward, to enter at the
## end of the next round. Returns null if no edge hex is free.
func _schedule_asteroid() -> SandboxState.Body:
	for _attempt in range(12):
		var heading := _drift_rng.randi_range(0, 5)
		var dir := Hex.DIRECTIONS[heading]
		var entries: Array[Vector2i] = []
		for c in world.map.cells():
			if not world.map.contains(c - dir) and not world.is_occupied(c) and not incoming.any(func(r: SandboxState.Body) -> bool: return r.hex == c):
				entries.append(c)
		if entries.is_empty():
			continue
		var rock := SandboxState.Body.new("asteroid", entries[_drift_rng.randi_range(0, entries.size() - 1)])
		rock.id = _next_rock_id
		_next_rock_id += 1
		rock.heading = heading
		rock.period = _drift_rng.randi_range(1, ASTEROID_MAX_PERIOD)
		rock.timer = _drift_rng.randi_range(1, rock.period)
		incoming.append(rock)
		return rock
	return null


# -- Turn order -------------------------------------------------------------


func _begin_side(new_side: int) -> void:
	side = new_side
	_queue.clear()
	for s in world.ships:
		if s.alive and s.team == side and not s.autopilot:
			_queue.append(s)
	active = _queue[0] if not _queue.is_empty() else null
	phase = Phase.MOVE
	_event("side_start", {"ships": world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return _ship_data(sh, false))})


func _finish_active() -> void:
	if active != null:
		active.jammed = false
	if phase == Phase.OVER:
		return
	_queue.erase(active)
	var living: Array[SandboxState.Ship] = []
	for s in _queue:
		if s.alive:
			living.append(s)
	_queue = living
	if _queue.is_empty():
		_fly_autopilots()
		if phase == Phase.OVER:
			return
		if mission != null:
			mission.after_side(self)
			if phase == Phase.OVER:
				return
		var next_side := 1 - side
		var round_ends := next_side == 0
		if not world.ships.any(func(sh: SandboxState.Ship) -> bool: return sh.alive and sh.team == next_side and not sh.autopilot):
			# Nobody on the other side to take a turn (a mission before its
			# enemies show up, or while they fly set routes): this side goes
			# again, and the round ends here.
			next_side = side
			round_ends = true
		if round_ends:
			_drift_asteroids()
			if phase == Phase.OVER:
				return
			turn += 1
			_log("Turn %d." % turn)
			if mission != null:
				mission.round_started(self)
		_begin_side(next_side)
	else:
		active = _queue[0]
		phase = Phase.MOVE


## Autopilot ships (an escort's freighter) fly after the rest of their side
## has acted. They head for their goal, never fire, and are not in the queue,
## so the player never chooses them and a replay skips their events.
func _fly_autopilots() -> void:
	var before := active
	for ship in world.ships:
		if phase == Phase.OVER:
			break
		if not (ship.alive and ship.autopilot and ship.team == side):
			continue
		active = ship
		phase = Phase.MOVE
		var plan := autopilot_plan(ship)
		if plan["speed"] < 0 or not execute_move(plan["steps"], plan["speed"], plan["turn_to"]):
			ship.throttle = 0
			_log("%s is boxed in and holds." % ship.name)
			_event("hold_position", {"ship": ship.name})
		ship.jammed = false
	active = before


## The move for an autopilot ship: the legal move that ends nearest its goal,
## going as fast as it can, and keeping out of the rocks' way.
func autopilot_plan(ship: SandboxState.Ship) -> Dictionary:
	var best := {"speed": -1, "steps": [], "turn_to": -1}
	var rock_hexes := {}
	for f in asteroid_forecast():
		rock_hexes[f["to"]] = true
	var best_score := -INF
	for speed in throttle_options(ship):
		if speed == 0:
			continue
		for path in _paths(ship, ship.hex, ship.facing, speed, []):
			if count_turns(path) > ship.turn_budget:
				continue
			var last: Dictionary = path[path.size() - 1]
			var score := -3.0 * Hex.distance(last["hex"], ship.goal) - 0.5 * count_turns(path)
			if rock_hexes.has(last["hex"]):
				score -= 4.0
			if score > best_score:
				best_score = score
				best = {"speed": speed, "steps": path, "turn_to": -1}
	return best


func _log(text: String) -> void:
	log_lines.append(text)


## Record a structured event (see `events`).
func _event(kind: String, data := {}) -> void:
	var e := {"seq": events.size(), "type": kind, "turn": turn, "side": side}
	e.merge(data)
	events.append(e)
	event_logged.emit(e)


static func _h(h: Vector2i) -> Array:
	return [h.x, h.y]


## A ship as data. `with_stats` adds the fixed numbers (for the battle start).
func _ship_data(sh: SandboxState.Ship, with_stats: bool) -> Dictionary:
	var d := {"name": sh.name, "team": sh.team, "hex": _h(sh.hex), "facing": sh.facing, "hp": sh.hp, "throttle": sh.throttle, "alive": sh.alive}
	if with_stats:
		d.merge({"hull": sh.hull, "max_speed": sh.max_speed, "min_speed": sh.min_speed, "turn_budget": sh.turn_budget, "skill": sh.skill, "max_hp": sh.max_hp, "gun_range": sh.gun_range, "gun_damage": sh.gun_damage})
	return d


## Record that the battle was left unfinished (the screen closed or restarted).
func abandon(reason: String) -> void:
	if phase != Phase.OVER:
		_event("battle_abandoned", {"reason": reason, "ships": world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return _ship_data(sh, false))})


# -- The computer opponent --------------------------------------------------


## Best safe move for the active ship: {speed, steps, turn_to}. Speed 0 (no
## steps) holds position, and `turn_to` is the facing it swings to; speed -1
## means no legal move at all (boxed in).
## It closes to about 3 hexes from the nearest enemy and prefers to face it.
func ai_plan(ship: SandboxState.Ship) -> Dictionary:
	var foe := focus_target(ship)
	var best := {"speed": -1, "steps": [], "turn_to": -1}  # speed -1: no legal move at all
	var rock_hexes := {}  # hexes a rock enters this round
	for f in asteroid_forecast():
		rock_hexes[f["to"]] = true
	var best_score := -INF
	for speed in throttle_options(ship):
		# Candidate moves: a stopped ship can face any way; otherwise the legal paths.
		var candidates: Array[Dictionary] = []
		if speed == 0:
			for f in range(6):
				candidates.append({"steps": [], "turn_to": f})
		else:
			for path in _paths(ship, ship.hex, ship.facing, speed, []):
				if count_turns(path) <= ship.turn_budget:
					candidates.append({"steps": path, "turn_to": -1})
		for cand in candidates:
			var steps: Array = cand["steps"]
			var last: Dictionary = {"hex": ship.hex, "facing": cand["turn_to"] if cand["turn_to"] >= 0 else ship.facing}
			if not steps.is_empty():
				last = steps[steps.size() - 1]
			var score := 0.0
			if foe != null:
				var d := Hex.distance(last["hex"], foe.hex)
				score -= absf(d - 3) * 2.0
				score -= Hex.facing_delta(last["facing"], Hex.facing_toward(last["hex"], foe.hex)) * 0.5
				# Get behind the enemy, and stay out of its tail arc.
				score += tail_bonus(last["hex"], foe.hex, foe.facing) * 1.5
				score -= tail_bonus(foe.hex, last["hex"], last["facing"]) * 1.5
			if rock_hexes.has(last["hex"]):
				score -= 4.0
			if score > best_score:
				best_score = score
				best = {"speed": speed, "steps": steps, "turn_to": cand["turn_to"]}
	return best


func _paths(ship: SandboxState.Ship, hex: Vector2i, facing: int, left: int, so_far: Array) -> Array:
	if left == 0:
		return [so_far]
	var out := []
	for opt in step_options(ship, hex, facing):
		out.append_array(_paths(ship, opt["hex"], opt["facing"], left - 1, so_far + [opt]))
	return out


func _nearest_enemy(ship: SandboxState.Ship) -> SandboxState.Ship:
	var best: SandboxState.Ship = null
	for other in world.ships:
		if other.alive and other.team != ship.team:
			if best == null or Hex.distance(ship.hex, other.hex) < Hex.distance(ship.hex, best.hex):
				best = other
	return best


## The enemy the computer's ships should work on (design.md 3.1, focus fire):
## the one with the least hull left, ties broken by distance from `ship`. It
## considers enemies that any ship on the side can shoot (in range, in line of
## sight); if there are none it heads for all of them. An enemy that is tailing
## one of our ships comes first, so a ship on our tail is dealt with before a
## wounded one far away, but only by a ship that can get a shot at it this turn
## (its top speed plus its gun range): a wingman too far off to help carries on
## with its own target instead of chasing. With a single enemy it is just that
## enemy.
func focus_target(ship: SandboxState.Ship) -> SandboxState.Ship:
	var pool: Array = []  # untyped: filter() returns plain arrays
	for other in world.ships:
		if other.alive and other.team != ship.team:
			pool.append(other)
	if pool.is_empty():
		return null
	# A ship worth more than the rest (an escort's charge) comes first.
	var vips := pool.filter(func(e: SandboxState.Ship) -> bool: return e.vip)
	if not vips.is_empty():
		pool = vips
	var friends: Array[SandboxState.Ship] = []
	for other in world.ships:
		if other.alive and other.team == ship.team:
			friends.append(other)
	var seen := pool.filter(func(e: SandboxState.Ship) -> bool: return friends.any(func(f: SandboxState.Ship) -> bool: return can_see(f, e)))
	if not seen.is_empty():
		pool = seen
	var reach := throttle_options(ship)[-1] + ship.gun_range
	var tailers := pool.filter(func(e: SandboxState.Ship) -> bool: return Hex.distance(ship.hex, e.hex) <= reach and friends.any(func(f: SandboxState.Ship) -> bool: return Hex.distance(e.hex, f.hex) <= e.gun_range and tail_bonus(e.hex, f.hex, f.facing) > 0))
	if not tailers.is_empty():
		pool = tailers
	var best: SandboxState.Ship = pool[0]
	for e in pool:
		if e.hp < best.hp or (e.hp == best.hp and Hex.distance(ship.hex, e.hex) < Hex.distance(ship.hex, best.hex)):
			best = e
	return best


## The unacted ship that should go next: the one nearest an enemy, so the
## exposed ship's shots land before its partner repositions. Ties go to the
## default order.
func ai_pick_next() -> SandboxState.Ship:
	var best: SandboxState.Ship = null
	var best_distance := 1 << 30
	for ship in _queue:
		var foe := _nearest_enemy(ship)
		var d := Hex.distance(ship.hex, foe.hex) if foe != null else 1 << 30
		if best == null or d < best_distance:
			best = ship
			best_distance = d
	return best


## Moves the computer's next ship (it chooses which; see ai_pick_next). Fire is
## separate so the screen can pause.
func ai_move() -> void:
	if phase == Phase.MOVE and _queue.size() > 1:
		activate(ai_pick_next())
	var plan := ai_plan(active)
	if plan["speed"] < 0 or not execute_move(plan["steps"], plan["speed"], plan["turn_to"]):
		hold_position()


## The active ship stays where it is and goes on to the fire step.
func hold_position() -> void:
	if phase != Phase.MOVE:
		return
	_log("%s holds position." % active.name)
	_event("hold_position", {"ship": active.name})
	phase = Phase.FIRE


## Fires the active (computer) ship: at the focus target if it can, otherwise at
## whichever target it has the best chance against (nearest on a tie).
func ai_fire() -> void:
	var targets := targets_for(active)
	if targets.is_empty():
		skip_fire()
		return
	var focus := focus_target(active)
	if focus in targets:
		fire(focus)
		return
	targets.sort_custom(func(a, b) -> bool:
		var need_a := hit_need(active, a)
		var need_b := hit_need(active, b)
		if need_a != need_b:
			return need_a < need_b
		return Hex.distance(active.hex, a.hex) < Hex.distance(active.hex, b.hex))
	fire(targets[0])
