class_name ArmyGearData
extends Resource
## One piece of equipment for a creature stack, sold at the equipment shop. One file per item in `data/army_gear/<id>.tres`.
## Read-only at runtime; what the player has is in Army.gear_bag and StackState.gear. Any stack can wear any item, and the
## player can buy as many of one as they like. It never carries an element: those are traits (UnitTraitData).

const MAX_TIER := GearData.MAX_TIER

@export var id: StringName ## Unique across data/army_gear. Saves refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var slot: StringName ## Its kind, one of Ids.ARMY_GEAR_KINDS. A stack wears one of each kind at most.
@export var tier: int = 1 ## 1 to MAX_TIER: its place in the shop.
@export var price: int = 0 ## Gold.
@export var bonuses: Dictionary[StringName, int] = {} ## Ids.UPGRADE_STATS -> bonus for every creature of the stack, above 0.


func get_bonus(stat: StringName) -> int:
	return int(bonuses.get(stat, 0))


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if not Ids.ARMY_GEAR_KINDS.has(slot):
		problems.append("slot '%s' is not one of %s" % [slot, Ids.ARMY_GEAR_KINDS])
	if tier < 1 or tier > MAX_TIER:
		problems.append("tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
	if price < 1:
		problems.append("price must be above 0 (got %d)" % price)
	if bonuses.is_empty():
		problems.append("bonuses is empty")
	for stat in bonuses:
		if not Ids.UPGRADE_STATS.has(stat):
			problems.append("bonuses: '%s' is not one of %s" % [stat, Ids.UPGRADE_STATS])
		if bonuses[stat] < 1:
			problems.append("bonuses: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	return problems
