class_name GearState
extends RefCounted
## The gear the player has found and what the commander wears of it (ROADMAP 4c.5.4). Owned by CommanderState
## (`commander.gear`), so whoever is handed the commander (battle setup, power rating, HUD) also has the gear.
## Saved as commander.gear. An item exists once per game: found again, it is not added twice.
## The bag shown on the inventory screen is get_bag(). Change what is worn through CommanderState.equip_gear /
## unequip_gear, which also keep the commander's HP legal. BaseStats works out the raised stats.
## Only outside battle: a battle takes its numbers from the gear when it is set up, except SP and KN, which it reads live.

var owned: Array[GearData] = [] ## Every item found, worn ones included, in the order they were found.
var equipped: Array[GearData] = [] ## What the commander wears, in the order put on. At most RulesConfig.equipment_slots.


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


func is_worn(item: GearData) -> bool:
	return equipped.has(item)


## Owned items that are not worn, in the order they were found.
func get_bag() -> Array[GearData]:
	return owned.filter(func(item: GearData) -> bool: return not is_worn(item))


## Wears an owned item in a free slot of `slots`, or in the place of the worn item `instead_of`, which goes back to the
## bag. False (nothing changes) for an item that is not owned or is already worn, and without a free slot.
func equip(item_id: StringName, slots: int, instead_of: StringName = &"") -> bool:
	var item := find_item(item_id)
	if item == null or is_worn(item):
		return false
	var place := equipped.find(find_item(instead_of)) if instead_of != &"" else -1
	if place != -1:
		equipped[place] = item
	elif equipped.size() < slots:
		equipped.append(item)
	else:
		return false
	return true


## Takes a worn item off, into the bag. False when it is not worn.
func unequip(item_id: StringName) -> bool:
	var item := find_item(item_id)
	if item == null or not is_worn(item):
		return false
	equipped.erase(item)
	return true


## Sum of what the worn items add to one of the commander's stats (Ids.GEAR_COMMANDER_STATS).
func get_commander_bonus(stat: StringName) -> int:
	return _sum(stat, false)


## What the worn banners add to one stat (Ids.GEAR_ARMY_STATS) of every stack in the army.
func get_army_bonus(stat: StringName) -> int:
	return _sum(stat, true)


func _sum(stat: StringName, for_army: bool) -> int:
	var total := 0
	for item in equipped:
		if item.is_for_army == for_army:
			total += item.get_bonus(stat)
	return total
