class_name Rng
extends RefCounted
## The only source of randomness in the game (CLAUDE.md: deterministic randomness).
## Wraps a private RandomNumberGenerator so every roll is reproducible from the seed, and the
## current position in the sequence (state) can be saved and restored.
## Never call randi(), randf(), Array.shuffle() or Array.pick_random() anywhere else in src/.
## Owner: GameState keeps one Rng for the whole game; CombatState uses that same object.
## Implemented in M1-T2.

var _rng := RandomNumberGenerator.new()


## Starts a new sequence from this seed.
func set_seed(seed_value: int) -> void:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.set_seed (done in M1-T2) got %d" % seed_value)


func get_seed() -> int:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.get_seed (done in M1-T2)")
	return 0


## Position in the sequence, for saving. set_state(get_state()) continues the same sequence.
func get_state() -> int:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.get_state (done in M1-T2)")
	return 0


func set_state(state: int) -> void:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.set_state (done in M1-T2) got %d" % state)


## Whole number from min_value to max_value, both included.
func roll(min_value: int, max_value: int) -> int:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.roll (done in M1-T2) got %d..%d" % [min_value, max_value])
	return 0


## 1..20.
func d20() -> int:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.d20 (done in M1-T2)")
	return 0


## True with the given probability (0..1).
func chance(probability: float) -> bool:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.chance (done in M1-T2) got %s" % probability)
	return false


## Decimal number from min_value to max_value (damage variance).
func range_float(min_value: float, max_value: float) -> float:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.range_float (done in M1-T2) got %s..%s" % [min_value, max_value])
	return 0.0


## Shuffles the array in place (Fisher-Yates using roll()). Used for decks and loot.
func shuffle(items: Array) -> void:
	# STUB M1-T1 -> M1-T2
	push_error("STUB M1-T1: Rng.shuffle (done in M1-T2) got %d items" % items.size())
