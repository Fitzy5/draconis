class_name Recruiting
extends RefCounted
## Creatures for sale at the player's base (ROADMAP 4b.4.12). Owned by GameState from M12-T3 and saved.
## Each creature type has an availability; every `growth_interval_days` days (7 [PLACEHOLDER]) it grows by
## the type's weekly_growth. Buying spends gold and availability and adds to the Army (same-type
## stacks merge; the 7-stack cap applies). New: v1 had no recruiting.

var available: Dictionary[StringName, int] = {} ## Creature type id -> creatures for sale.
var last_growth_day: int = 1 ## Day the last growth happened (day 1 = the starting stock).


## Starting stock: one week of growth for every creature type in `units`.
func setup(units: DataCatalog) -> void:
	# STUB M9-T1 -> M12-T3
	push_error("STUB M9-T1: Recruiting.setup (done in M12-T3) %s" % units)


## Gold for `amount` creatures of a type.
static func price(definition: UnitTypeData, amount: int) -> int:
	# STUB M9-T1 -> M12-T3
	push_error("STUB M9-T1: Recruiting.price (done in M12-T3) %s x%d" % [definition, amount])
	return 0


## Buys creatures. Fails (nothing changes) on unknown type, too few available, too little gold, or a
## new stack past the army cap.
func buy(type_id: StringName, amount: int, army: Army, overworld: OverworldState, units: DataCatalog,
		rules: RulesConfig) -> ActionResult:
	# STUB M9-T1 -> M12-T3
	push_error("STUB M9-T1: Recruiting.buy (done in M12-T3) %s x%d %s %s %s %s" % [type_id, amount, army, overworld, units, rules])
	return null


## Called when the day changes (End Day). Grows availability on day 8, 15, ...; true if it grew.
func on_new_day(day: int, units: DataCatalog, rules: RulesConfig) -> bool:
	# STUB M9-T1 -> M12-T3
	push_error("STUB M9-T1: Recruiting.on_new_day (done in M12-T3) %d %s %s" % [day, units, rules])
	return false
