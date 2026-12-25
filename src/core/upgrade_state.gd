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

var levels: Dictionary[StringName, Dictionary] = {} ## Unit type id -> {UpgradePathData: level, 1 or more}.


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
