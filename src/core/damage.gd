class_name Damage
extends RefCounted
## Stack damage (ROADMAP 4b.4.2). Stateless: every input is a parameter, so a test can fix the Rng seed and
## check exact numbers. Every number comes from RulesConfig (data/rules/). Attacks never miss: one damage roll
## per attack, then the crit roll.
##   roll   = random in [DMG_MIN, DMG_MAX]  (Rng.roll)
##   base   = count * roll
##   mod    = clamp(1 + stack_atk_weight * (ATK - stack_atk_average), stack_mod_min, stack_mod_max)
##   damage = max(min_damage, round(base * mod * types * ranged_mult * pct_mods * crit)), or 0 for an immune target
## ATK is read with StackState.get_stat and resistances with get_resistance, so modifiers count. types is what gets through
## of the attacker's physical type, plus the element's share times what gets through of its element (type_multiplier).
## round() is Godot's roundi (halves away from zero).
##
## A concentrated attack (AttackShape) does more damage and ignores part of the resistance; a retaliation never has a shape.
##
## An attack is a shot when the attacker can_shoot() (ranged type, shots left). A shot
## spends one shot and is never struck back. Every other attack is melee:
## ranged_mult 1.0, and the target may retaliate (once until its own next turn, never against
## no_retaliation). Retaliation is always melee, even from a ranged stack, and spends no shot.
##
## Range: no attack reaches further than StackState.get_reach() tiles. Within it every shot does full damage, except
## for the trait far_shot (TraitRules.far_shot_multiplier, part of the caller's pct_mods).
##
## Roll order (fixed, so seeds are reproducible): attack damage, attack crit, then (if it happens)
## retaliation damage, retaliation crit. Every attack uses exactly two rolls.


## Outcome of one attack.
class Result:
	extends RefCounted
	var hit: bool = false ## False only when the attack was refused (bad input).
	var crit: bool = false
	var amount: int = 0 ## HP the target should lose (0 when refused, and for an immune target).
	var unresisted: float = 0.0 ## The hit before the target's resistances: what a cone shares out.


## What resolve_stack_attack did: the attack, the creatures it killed, and the retaliation if any.
class StackAttackOutcome:
	extends RefCounted
	var valid: bool = false ## False when the attack was refused (bad input or out of range); nothing changed.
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
static func roll_stack_attack(attacker: StackState, target: StackState, shooter_is_adjacent: bool,
		pct_mods: float, rng: Rng, rules: RulesConfig) -> Result:
	if rng == null:
		push_error("Damage.roll_stack_attack: rng is missing")
		return Result.new()
	var problem := _check_stack_input(attacker, target, pct_mods, rules)
	if not problem.is_empty():
		push_error("Damage.roll_stack_attack: " + problem)
		return Result.new()
	return _roll_stack(attacker, target, stack_ranged_multiplier(attacker, shooter_is_adjacent, rules),
		pct_mods, true, rng, rules)


## Average damage with no rolls, for previews (no crit): the roll is the middle of
## the damage range. Not rounded, but never below min_damage unless
## the target is immune. `extra_resistance`: physical resistance added to the target's, for "what if". Returns 0.0 (and reports an error) on bad input.
static func expected_stack_damage(attacker: StackState, target: StackState, shooter_is_adjacent: bool,
		pct_mods: float, rules: RulesConfig, is_retaliation := false,
		extra_resistance := 0) -> float:
	var problem := _check_stack_input(attacker, target, pct_mods, rules)
	if not problem.is_empty():
		push_error("Damage.expected_stack_damage: " + problem)
		return 0.0
	var through := type_multiplier(attacker, target, rules, not is_retaliation, extra_resistance)
	if through <= 0.0:
		return 0.0
	return maxf(float(rules.min_damage), through * expected_unresisted(attacker, shooter_is_adjacent, pct_mods, rules,
		is_retaliation))


## The same before the resistances of whoever is hit.
static func expected_unresisted(attacker: StackState, shooter_is_adjacent: bool, pct_mods: float, rules: RulesConfig,
		is_retaliation := false) -> float:
	return _unresisted(attacker, (attacker.type.dmg_min + attacker.type.dmg_max) / 2.0,
		stack_ranged_multiplier(attacker, shooter_is_adjacent, rules), pct_mods, not is_retaliation, rules)


## clamp(1 + stack_atk_weight * (ATK - stack_atk_average), stack_mod_min, stack_mod_max).
static func stack_attack_mod(atk: int, rules: RulesConfig) -> float:
	return clampf(1.0 + rules.stack_atk_weight * (atk - rules.stack_atk_average), rules.stack_mod_min, rules.stack_mod_max)


