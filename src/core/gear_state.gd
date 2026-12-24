class_name GearState
extends RefCounted
## The gear the player has found, what the commander wears of it (ROADMAP 4c.5.4) and which army item each stack and
## champion wears (4d.7). Owned by CommanderState
## (`commander.gear`), so whoever is handed the commander (battle setup, power rating, HUD) also has the gear.
## Saved as commander.gear. An item exists once per game: found again, it is not added twice.
## The bag shown on the inventory screen is get_bag(): what the commander could wear. Army items are in get_army_items().
## Change what is worn through CommanderState.equip_gear / unequip_gear, which also keep the commander's HP legal.
## Only outside battle: a battle takes its numbers from the gear when it is set up, except SP and KN, which it reads live.

const MODIFIER_SOURCE := &"gear" ## Source of the banner's modifiers on a StackState.

var owned: Array[GearData] = [] ## Every item found, worn ones included, in the order they were found.
var equipped: Dictionary[StringName, GearData] = {} ## Slot (Ids.GEAR_SLOTS) -> the item worn there. An empty slot has no key.
var army: Dictionary[StringName, GearData] = {} ## Unit type id -> the army item it wears. A unit without one has no key.


func has_item(item_id: StringName) -> bool:
	return find_item(item_id) != null


## The owned item with this id, or null.
func find_item(item_id: StringName) -> GearData:
	for item in owned:
		if item.id == item_id:
			return item
	return null


## Puts a found item in the bag. False (nothing changes) for null or an item already owned.
func add_item(item: GearData) -> bool:
	if item == null or has_item(item.id):
		return false
	owned.append(item)
	return true


## The item worn in a slot, or null.
func get_equipped(slot: StringName) -> GearData:
	return equipped.get(slot)


## Owned items for the commander that are not worn, in the order they were found.
func get_bag() -> Array[GearData]:
	return owned.filter(func(item: GearData) -> bool: return not item.is_army_item() and get_equipped(item.slot) != item)


## Owned army items, worn ones included, in the order they were found.
func get_army_items() -> Array[GearData]:
	return owned.filter(func(item: GearData) -> bool: return item.is_army_item())


## Wears an owned item in its slot; the item worn there before goes back to the bag. False (nothing changes) for
## an item that is not owned, is already worn or is for the army.
func equip(item_id: StringName) -> bool:
	var item := find_item(item_id)
	if item == null or item.is_army_item() or get_equipped(item.slot) == item:
		return false
	equipped[item.slot] = item
	return true


## Takes the item in a slot off, into the bag. False when the slot is empty.
func unequip(slot: StringName) -> bool:
	return equipped.erase(slot)


## Sum of what the worn weapon, armor and relic add to one of the commander's stats (Ids.GEAR_COMMANDER_STATS).
func get_commander_bonus(stat: StringName) -> int:
	return _sum(stat, false)


## What the worn banner adds to one stat (Ids.GEAR_ARMY_STATS) of every stack in the army.
func get_army_bonus(stat: StringName) -> int:
	return _sum(stat, true)


## Puts the banner's bonus on a stack or champion of a battle, as a modifier. Not for the commander [PLACEHOLDER].
func apply_banner(stack: StackState) -> void:
	for stat in Ids.GEAR_ARMY_STATS:
		var bonus := get_army_bonus(stat)
		if bonus != 0:
			stack.set_modifier(MODIFIER_SOURCE, stat, bonus)


## The stat block of a stack or champion with the banner's bonus in it, for the power rating. The same block when the
## banner changes nothing; otherwise a copy, because the original is read-only.
func raise_army_type(type: UnitTypeData) -> UnitTypeData:
	return _raise(type, Ids.GEAR_ARMY_STATS, true)


## The commander's stat block with the ATK, DEF and INI of the worn items in it (a copy, as above). HP is not in it:
## see CommanderState.get_max_hp.
func raise_commander_type(type: UnitTypeData) -> UnitTypeData:
	return _raise(type, [Ids.STAT_ATK, Ids.STAT_DEF, Ids.STAT_INI], false)


func _sum(stat: StringName, for_army: bool) -> int:
	var total := 0
	for slot: StringName in equipped:
		if equipped[slot].is_for_army() == for_army:
			total += equipped[slot].get_bonus(stat)
	return total


## The stat ids used here are also the names of the UnitTypeData fields.
func _raise(type: UnitTypeData, stats: Array[StringName], for_army: bool) -> UnitTypeData:
	var raised := type
	for stat in stats:
		var bonus := _sum(stat, for_army)
		if bonus == 0:
			continue
		if raised == type:
			raised = type.duplicate() as UnitTypeData
		raised.set(stat, int(type.get(stat)) + bonus)
	return raised
