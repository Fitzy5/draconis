class_name Initiative
extends RefCounted
## Turn order for one round. At round start every living unit rolls (initiative die + SPD);
## highest acts first. Ties: higher SPD, then heroes before enemies, then lower unit id.
## Owned by CombatState. Holds unit ids only, never UnitState references.
## A unit that is down when its turn comes (at round start, or because it went down earlier in
## the round) is skipped and loses that turn. Units are only added at round start, so a unit that
## was down at round start never acts that round.

var order: Array[int] = [] ## Unit ids for this round, first to act first.
var rolls: Dictionary[int, int] = {} ## Unit id -> initiative total this round (for the turn order bar).
var _next_index: int = 0


## Rolls for every living unit and builds `order`. Replaces the previous round's order, including
## any turns still left in it. Units roll in ascending unit id order, so the same seed gives the
## same rolls whatever order `units` is in. SPD includes modifiers (buffs and debuffs).
## The die size comes from rules.initiative_die.
func start_round(units: Array[UnitState], rng: Rng, rules: RulesConfig) -> void:
	order.clear()
	rolls.clear()
	_next_index = 0
	if rng == null or rules == null:
		push_error("Initiative.start_round: needs an Rng and a RulesConfig")
		return
	if rules.initiative_die < 1:
		push_error("Initiative.start_round: initiative_die must be at least 1 (got %d)" % rules.initiative_die)
		return
	var living: Array[UnitState] = []
	var seen: Dictionary[int, bool] = {}
	for unit: UnitState in units:
		if unit == null or unit.is_down:
			continue
		if seen.has(unit.unit_id):
			push_error("Initiative.start_round: unit id %d appears twice" % unit.unit_id)
			return
		seen[unit.unit_id] = true
		living.append(unit)
	living.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
	var entries: Array[Dictionary] = []
	for unit: UnitState in living:
		var spd := unit.get_stat(Ids.STAT_SPD)
		var total := rng.roll(1, rules.initiative_die) + spd
		rolls[unit.unit_id] = total
		entries.append({"unit_id": unit.unit_id, "total": total, "spd": spd, "side": unit.side})
	order = sort_order(entries)


## Pure sort used by start_round, so tests can pass fixed rolls.
## Each entry: {"unit_id": int, "total": int, "spd": int, "side": StringName}. Returns unit ids in order.
## Order: higher total, then higher SPD, then heroes before enemies, then lower unit id.
## Unit ids must be unique; a bad entry list reports an error and returns an empty order.
static func sort_order(entries: Array[Dictionary]) -> Array[int]:
	var seen: Dictionary[int, bool] = {}
	for entry: Dictionary in entries:
		for key: String in ["unit_id", "total", "spd", "side"]:
			if not entry.has(key):
				push_error("Initiative.sort_order: entry %s has no '%s'" % [entry, key])
				return []
		var id := int(entry["unit_id"])
		if seen.has(id):
			push_error("Initiative.sort_order: unit id %d appears twice" % id)
			return []
		seen[id] = true
	var sorted := entries.duplicate()
	sorted.sort_custom(_acts_before)
	var result: Array[int] = []
	for entry: Dictionary in sorted:
		result.append(int(entry["unit_id"]))
	return result


## True when entry a acts before entry b. A strict total order because unit ids are unique,
## so the result never depends on the input order.
static func _acts_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["total"]) != int(b["total"]):
		return int(a["total"]) > int(b["total"])
	if int(a["spd"]) != int(b["spd"]):
		return int(a["spd"]) > int(b["spd"])
	var a_hero: bool = a["side"] == Ids.SIDE_HERO
	var b_hero: bool = b["side"] == Ids.SIDE_HERO
	if a_hero != b_hero:
		return a_hero
	return int(a["unit_id"]) < int(b["unit_id"])


## Id of the next unit to act, skipping units that are down (a unit that went down mid-round
## loses its remaining turn) or no longer in the battle. Returns -1 when the round is over.
## Advances the round: each id is returned at most once per round.
func next_unit(units_by_id: Dictionary[int, UnitState]) -> int:
	while _next_index < order.size():
		var id := order[_next_index]
		_next_index += 1
		if _can_act(id, units_by_id):
			return id
	return -1


## Ids still to act this round (not yet returned by next_unit, down units removed). For the UI.
func remaining(units_by_id: Dictionary[int, UnitState]) -> Array[int]:
	var ids: Array[int] = []
	for i in range(_next_index, order.size()):
		if _can_act(order[i], units_by_id):
			ids.append(order[i])
	return ids


## True when every turn of this round has been handed out (or skipped).
func is_round_over(units_by_id: Dictionary[int, UnitState]) -> bool:
	return remaining(units_by_id).is_empty()


static func _can_act(id: int, units_by_id: Dictionary[int, UnitState]) -> bool:
	var unit: UnitState = units_by_id.get(id)
	return unit != null and not unit.is_down
