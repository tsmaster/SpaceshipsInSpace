class_name GameRng
extends RefCounted
## Seeded RNG wrapper so battles are reproducible. All game logic must use this,
## never the global randi()/randf().

var _rng := RandomNumberGenerator.new()
var seed_value: int

func _init(p_seed: int = 1) -> void:
	seed_value = p_seed
	_rng.seed = p_seed

func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)

func randf() -> float:
	return _rng.randf()

func chance(p: float) -> bool:
	return _rng.randf() < p

func pick(items: Array):
	return items[_rng.randi_range(0, items.size() - 1)]
