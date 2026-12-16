class_name Rng
extends RefCounted
## The only source of randomness in the game (CLAUDE.md: deterministic randomness).
## Wraps a private RandomNumberGenerator so every roll is reproducible from the seed, and the
## current position in the sequence (state) can be saved and restored.
## Never call randi(), randf(), Array.shuffle() or Array.pick_random() anywhere else in src/.
## Owner: GameState keeps one Rng for the whole game; CombatState uses that same object.
## 
var _rng := RandomNumberGenerator.new()


## Starts a new sequence from this seed.
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func get_seed() -> int:
	return _rng.seed


## Position in the sequence, for saving. set_state(get_state()) continues the same sequence.
func get_state() -> int:
	return _rng.state


func set_state(state: int) -> void:
	_rng.state = state


## Whole number from min_value to max_value, both included.
func roll(min_value: int, max_value: int) -> int:
	return _rng.randi_range(min_value, max_value)


## 1..20.
func d20() -> int:
	return roll(1, 20)


## True with the given probability (0..1).
func chance(probability: float) -> bool:
	return _rng.randf() < probability


## Decimal number from min_value to max_value (damage variance).
func range_float(min_value: float, max_value: float) -> float:
	return _rng.randf_range(min_value, max_value)


## Shuffles the array in place (Fisher-Yates using roll()). Used for decks and loot.
func shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := roll(0, i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp
