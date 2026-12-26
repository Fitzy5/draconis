class_name UpgradePathData
extends Resource
## One upgrade path of the army's units (ROADMAP 4g): weapons (offensive) or armor (defensive), LEVELS levels each. One
## file per path in `data/upgrades/<id>.tres`. Read-only at runtime; the levels the player paid for are UpgradeState.

const LEVELS := 5

@export var id: StringName ## Unique across data/upgrades. Saves refer to it, so a new name changes only display_name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var description: String = "" ## What it does, for the player.
@export var order: int = 0 ## Place on the base screen, lowest first.
## Gold for each level, for a unit of tier 1. RulesConfig.upgrade_tier_price_factors makes higher tiers dearer.
@export var level_prices: Array[int] = []
## What each level gives IN TOTAL (not on top of the level before): stat (Ids.UPGRADE_STATS) -> bonus above 0.
@export var level_bonuses: Array[Dictionary] = []


## The total bonus to one stat at a level, 0 at level 0.
func get_bonus(level: int, stat: StringName) -> int:
	return int(level_bonuses[level - 1].get(stat, 0)) if level > 0 else 0


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if level_prices.size() != LEVELS or level_bonuses.size() != LEVELS:
		problems.append("needs %d level_prices and level_bonuses (got %d and %d)" % [
			LEVELS, level_prices.size(), level_bonuses.size()])
	for price in level_prices:
		if price < 1:
			problems.append("level_prices must be above 0 (got %d)" % price)
	for level in level_bonuses.size():
		var bonuses := level_bonuses[level]
		if bonuses.is_empty():
			problems.append("level %d has no bonus" % (level + 1))
		for stat: Variant in bonuses:
			if not Ids.UPGRADE_STATS.has(stat):
				problems.append("level %d: '%s' is not one of %s" % [level + 1, stat, Ids.UPGRADE_STATS])
			elif typeof(bonuses[stat]) != TYPE_INT or bonuses[stat] < 1:
				problems.append("level %d: %s must be a whole number above 0 (got %s)" % [level + 1, stat, bonuses[stat]])
	return problems
