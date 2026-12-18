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


# --- Phase 2 stack damage (ROADMAP 4b.4.2). Added next to the v1 formula above, which keeps serving the
# v1 CombatState until M14-T1. Stacks have no miss roll; one damage roll per attack, then the crit roll.
#   roll   = random in [DMG_MIN, DMG_MAX]  (Rng.roll)
#   base   = count * roll
#   mod    = clamp(1 + stack_atk_weight * (ATK - target DEF), stack_mod_min, stack_mod_max)
#   damage = max(min_damage, round(base * mod * resist * ranged_mult * pct_mods * crit))
# ATK and DEF are read with StackState.get_stat, so modifiers count. resist is the target's multiplier for
# the attacker's damage type. round() is Godot's roundi (halves away from zero).
#
# An attack is a shot when the attacker can_shoot() (ranged type, shots left). A shot may target any
# distance, spends one shot and is never struck back. Every other attack is melee: distance 1 only,
# ranged_mult 1.0, and the target may retaliate (once until its own next turn, never against
# no_retaliation). Retaliation is always melee, even from a ranged stack, and spends no shot.
#
# Roll order (fixed, so seeds are reproducible): attack damage, attack crit, then (if it happens)
# retaliation damage, retaliation crit. Every attack uses exactly two rolls.


## What resolve_stack_attack did: the attack, the creatures it killed, and the retaliation if any.
class StackAttackOutcome:
	extends RefCounted
	var valid: bool = false ## False when the attack was refused (bad input or melee out of reach); nothing changed.
	var was_shot: bool = false ## True when the attack was a shot (one shot spent).
	var attack := Result.new() ## The attacker's hit on the target.
	var killed: int = 0 ## Target creatures killed by the attack.
	var retaliated: bool = false ## True when the target struck back.
	var retaliation := Result.new() ## The target's hit on the attacker (amount 0 when no retaliation).
	var retaliation_killed: int = 0 ## Attacker creatures killed by the retaliation.


## Rolls one stack attack (damage roll, then crit roll). The attack is a shot when the attacker
## can_shoot(), else melee. `pct_mods` is the product of active "+/- % damage" effects. Returns a Result
## with hit = true. Does not change either stack. Bad input is reported with push_error and returns a
## Result with hit = false and amount 0, without using any roll.
static func roll_stack_attack(attacker: StackState, target: StackState, distance: int, shooter_is_adjacent: bool,
		pct_mods: float, rng: Rng, rules: RulesConfig) -> Result:
	if rng == null:
		push_error("Damage.roll_stack_attack: rng is missing")
		return Result.new()
	var problem := _check_stack_input(attacker, target, pct_mods, rules)
	if not problem.is_empty():
		push_error("Damage.roll_stack_attack: " + problem)
		return Result.new()
	return _roll_stack(attacker, target, stack_ranged_multiplier(attacker, distance, shooter_is_adjacent, rules),
		pct_mods, rng, rules)


## Average damage with no rolls, for previews and the range cursor (no crit): the roll is the middle of
## the damage range. Not rounded, but never below min_damage. Returns 0.0 (and reports an error) on bad input.
static func expected_stack_damage(attacker: StackState, target: StackState, distance: int, shooter_is_adjacent: bool,
		pct_mods: float, rules: RulesConfig) -> float:
	var problem := _check_stack_input(attacker, target, pct_mods, rules)
	if not problem.is_empty():
		push_error("Damage.expected_stack_damage: " + problem)
		return 0.0
	var average_roll := (attacker.type.dmg_min + attacker.type.dmg_max) / 2.0
	var scaled := _stack_scaled(attacker, target, average_roll,
		stack_ranged_multiplier(attacker, distance, shooter_is_adjacent, rules), pct_mods, rules)
	return maxf(float(rules.min_damage), scaled)


## clamp(1 + stack_atk_weight * (ATK - DEF), stack_mod_min, stack_mod_max).
static func stack_attack_mod(atk: int, def: int, rules: RulesConfig) -> float:
	return clampf(1.0 + rules.stack_atk_weight * (atk - def), rules.stack_mod_min, rules.stack_mod_max)


## For a shot: 1.0 within RNG, long_range_multiplier beyond it, times shooter_adjacent_multiplier when an
## enemy is next to the shooter (both can apply). 1.0 for melee attacks (attacker cannot shoot).
static func stack_ranged_multiplier(attacker: StackState, distance: int, shooter_is_adjacent: bool, rules: RulesConfig) -> float:
	if not attacker.can_shoot():
		return 1.0
	var mult := 1.0
	if distance > attacker.get_stat(Ids.STAT_ATTACK_RANGE):
		mult *= rules.long_range_multiplier
	if shooter_is_adjacent:
		mult *= rules.shooter_adjacent_multiplier
	return mult