## What gets through of the damage types of an attack: the physical type, and the element's extra damage. 1.0 for a plain
## physical hit without any resistance, 0.0 for a target immune to all of it. The attacker's perks count too. `is_shaped`:
## false for a retaliation.
static func type_multiplier(attacker: StackState, target: StackState, rules: RulesConfig, is_shaped := true,
		extra_resistance := 0) -> float:
	var ignored := 0.0
	if is_shaped and attacker.get_shape(rules) == Ids.SHAPE_CONCENTRATED:
		ignored = maxf(rules.concentrated_resist_ignored, attacker.get_perk(SkillData.PERK_RESIST_IGNORED) / 100.0)
	var multiplier := part_through(target.get_resistance(attacker.type.damage_type) + extra_resistance, ignored)
	if attacker.type.damage_type != Ids.DAMAGE_BLUNT:
		multiplier *= 1.0 + attacker.get_perk(SkillData.PERK_EDGE) / 100.0
	if target.statuses.is_hexed():
		multiplier *= 1.0 + attacker.get_perk(SkillData.PERK_VS_HEXED) / 100.0
	var element := attacker.get_element(rules)
	if element != &"":
		multiplier += attacker.get_element_share(rules) * (1.0 + attacker.get_perk(SkillData.PERK_ELEMENT) / 100.0) \
			* part_through(target.get_resistance(element), ignored)
	return multiplier


## The part of a damage type that gets through a resistance: 0.8 for 20, 0.0 from IMMUNE on, 1.5 for -50. `ignored` is the
## part of a resistance that does not count; a weakness and an immunity always do.
static func part_through(resistance: int, ignored := 0.0) -> float:
	if resistance >= UnitTypeData.IMMUNE:
		return 0.0
	return 1.0 - resistance / 100.0 * (1.0 - ignored if resistance > 0 else 1.0)


## For a shot while an enemy is next to the shooter: shooter_adjacent_multiplier. 1.0 for any other shot and for melee
## attacks (attacker cannot shoot).
static func stack_ranged_multiplier(attacker: StackState, shooter_is_adjacent: bool, rules: RulesConfig) -> float:
	if not attacker.can_shoot():
		return 1.0
	return rules.shooter_adjacent_multiplier if shooter_is_adjacent else 1.0


## True when `defender` strikes back at a melee `attacker` now: alive, not yet retaliated since its own
## last turn (or its special trait lets it do so every time), and the attacker is not no_retaliation.
static func can_retaliate(defender: StackState, attacker: StackState) -> bool:
	if defender == null or attacker == null or attacker.type == null:
		return false
	return not defender.is_dead() \
		and (not defender.has_retaliated or TraitRules.has(defender, Ids.SPECIAL_ALWAYS_RETALIATES)) \
		and not attacker.type.has_trait(Ids.TRAIT_NO_RETALIATION)


## True when `attacker` may attack a target `distance` tiles away (footprint distance).
static func can_attack_at(attacker: StackState, distance: int) -> bool:
	return distance <= attacker.get_reach()


## Resolves one full attack and changes both stacks: rolls the attack, spends a shot if it is one, applies
## the damage, then lets the target strike back if it is melee and can_retaliate (with the creatures it has
## left, marking has_retaliated). `attacker_pct` and `defender_pct` are each side's "% damage" product.
## Refuses (valid = false, nothing changed, no roll used) bad input, a dead stack, or a target out of range.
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
		problem = "the target is %d tiles away, out of range (%d)" % [distance, attacker.get_reach()]
	if not problem.is_empty():
		push_error("Damage.resolve_stack_attack: " + problem)
		return outcome

	outcome.valid = true
	outcome.was_shot = attacker.can_shoot()
	outcome.attack = _roll_stack(attacker, target,
		stack_ranged_multiplier(attacker, shooter_is_adjacent, rules), attacker_pct, true, rng, rules)
	if outcome.was_shot:
		attacker.shots_left -= 1
	outcome.killed = target.take_damage(outcome.attack.amount)

	if not outcome.was_shot and can_retaliate(target, attacker):
		outcome.retaliated = true
		target.has_retaliated = true
		outcome.retaliation = _roll_stack(target, attacker, 1.0, defender_pct, false, rng, rules)
		outcome.retaliation_killed = attacker.take_damage(outcome.retaliation.amount)
	return outcome


## Damage roll, then crit roll; `ranged_mult` already chosen by the caller.
static func _roll_stack(attacker: StackState, target: StackState, ranged_mult: float, pct_mods: float,
		is_shaped: bool, rng: Rng, rules: RulesConfig) -> Result:
	var result := Result.new()
	result.hit = true
	var damage_roll := rng.roll(attacker.type.dmg_min, attacker.type.dmg_max)
	result.crit = rng.chance(rules.crit_chance)
	var crit_mult := rules.crit_multiplier if result.crit else 1.0
	result.unresisted = _unresisted(attacker, float(damage_roll), ranged_mult, pct_mods, is_shaped, rules) * crit_mult
	var through := type_multiplier(attacker, target, rules, is_shaped)
	if through > 0.0:
		result.amount = maxi(rules.min_damage, roundi(result.unresisted * through))
	return result


## count * roll * mod * ranged_mult * pct_mods (no crit, not rounded).
static func _unresisted(attacker: StackState, damage_roll: float, ranged_mult: float, pct_mods: float, is_shaped: bool,
		rules: RulesConfig) -> float:
	if is_shaped and attacker.get_shape(rules) == Ids.SHAPE_CONCENTRATED:
		pct_mods *= 1.0 + rules.concentrated_bonus
	return attacker.count * damage_roll * stack_attack_mod(attacker.get_stat(Ids.STAT_ATK), rules) * ranged_mult * pct_mods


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
