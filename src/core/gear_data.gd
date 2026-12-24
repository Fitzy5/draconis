class_name GearData
extends Resource
## Definition of one gear item for the commander (ROADMAP 4c.5.4). One file per item in `data/gear/<id>.tres`.
## Read-only at runtime; which items the player has and wears is GearState (owned by CommanderState).
## Weapon, armor and relic change the commander; a banner changes one stat of every stack in the army.

@export var id: StringName ## Unique across data/gear, e.g. &"iron_sword". Saves, maps and dungeons refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var slot: StringName ## One of Ids.GEAR_SLOTS.
@export var tier: int = 1 ## 1 to 3. Dungeon bosses give tier 3.
## Stat -> flat bonus, above 0. Stats: Ids.GEAR_COMMANDER_STATS, or exactly one of Ids.GEAR_ARMY_STATS for a banner.
@export var bonuses: Dictionary[StringName, int] = {}


## True when the bonus goes to the army's stacks and not to the commander.
func is_for_army() -> bool:
	return slot == Ids.GEAR_BANNER


## The bonus to one stat, 0 when the item does not change it.
func get_bonus(stat: StringName) -> int:
	return int(bonuses.get(stat, 0))


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if not Ids.GEAR_SLOTS.has(slot):
		problems.append("slot '%s' is not one of %s" % [slot, Ids.GEAR_SLOTS])
	if tier < 1 or tier > 3:
		problems.append("tier must be 1 to 3 (got %d)" % tier)
	if bonuses.is_empty():
		problems.append("bonuses is empty")
	if is_for_army() and bonuses.size() > 1:
		problems.append("a banner changes exactly one stat (got %d)" % bonuses.size())
	var legal := Ids.GEAR_ARMY_STATS if is_for_army() else Ids.GEAR_COMMANDER_STATS
	for stat: StringName in bonuses:
		if not legal.has(stat):
			problems.append("bonuses: '%s' is not one of %s" % [stat, legal])
		if bonuses[stat] < 1:
			problems.append("bonuses: %s must be above 0 (got %d)" % [stat, bonuses[stat]])
	return problems
