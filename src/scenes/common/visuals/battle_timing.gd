class_name BattleTiming
extends Resource
## How long each step of BattlePlayback takes (ROADMAP 4c.9), in `data/visuals/battle_timing.tres`. Display only.

# The kinds of step that take time. Keys of `lengths` and `limits`.
const WALK := &"walk" # per tile
const STRIKE := &"strike" # from the start of the swing until it lands
const SHOT := &"shot" # from the start of the shot until it lands
const RETALIATION := &"retaliation"
const CAST := &"cast" # a card or an ability, before its effects
const HIT := &"hit"
const HEAL := &"heal"
const STATUS := &"status" # a buff or debuff that lands
const SPLIT := &"split"
const DEATH := &"death"
const KINDS: Array[StringName] = [WALK, STRIKE, SHOT, RETALIATION, CAST, HIT, HEAL, STATUS, SPLIT, DEATH]

## Kind -> seconds a move played by code takes. A clip takes as long as it is.
@export var lengths: Dictionary[StringName, float] = {}
## Kind -> seconds after which the step is cut short, whatever its animations are doing.
@export var limits: Dictionary[StringName, float] = {}
@export var recover: float = 0.15 ## A striker going back to its place, while the hit plays.
@export var float_text: float = 1.1 ## A number rising and fading over a unit. Nothing waits for it.
@export var enemy_delay: float = 0.45 ## Pause before each enemy order, so it can be followed.


func get_length(kind: StringName) -> float:
	return lengths.get(kind, 0.0)


func get_limit(kind: StringName) -> float:
	return limits.get(kind, 0.0)


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for kind in KINDS:
		if not lengths.has(kind) or not limits.has(kind):
			problems.append("'%s' needs a length and a limit" % kind)
		elif lengths[kind] < 0.0 or limits[kind] <= lengths[kind]:
			problems.append("%s: the limit (%s) must be above the length (%s)" % [kind, limits[kind], lengths[kind]])
	return problems
