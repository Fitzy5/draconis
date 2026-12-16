extends GutTest
## M1-T2: seeded RNG tests.


func _rng(seed_value: int) -> Rng:
	var r := Rng.new()
	r.set_seed(seed_value)
	return r


func test_same_seed_gives_same_1000_rolls() -> void:
	var a := _rng(12345)
	var b := _rng(12345)
	for i in 1000:
		assert_eq(a.roll(1, 1000000), b.roll(1, 1000000), "roll %d differs" % i)


func test_different_seeds_differ() -> void:
	var a := _rng(1)
	var b := _rng(2)
	var same := 0
	for i in 100:
		if a.roll(1, 1000000) == b.roll(1, 1000000):
			same += 1
	assert_lt(same, 5)


func test_get_seed_returns_seed() -> void:
	assert_eq(_rng(777).get_seed(), 777)


func test_d20_in_range_and_hits_every_value() -> void:
	var r := _rng(42)
	var seen := {}
	for i in 10000:
		var v := r.d20()
		assert_between(v, 1, 20)
		seen[v] = true
	for face in range(1, 21):
		assert_true(seen.has(face), "d20 never rolled %d" % face)


func test_roll_includes_both_ends() -> void:
	var r := _rng(7)
	var seen := {}
	for i in 2000:
		seen[r.roll(3, 6)] = true
	assert_eq(seen.keys().size(), 4)
	assert_true(seen.has(3) and seen.has(6))


func test_roll_single_value() -> void:
	assert_eq(_rng(1).roll(5, 5), 5)


func test_chance_09_within_88_to_92_percent() -> void:
	var r := _rng(2024)
	var hits := 0
	for i in 10000:
		if r.chance(0.9):
			hits += 1
	assert_between(hits, 8800, 9200)


func test_chance_extremes() -> void:
	var r := _rng(9)
	for i in 200:
		assert_false(r.chance(0.0))
		assert_true(r.chance(1.0))


func test_range_float_in_range_and_deterministic() -> void:
	var a := _rng(5)
	var b := _rng(5)
	for i in 500:
		var v := a.range_float(0.9, 1.1)
		assert_between(v, 0.9, 1.1)
		assert_eq(v, b.range_float(0.9, 1.1))


func test_state_save_and_restore_continues_sequence() -> void:
	var r := _rng(99)
	for i in 10:
		r.d20()
	var saved := r.get_state()
	var expected: Array[int] = []
	for i in 20:
		expected.append(r.d20())
	r.set_state(saved)
	for i in 20:
		assert_eq(r.d20(), expected[i])


func test_shuffle_is_permutation_and_deterministic() -> void:
	var a := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
	var b := a.duplicate()
	_rng(31).shuffle(a)
	_rng(31).shuffle(b)
	assert_eq(a, b)
	var sorted := a.duplicate()
	sorted.sort()
	assert_eq(sorted, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert_ne(a, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])


func test_shuffle_empty_and_single() -> void:
	var r := _rng(1)
	var e := []
	r.shuffle(e)
	assert_eq(e, [])
	var s := [4]
	r.shuffle(s)
	assert_eq(s, [4])
