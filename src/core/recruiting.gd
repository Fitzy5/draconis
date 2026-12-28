class_name Recruiting
extends RefCounted
## Creatures for sale at the player's base, the `town` map object (ROADMAP 4b.4.12).
## Owned by GameState (`recruiting`) and saved.
## Each creature type for sale has an availability. It starts at one week of growth and every
## `growth_interval_days` days (7 [PLACEHOLDER]: day 8, 15, 22, ...) it grows by the type's weekly_growth.
## Unsold creatures stay, so availability adds up. A creature with weekly_growth 0 (the converted enemies)
## is never sold. Buying spends gold and availability and adds to the Army (same-type stacks merge;
## the 7-stack cap applies). No dice: the same days and purchases always give the same stock.

# Event types in ActionResult.events.
## Creatures were bought. {"type", "unit_type": StringName, "amount": int, "cost": int (gold),
## "gold_left": int, "available_left": int, "stack_count": int (creatures in the army stack now)}
const EVENT_CREATURES_RECRUITED := &"creatures_recruited"

var available: Dictionary[StringName, int] = {} ## Creature type id -> creatures for sale.
var last_growth_day: int = 1 ## Day the last growth happened (day 1 = the starting stock).


## Starting stock: one week of growth for every creature type for sale in `units`.
func setup(units: DataCatalog) -> void:
	available.clear()
	last_growth_day = 1
	_grow(units, 1)


## True for a creature type the base sells: a creature with weekly growth.
static func is_for_sale(definition: UnitTypeData) -> bool:
	return definition != null and definition.kind == Ids.UNIT_KIND_CREATURE and definition.weekly_growth > 0


## Gold for `amount` creatures of a type: recruit_price_share of what they are worth, and what it takes to bring them to
## the tier of the stack they join (UnitTiers).
static func price(definition: UnitTypeData, amount: int, rules: RulesConfig, tier := 1) -> int:
	if definition == null or amount < 0:
		push_error("Recruiting.price: needs a unit type and an amount of 0 or more (got %d)" % amount)
		return 0
	var each := maxi(1, roundi(definition.gold_cost * rules.recruit_price_share))
	if tier > 1:
		each += UnitTiers.full_price(definition, tier, rules)
	return each * amount


## The tier recruits of this type arrive at: that of the stack in the army they join, or 1.
static func arrival_tier(type_id: StringName, army: Army) -> int:
	var stack := army.find_of_type(type_id)
	return 1 if stack == null else stack.barracks_tier


## Buys creatures: spends their price in gold and their availability, and adds them to the army.
## Fails and changes nothing, checked in this order: a type the base does not sell (ERR_INVALID_TARGET),
## an amount below 1 (ERR_INVALID_ACTION), more than are available (ERR_NOT_AVAILABLE), too little gold
## (ERR_NOT_ENOUGH_GOLD), or a new stack past the army cap (ERR_ARMY_FULL).
func buy(type_id: StringName, amount: int, army: Army, overworld: OverworldState, units: DataCatalog,
		rules: RulesConfig) -> ActionResult:
	if army == null or overworld == null or units == null or rules == null:
		push_error("Recruiting.buy: needs an army, the overworld, the unit types and the rules")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var definition := units.get_by_id(type_id) as UnitTypeData
	if not is_for_sale(definition):
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	if amount < 1:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var in_stock: int = available.get(type_id, 0)
	if amount > in_stock:
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	var cost := price(definition, amount, rules, arrival_tier(type_id, army))
	if cost > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	# The type and amount are fine here, so the army can only refuse because of its stack cap.
	if not army.add_creatures(definition, amount, rules):
		return ActionResult.failure(ActionResult.ERR_ARMY_FULL)
	overworld.add_resource(Ids.RESOURCE_GOLD, -cost)
	available[type_id] = in_stock - amount
	return ActionResult.success([{"type": EVENT_CREATURES_RECRUITED, "unit_type": type_id, "amount": amount,
		"cost": cost, "gold_left": overworld.get_resource(Ids.RESOURCE_GOLD),
		"available_left": available[type_id], "stack_count": army.find_of_type(type_id).count}])


## Called when the day changes (End Day) with the new day number. Grows availability on day 8, 15, ...;
## true if it grew. Growth is counted from last_growth_day, so calling it twice for a day grows once, and
## a call that comes days late still adds every week that passed.
func on_new_day(day: int, units: DataCatalog, rules: RulesConfig) -> bool:
	if units == null or rules == null or rules.growth_interval_days < 1:
		push_error("Recruiting.on_new_day: needs the unit types and rules with growth_interval_days of at least 1")
		return false
	@warning_ignore("integer_division")
	var weeks := (day - last_growth_day) / rules.growth_interval_days
	if weeks < 1:
		return false
	_grow(units, weeks)
	last_growth_day += weeks * rules.growth_interval_days
	return true


## Adds `weeks` weeks of growth to every type for sale.
func _grow(units: DataCatalog, weeks: int) -> void:
	for resource in units.get_all():
		var definition := resource as UnitTypeData
		if is_for_sale(definition):
			available[definition.id] = available.get(definition.id, 0) + definition.weekly_growth * weeks
