class_name HeroGearData
extends Resource
## One piece of equipment for the heroes of the army. One file per item in `data/hero_gear/<id>.tres`. Read-only at runtime;
## which items the player has and who wears them is HeroGearState. The commander has gear of their own (GearData).
## Found by chance after battles and always with bosses and in chests (EncounterRewards). Each exists once per game.

const MAX_TIER := GearData.MAX_TIER

@export var id: StringName ## Unique across data/hero_gear, e.g. &"winter_edge". Saves refer to it.
@export var display_name: String = "" ## [PLACEHOLDER] names.
@export var slot: StringName ## One of Ids.HERO_GEAR_SLOTS.
@export var tier: int = 1 ## 1 to MAX_TIER, like the commander's gear.
@export var hero_classes: Array[HeroClassData] = [] ## The classes that can wear it. Empty = every hero.
@export var bonuses: Dictionary[StringName, int] = {} ## Ids.HERO_GEAR_STATS -> flat bonus, above 0.
@export var element: StringName = &"" ## The element the wearer's attack carries, instead of its own. Weapons only.
@export var perks: Dictionary[StringName, int] = {} ## SkillData.PERKS -> its number, for the wearer alone.
@export var class_power_discount: int = 0 ## The powers from the wearer's class cost this much less mana, at least 1.


func fits(type: UnitTypeData) -> bool:
	return type != null and type.kind == Ids.UNIT_KIND_CHAMPION and (hero_classes.is_empty()
		or type.hero_classes.any(func(hero_class: HeroClassData) -> bool: return hero_classes.has(hero_class)))


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if not Ids.HERO_GEAR_SLOTS.has(slot):
		problems.append("slot '%s' is not one of %s" % [slot, Ids.HERO_GEAR_SLOTS])
	if tier < 1 or tier > MAX_TIER:
		problems.append("tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
	if hero_classes.has(null):
		problems.append("hero_classes has an empty entry")
	if bonuses.is_empty() and element == &"" and perks.is_empty() and class_power_discount == 0:
		problems.append("it does nothing")
	for stat in bonuses:
		if not Ids.HERO_GEAR_STATS.has(stat):
			problems.append("bonuses: '%s' is not one of %s" % [stat, Ids.HERO_GEAR_STATS])
		if bonuses[stat] < 1:
			problems.append("bonuses: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	if element != &"" and (slot != Ids.GEAR_WEAPON or not Ids.ELEMENTS.has(element)):
		problems.append("element '%s' must be one of %s, on a weapon" % [element, Ids.ELEMENTS])
	for perk in perks:
		if not SkillData.PERKS.has(perk) or perks[perk] < 1:
			problems.append("perks: '%s' (%d) is not a known perk above 0" % [perk, perks[perk]])
	if class_power_discount < 0:
		problems.append("class_power_discount must not be negative (got %d)" % class_power_discount)
	return problems
