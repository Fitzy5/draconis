class_name Timeline
extends RefCounted
## The initiative timeline (ROADMAP 4b.4.3).
## Every unit has a `next_at` time; the lowest acts next. Times are floats in timeline units:
##   interval      = timeline_scale / INI            (1000 / INI [PLACEHOLDER])
##   first turn at = now + random in [0, interval]   (one Rng roll per add_unit call)
##   after a turn  : next_at += interval
##   wait          : next_at += interval / 2
##   act now       : next_at = now
##   delay         : next_at += interval, once until the unit has taken a turn [PLACEHOLDER]
##   INI change    : remaining = (next_at - now) * old_INI / new_INI
## Ties: higher INI, then the player's side (Ids.SIDE_HERO), then lower unit id.
## There are no rounds: effect durations count the affected unit's own turns.
## INI below 1 (a big Slow) counts as 1, so every unit keeps a finite interval.
## Owned by BattleState. Holds unit ids only, never StackState references.
##
## Turn flow: next_unit() starts a turn (the unit becomes the active unit, `now` = its next_at), then exactly
## one of end_turn() or wait() ends it. remove_unit() on the active unit (it died on its own turn) also ends it.
## next_unit() while a turn is in progress is an error: BattleState must end the turn first.


## One unit on the timeline.
class Entry:
	extends RefCounted
	var unit_id: int = -1
	var side: StringName = Ids.SIDE_HERO
	var ini: int = 1 ## Current INI, modifiers included (at least 1).
	var next_at: float = 0.0
	var is_delayed: bool = false ## Pushed back by delay() and has not taken a turn since.


## Two next_at times closer than this are the same time (float rounding, not a real difference).
const TIE_EPSILON := 0.000001

var now: float = 0.0 ## Time of the turn in progress (next_at of the unit that last started a turn).
var _entries: Dictionary[int, Entry] = {}
var _active_id: int = -1 ## Unit whose turn is in progress, -1 between turns.


## The time between two turns of a unit with this INI.
static func interval_for(ini: int, rules: RulesConfig) -> float:
	if rules == null:
		push_error("Timeline.interval_for: needs RulesConfig")
		return 0.0
	return rules.timeline_scale / float(maxi(ini, 1))


## Puts a unit on the timeline with its random first turn (between now and now + one interval).
func add_unit(unit_id: int, side: StringName, ini: int, rng: Rng, rules: RulesConfig) -> void:
	if _entries.has(unit_id):
		push_error("Timeline.add_unit: unit %d is already on the timeline" % unit_id)
		return
	if not Ids.SIDES.has(side):
		push_error("Timeline.add_unit: unknown side '%s' for unit %d" % [side, unit_id])
		return
	if rng == null or rules == null:
		push_error("Timeline.add_unit: needs an Rng and RulesConfig (unit %d)" % unit_id)
		return
	if rules.timeline_scale <= 0.0:
		push_error("Timeline.add_unit: timeline_scale must be above 0 (got %s)" % rules.timeline_scale)
		return
	var entry := Entry.new()
	entry.unit_id = unit_id
	entry.side = side
	entry.ini = maxi(ini, 1)
	entry.next_at = now + rng.range_float(0.0, interval_for(entry.ini, rules))
	_entries[unit_id] = entry


## Brings a unit's next turn closer by `share` of the time left until it (0.5 = twice as soon).
func hurry(unit_id: int, share: float) -> void:
	var entry: Entry = _entries[unit_id]
	entry.next_at -= (entry.next_at - now) * clampf(share, 0.0, 1.0)


## Puts a new unit next to one already on the timeline, without a roll: same side, INI and next turn as `source_id`,
## so it acts right after it. If the source's turn is in progress, the new unit waits a full interval first.
func add_twin(unit_id: int, source_id: int, rules: RulesConfig) -> void:
	if _entries.has(unit_id):
		push_error("Timeline.add_twin: unit %d is already on the timeline" % unit_id)
		return
	var source := _get_entry(source_id, "add_twin")
	if source == null or not _check_rules(rules, "add_twin"):
		return
	var entry := Entry.new()
	entry.unit_id = unit_id
	entry.side = source.side
	entry.ini = source.ini
	entry.next_at = source.next_at
	entry.is_delayed = source.is_delayed
	if source_id == _active_id:
		entry.next_at += interval_for(entry.ini, rules)
		entry.is_delayed = false
	_entries[unit_id] = entry


## Takes a dead unit off. Its future turns disappear. If it was the active unit, its turn ends.
func remove_unit(unit_id: int) -> void:
	if not _entries.has(unit_id):
		push_error("Timeline.remove_unit: unit %d is not on the timeline" % unit_id)
		return
	_entries.erase(unit_id)
	if _active_id == unit_id:
		_active_id = -1


func has_unit(unit_id: int) -> bool:
	return _entries.has(unit_id)


## Unit ids on the timeline, ascending.
func get_unit_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_entries.keys())
	ids.sort()
	return ids


## The unit whose turn is in progress, -1 between turns.
func get_active_unit() -> int:
	return _active_id


## Id of the unit whose turn starts now (sets `now` to its next_at). -1 when empty.
func next_unit() -> int:
	if _active_id != -1:
		push_error("Timeline.next_unit: unit %d's turn is still in progress (call end_turn or wait first)"
			% _active_id)
		return -1
	var best: Entry = null
	for entry: Entry in _entries.values():
		if best == null or _goes_before(entry, best):
			best = entry
	if best == null:
		return -1
	now = best.next_at
	_active_id = best.unit_id
	return best.unit_id


