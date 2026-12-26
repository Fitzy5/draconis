class_name GearData
extends Resource
## Definition of one piece of equipment. One file per item in `data/gear/<id>.tres`. Read-only at runtime; what the player
## has is in Army.gear_bag, what is worn in GearState (the commander and the heroes) and StackState.gear (creature stacks).
## Any unit can wear any item in any slot, but not the same one twice. Only special pieces are kept for some kinds of unit
## (worn_by), and each of those exists once per game.
## HP, ATK, INI and MAG go up by a percentage of the wearer's own stats, so an item is worth as much to a Goblin as to a
## Dragon. Resistance and Speed go up by points (Ids.GEAR_POINT_STATS): a share of nothing is nothing.

const MAX_TIER := 3

@export var id: StringName ## Unique across data/gear, e.g. &"chain_mail". Saves refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var icon: StringName ## Name of its picture in art/ui/icons, e.g. &"relic".
@export var tier: int = 1 ## 1 to MAX_TIER. Dungeon bosses give tier 3.
@export var worn_by: Array[StringName] = [] ## The kinds of unit that can wear it (Ids.GEAR_WEARERS). Empty = every unit.
@export var is_for_army := false ## True for a banner: the bonus goes to every stack and hero of the army, not to the commander, who wears it.
@export var bonuses: Dictionary[StringName, int] = {} ## Ids.GEAR_STATS -> percent, or points for Ids.GEAR_POINT_STATS. Above 0.
@export var element: StringName = &"" ## The element the wearer's attack carries, instead of its own. Of two such items the one put on last counts.
@export var perks: Dictionary[StringName, int] = {} ## SkillData.PERKS -> its number, for the wearer alone.
@export var class_power_discount: int = 0 ## The powers from a hero's class cost this much less mana, at least 1.


## The percent or points for one stat, 0 when the item does not change it.
func get_bonus(stat: StringName) -> int:
	return int(bonuses.get(stat, 0))


func fits(type: UnitTypeData) -> bool:
	return type != null and Ids.GEAR_WEARERS.has(type.kind) and (worn_by.is_empty() or worn_by.has(type.kind))


## A special piece exists once per game; of the others the player can have many.
func is_unique() -> bool:
	return not worn_by.is_empty()


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if icon == &"":
		problems.append("icon is empty")
	if tier < 1 or tier > MAX_TIER:
		problems.append("tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
	for kind in worn_by:
		if not Ids.GEAR_WEARERS.has(kind):
			problems.append("worn_by: '%s' is not one of %s" % [kind, Ids.GEAR_WEARERS])
	if bonuses.is_empty() and element == &"" and perks.is_empty() and class_power_discount == 0:
		problems.append("it does nothing")
	for stat in bonuses:
		if not (Ids.GEAR_ARMY_STATS if is_for_army else Ids.GEAR_STATS).has(stat):
			problems.append("bonuses: '%s' is not one of %s" % [stat, Ids.GEAR_ARMY_STATS if is_for_army else Ids.GEAR_STATS])
		if bonuses[stat] < 1:
			problems.append("bonuses: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	if is_for_army and (bonuses.size() != 1 or worn_by != [Ids.UNIT_KIND_COMMANDER]):
		problems.append("a banner changes exactly one stat and is worn by the commander")
	if element != &"" and not Ids.ELEMENTS.has(element):
		problems.append("element '%s' is not one of %s" % [element, Ids.ELEMENTS])
	if element != &"" and fits_creatures():
		problems.append("creature stacks have their element from traits: worn_by must leave them out")
	for perk in perks:
		if not SkillData.PERKS.has(perk) or perks[perk] < 1:
			problems.append("perks: '%s' (%d) is not a known perk above 0" % [perk, perks[perk]])
	if class_power_discount < 0:
		problems.append("class_power_discount must not be negative (got %d)" % class_power_discount)
	return problems


func fits_creatures() -> bool:
	return worn_by.is_empty() or worn_by.has(Ids.UNIT_KIND_CREATURE)
