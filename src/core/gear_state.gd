class_name GearState
extends RefCounted
## What the commander and the heroes wear (`commander.gear`), so whoever is handed the commander also has it, and the one
## place that works out what equipment adds to a unit, creature stacks included (raise, total, add_perks).
## Change what is worn through GameState.equip_item / unequip_item, which also move the item from and to the bag and keep
## the HP legal. Only outside battle: a battle takes its numbers when it is set up, except SP, which it reads live.

var worn: Dictionary[StringName, Array] = {} ## Unit type id -> what it wears (Array[GearData]), in the order put on. Missing = nothing.


func get_worn(wearer: StringName) -> Array[GearData]:
	var items: Array[GearData] = []
	items.assign(worn.get(wearer, []))
	return items


func set_worn(wearer: StringName, items: Array[GearData]) -> void:
	if items.is_empty():
		worn.erase(wearer)
	else:
		worn[wearer] = items


func is_worn(item: GearData) -> bool:
	return worn.values().any(func(items: Array) -> bool: return items.has(item))


## What banners add to one stat (Ids.GEAR_ARMY_STATS) of a unit of the army whose own value is `own`.
func get_army_bonus(stat: StringName, own: int) -> int:
	return _add_up(_banners(), stat, own)


## The attack is not rounded to whole points like the other stats, so the banners give their percentage.
func get_army_atk_percent() -> int:
	return _percent(_banners(), Ids.STAT_ATK)


func _banners() -> Array[GearData]:
	var banners: Array[GearData] = []
	for items: Array in worn.values():
		banners.append_array(items.filter(func(item: GearData) -> bool: return item.is_for_army))
	return banners


## What the items add to one stat of their wearer, whose own value is `own`. Banners add nothing to the one who carries them.
static func total(items: Array[GearData], stat: StringName, own: int) -> int:
	return _add_up(_own_items(items), stat, own)


## The same for the attack of one creature, which is not rounded to whole points.
static func atk_bonus(items: Array[GearData], own: float) -> float:
	return own * _percent(_own_items(items), Ids.STAT_ATK) / 100.0


static func _own_items(items: Array[GearData]) -> Array[GearData]:
	return items.filter(func(item: GearData) -> bool: return not item.is_for_army)


## The percentages are added up first, then rounded; they are worth at least 1.
static func _add_up(items: Array[GearData], stat: StringName, own: int) -> int:
	var sum := _percent(items, stat)
	if sum == 0 or Ids.GEAR_POINT_STATS.has(stat):
		return sum
	return maxi(1, roundi(own * sum / 100.0)) if own > 0 else 0


static func _percent(items: Array[GearData], stat: StringName) -> int:
	var sum := 0
	for item in items:
		sum += item.get_bonus(stat)
	return sum


## `current` with what the items add. The percentages are of `own`, the wearer without anything else that raises it.
## `original` is the wearer's definition. The same block when there are no items, otherwise a copy.
static func raise(current: UnitTypeData, own: UnitTypeData, original: UnitTypeData, items: Array[GearData]) -> UnitTypeData:
	if items.is_empty():
		return current
	var raised := current.duplicate() as UnitTypeData
	for stat in Ids.GEAR_STATS:
		if stat == Ids.STAT_RESIST:
			raised.add_physical_resistance(total(items, stat, 0))
		elif stat == Ids.STAT_ATK:
			raised.atk = snappedf(raised.atk + atk_bonus(items, own.atk), 0.1)
		else: # the other stat ids are also the names of the UnitTypeData fields
			raised.set(stat, int(raised.get(stat)) + total(items, stat, int(own.get(stat))))
	for item in items:
		if item.element != &"":
			raised.element = item.element
		if item.class_power_discount > 0:
			raised.abilities = _cheaper_powers(raised, original, item.class_power_discount)
	return raised


## Gives a battle unit the perks of what it wears.
static func add_perks(unit: StackState, items: Array[GearData]) -> void:
	for item in items:
		for perk in item.perks:
			unit.perks[perk] = unit.get_perk(perk) + item.perks[perk]


## The abilities with those that came with the class cheaper; the hero's own keep their price.
static func _cheaper_powers(raised: UnitTypeData, original: UnitTypeData, discount: int) -> Array[AbilityData]:
	var abilities: Array[AbilityData] = []
	for ability in raised.abilities:
		if original.get_ability(ability.id) == null:
			ability = ability.duplicate() as AbilityData
			ability.mana_cost = maxi(ability.mana_cost - discount, 1)
		abilities.append(ability)
	return abilities
