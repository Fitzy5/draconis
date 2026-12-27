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
## A walker takes as long per tile as its walk clip needs at this speed, never less than lengths["walk"] ...
@export var walk_clip_rate: float = 3.5
## ... nor more than this. The clip then plays at whatever speed keeps its feet on the ground.
@export var walk_max_per_tile: float = 0.45
## The fastest a walk clip plays. Small models would need more to cover a tile in time, and slide a little instead.
@export var walk_max_clip_rate: float = 5.0
## An attack clip is sped up so that its blow or shot comes at most this long after it starts ...
@export var contact_max: float = 0.45
@export var draw_max: float = 0.4 ## ... a bow is drawn at most this long ...
@export var flight_max: float = 0.6 ## ... and a shot flies at most this long.
@export var recover: float = 0.15 ## A striker going back to its place, while the hit plays.
@export var float_text: float = 0.9 ## A number rising and fading over a unit. Nothing waits for it.
@export var float_lost: float = 1.3 ## The same for the number of creatures a stack lost, which follows the damage's.
@export var enemy_delay: float = 0.3 ## Pause before each enemy order, so it can be followed.
@export var fast_rate: float = 2.0 ## How many times faster the fast speed of the battle HUD shows everything.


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
	if fast_rate <= 1.0:
		problems.append("fast_rate (%s) must be above 1" % fast_rate)
	return problems
