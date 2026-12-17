extends GutTest
# Deliberately broken (proof for CI, reverted in the next commit): _set clashes with Object._set.

func _set(a):
	return 1


func test_never_runs():
	assert_true(true)
