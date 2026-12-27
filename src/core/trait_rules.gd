class_name TraitRules
extends RefCounted
## What the special traits do in a battle (TraitData, ROADMAP 4h), worked out without changing anything: BattleState
## applies the answers and BattleAI uses the same numbers. Stateless, no dice.


## True when a special trait of this unit has this effect (one of Ids.SPECIAL_EFFECTS).
static func has(stack: StackState, effect: StringName) -> bool:
	return find(stack, effect) != null


## The special trait of this unit with this effect, or null. Most units have one trait; `passives` holds the others.
static func find(stack: StackState, effect: StringName) -> TraitData:
	if stack == null:
		return null
	if stack.type.special != null and stack.type.special.effect == effect:
		return stack.type.special
	for passive in stack.type.passives:
		if passive.effect == effect:
			return passive
	return null


## What the traits and perks of both sides multiply a hit by. `is_shot`: shot or melee. `walked`: tiles the attacker moved
## this turn, 0 for a retaliation, which does the share of the damage that the trait Strike Back gives.
static func hit_multiplier(battle: BattleState, attacker: StackState, target: StackState, is_shot: bool,
		walked: int, is_retaliation := false) -> float:
	var product := 1.0
	for special in attacker.type.get_specials():
		match special.effect:
			Ids.SPECIAL_CHARGE:
				product += special.amount / 100.0 * walked
			Ids.SPECIAL_GANG_UP:
				product += mini(special.amount * _friends_next_to(battle, attacker, target), special.limit) / 100.0
			Ids.SPECIAL_RAGE:
				var missing := 1.0 - attacker.get_total_hp() / float(attacker.start_count * attacker.type.hp)
				product += special.amount / 100.0 * missing
	var armor := find(target, Ids.SPECIAL_ARMOR)
	if armor != null and armor.against_shots == is_shot:
		product *= 1.0 - armor.amount / 100.0
	if is_retaliation:
		product *= attacker.get_perk(SkillData.PERK_STRIKE_BACK) / 100.0
	elif attacker.attacks_made == 0:
		product *= 1.0 + attacker.get_perk(SkillData.PERK_FIRST_ATTACK) / 100.0
	if target.hits_taken == 0:
		product *= 1.0 - target.get_perk(SkillData.PERK_FIRST_HIT) / 100.0
	if is_shot and target.statuses.has_effect(StatusEffects.DEFEND):
		product *= 1.0 - target.get_perk(SkillData.PERK_DEFEND_SHOTS) / 100.0
	return product


## What a shot at a target `distance` tiles away keeps of its damage: less beyond the unit's own range with the trait far_shot.
static func far_shot_multiplier(attacker: StackState, distance: int) -> float:
	var far := find(attacker, Ids.SPECIAL_FAR_SHOT)
	if far == null or not attacker.can_shoot() or distance <= attacker.get_stat(Ids.STAT_ATTACK_RANGE):
		return 1.0
	return 1.0 - far.amount / 100.0


## Physical resistance a unit has for standing next to a friend (perk Side by Side), 0 when it stands alone.
static func side_by_side(battle: BattleState, stack: StackState) -> int:
	var amount := stack.get_perk(SkillData.PERK_SIDE_BY_SIDE)
	if amount == 0:
		return 0
	return amount if battle.get_stacks_on_side(stack.side).any(func(friend: StackState) -> bool:
		return friend != stack and battle.get_distance(friend, stack) == 1) else 0


## The auras that reach this unit, by trait id: the same aura from two units counts once, and none reaches its own unit.
static func auras_on(battle: BattleState, stack: StackState) -> Dictionary[StringName, TraitData]:
	var found: Dictionary[StringName, TraitData] = {}
	for source: StackState in battle.stacks.values():
		if source == stack or source.is_dead() or not has(source, Ids.SPECIAL_AURA):
			continue
		for special in source.type.get_specials():
			if special.effect == Ids.SPECIAL_AURA and special.on_enemies == (source.side != stack.side) \
					and battle.get_distance(source, stack) <= special.radius:
				found[special.id] = special
	return found


## The friend a `tend` unit heals at the start of its turn: the one in reach that misses the most HP (ties: lower id).
## Null when nobody needs it.
static func tend_target(battle: BattleState, stack: StackState) -> StackState:
	var best: StackState = null
	var most := 0
	var reach := find(stack, Ids.SPECIAL_TEND).radius
	for other: StackState in battle.get_stacks_on_side(stack.side):
		var missing := other.start_count * other.type.hp - other.get_total_hp()
		if other != stack and missing > most and battle.get_distance(stack, other) <= reach:
			best = other
			most = missing
	return best


## HP `tend` restores.
static func tend_amount(stack: StackState) -> int:
	var special := find(stack, Ids.SPECIAL_TEND)
	return special.amount * (stack.count if special.per_creature else 1)


## Creatures a `multiply` stack gains at the start of its current turn: a share of what it has now, at least 1, every
## `every` turns, and never more in all than `limit` percent of the creatures it started with.
static func newborn_count(stack: StackState) -> int:
	var special := find(stack, Ids.SPECIAL_MULTIPLY)
	if stack.turns_taken % special.every != 0:
		return 0
	var most := roundi(special.limit / 100.0 * (stack.start_count - stack.born)) - stack.born
	return clampi(roundi(special.amount / 100.0 * stack.count), 1, maxi(most, 1)) if most > 0 else 0


## The other enemies of the attacker right next to its target, ascending by id: who a `splash` also hits.
static func splash_targets(battle: BattleState, target: StackState) -> Array[StackState]:
	return battle.get_stacks_on_side(target.side).filter(func(other: StackState) -> bool:
		return other != target and battle.get_distance(other, target) == 1)


## The attacker's living friends right next to the target, itself not counted.
static func _friends_next_to(battle: BattleState, attacker: StackState, target: StackState) -> int:
	return battle.get_stacks_on_side(attacker.side).filter(func(friend: StackState) -> bool:
		return friend != attacker and battle.get_distance(friend, target) == 1).size()
