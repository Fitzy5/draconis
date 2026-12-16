class_name Damage
extends RefCounted
## The damage formula (ROADMAP section 2). Stateless: every input is a parameter, so a test can
## fix the Rng seed and check exact numbers.
##   physical:  raw = attacker ATK * power / 100 - target DEF / defense_stat_divisor
##   elemental: raw = attacker MAG * power / 100 - target RES / defense_stat_divisor
##   damage = max(min_damage, round(raw * resistance * variance * crit))
## Hit chance: hit_chance_melee or hit_chance_ranged (attacker's range). Miss = 0 damage.
## Ranged attack on an adjacent target: times ranged_adjacent_multiplier.
## Roll order (fixed, so seeds are reproducible): hit, then variance, then crit.
## Implemented in M1-T4.


## Outcome of one attack.
class Result:
	extends RefCounted
	var hit: bool = false
	var crit: bool = false
	var amount: int = 0 ## HP the target should lose (0 on a miss).


## Rolls one attack. `power` is the attack or card power (100 = 1x stat). `distance` is the grid
## distance between attacker and target. Does not change the units: CombatState applies amount.
static func roll_attack(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		distance: int, rng: Rng, rules: RulesConfig) -> Result:
	# STUB M1-T1 -> M1-T4
	push_error("STUB M1-T1: Damage.roll_attack (done in M1-T4) got %s %s %d %s %d %s %s" % [
		attacker, target, power, damage_type, distance, rng, rules])
	return null


## The formula before randomness (raw * resistance, and the ranged-adjacent multiplier), for UI previews.
static func expected_damage(attacker: UnitState, target: UnitState, power: int, damage_type: StringName,
		distance: int, rules: RulesConfig) -> float:
	# STUB M1-T1 -> M1-T4
	push_error("STUB M1-T1: Damage.expected_damage (done in M1-T4) got %s %s %d %s %d %s" % [
		attacker, target, power, damage_type, distance, rules])
	return 0.0
