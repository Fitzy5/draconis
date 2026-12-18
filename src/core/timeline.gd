class_name Timeline
extends RefCounted
## The initiative timeline (ROADMAP 4b.4.3). Replaces Initiative (d20 + SPD rounds) for v2 battles.
## Every unit has a `next_at` time; the lowest acts next. Times are floats in timeline units:
##   interval      = timeline_scale / INI            (1000 / INI [PLACEHOLDER])
##   first turn at = random in [0, interval]         (one Rng roll per unit, ascending unit id)
##   after a turn  : next_at += interval
##   wait          : next_at += interval / 2
##   act now       : next_at = now
##   delay         : next_at += interval
##   INI change    : remaining = (next_at - now) * old_INI / new_INI
## Ties: higher INI, then the player's side (Ids.SIDE_HERO), then lower unit id.
## There are no rounds: effect durations count the affected unit's own turns.
## Owned by BattleState. Holds unit ids only, never StackState references.


## One unit on the timeline.
class Entry:
	extends RefCounted
	var unit_id: int = -1
	var side: StringName = Ids.SIDE_HERO
	var ini: int = 1 ## Current INI, modifiers included.
	var next_at: float = 0.0


var now: float = 0.0 ## Time of the turn in progress (next_at of the unit that last started a turn).
var _entries: Dictionary[int, Entry] = {}


## The time between two turns of a unit with this INI.
static func interval_for(ini: int, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.interval_for (done in M10-T2) ini %d %s" % [ini, rules])
	return 0.0


## Puts a unit on the timeline with its random first turn.
func add_unit(unit_id: int, side: StringName, ini: int, rng: Rng, rules: RulesConfig) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.add_unit (done in M10-T2) %d %s ini %d %s %s" % [unit_id, side, ini, rng, rules])


## Takes a dead unit off. Its future turns disappear.
func remove_unit(unit_id: int) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.remove_unit (done in M10-T2) %d" % unit_id)


func has_unit(unit_id: int) -> bool:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.has_unit (done in M10-T2) %d" % unit_id)
	return false


## Id of the unit whose turn starts now (sets `now` to its next_at). -1 when empty.
func next_unit() -> int:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.next_unit (done in M10-T2)")
	return -1


## Called when a unit's turn ends normally: next_at += interval.
func end_turn(unit_id: int, rules: RulesConfig) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.end_turn (done in M10-T2) %d %s" % [unit_id, rules])


## Wait: the unit acts again half an interval later instead of a full one.
func wait(unit_id: int, rules: RulesConfig) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.wait (done in M10-T2) %d %s" % [unit_id, rules])


## "Act now" cards: the unit is next (next_at = now; the tie rule still applies).
func act_now(unit_id: int) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.act_now (done in M10-T2) %d" % unit_id)


## "Delay" cards: pushes the unit back one full interval.
func delay(unit_id: int, rules: RulesConfig) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.delay (done in M10-T2) %d %s" % [unit_id, rules])


## INI changed (Haste, Slow, an effect ending): rescales the time still to wait.
func set_initiative(unit_id: int, new_ini: int) -> void:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.set_initiative (done in M10-T2) %d ini %d" % [unit_id, new_ini])


func get_next_at(unit_id: int) -> float:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.get_next_at (done in M10-T2) %d" % unit_id)
	return 0.0


## The next `count` turns as unit ids (a fast unit can appear more than once). Changes nothing.
func preview_turns(count: int, rules: RulesConfig) -> Array[int]:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.preview_turns (done in M10-T2) %d %s" % [count, rules])
	return []


## A deep copy, so a card preview can change the copy and call preview_turns on it.
func copy() -> Timeline:
	# STUB M9-T1 -> M10-T2
	push_error("STUB M9-T1: Timeline.copy (done in M10-T2)")
	return null
