class_name Damage
extends RefCounted
## Stack damage, as camilo drew it (2026-12-27). No dice and no critical hits: the same attack always does the same.
##   total  = count * attack                                  5 soldiers with attack 5: 25
##   damage = round(total * buffs * what gets through)        50 slash resistance: 25 * 0.5 = 12.5, so 13 HP
## The damage comes off the HP of the whole stack (StackState.take_damage), and never less than min_damage unless the target
## is immune. Attack is one creature's number (StackState.get_attack): levels, ranks and equipment raise it. Buffs and
## debuffs multiply the total instead (`pct_mods`, from StackState.get_damage_multiplier and TraitRules.hit_multiplier).
## An attack with more than one damage type is one hit after the other: the physical type, then the element's share of the
## total against its own resistance. Each is rounded and taken off the HP before the next one lands (type_parts, land).
##
## A concentrated attack (AttackShape) does more damage and ignores part of the resistance; a retaliation never has a shape.
##
## An attack is a shot when the attacker can_shoot() (ranged type, shots left). A shot spends one shot, is never struck back
## and does shooter_adjacent_multiplier with an enemy next to the shooter. Every other attack is melee: a target with
## the trait Strike Back (perk strike_back_pct) retaliates, once until its own next turn. Nobody else does. Retaliation is
## always melee, even from a ranged stack, and spends no shot.
##
## Range: no attack reaches further than StackState.get_reach() tiles. Within it every shot does full damage, except
## for the trait far_shot (TraitRules.far_shot_multiplier, part of the caller's pct_mods).


## Outcome of one attack.
class Result:
	extends RefCounted
	var hit: bool = false ## False only when the attack was refused (bad input).
	var amount: int = 0 ## HP the target should lose to all damage types (0 when refused, and for an immune target).
	var losses: Array[Loss] = [] ## What the target lost to each damage type, in order. Ends with the one that felled it.
	var unresisted: float = 0.0 ## The hit before the target's resistances: what a cone shares out.


## What a stack lost to one damage type of a hit.
class Loss:
	extends RefCounted
	var hp_lost: int = 0 ## HP really lost.
	var absorbed: int = 0 ## Temporary HP lost.
	var hp_left: int = 0 ## The stack's total HP after it.
	var killed: int = 0 ## Creatures killed by it.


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


## The damage of one attack before rounding, all types together, for the AI, but no type is below min_damage unless the
## target is immune to it. `pct_mods` is the product of active "+/- % damage" effects. `extra_resistance`: physical resistance added to the
## target's, for "what if". Returns 0.0 (and reports an error) on bad input.
static func expected_stack_damage(attacker: StackState, target: StackState, shooter_is_adjacent: bool,
		pct_mods: float, rules: RulesConfig, is_retaliation := false,
		extra_resistance := 0) -> float:
	var problem := _check_stack_input(attacker, target, pct_mods, rules)
	if not problem.is_empty():
		push_error("Damage.expected_stack_damage: " + problem)
		return 0.0
	return _sum(split_by_type(attacker, target, expected_unresisted(attacker, shooter_is_adjacent, pct_mods, rules,
		is_retaliation), rules, not is_retaliation, extra_resistance))


## The same before the resistances of whoever is hit.
static func expected_unresisted(attacker: StackState, shooter_is_adjacent: bool, pct_mods: float, rules: RulesConfig,
		is_retaliation := false) -> float:
	if not is_retaliation and attacker.get_shape(rules) == Ids.SHAPE_CONCENTRATED:
		pct_mods *= 1.0 + rules.concentrated_bonus
	return attacker.count * attacker.get_attack() * pct_mods \
		* (1.0 if is_retaliation else stack_ranged_multiplier(attacker, shooter_is_adjacent, rules))


## What gets through of all damage types of an attack together (type_parts).
static func type_multiplier(attacker: StackState, target: StackState, rules: RulesConfig, is_shaped := true,
		extra_resistance := 0) -> float:
	return _sum(type_parts(attacker, target, rules, is_shaped, extra_resistance))


## The damage each type of an attack does to `target`, before rounding, in the order they land: at least min_damage, or
## 0.0 when the target is immune to that type. `unresisted`: the whole hit before resistances.
static func split_by_type(attacker: StackState, target: StackState, unresisted: float, rules: RulesConfig,
		is_shaped := true, extra_resistance := 0) -> Array[float]:
	var amounts: Array[float] = []
	for through in type_parts(attacker, target, rules, is_shaped, extra_resistance):
		amounts.append(maxf(float(rules.min_damage), through * unresisted) if through > 0.0 else 0.0)
	return amounts


## Takes a hit off a stack, one damage type (split_by_type) after the other, until it is dead.
static func land(target: StackState, amounts: Array[float]) -> Array[Loss]:
	var losses: Array[Loss] = []
	for amount in amounts:
		if target.is_dead() and not losses.is_empty():
			break
		var loss := Loss.new()
		var hp_before := target.get_total_hp()
		var temp_before := target.temp_hp
		loss.killed = target.take_damage(roundi(amount))
		loss.hp_left = target.get_total_hp()
		loss.hp_lost = hp_before - loss.hp_left
		loss.absorbed = temp_before - target.temp_hp
		losses.append(loss)
	return losses


