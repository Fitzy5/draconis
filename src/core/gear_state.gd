class_name GearState
extends RefCounted
## The gear the player has found, what the commander wears of it (ROADMAP 4c.5.4) and which army item each stack and
## champion wears (4d.7). Owned by CommanderState
## (`commander.gear`), so whoever is handed the commander (battle setup, power rating, HUD) also has the gear.
## Saved as commander.gear. An item exists once per game: found again, it is not added twice.
## The bag shown on the inventory screen is get_bag(): what the commander could wear. Army items are in get_army_items().
## Change what is worn through CommanderState.equip_gear / unequip_gear and GameState.equip_army_item /
## unequip_army_item, which also keep the HP legal. BaseStats works out the raised stats.
## Only outside battle: a battle takes its numbers from the gear when it is set up, except SP and KN, which it reads live.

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


## The army item a unit type wears, or null.
func get_army_item(type_id: StringName) -> GearData:
	return army.get(type_id)


## The unit type wearing this army item, or &"" when it is in the bag.
func get_army_item_wearer(item_id: StringName) -> StringName:
	for type_id: StringName in army:
		if army[type_id].id == item_id:
			return type_id
	return &""


## Puts an owned army item on a unit type; what it wore goes back to the bag, and an item another unit wears moves over.
## False (nothing changes) for an item that is not owned, does not fit or is already worn by this unit.
func equip_army(item_id: StringName, type: UnitTypeData) -> bool:
	var item := find_item(item_id)
	if item == null or not item.fits_unit(type) or get_army_item(type.id) == item:
		return false
	army.erase(get_army_item_wearer(item_id))
	army[type.id] = item
	return true


## Takes a unit type's army item off, into the bag. False when it wears none.
func unequip_army(type_id: StringName) -> bool:
	return army.erase(type_id)


## Sum of what the worn weapon, armor and relic add to one of the commander's stats (Ids.GEAR_COMMANDER_STATS).
func get_commander_bonus(stat: StringName) -> int:
	return _sum(stat, false)


## What the worn banner adds to one stat (Ids.GEAR_ARMY_STATS) of every stack in the army.
func get_army_bonus(stat: StringName) -> int:
	return _sum(stat, true)


func _sum(stat: StringName, for_army: bool) -> int:
	var total := 0
	for slot: StringName in equipped:
		if equipped[slot].is_for_army() == for_army:
			total += equipped[slot].get_bonus(stat)
	return total