## Called when a unit's turn ends normally: next_at += interval.
func end_turn(unit_id: int, rules: RulesConfig) -> void:
	_finish_turn(unit_id, rules, 1.0, "end_turn")


## Wait: the unit acts again half an interval later instead of a full one. Ends its turn.
func wait(unit_id: int, rules: RulesConfig) -> void:
	_finish_turn(unit_id, rules, 0.5, "wait")


## "Act now" cards: the unit is next (next_at = now; the tie rule still applies).
## Used on the active unit it changes nothing (its next_at already is now).
func act_now(unit_id: int) -> void:
	var entry := _get_entry(unit_id, "act_now")
	if entry == null:
		return
	entry.next_at = now


## "Delay" cards: pushes the unit back one full interval. Only once until it has taken a turn (waiting counts)
## [PLACEHOLDER]: at a slowed INI the interval is so long that repeated delays would freeze it for good. BattleCards
## does not offer such a target, so a second delay() is an error and changes nothing.
func delay(unit_id: int, rules: RulesConfig) -> void:
	var entry := _get_entry(unit_id, "delay")
	if entry == null or not _check_rules(rules, "delay"):
		return
	if entry.is_delayed:
		push_error("Timeline.delay: unit %d was already delayed and has not taken a turn since" % unit_id)
		return
	entry.next_at += interval_for(entry.ini, rules)
	entry.is_delayed = true


## True while a unit cannot be delayed again (see delay()).
func is_delayed(unit_id: int) -> bool:
	var entry := _get_entry(unit_id, "is_delayed")
	return entry != null and entry.is_delayed


## INI changed (Haste, Slow, an effect ending): rescales the time still to wait.
## The next full interval (after this unit's next turn) uses the new INI too.
func set_initiative(unit_id: int, new_ini: int) -> void:
	var entry := _get_entry(unit_id, "set_initiative")
	if entry == null:
		return
	var ini := maxi(new_ini, 1)
	var remaining := maxf(entry.next_at - now, 0.0)
	entry.next_at = now + remaining * float(entry.ini) / float(ini)
	entry.ini = ini


func get_next_at(unit_id: int) -> float:
	var entry := _get_entry(unit_id, "get_next_at")
	return entry.next_at if entry != null else 0.0


## Current INI of a unit (modifiers included, at least 1). 0 for a unit not on the timeline.
func get_ini(unit_id: int) -> int:
	var entry := _get_entry(unit_id, "get_ini")
	return entry.ini if entry != null else 0


## The next `count` turns as unit ids (a fast unit can appear more than once). Changes nothing.
## While a turn is in progress the active unit is first: it is the turn being played.
func preview_turns(count: int, rules: RulesConfig) -> Array[int]:
	var result: Array[int] = []
	if count <= 0 or not _check_rules(rules, "preview_turns"):
		return result
	var sim := copy()
	if sim._active_id != -1:
		result.append(sim._active_id)
		sim.end_turn(sim._active_id, rules)
	while result.size() < count:
		var unit_id := sim.next_unit()
		if unit_id == -1:
			break
		result.append(unit_id)
		sim.end_turn(unit_id, rules)
	return result


## A deep copy, so a card preview can change the copy and call preview_turns on it.
func copy() -> Timeline:
	var result := Timeline.new()
	result.now = now
	result._active_id = _active_id
	for unit_id: int in _entries:
		var source: Entry = _entries[unit_id]
		var entry := Entry.new()
		entry.unit_id = source.unit_id
		entry.side = source.side
		entry.ini = source.ini
		entry.next_at = source.next_at
		entry.is_delayed = source.is_delayed
		result._entries[unit_id] = entry
	return result


## True when a acts before b: lower next_at, then higher INI, then the player's side, then lower id.
## Times closer than TIE_EPSILON are a tie, so float rounding (3 x 1000/12 against 1000/4) cannot break the rule.
static func _goes_before(a: Entry, b: Entry) -> bool:
	if absf(a.next_at - b.next_at) > TIE_EPSILON:
		return a.next_at < b.next_at
	if a.ini != b.ini:
		return a.ini > b.ini
	if a.side != b.side:
		return a.side == Ids.SIDE_HERO
	return a.unit_id < b.unit_id


func _finish_turn(unit_id: int, rules: RulesConfig, fraction: float, caller: String) -> void:
	if _active_id != unit_id:
		push_error("Timeline.%s: unit %d is not the active unit (active: %d)" % [caller, unit_id, _active_id])
		return
	var entry := _get_entry(unit_id, caller)
	if entry == null or not _check_rules(rules, caller):
		return
	entry.next_at += interval_for(entry.ini, rules) * fraction
	entry.is_delayed = false
	_active_id = -1


func _get_entry(unit_id: int, caller: String) -> Entry:
	var entry: Entry = _entries.get(unit_id)
	if entry == null:
		push_error("Timeline.%s: unit %d is not on the timeline" % [caller, unit_id])
	return entry


func _check_rules(rules: RulesConfig, caller: String) -> bool:
	if rules == null:
		push_error("Timeline.%s: needs RulesConfig" % caller)
		return false
	return true