## Creatures killed by all damage types of a hit.
static func count_killed(losses: Array[Loss]) -> int:
	var killed := 0
	for loss in losses:
		killed += loss.killed
	return killed


## What gets through of each damage type of an attack, in the order they land: the physical type, then the element's extra
## damage. 1.0 for a plain physical hit without any resistance, 0.0 for a type the target is immune to. The attacker's
## perks count too. `is_shaped`: false for a retaliation.
static func type_parts(attacker: StackState, target: StackState, rules: RulesConfig, is_shaped := true,
		extra_resistance := 0) -> Array[float]:
	var ignored := 0.0
	if is_shaped and attacker.get_shape(rules) == Ids.SHAPE_CONCENTRATED:
		ignored = maxf(rules.concentrated_resist_ignored, attacker.get_perk(SkillData.PERK_RESIST_IGNORED) / 100.0)
	var shares := type_shares(attacker, rules)
	var parts: Array[float] = []
	for damage_type in shares:
		var is_physical := damage_type == attacker.type.damage_type
		var multiplier := shares[damage_type] * part_through(
			target.get_resistance(damage_type) + (extra_resistance if is_physical else 0), ignored)
		if is_physical and target.statuses.is_hexed():
			multiplier *= 1.0 + attacker.get_perk(SkillData.PERK_VS_HEXED) / 100.0
		parts.append(multiplier)
	return parts


## The damage types of an attack in the order they land, each with its share of the hit before the target's resistances:
## 1.0 for the physical type, then what the element adds. With the attacker's perks.
static func type_shares(attacker: StackState, rules: RulesConfig) -> Dictionary[StringName, float]:
	var physical := attacker.type.damage_type
	var shares: Dictionary[StringName, float] = {
		physical: 1.0 if physical == Ids.DAMAGE_BLUNT else 1.0 + attacker.get_perk(SkillData.PERK_EDGE) / 100.0}
	var element := attacker.get_element(rules)
	if element != &"":
		shares[element] = attacker.get_element_share(rules) * (1.0 + attacker.get_perk(SkillData.PERK_ELEMENT) / 100.0)
	return shares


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


## True when `defender` strikes back at a melee `attacker` now: alive, with the trait for it, and not yet
## retaliated since its own last turn.
static func can_retaliate(defender: StackState, attacker: StackState) -> bool:
	if defender == null or attacker == null or attacker.type == null:
		return false
	return not defender.is_dead() and not defender.has_retaliated \
		and defender.get_perk(SkillData.PERK_STRIKE_BACK) > 0


## True when `attacker` may attack a target `distance` tiles away (footprint distance).
static func can_attack_at(attacker: StackState, distance: int) -> bool:
	return distance <= attacker.get_reach()


## Resolves one full attack and changes both stacks: works out the hit, spends a shot if it is one, applies
## the damage, then lets the target strike back if it is melee and can_retaliate (with the creatures it has
## left, marking has_retaliated). `attacker_pct` and `defender_pct` are each side's "% damage" product
## (`defender_pct` with the share its trait strikes back with: TraitRules.hit_multiplier).
## Refuses (valid = false, nothing changed) bad input, a dead stack, or a target out of range.
static func resolve_stack_attack(attacker: StackState, target: StackState, distance: int, shooter_is_adjacent: bool,
		attacker_pct: float, defender_pct: float, rules: RulesConfig) -> StackAttackOutcome:
	var outcome := StackAttackOutcome.new()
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
	outcome.attack = _hit(attacker, target, shooter_is_adjacent, attacker_pct, false, rules)
	outcome.killed = count_killed(outcome.attack.losses)

	if not outcome.was_shot and can_retaliate(target, attacker):
		outcome.retaliated = true
		target.has_retaliated = true
		outcome.retaliation = _hit(target, attacker, false, defender_pct, true, rules)
		outcome.retaliation_killed = count_killed(outcome.retaliation.losses)
	return outcome


static func _sum(parts: Array[float]) -> float:
	var total := 0.0
	for part in parts:
		total += part
	return total


## Works out one hit and takes it off the target.
static func _hit(attacker: StackState, target: StackState, shooter_is_adjacent: bool, pct_mods: float,
		is_retaliation: bool, rules: RulesConfig) -> Result:
	var result := Result.new()
	result.hit = true
	result.unresisted = expected_unresisted(attacker, shooter_is_adjacent, pct_mods, rules, is_retaliation)
	var amounts := split_by_type(attacker, target, result.unresisted, rules, not is_retaliation)
	for amount in amounts:
		result.amount += roundi(amount)
	result.losses = land(target, amounts)
	return result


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
