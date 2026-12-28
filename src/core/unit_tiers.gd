class_name UnitTiers
extends RefCounted
## The tier of a creature stack (StackState.barracks_tier), improved for gold in the barracks (GameState.improve_tier):
## better base stats for every creature in it. It is not its level, which comes from won battles, and not
## UnitTypeData.tier, which says how strong a kind of creature is. Stateless; the numbers are in RulesConfig (unit_tier_*).

const NUMERALS: Array[String] = ["", "I", "II", "III", "IV", "V", "VI"]


## The highest tier a barracks of this level improves a stack to: 1 without one, then one more for each level.
static func max_tier(barracks_level: int, rules: RulesConfig) -> int:
	return 1 + mini(barracks_level, rules.unit_tier_price_shares.size())


## Gold to improve one creature of a type from the tier before to `tier`.
static func step_price(type: UnitTypeData, tier: int, rules: RulesConfig) -> int:
	return maxi(1, roundi(Recruiting.price(type, 1, rules) * rules.unit_tier_price_shares[tier - 2]))


## Gold to improve one creature of a type from tier 1 to `tier`: what a recruit for a stack of that tier costs on top.
static func full_price(type: UnitTypeData, tier: int, rules: RulesConfig) -> int:
	var total := 0
	for step in range(2, tier + 1):
		total += step_price(type, step, rules)
	return total


## Gold to improve the whole stack by one tier.
static func next_price(stack: StackState, rules: RulesConfig) -> int:
	return step_price(stack.type, stack.barracks_tier + 1, rules) * stack.count


## The base stats of a type at a tier, with the tier in its name ("Swordsman II"): the type itself at tier 1, else a copy.
static func raise(type: UnitTypeData, tier: int, rules: RulesConfig) -> UnitTypeData:
	if tier <= 1:
		return type
	var raised := type.duplicate() as UnitTypeData
	var steps := tier - 1
	raised.display_name = "%s %s" % [type.display_name, NUMERALS[tier]]
	raised.hp = roundi(type.hp * (1.0 + steps * rules.unit_tier_stat_percent / 100.0))
	raised.raise_atk(steps * rules.unit_tier_stat_percent)
	raised.ini += steps * rules.unit_tier_ini
	return raised
