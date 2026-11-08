extends SceneTree
## Run: godot --headless --path . --script tests/run_tests.gd

var _fail := 0
var _pass := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", msg)

func _init() -> void:
	test_hex()
	test_layout()
	test_rng()
	print("%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

func test_hex() -> void:
	check(Hex.distance(Vector2i(0, 0), Vector2i(2, -1)) == 2, "distance")
	check(Hex.distance(Vector2i(0, 0), Vector2i(-3, 3)) == 3, "distance diag")
	check(Hex.neighbors(Vector2i(0, 0)).size() == 6, "6 neighbors")
	check(Hex.ring(Vector2i.ZERO, 2).size() == 12, "ring size")
	check(Hex.within(Vector2i.ZERO, 2).size() == 19, "within size")
	for rad in range(1, 5):
		var seen := {}
		for h in Hex.ring(Vector2i(2, -1), rad):
			check(Hex.distance(Vector2i(2, -1), h) == rad, "ring cell at radius %d" % rad)
			seen[h] = true
		check(seen.size() == rad * 6, "ring cells unique r=%d" % rad)
	for h in Hex.within(Vector2i.ZERO, 4):
		check(Hex.from_pixel(Hex.to_pixel(h, 32.0), 32.0) == h, "pixel roundtrip %s" % h)
	for f in range(6):
		check(Hex.facing_toward(Vector2i.ZERO, Hex.neighbor(Vector2i.ZERO, f)) == f, "facing_toward %d" % f)
	check(Hex.facing_delta(0, 5) == 1 and Hex.facing_delta(0, 3) == 3, "facing_delta")
	check(Hex.in_arc(Vector2i.ZERO, 0, Vector2i(3, 0), 0), "in arc dead ahead")
	check(not Hex.in_arc(Vector2i.ZERO, 0, Vector2i(-3, 0), 1), "behind not in 180 arc")
	check(Hex.in_arc(Vector2i.ZERO, 0, Vector2i(-3, 0), 3), "all-around arc")
	var ln := Hex.line(Vector2i.ZERO, Vector2i(3, 0))
	check(ln.size() == 4 and ln[3] == Vector2i(3, 0), "line")

func test_layout() -> void:
	var s := ShipLayout.load_file("res://data/ships/corvette.json")
	check(s != null and s.rooms.size() == 6, "corvette loads 6 rooms")
	if s == null:
		return
	check(s.room_at(Vector2i(3, 0)).id == "bridge", "room_at")
	check(not s.is_walkable(Vector2i(0, 0)), "void not walkable")
	check(s.can_step(Vector2i(3, 1), Vector2i(3, 2)), "door step")
	check(not s.can_step(Vector2i(4, 1), Vector2i(4, 2)), "wall blocks")
	var p := s.find_path(Vector2i(3, 0), Vector2i(7, 5))
	check(not p.is_empty() and p[0] == Vector2i(3, 0) and p[-1] == Vector2i(7, 5), "path bridge->engines")
	for i in range(p.size() - 1):
		check(s.can_step(p[i], p[i + 1]), "path step valid %d" % i)
	check(s.find_path(Vector2i(3, 0), Vector2i(0, 0)).is_empty(), "unreachable")

func test_rng() -> void:
	var a := GameRng.new(42)
	var b := GameRng.new(42)
	for i in range(20):
		check(a.randi_range(0, 1000) == b.randi_range(0, 1000), "rng deterministic")
