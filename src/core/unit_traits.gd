class_name UnitTraits
extends RefCounted
## The traits creature stacks pick at their level-ups: what is on offer and what the picked ones do. Stateless.
##   One pick for every level after the first, one of trait_offer_size traits. StackState.traits holds the picks in order,
##   so the first pick belongs to level 2; the picks of levels the stack lost sleep until it has those levels again.
##   Rarity: the weights go from trait_weights_first at level 2 to trait_weights_last at the level before the last one.
##   The last level offers the highest rarity only, with every attack shape the unit can learn among them.
##   A stack has one element and one attack shape at most, and no trait above its highest tier.
##   An element whose settlement is free (its mage tower) comes up trait_tower_factor times as often.


const MODIFIER_SOURCE := &"unit_traits" ## Of their damage bonus on a battle copy.


## The offer for the next level the stack has yet to pick for, rolled once and kept in StackState.trait_offer. `taught`:
## the elements of the free settlements. Changes nothing when no pick is open or the offer is there already.
static func roll_offer(stack: StackState, catalog: DataCatalog, taught: Array[StringName], rng: Rng, rules: RulesConfig) -> void:
	if not stack.has_open_trait(rules) or not stack.trait_offer.is_empty():
		return
	var pool := possible(stack, catalog)
	var level := stack.traits.size() + 2
	var weights := _rarity_weights(level, rules)
	if level >= rules.unit_max_level:
		for unit_trait in pool:
			if unit_trait.effect == UnitTraitData.EFFECT_SHAPE:
				stack.trait_offer.append(unit_trait)
	while stack.trait_offer.size() < rules.trait_offer_size:
		pool = pool.filter(func(unit_trait: UnitTraitData) -> bool: return not stack.trait_offer.has(unit_trait))
		var picked := _roll_one(pool, weights, taught, rng, rules)
		if picked == null:
			break
		stack.trait_offer.append(picked)


## The traits this stack could pick next, by id.
static func possible(stack: StackState, catalog: DataCatalog) -> Array[UnitTraitData]:
	var element := stack.type.element
	var has_shape := false
	for owned in stack.traits:
		if owned.effect == UnitTraitData.EFFECT_ELEMENT:
			element = owned.damage_types[0]
		has_shape = has_shape or owned.effect == UnitTraitData.EFFECT_SHAPE
	var result: Array[UnitTraitData] = []
	for unit_trait: UnitTraitData in catalog.get_all():
		if stack.traits.count(unit_trait) >= unit_trait.get_max_tier() \
				or not (unit_trait.only_for.is_empty() or unit_trait.only_for.has(stack.type.damage_type)):
			continue
		match unit_trait.effect:
			UnitTraitData.EFFECT_SHAPE:
				if has_shape:
					continue
			UnitTraitData.EFFECT_ELEMENT:
				if element != &"" and element != unit_trait.damage_types[0]:
					continue
			UnitTraitData.EFFECT_RESIST:
				if unit_trait.damage_types.all(func(type: StringName) -> bool:
						return stack.type.get_resistance(type) >= UnitTypeData.IMMUNE):
					continue
		result.append(unit_trait)
	return result


## What "pick for me" takes: the rarest on offer, among those a trait the stack has already, then the first.
static func best_of(stack: StackState) -> UnitTraitData:
	var best: UnitTraitData = null
	var most := -1
	for unit_trait in stack.trait_offer:
		var score := Ids.TRAIT_RARITIES.find(unit_trait.rarity) * 2 + int(stack.traits.has(unit_trait))
		if score > most:
			best = unit_trait
			most = score
	return best


## The working traits of a stack with their tiers, in the order first picked.
static func tiers(stack: StackState, rules: RulesConfig) -> Dictionary[UnitTraitData, int]:
	var result: Dictionary[UnitTraitData, int] = {}
	for unit_trait in stack.get_active_traits(rules):
		result[unit_trait] = result.get(unit_trait, 0) + 1
	return result


