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

## Bump when a rules change would make old battle logs replay differently.
const RULES_VERSION := 4

const HAZARDS := [
	"hull stress (1 damage)",
	"engine strain (top speed -1 next move)",
	"wobble (ends the move one side off)",
	"guns knocked out (no fire this turn)",
]
## Pilot check: d10 + skill must reach BASE + PER_EXTRA_TURN * extra turns.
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


## Asteroids (fixed for now) are scattered at least this far from each ship.
const ASTEROID_KEEP_CLEAR := 3


## A new duel. `asteroid_count` fixed asteroids are scattered from the seed
## (they block movement and the line of fire, like planets).
static func make_default(p_seed := 1, asteroid_count := 6) -> DuelState:
	var d := DuelState.new()
	d.world = SandboxState.make_default()
	d.world.scatter_asteroids(asteroid_count, GameRng.new(p_seed + 7919), ASTEROID_KEEP_CLEAR)
	d.seed_value = p_seed
	d.rng = GameRng.new(p_seed)
	d._event("battle_start", {"seed": p_seed, "rules_version": RULES_VERSION, "asteroid_count": asteroid_count, "map": [d.world.map.cols, d.world.map.rows], "bodies": d.world.bodies.map(func(b: SandboxState.Body) -> Dictionary: return {"kind": b.kind, "hex": _h(b.hex)}), "ships": d.world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return d._ship_data(sh, true))})
	d._begin_side(0)
	d._log("Turn 1. Your move.")
	return d


# -- Movement ---------------------------------------------------------------


## Speeds the ship may choose this move.
func throttle_options(ship: SandboxState.Ship) -> Array[int]:
	var hi := maxi(ship.min_speed, mini(ship.max_speed - ship.strain, ship.throttle + 1))
	var lo := mini(hi, maxi(ship.min_speed, ship.throttle - 1))
	var out: Array[int] = []
	for v in range(lo, hi + 1):
		out.append(v)
	return out


## True if the ship cannot enter this hex (off the map, a body, another ship).
func is_blocked(ship: SandboxState.Ship, h: Vector2i) -> bool:
	if not world.map.contains(h):
		return true
	for body in world.bodies:
		if body.hex == h:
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
func execute_move(steps: Array, speed: int) -> bool:
	if phase != Phase.MOVE or not is_valid_move(active, steps, speed):
		return false
	var ship := active
	var info := stunt_info(ship, steps)
	ship.strain = 0
	var start_facing := ship.facing
	var trail: Array[Vector2i] = [ship.hex]
	for st in steps:
		trail.append(st["hex"])
	trails[ship] = trail
	if not steps.is_empty():  # speed 0: the ship holds its hex and facing
		ship.hex = steps[steps.size() - 1]["hex"]
		ship.facing = steps[steps.size() - 1]["facing"]
	ship.throttle = speed
	if speed == 0:
		_log("%s holds position at speed 0." % ship.name)
	else:
		_log("%s moves %d, %d turn(s)." % [ship.name, speed, info["turns"]])
	var path := []
	for st in steps:
		path.append([st["hex"].x, st["hex"].y, st["facing"]])
	_event("move", {"ship": ship.name, "from": _h(trail[0]), "from_facing": start_facing, "speed": speed, "path": path, "turns": info["turns"], "budget": ship.turn_budget, "extra": info["extra"]})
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
	var cells := Hex.line(a, b)
	for i in range(1, cells.size() - 1):
		for body in world.bodies:
			if body.hex == cells[i]:
				return false
	return true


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


## The d10 roll needed to hit: closer and more skilled is easier.
func hit_need(ship: SandboxState.Ship, target: SandboxState.Ship) -> int:
	var need := 4 + Hex.distance(ship.hex, target.hex) - ship.skill
	return clampi(need - tail_bonus(ship.hex, target.hex, target.facing), 2, 10)


## Bonus for a shooter at `from` against a target at `at` facing `facing`.
## Measured by the true angle off the target's nose: within 30 degrees of
## straight astern is the full bonus, 30 to 60 degrees off astern the smaller
## one, and anything forward of that (including abeam) none.
func tail_bonus(from: Vector2i, at: Vector2i, facing: int) -> int:
	if from == at:
		return 0
	var to_shooter := Hex.to_pixel(from, 1.0) - Hex.to_pixel(at, 1.0)
	var off_nose := absf(rad_to_deg(angle_difference(Hex.facing_angle(facing), to_shooter.angle())))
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
	var teams := {}
	for s in world.ships:
		if s.alive:
			teams[s.team] = true
	if teams.size() <= 1:
		phase = Phase.OVER
		winner = teams.keys()[0] if teams.size() == 1 else -1
		_log("Battle over." if winner >= 0 else "Battle over: no survivors.")
		_event("battle_end", {"winner": winner, "ships": world.ships.map(func(sh: SandboxState.Ship) -> Dictionary: return _ship_data(sh, false))})


# -- Turn order -------------------------------------------------------------


func _begin_side(new_side: int) -> void:
	side = new_side
	_queue.clear()
	for s in world.ships:
		if s.alive and s.team == side:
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
		var next_side := 1 - side
		if next_side == 0:
			turn += 1
			_log("Turn %d." % turn)
		_begin_side(next_side)
	else:
		active = _queue[0]
		phase = Phase.MOVE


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


## Best safe move for the active ship: {speed, steps}. Speed 0 (no steps) holds
## position; speed -1 means no legal move at all (boxed in).
## It closes to about 3 hexes from the nearest enemy and prefers to face it.
func ai_plan(ship: SandboxState.Ship) -> Dictionary:
	var foe := _nearest_enemy(ship)
	var best := {"speed": -1, "steps": []}  # speed -1: no legal move at all
	var best_score := -INF
	for speed in throttle_options(ship):
		for steps in _paths(ship, ship.hex, ship.facing, speed, []):
			if count_turns(steps) > ship.turn_budget:
				continue
			var last: Dictionary = {"hex": ship.hex, "facing": ship.facing}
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
			if score > best_score:
				best_score = score
				best = {"speed": speed, "steps": steps}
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


## Moves the active (computer) ship. Fire is separate so the screen can pause.
func ai_move() -> void:
	var plan := ai_plan(active)
	if plan["speed"] < 0 or not execute_move(plan["steps"], plan["speed"]):
		hold_position()


## The active ship stays where it is and goes on to the fire step.
func hold_position() -> void:
	if phase != Phase.MOVE:
		return
	_log("%s holds position." % active.name)
	_event("hold_position", {"ship": active.name})
	phase = Phase.FIRE


## Fires the active (computer) ship at its nearest visible target, if any.
func ai_fire() -> void:
	var targets := targets_for(active)
	if targets.is_empty():
		skip_fire()
		return
	targets.sort_custom(func(a, b) -> bool: return Hex.distance(active.hex, a.hex) < Hex.distance(active.hex, b.hex))
	fire(targets[0])
