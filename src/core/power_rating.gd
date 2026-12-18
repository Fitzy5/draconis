class_name PowerRating
extends RefCounted
## Army strength as one number (ROADMAP 4b.4.8), for auto combat (4b.4.9), overworld threat labels
## and XP (4b.4.11). Stateless; every weight comes from RulesConfig (data/rules/, added in M9-T4).
##   offense        = avg(DMG) * (1 + atk_w * ATK) * (INI / ini_divisor) * ranged_f * trait_f
##   defense        = HP * (1 + def_w * DEF)
##   creature_power = round(scale * sqrt(offense * defense) * (1 + ability_w * abilities))
##   stack_power    = creature_power * total_HP / HP                   (wounded stacks count less)
##   champion_power = creature_power * (1 + slot_w * slotted cards)
##   hero_bonus     = sp_kn_w * (SP + KN) + level_w * level + tier_w * (average card tier - 1)
##   army_power     = (sum stack_power + sum champion_power) * (1 + hero_bonus) + commander unit power
## New: there is no v1 equivalent.

const THREAT_WEAK := &"weak"
const THREAT_EVEN := &"even"
const THREAT_STRONG := &"strong"
const THREAT_DEADLY := &"deadly"


## Power of one creature of this type at full HP.
static func creature_power(definition: UnitTypeData, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.creature_power (done in M9-T4) %s %s" % [definition, rules])
	return 0


## Power of a stack, scaled by its total HP (so a wounded stack counts less).
static func stack_power(stack: StackState, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.stack_power (done in M9-T4) %s %s" % [stack, rules])
	return 0.0


## Power of a champion with `slotted_cards` cards in its slots.
static func champion_power(champion: StackState, slotted_cards: int, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.champion_power (done in M9-T4) %s %d %s" % [champion, slotted_cards, rules])
	return 0.0


## The commander's own unit power (creature formula on its stat block at current HP).
static func commander_power(commander: CommanderState, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.commander_power (done in M9-T4) %s %s" % [commander, rules])
	return 0.0


## The multiplier bonus the commander's skills and deck give the army.
static func hero_bonus(commander: CommanderState, average_card_tier: float, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.hero_bonus (done in M9-T4) %s %f %s" % [commander, average_card_tier, rules])
	return 0.0


## Whole player army. `slotted_by_champion`: champion type id -> number of slotted cards.
static func army_power(army: Army, commander: CommanderState, average_card_tier: float,
		slotted_by_champion: Dictionary[StringName, int], rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.army_power (done in M9-T4) %s %s %f %s %s" % [army, commander, average_card_tier, slotted_by_champion, rules])
	return 0.0


## Sum of stack_power for a list of stacks (an enemy group has no commander).
static func stacks_power(stacks: Array[StackState], rules: RulesConfig) -> float:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.stacks_power (done in M9-T4) %d stacks %s" % [stacks.size(), rules])
	return 0.0


## THREAT_* from enemy_power / player_power, thresholds in RulesConfig.
static func threat_label(enemy_power: float, player_power: float, rules: RulesConfig) -> StringName:
	# STUB M9-T1 -> M9-T4
	push_error("STUB M9-T1: PowerRating.threat_label (done in M9-T4) %f %f %s" % [enemy_power, player_power, rules])
	return THREAT_DEADLY
