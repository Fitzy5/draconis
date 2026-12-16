class_name Initiative
extends RefCounted
## Turn order for one round. At round start every living unit rolls (initiative die + SPD);
## highest acts first. Ties: higher SPD, then heroes before enemies, then lower unit id.
## Owned by CombatState. Holds unit ids only, never UnitState references.
## Implemented in M1-T5.

var order: Array[int] = [] ## Unit ids for this round, first to act first.
var rolls: Dictionary[int, int] = {} ## Unit id -> initiative total this round (for the turn order bar).
var _next_index: int = 0


## Rolls for every living unit and builds `order`. Replaces the previous round's order.
func start_round(units: Array[UnitState], rng: Rng, rules: RulesConfig) -> void:
	# STUB M1-T1 -> M1-T5
	push_error("STUB M1-T1: Initiative.start_round (done in M1-T5) got %d units %s %s" % [units.size(), rng, rules])


## Pure sort used by start_round, so tests can pass fixed rolls.
## Each entry: {"unit_id": int, "total": int, "spd": int, "side": StringName}. Returns unit ids in order.
static func sort_order(entries: Array[Dictionary]) -> Array[int]:
	# STUB M1-T1 -> M1-T5
	push_error("STUB M1-T1: Initiative.sort_order (done in M1-T5) got %d entries" % entries.size())
	return []


## Id of the next unit to act, skipping units that are down (a unit that went down mid-round
## loses its remaining turn). Returns -1 when the round is over. Advances the round.
func next_unit(units_by_id: Dictionary[int, UnitState]) -> int:
	# STUB M1-T1 -> M1-T5
	push_error("STUB M1-T1: Initiative.next_unit (done in M1-T5) got %d units" % units_by_id.size())
	return -1


## Ids still to act this round (not yet returned by next_unit, down units removed). For the UI.
func remaining(units_by_id: Dictionary[int, UnitState]) -> Array[int]:
	# STUB M1-T1 -> M1-T5
	push_error("STUB M1-T1: Initiative.remaining (done in M1-T5) got %d units" % units_by_id.size())
	return []