## True when `defender` strikes back at a melee `attacker` now: alive, not yet retaliated since its own
## last turn, and the attacker is not no_retaliation.
static func can_retaliate(defender: StackState, attacker: StackState) -> bool:
	if defender == null or attacker == null or attacker.type == null:
		return false
	return not defender.is_dead() and not defender.has_retaliated \
		and not attacker.type.has_trait(Ids.TRAIT_NO_RETALIATION)


## True when `attacker` may attack a target `distance` tiles away (footprint distance, M10-T1): a shot
## reaches any distance, melee only distance 1.
static func can_attack_at(attacker: StackState, distance: int) -> bool:
	return attacker.can_shoot() or distance <= 1


## Resolves one full attack and changes both stacks: rolls the attack, spends a shot if it is one, applies
## the damage, then lets the target strike back if it is melee and can_retaliate (with the creatures it has
## left, marking has_retaliated). `attacker_pct` and `defender_pct` are each side's "% damage" product.
## Refuses (valid = false, nothing changed, no roll used) bad input, a dead stack, or melee beyond distance 1.
static func resolve_stack_attack(attacker: StackState, target: StackState, distance: int, shooter_is_adjacent: bool,
		attacker_pct: float, defender_pct: float, rng: Rng, rules: RulesConfig) -> StackAttackOutcome:
	var outcome := StackAttackOutcome.new()
	if rng == null:
		push_error("Damage.resolve_stack_attack: rng is missing")
		return outcome
	var problem := _check_stack_input(attacker, target, attacker_pct, rules)
	if problem.is_empty() and defender_pct < 0.0:
		problem = "pct_mods must not be negative (got %s)" % defender_pct
	if problem.is_empty() and not can_attack_at(attacker, distance):
		problem = "a melee attack needs distance 1 (got %d)" % distance
	if not problem.is_empty():
		push_error("Damage.resolve_stack_attack: " + problem)
		return outcome

	outcome.valid = true
	outcome.was_shot = attacker.can_shoot()
	outcome.attack = _roll_stack(attacker, target,
		stack_ranged_multiplier(attacker, distance, shooter_is_adjacent, rules), attacker_pct, rng, rules)
	if outcome.was_shot:
		attacker.shots_left -= 1
	outcome.killed = target.take_damage(outcome.attack.amount)

	if not outcome.was_shot and can_retaliate(target, attacker):
		outcome.retaliated = true
		target.has_retaliated = true
		outcome.retaliation = _roll_stack(target, attacker, 1.0, defender_pct, rng, rules)
		outcome.retaliation_killed = attacker.take_damage(outcome.retaliation.amount)
	return outcome


## Damage roll, then crit roll; `ranged_mult` already chosen by the caller.
static func _roll_stack(attacker: StackState, target: StackState, ranged_mult: float, pct_mods: float,
		rng: Rng, rules: RulesConfig) -> Result:
	var result := Result.new()
	result.hit = true
	var damage_roll := rng.roll(attacker.type.dmg_min, attacker.type.dmg_max)
	result.crit = rng.chance(rules.crit_chance)
	var crit_mult := rules.crit_multiplier if result.crit else 1.0
	var scaled := _stack_scaled(attacker, target, float(damage_roll), ranged_mult, pct_mods, rules)
	result.amount = maxi(rules.min_damage, roundi(scaled * crit_mult))
	return result


## count * roll * mod * resist * ranged_mult * pct_mods (no crit, not rounded).
static func _stack_scaled(attacker: StackState, target: StackState, damage_roll: float, ranged_mult: float,
		pct_mods: float, rules: RulesConfig) -> float:
	var mod := stack_attack_mod(attacker.get_stat(Ids.STAT_ATK), target.get_stat(Ids.STAT_DEF), rules)
	return attacker.count * damage_roll * mod * target.type.get_resistance(attacker.type.damage_type) \
		* ranged_mult * pct_mods


## Empty when the input is usable, else a description of the problem.
static func _check_stack_input(attacker: StackState, target: StackState, pct_mods: float, rules: RulesConfig) -> String:
	if attacker == null or attacker.type == null:
		return "attacker is missing"
	if target == null or target.type == null:
		return "target is missing"
	if rules == null:
		return "rules are missing"
	if attacker.is_dead():
		return "attacker stack is dead"
	if target.is_dead():
		return "target stack is dead"
	if pct_mods < 0.0:
		return "pct_mods must not be negative (got %s)" % pct_mods
	return ""
