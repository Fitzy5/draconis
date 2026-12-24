class_name GearState
extends RefCounted
## The gear the player has found and which of it the commander wears (ROADMAP 4c.5.4). Owned by CommanderState
## (`commander.gear`), so whoever is handed the commander (battle setup, power rating, HUD) also has the gear.
## Saved as commander.gear. An item exists once per game: found again, it is not added twice.
## The bag shown on the gear screen is get_bag(): owned and not worn.
## Change what is worn through CommanderState.equip_gear / unequip_gear, which also keep the commander's HP legal.

var owned: Array[GearData] = [] ## Every item found, worn ones included, in the order they were found.
var equipped: Dictionary[StringName, GearData] = {} ## Slot (Ids.GEAR_SLOTS) -> the item worn there. An empty slot has no key.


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


## Owned items that are not worn, in the order they were found.
func get_bag() -> Array[GearData]:
	return owned.filter(func(item: GearData) -> bool: return get_equipped(item.slot) != item)


## Wears an owned item in its slot; the item worn there before goes back to the bag. False (nothing changes) for
## an item that is not owned or is already worn.
func equip(_item_id: StringName) -> bool:
	# STUB M15-T1 -> M17-T3
	push_error("STUB M15-T1: GearState.equip")
	return false


## Takes the item in a slot off, into the bag. False when the slot is empty.
func unequip(_slot: StringName) -> bool:
	# STUB M15-T1 -> M17-T3
	push_error("STUB M15-T1: GearState.unequip")
	return false


## Sum of what the worn weapon, armor and relic add to one of the commander's stats (Ids.GEAR_COMMANDER_STATS).
func get_commander_bonus(_stat: StringName) -> int:
	# STUB M15-T1 -> M17-T3
	push_error("STUB M15-T1: GearState.get_commander_bonus")
	return 0


## What the worn banner adds to one stat (Ids.GEAR_ARMY_STATS) of every stack in the army.
func get_army_bonus(_stat: StringName) -> int:
	# STUB M15-T1 -> M17-T3
	push_error("STUB M15-T1: GearState.get_army_bonus")
	return 0
