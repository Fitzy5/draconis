class_name PowerRating
extends RefCounted
## Army strength as one number (ROADMAP 4b.4.8), for auto combat (4b.4.9), overworld threat labels
## and XP (4b.4.11). Stateless; every weight comes from RulesConfig (data/rules/default_rules.tres).
##   offense        = avg(DMG) * (1 + atk_w * ATK) * (INI / ini_divisor) * ranged_f * trait_f
##   defense        = HP * (1 + def_w * DEF)
##   creature_power = round(scale * sqrt(offense * defense) * (1 + ability_w * abilities))
##   stack_power    = creature_power * total_HP / HP                   (wounded stacks count less)
##   champion_power = stack_power of the champion (count 1) * (1 + slot_w * slotted cards)
##   commander      = creature_power of its stat block * current_hp / type.hp     (ATK, DEF, INI and HP gear included)
##   hero_bonus     = sp_kn_w * (SP + KN) + level_w * level + tier_w * (average card tier - 1)
##   army_power     = (sum stack_power + sum champion_power) * (1 + hero_bonus) + commander unit power
## The banner (4c.5.4) counts in the ATK, DEF and INI of every stack and champion of the player: pass the commander's gear.

const THREAT_WEAK := &"weak"
const THREAT_EVEN := &"even"
const THREAT_STRONG := &"strong"
const THREAT_DEADLY := &"deadly"


## Power of one creature of this type at full HP (base stats, no battle modifiers).
static func creature_power(definition: UnitTypeData, rules: RulesConfig) -> int:
	if definition == null or rules == null:
		push_error("PowerRating.creature_power: needs a unit type and rules")
		return 0
	var avg_dmg := (definition.dmg_min + definition.dmg_max) / 2.0
	var offense := avg_dmg * (1.0 + rules.power_atk_weight * definition.atk) \
		* (definition.ini / rules.power_ini_divisor)
	if definition.is_ranged():
		offense *= rules.power_ranged_factor
	for trait_id: StringName in definition.traits:
		offense *= float(rules.power_trait_factors.get(trait_id, 1.0))
	var defense := definition.hp * (1.0 + rules.power_def_weight * definition.def)
	var ability_f := 1.0 + rules.power_ability_weight * definition.abilities.size()
	return roundi(rules.power_scale * sqrt(offense * defense) * ability_f)


## Power of a stack, scaled by its total HP (so a wounded stack counts less). 0 when dead. `gear` is the player's, for
## the banner; null for enemies.
static func stack_power(stack: StackState, rules: RulesConfig, gear: GearState = null) -> float:
	if stack == null or stack.type == null:
		push_error("PowerRating.stack_power: needs a stack with a unit type")
		return 0.0
	if stack.is_dead():
		return 0.0
	var definition := stack.type if gear == null else gear.raise_army_type(stack.type)
	return creature_power(definition, rules) * float(stack.get_total_hp()) / float(stack.type.hp)


## Power of a champion with `slotted_cards` cards in its slots (a wounded champion counts less).
static func champion_power(champion: StackState, slotted_cards: int, rules: RulesConfig,
		gear: GearState = null) -> float:
	if slotted_cards < 0:
		push_error("PowerRating.champion_power: slotted_cards must not be negative (got %d)" % slotted_cards)
		return 0.0
	if champion == null or rules == null:
		push_error("PowerRating.champion_power: needs a champion and rules")
		return 0.0
	return stack_power(champion, rules, gear) * (1.0 + rules.power_champion_slot_weight * slotted_cards)


## The commander's own unit power: creature formula on its stat block, scaled by current_hp / type.hp
## (so levels and gear that raise max HP add power once healed, and a hurt commander counts less). 0 at 0 HP.
static func commander_power(commander: CommanderState, rules: RulesConfig) -> float:
	if commander == null or commander.type == null:
		push_error("PowerRating.commander_power: needs a commander with a stat block")
		return 0.0
	if commander.current_hp <= 0:
		return 0.0
	return creature_power(commander.gear.raise_commander_type(commander.type), rules) \
		* float(commander.current_hp) / float(commander.type.hp)


## The multiplier bonus the commander's skills and deck give the army. A tier below 1 (an empty deck)
## adds nothing.
static func hero_bonus(commander: CommanderState, average_card_tier: float, rules: RulesConfig) -> float:
	if commander == null or rules == null:
		push_error("PowerRating.hero_bonus: needs a commander and rules")
		return 0.0
	return rules.hero_bonus_sp_kn_weight * (commander.get_spell_power() + commander.get_knowledge()) \
		+ rules.hero_bonus_level_weight * commander.level \
		+ rules.hero_bonus_skill_weight * commander.skills.learned.size() \
		+ rules.hero_bonus_tier_weight * maxf(0.0, average_card_tier - 1.0)


## Whole player army. `slotted_by_champion`: champion type id -> number of slotted cards (missing = 0).
static func army_power(army: Army, commander: CommanderState, average_card_tier: float,
		slotted_by_champion: Dictionary[StringName, int], rules: RulesConfig) -> float:
	if army == null or commander == null or rules == null:
		push_error("PowerRating.army_power: needs an army, a commander and rules")
		return 0.0
	var units := stacks_power(army.stacks, rules, commander.gear)
	for champion in army.champions:
		units += champion_power(champion, int(slotted_by_champion.get(champion.type.id, 0)), rules, commander.gear)
	return units * (1.0 + hero_bonus(commander, average_card_tier, rules)) + commander_power(commander, rules)


## Sum of stack_power for a list of stacks (an enemy group has no commander).
static func stacks_power(stacks: Array[StackState], rules: RulesConfig, gear: GearState = null) -> float:
	var total := 0.0
	for stack in stacks:
		total += stack_power(stack, rules, gear)
	return total


## THREAT_* from enemy_power / player_power, thresholds in RulesConfig.
## A player with no power faces Deadly unless the enemy has none either (then Weak).
static func threat_label(enemy_power: float, player_power: float, rules: RulesConfig) -> StringName:
	if player_power <= 0.0:
		return THREAT_DEADLY if enemy_power > 0.0 else THREAT_WEAK
	var ratio := enemy_power / player_power
	if ratio < rules.threat_weak_below:
		return THREAT_WEAK
	if ratio < rules.threat_even_below:
		return THREAT_EVEN
	if ratio < rules.threat_strong_below:
		return THREAT_STRONG
	return THREAT_DEADLY
