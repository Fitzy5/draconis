class_name HeroGearState
extends RefCounted
## The equipment for heroes the player has found, and who wears it. Owned by CommanderState (`commander.hero_gear`), so
## whoever is handed the commander also has it. Saved as commander.hero_gear. An item exists once per game.
## Change what is worn through CommanderState.equip_hero_gear / unequip_hero_gear, which also keep the hero's HP legal.
## Only outside battle: a battle takes its numbers when it is set up.

var owned: Array[HeroGearData] = [] ## Every item found, in the order they were found.
var wearers: Dictionary[StringName, StringName] = {} ## Item id -> the unit type id of the hero who wears it. Missing = in the bag.


func has_item(item_id: StringName) -> bool:
	return find_item(item_id) != null


## The owned item with this id, or null.
func find_item(item_id: StringName) -> HeroGearData:
	for item in owned:
		if item.id == item_id:
			return item
	return null


## Puts a found item in the bag. False (nothing changes) for null or an item already owned.
func add_item(item: HeroGearData) -> bool:
	if item == null or has_item(item.id):
		return false
	owned.append(item)
	return true


## What a hero wears, in the order found.
func get_worn(hero_id: StringName) -> Array[HeroGearData]:
	return owned.filter(func(item: HeroGearData) -> bool: return wearers.get(item.id, &"") == hero_id)


## Owned items nobody wears, in the order they were found.
func get_bag() -> Array[HeroGearData]:
	return owned.filter(func(item: HeroGearData) -> bool: return not wearers.has(item.id))


## A hero puts on an item from the bag in one of its `slots`. False (nothing changes) for an item that is not in the bag or
## not for its class, and without a free slot.
func equip(item_id: StringName, hero: UnitTypeData, slots: int) -> bool:
	var item := find_item(item_id)
	if item == null or wearers.has(item_id) or not item.fits(hero) or get_worn(hero.id).size() >= slots:
		return false
	wearers[item_id] = hero.id
	return true


## Takes an item off whoever wears it, into the bag. False when nobody does.
func unequip(item_id: StringName) -> bool:
	return wearers.erase(item_id)


## A hero's stat block with its equipment: `type` raised by its rank already, `original` its definition. The same block when
## it wears nothing that changes it, otherwise a copy.
func raise(type: UnitTypeData, original: UnitTypeData) -> UnitTypeData:
	var worn := get_worn(original.id)
	if worn.is_empty():
		return type
	var raised := type.duplicate() as UnitTypeData
	for item in worn:
		for stat in item.bonuses:
			if stat == Ids.STAT_RESIST:
				raised.add_physical_resistance(item.bonuses[stat])
			else: # the other stat ids are also the names of the UnitTypeData fields
				raised.set(stat, int(raised.get(stat)) + item.bonuses[stat])
		if item.element != &"":
			raised.element = item.element
		if item.class_power_discount > 0:
			raised.abilities = _cheaper_powers(raised, original, item.class_power_discount)
	return raised


## Gives the hero's battle unit the perks of what it wears.
func apply_perks(unit: StackState) -> void:
	for item in get_worn(unit.type.id):
		for perk in item.perks:
			unit.perks[perk] = unit.get_perk(perk) + item.perks[perk]


## The abilities with those that came with the class cheaper; the hero's own keep their price.
func _cheaper_powers(raised: UnitTypeData, original: UnitTypeData, discount: int) -> Array[AbilityData]:
	var abilities: Array[AbilityData] = []
	for ability in raised.abilities:
		if original.get_ability(ability.id) == null:
			ability = ability.duplicate() as AbilityData
			ability.mana_cost = maxi(ability.mana_cost - discount, 1)
		abilities.append(ability)
	return abilities
