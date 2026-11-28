class_name Mission
extends RefCounted
## What every mission shares: a title, the hooks DuelState calls
## (`after_side`, `round_started`, `shot_fired`, `check_end`), and waves of raiders that
## arrive on turn counts. A mission adds its own rules on top of the duel's
## flying and shooting. See MissionCatalog for the list.


## A group of raiders due at the start of a turn, near a hex.
class Wave:
	extends RefCounted
	var turn: int
	var ship: String
	var count: int
	var at: Vector2i
	var arrived := false


var title := ""
var waves: Array[Wave] = []
var _raiders := 0


## The end of a side's turn (after any autopilot ships have moved).
func after_side(_d: DuelState) -> void:
	pass


## The start of a new round: waves that are due arrive, so the player moves
## before they can fire.
func round_started(d: DuelState) -> void:
	for w in waves:
		if not w.arrived and d.turn >= w.turn:
			_arrive(d, w)


## A shot has been fired (its damage not yet applied).
func shot_fired(_d: DuelState, _shooter: SandboxState.Ship) -> void:
	pass


## Called when a ship is destroyed and after each side. Ends the battle if the
## mission is won or lost.
func check_end(_d: DuelState) -> void:
	pass


## The ship the raiders arrive facing.
func raider_target(d: DuelState) -> SandboxState.Ship:
	return d.world.ships[0]


## Turns until the next wave arrives at the start of a turn (1 means the next
## one), or -1 when none are left.
func next_wave_in(d: DuelState) -> int:
	var best := -1
	for w in waves:
		if not w.arrived and (best < 0 or w.turn - d.turn < best):
			best = w.turn - d.turn
	return best


## Reads the waves from mission data. A spec's `at` is a [col, row] pair, or a
## list of pairs for `deal` to choose from. Returns what was planned, for the
## battle log.
func deal_waves(specs: Array, deal: GameRng) -> Array:
	var planned: Array = []
	for spec: Dictionary in specs:
		var wave := Wave.new()
		wave.turn = int(spec["turn"])
		wave.ship = str(spec["ship"])
		wave.count = int(spec["count"])
		var at: Array = spec["at"]
		if at[0] is Array:
			at = at[deal.randi_range(0, at.size() - 1)]
		wave.at = offset_hex(at)
		waves.append(wave)
		planned.append({"turn": wave.turn, "hex": DuelState._h(wave.at)})
	return planned


## The axial hex for a [col, row] pair from mission data.
static func offset_hex(pair: Array) -> Vector2i:
	return HexMap.offset_to_axial(int(pair[0]), int(pair[1]))


static func load_data_at(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## A wave drops in at the nearest free hex to its spot, facing the target.
func _arrive(d: DuelState, w: Wave) -> void:
	w.arrived = true
	var stats := SandboxState.load_ship_stats()
	var target := raider_target(d)
	var names: Array = []
	for i in w.count:
		var h := _free_near(d, w.at)
		var label := "Raider" if _raiders == 0 else "Raider %s" % (SandboxState.NUMERALS[_raiders] if _raiders < SandboxState.NUMERALS.size() else str(_raiders + 1))
		_raiders += 1
		var raider := SandboxState.Ship.new(label, 1, "wedge", h, Hex.facing_toward(h, target.hex))
		raider.apply_stats(stats.get(w.ship, {}))
		d.world.ships.append(raider)
		names.append(label)
	d._log("  Raiders! %s drop out of hiding." % ", ".join(names))
	d._event("raiders_arrive", {"ships": names, "hex": DuelState._h(w.at)})


func _free_near(d: DuelState, want: Vector2i) -> Vector2i:
	for r in range(0, 5):
		for h in (Hex.ring(want, r) if r > 0 else [want] as Array[Vector2i]):
			if d.world.map.contains(h) and not d.world.is_occupied(h):
				return h
	return want
