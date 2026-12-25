class_name UpgradeState
extends RefCounted
## The upgrades paid for at the base (ROADMAP 4g). They belong to a unit type, so every stack of it has them wherever it
## is, also one recruited later, and losing a stack never loses them. Only the creatures the base sells have upgrades.
## Owned by CommanderState (`commander.upgrades`), so whoever is handed the commander also has them: BaseStats turns
## them into raised stats. Saved as commander.upgrades. Buy through GameState.buy_upgrade.

# Event types in ActionResult.events.
## A level was bought. {"type", "unit_type": StringName, "path": StringName, "level": int (now), "cost": int (gold),
## "gold_left": int}
const EVENT_UPGRADE_BOUGHT := &"upgrade_bought"
## A level of a magic weapon or armor was bought. {"type", "item": one of Ids.MAGIC_ITEMS, "unit_type": StringName, "element": StringName, "level": int (now),
## "cost": int (gold), "gold_left": int}
const EVENT_MAGIC_BOUGHT := &"magic_bought"

var levels: Dictionary[StringName, Dictionary] = {} ## Unit type id -> {UpgradePathData: level, 1 or more}.

## The magic weapon and armor of the unit types, bought at the mage towers of free settlements: one of Ids.MAGIC_ITEMS ->
## unit type id -> {"element": one of Ids.ELEMENTS, "level": int}.
var magic: Dictionary[StringName, Dictionary] = {Ids.MAGIC_WEAPON: {}, Ids.MAGIC_ARMOR: {}}


## Every stack of the type has it, but only one of unit_weapon_level or more can use it (StackState).
func set_magic(item: StringName, type_id: StringName, element: StringName, level: int) -> void:
	magic[item][type_id] = {"element": element, "level": level}


func get_magic_element(item: StringName, type_id: StringName) -> StringName:
	return magic[item].get(type_id, {}).get("element", &"")


func get_magic_level(item: StringName, type_id: StringName) -> int:
	return magic[item].get(type_id, {}).get("level", 0)


## The level the next purchase of this element gives: one more of the same, or the first of another, which replaces it.
func next_magic_level(item: StringName, type_id: StringName, element: StringName) -> int:
	return get_magic_level(item, type_id) + 1 if get_magic_element(item, type_id) == element else 1


## Gold for it, or 0 when that element is at the last level.
func next_magic_price(item: StringName, type: UnitTypeData, element: StringName, rules: RulesConfig) -> int:
	var level := next_magic_level(item, type.id, element)
	if level > rules.magic_item_prices.size():
		return 0
	return roundi(rules.magic_item_prices[level - 1] * rules.upgrade_tier_price_factors[type.tier])


## Buys the next level of a magic weapon or armor. Fails and changes nothing, checked in this order: a unit the base does not sell
## (ERR_INVALID_TARGET), no free settlement teaches the element or the last level is reached (ERR_NOT_AVAILABLE), too
## little gold (ERR_NOT_ENOUGH_GOLD).
func buy_magic(item: StringName, type: UnitTypeData, element: StringName, overworld: OverworldState, rules: RulesConfig) -> ActionResult:
	if not Recruiting.is_for_sale(type):
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	var cost := next_magic_price(item, type, element, rules)
	if cost == 0 or not overworld.is_element_taught(element, rules):
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	if cost > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -cost)
	set_magic(item, type.id, element, next_magic_level(item, type.id, element))
	return ActionResult.success([{"type": EVENT_MAGIC_BOUGHT, "item": item, "unit_type": type.id, "element": element,
		"level": get_magic_level(item, type.id), "cost": cost, "gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])


func get_level(type_id: StringName, path: UpgradePathData) -> int:
	return levels.get(type_id, {}).get(path, 0)


func set_level(type_id: StringName, path: UpgradePathData, level: int) -> void:
	if not levels.has(type_id):
		levels[type_id] = {}
	levels[type_id][path] = level


## What the upgrades of a unit type add to one stat (Ids.UPGRADE_STATS), all paths together.
func get_bonus(type_id: StringName, stat: StringName) -> int:
	var total := 0
	var paths: Dictionary = levels.get(type_id, {})
	for path: UpgradePathData in paths:
		total += path.get_bonus(paths[path], stat)
	return total


## Gold for the next level of a path, or 0 when it is at the last one.
func next_price(type: UnitTypeData, path: UpgradePathData, rules: RulesConfig) -> int:
	var level := get_level(type.id, path)
	if level >= UpgradePathData.LEVELS:
		return 0
	return roundi(path.level_prices[level] * rules.upgrade_tier_price_factors[type.tier])


## Buys the next level. Fails and changes nothing, checked in this order: no path or a unit the base does not sell
## (ERR_INVALID_TARGET), the last level is reached (ERR_NOT_AVAILABLE), too little gold (ERR_NOT_ENOUGH_GOLD).
func buy(type: UnitTypeData, path: UpgradePathData, overworld: OverworldState, rules: RulesConfig) -> ActionResult:
	if path == null or not Recruiting.is_for_sale(type):
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	var level := get_level(type.id, path)
	if level >= UpgradePathData.LEVELS:
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	var cost := next_price(type, path, rules)
	if cost > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -cost)
	set_level(type.id, path, level + 1)
	return ActionResult.success([{"type": EVENT_UPGRADE_BOUGHT, "unit_type": type.id, "path": path.id,
		"level": level + 1, "cost": cost, "gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])
