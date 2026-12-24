class_name TraitRules
extends RefCounted
## What the special traits do in a battle (TraitData, ROADMAP 4g), worked out without changing anything: BattleState
## applies the answers and BattleAI uses the same numbers. Stateless, no dice.


## True when this unit's special trait has this effect (one of Ids.SPECIAL_EFFECTS).
static func has(stack: StackState, effect: StringName) -> bool:
	return stack != null and stack.type.special != null and stack.type.special.effect == effect


## What the traits of both sides multiply a hit by. `is_shot`: shot or melee. `walked`: tiles the attacker moved this
## turn, 0 for a retaliation.
static func hit_multiplier(battle: BattleState, attacker: StackState, target: StackState, is_shot: bool,
		walked: int) -> float:
	var product := 1.0
	var special := attacker.type.special
	if special != null:
		match special.effect:
			Ids.SPECIAL_CHARGE:
				product += special.amount / 100.0 * walked
			Ids.SPECIAL_GANG_UP:
				product += mini(special.amount * _friends_next_to(battle, attacker, target), special.limit) / 100.0
			Ids.SPECIAL_RAGE:
				var missing := 1.0 - attacker.get_total_hp() / float(attacker.start_count * attacker.type.hp)
				product += special.amount / 100.0 * missing
	if has(target, Ids.SPECIAL_ARMOR) and target.type.special.against_shots == is_shot:
		product *= 1.0 - target.type.special.amount / 100.0
	return product


## The auras that reach this unit, by trait id: the same aura from two units counts once, and none reaches its own unit.
static func auras_on(battle: BattleState, stack: StackState) -> Dictionary[StringName, TraitData]:
	var found: Dictionary[StringName, TraitData] = {}
	for source: StackState in battle.stacks.values():
		if source == stack or source.is_dead() or not has(source, Ids.SPECIAL_AURA):
			continue
		var special := source.type.special
		if special.on_enemies == (source.side != stack.side) and battle.get_distance(source, stack) <= special.radius:
			found[special.id] = special
	return found


## The friend a `tend` unit heals at the start of its turn: the one in reach that misses the most HP (ties: lower id).
## Null when nobody needs it.
static func tend_target(battle: BattleState, stack: StackState) -> StackState:
	var best: StackState = null
	var most := 0
	for other: StackState in battle.get_stacks_on_side(stack.side):
		var missing := other.start_count * other.type.hp - other.get_total_hp()
		if other != stack and missing > most and battle.get_distance(stack, other) <= stack.type.special.radius:
			best = other
			most = missing
	return best


## HP `tend` restores.
static func tend_amount(stack: StackState) -> int:
	return stack.type.special.amount * (stack.count if stack.type.special.per_creature else 1)


## Creatures a `multiply` stack gains at the start of its current turn: a share of what it has now, at least 1, every
## `every` turns, and never more in all than `limit` percent of the creatures it started with.
static func newborn_count(stack: StackState) -> int:
	var special := stack.type.special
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
