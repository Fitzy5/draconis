class_name Damage
extends RefCounted
## The damage formula (ROADMAP section 2). Stateless: every input is a parameter, so a test can
## fix the Rng seed and check exact numbers. Every number comes from RulesConfig (data/rules/).
##   physical:  raw = attacker ATK * power / 100 - target DEF / defense_stat_divisor
##   elemental: raw = attacker MAG * power / 100 - target RES / defense_stat_divisor
##   damage = max(min_damage, round(raw * resistance * variance * crit * ranged_adjacent))
##     resistance      = target's multiplier for the damage type (0.5 resist, 1.0 normal, 1.5 weak)
##     variance        = random from variance_min to variance_max
##     crit            = crit_multiplier on a crit_chance roll, else 1.0
##     ranged_adjacent = ranged_adjacent_multiplier when a ranged attacker hits an adjacent target, else 1.0
## Hit chance: hit_chance_ranged when the attacker is a ranged unit (base RNG above 1), else
## hit_chance_melee. Miss = 0 damage.
## Stats are read with UnitState.get_stat, so buffs, debuffs and Defend count.
## All math is in floats; round() is Godot's roundi (halves round away from zero).
##
## Roll order (fixed, so seeds are reproducible): hit, then variance, then crit.
## A miss stops after the hit roll, so it uses exactly one roll; a hit uses exactly three.


## Outcome of one attack.
class Result:
	extends RefCounted
	var hit: bool = false
	var crit: bool = false
	var amount: int = 0 ## HP the target should lose (0 on a miss).


## Rolls one attack. `power` is the attack or card power (100 = 1x stat). `distance` is the grid
## distance between attacker and target. Does not change the units: CombatState applies amount.
## Bad input (a missing unit, Rng or rules, an unknown damage type, negative power) is reported with
## push_error and returns a miss without using any roll.
static func roll_attack(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		distance: int, rng: Rng, rules: RulesConfig) -> Result:
	var result := Result.new()
	if rng == null:
		push_error("Damage.roll_attack: rng is missing")
		return result
	var problem := _check_input(attacker, target, power, damage_type, rules)
	if not problem.is_empty():
		push_error("Damage.roll_attack: " + problem)
		return result

	result.hit = rng.chance(hit_chance(attacker, rules))
	if not result.hit:
		return result
	var variance := rng.range_float(rules.variance_min, rules.variance_max)
	result.crit = rng.chance(rules.crit_chance)
	var crit_mult := rules.crit_multiplier if result.crit else 1.0

	var scaled := _scaled_damage(attacker, target, power, damage_type, distance, rules)
	result.amount = maxi(rules.min_damage, roundi(scaled * variance * crit_mult))
	return result


## The formula before randomness (raw * resistance, and the ranged-adjacent multiplier), for UI previews.
## Not rounded, but never below min_damage, because any hit deals at least that.
## Returns 0.0 (and reports an error) on bad input, like roll_attack.
static func expected_damage(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		distance: int, rules: RulesConfig) -> float:
	var problem := _check_input(attacker, target, power, damage_type, rules)
	if not problem.is_empty():
		push_error("Damage.expected_damage: " + problem)
		return 0.0
	var scaled := _scaled_damage(attacker, target, power, damage_type, distance, rules)
	return maxf(float(rules.min_damage), scaled)


## Chance (0..1) that this attacker's attack hits: ranged units use hit_chance_ranged, others hit_chance_melee.
static func hit_chance(attacker: UnitState, rules: RulesConfig) -> float:
	return rules.hit_chance_ranged if attacker.data.is_ranged() else rules.hit_chance_melee


## raw = attack stat * power / 100 - defense stat / defense_stat_divisor. May be negative
## (min_damage is applied at the end of the formula, not here).
static func raw_damage(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		rules: RulesConfig) -> float:
	var attack_stat := Ids.STAT_ATK if damage_type == Ids.DAMAGE_PHYSICAL else Ids.STAT_MAG
	var defense_stat := Ids.STAT_DEF if damage_type == Ids.DAMAGE_PHYSICAL else Ids.STAT_RES
	return attacker.get_stat(attack_stat) * power / 100.0 \
		- target.get_stat(defense_stat) / rules.defense_stat_divisor


## Multiplier for distance: ranged_adjacent_multiplier when a ranged attacker hits a target at distance
## 1 or less (adjacent), else 1.0.
static func distance_multiplier(attacker: UnitState, distance: int, rules: RulesConfig) -> float:
	if attacker.data.is_ranged() and distance <= 1:
		return rules.ranged_adjacent_multiplier
	return 1.0


## raw * resistance * distance multiplier (everything except variance, crit and rounding).
static func _scaled_damage(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		distance: int, rules: RulesConfig) -> float:
	return raw_damage(attacker, target, power, damage_type, rules) \
		* target.data.get_resistance(damage_type) \
		* distance_multiplier(attacker, distance, rules)


## Empty when the input is usable, else a description of the problem.
static func _check_input(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		rules: RulesConfig) -> String:
	if attacker == null or attacker.data == null:
		return "attacker is missing"
	if target == null or target.data == null:
		return "target is missing"
	if rules == null:
		return "rules are missing"
	if not Ids.DAMAGE_TYPES.has(damage_type):
		return "unknown damage type '%s'" % damage_type
	if power < 0:
		return "power must not be negative (got %d)" % power
	return ""
