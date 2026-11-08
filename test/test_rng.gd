extends GdUnitTestSuite


func test_same_seed_same_sequence() -> void:
	var a := GameRng.new(42)
	var b := GameRng.new(42)
	for i in range(20):
		assert_int(a.randi_range(0, 1000)).is_equal(b.randi_range(0, 1000))