## All working traits with this effect together. `damage_type`: only those for it.
static func total(stack: StackState, effect: StringName, rules: RulesConfig, damage_type: StringName = &"") -> int:
	var sum := 0
	var by_tier := tiers(stack, rules)
	for unit_trait in by_tier:
		if unit_trait.effect == effect and (damage_type == &"" or unit_trait.damage_types.has(damage_type)):
			sum += unit_trait.get_amount(by_tier[unit_trait])
	return sum


## Puts the working traits on a battle copy whose stats are raised already (BaseStats.make_unit): its own copy of the
## stat block, a modifier and its perks. The element and the attack shape are read from the picks (StackState).
static func apply(unit: StackState, rules: RulesConfig) -> void:
	if unit.get_active_traits(rules).is_empty():
		return
	var type := unit.type.duplicate() as UnitTypeData
	unit.type = type
	type.hp = roundi(type.hp * (1.0 + total(unit, UnitTraitData.EFFECT_HP, rules) / 100.0))
	type.ini += total(unit, UnitTraitData.EFFECT_INI, rules)
	type.mov += total(unit, UnitTraitData.EFFECT_MOV, rules)
	type.resistances = type.resistances.duplicate()
	for damage_type in Ids.DAMAGE_TYPES:
		var points := total(unit, UnitTraitData.EFFECT_RESIST, rules, damage_type)
		if points > 0:
			type.resistances[damage_type] = type.get_resistance(damage_type) + points
	var damage := total(unit, UnitTraitData.EFFECT_DAMAGE, rules)
	if damage > 0:
		unit.set_modifier(MODIFIER_SOURCE, Ids.STAT_DAMAGE_PCT, 0, 1.0 + damage / 100.0)
	var strike_back := total(unit, UnitTraitData.EFFECT_STRIKE_BACK, rules)
	if strike_back > 0:
		unit.perks[SkillData.PERK_STRIKE_BACK] = unit.get_perk(SkillData.PERK_STRIKE_BACK) + strike_back
	var regrowth := total(unit, UnitTraitData.EFFECT_REGROWTH, rules)
	if regrowth > 0:
		unit.perks[SkillData.PERK_REGROWTH] = regrowth


static func _rarity_weights(level: int, rules: RulesConfig) -> Dictionary[StringName, float]:
	var weights: Dictionary[StringName, float] = {}
	if level >= rules.unit_max_level:
		weights[Ids.TRAIT_RARITIES[-1]] = 1.0
		return weights
	var way := inverse_lerp(2.0, maxf(3.0, rules.unit_max_level - 1.0), level)
	for rarity in Ids.TRAIT_RARITIES:
		weights[rarity] = lerpf(rules.trait_weights_first[rarity], rules.trait_weights_last[rarity], way)
	return weights


## One trait of the pool: first its rarity, then which of that rarity. Null when nothing can come up.
static func _roll_one(pool: Array[UnitTraitData], weights: Dictionary[StringName, float], taught: Array[StringName],
		rng: Rng, rules: RulesConfig) -> UnitTraitData:
	var open: Array[StringName] = []
	var chances: Array[float] = []
	for rarity in weights:
		if weights[rarity] > 0.0 and pool.any(func(unit_trait: UnitTraitData) -> bool: return unit_trait.rarity == rarity):
			open.append(rarity)
			chances.append(weights[rarity])
	if open.is_empty():
		return null
	var rolled := open[_roll_index(chances, rng)]
	var listed := pool.filter(func(unit_trait: UnitTraitData) -> bool: return unit_trait.rarity == rolled)
	chances.clear()
	for unit_trait: UnitTraitData in listed:
		var is_taught := unit_trait.effect == UnitTraitData.EFFECT_ELEMENT and taught.has(unit_trait.damage_types[0])
		chances.append(unit_trait.weight * (rules.trait_tower_factor if is_taught else 1.0))
	return listed[_roll_index(chances, rng)]


static func _roll_index(chances: Array[float], rng: Rng) -> int:
	var left := rng.range_float(0.0, chances.reduce(func(sum: float, chance: float) -> float: return sum + chance, 0.0))
	for i in chances.size():
		left -= chances[i]
		if left < 0.0:
			return i
	return chances.size() - 1
