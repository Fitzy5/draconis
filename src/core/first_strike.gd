class_name FirstStrike
extends RefCounted
## Striking an enemy group before the battle (ROADMAP 4j.1). Stateless. A strike has a share of the army's power
## (PowerRating.army_power) and takes whole creatures off the group, weakest first. Armies are lists with one unit id per
## creature, as EnemyArmy.ids_from gives them and GameState.begin_battle takes them.


class Outcome:
	extends RefCounted
	var left: Array[StringName] = [] ## Creatures still standing. Empty = no battle (won_outright).
	var killed: Array[StringName] = [] ## Creatures this strike killed, weakest first.
	## Strength that was too little for the next creature. The next hit on the group adds it to its own strength, so that
	## many small hits also bring down a big creature. 0 when nobody else can be killed.
	var leftover: float = 0.0


## Strength of one strike by an army of this power.
static func strength(army_power: float, arena: StringName, rules: RulesConfig) -> float:
	return army_power * rules.strike_power_share[arena]


## Strikes a group. `guarded_army`: for a guard of a pass, a boss or the castle, its whole army before any strike; strikes
## never leave less than strike_guard_share of the power of that. Empty for any other group.
## Returns null (with an error) for an unknown unit id.
static func strike(enemy_ids: Array[StringName], strike_strength: float, content: Content,
		guarded_army: Array[StringName] = []) -> Outcome:
	var stacks := GameState.make_enemy_stacks(enemy_ids, content)
	var guarded_stacks := GameState.make_enemy_stacks(guarded_army, content)
	if stacks.is_empty() != enemy_ids.is_empty() or guarded_stacks.is_empty() != guarded_army.is_empty():
		return null # make_enemy_stacks has reported the id
	var rules := content.rules
	var least_power := PowerRating.stacks_power(guarded_stacks, rules) * rules.strike_guard_share
	var group_power := PowerRating.stacks_power(stacks, rules)
	stacks.sort_custom(func(a: StackState, b: StackState) -> bool:
		var power_a := PowerRating.creature_power(a.type, rules)
		var power_b := PowerRating.creature_power(b.type, rules)
		return power_a < power_b if power_a != power_b else String(a.type.id) < String(b.type.id))
	var outcome := Outcome.new()
	outcome.left = enemy_ids.duplicate()
	outcome.leftover = maxf(0.0, strike_strength)
	for stack in stacks:
		var power := PowerRating.creature_power(stack.type, rules)
		for i in stack.count:
			if group_power - power < least_power:
				outcome.leftover = 0.0
				return outcome
			if outcome.leftover < power:
				return outcome
			outcome.leftover -= power
			group_power -= power
			outcome.left.erase(stack.type.id)
			outcome.killed.append(stack.type.id)
	outcome.leftover = 0.0
	return outcome


## Adds the creatures killed before the battle to its result, so that they give gold and XP like the others.
static func count_kills(result: BattleState.Result, killed: Array[StringName], content: Content) -> void:
	for stack in GameState.make_enemy_stacks(killed, content):
		result.defeated_enemies.append(stack)
		result.killed_enemy_power += PowerRating.stack_power(stack, content.rules)


## The victory over a group that strikes killed to the last creature, for GameState.apply_battle_result: nobody on the
## player's side was hurt. `killed` is everybody all the strikes on it killed.
static func won_outright(killed: Array[StringName], commander: CommanderState, content: Content) -> BattleState.Result:
	var result := BattleState.Result.new()
	result.outcome = Ids.SIDE_HERO
	result.commander_hp = commander.current_hp
	count_kills(result, killed, content)
	return result
