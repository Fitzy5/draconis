class_name PowerRating
extends RefCounted
## Army strength as one number (ROADMAP 4b.4.8), for auto combat (4b.4.9), overworld threat labels
## and XP (4b.4.11). Stateless; every weight comes from RulesConfig (data/rules/default_rules.tres).
##   offense        = avg(DMG) * (1 + atk_w * ATK) * (INI / ini_divisor) * ranged_f * trait_f
##   defense        = HP / (part of physical damage that gets through, the average of its three types, at least min_through)
##   stat_power     = scale * sqrt(offense * defense) * (1 + ability_w * abilities)
##   creature_power = round(stat_power * power_factor)                 (power_factor: per unit, measured in battles)
##   stack_power    = creature_power * total_HP / HP                   (wounded stacks count less)
##                    * what the damage, the element and the attack shape from its traits add
##   champion_power = stack_power of the champion (count 1) * (1 + slot_w * slotted cards)
##   commander      = creature_power of its stat block with its maximum HP * current_hp / maximum HP     (gear included)
##   hero_bonus     = sp_kn_w * (SP + KN) + skill_w * learned abilities + tier_w * (average card tier - 1)
##   combine(p...)  = (p1^c + p2^c + ...)^(1/c)                        (c = combine exponent, a little above 1)
##   army_power     = combine(stack powers, champion powers) * (1 + hero_bonus) + commander unit power
##   group_power    = combine(stack powers)                            (an enemy group)
## combine: the same creatures in one big stack win more often than spread over many small ones, which fall one by one.
## The numbers were fitted to about 15,000 simulated battles so that equal powers win half of the time (docs/balance.md).
## Items, banner and passives count: army_power rates the player's units with their raised stats (BaseStats), and in a
## battle they already have them. Of the champions only the strongest that fit the hero places count (4d.6).

const THREAT_WEAK := &"weak"
const THREAT_EVEN := &"even"
const THREAT_STRONG := &"strong"
const THREAT_DEADLY := &"deadly"


## Power of one creature of this type at full HP (base stats, no battle modifiers).
static func creature_power(definition: UnitTypeData, rules: RulesConfig) -> int:
	var power := stat_power(definition, rules)
	return roundi(power * definition.power_factor) if definition != null else 0


## What the stats alone say one creature is worth, without its measured power_factor. BattleAI compares hits with it.
static func stat_power(definition: UnitTypeData, rules: RulesConfig) -> float:
	if definition == null or rules == null:
		push_error("PowerRating.stat_power: needs a unit type and rules")
		return 0.0
	var avg_dmg := (definition.dmg_min + definition.dmg_max) / 2.0
	var offense := avg_dmg * (1.0 + rules.power_atk_weight * definition.atk) \
		* (definition.ini / rules.power_ini_divisor)
	if definition.is_ranged():
		offense *= rules.power_ranged_factor
	for trait_id: StringName in definition.traits:
		offense *= float(rules.power_trait_factors.get(trait_id, 1.0))
	var through := 0.0
	for damage_type in Ids.PHYSICAL_TYPES:
		through += maxf(rules.power_min_through, Damage.part_through(definition.get_resistance(damage_type)))
	var defense := definition.hp * Ids.PHYSICAL_TYPES.size() / through
	var ability_f := 1.0 + rules.power_ability_weight * definition.abilities.size()
	return rules.power_scale * sqrt(offense * defense) * ability_f


## Power of a stack as it is, scaled by its total HP (so a wounded stack counts less). 0 when dead.
static func stack_power(stack: StackState, rules: RulesConfig) -> float:
	if stack == null or stack.type == null:
		push_error("PowerRating.stack_power: needs a stack with a unit type")
		return 0.0
	if stack.is_dead():
		return 0.0
	return creature_power(stack.type, rules) * _training(stack, rules) * float(stack.get_total_hp()) / float(stack.type.hp)


## What the traits a stat block does not show, element, shape and damage, make of a stack's power. An element from its nature is
## in its power_factor already.
static func _training(stack: StackState, rules: RulesConfig) -> float:
	var factor := rules.power_shape_factor if stack.get_shape(rules) != &"" else 1.0
	var natural := rules.element_share if stack.type.element != &"" else 0.0
	factor *= sqrt(1.0 + UnitTraits.total(stack, UnitTraitData.EFFECT_DAMAGE, rules) / 100.0)
	return factor * sqrt((1.0 + stack.get_element_share(rules)) / (1.0 + natural))


## Power of a champion with `slotted_cards` cards in its slots (a wounded champion counts less).
static func champion_power(champion: StackState, slotted_cards: int, rules: RulesConfig) -> float:
	if slotted_cards < 0:
		push_error("PowerRating.champion_power: slotted_cards must not be negative (got %d)" % slotted_cards)
		return 0.0
	if champion == null or rules == null:
		push_error("PowerRating.champion_power: needs a champion and rules")
		return 0.0
	return stack_power(champion, rules) * (1.0 + rules.power_champion_slot_weight * slotted_cards)


## The commander's own unit power: creature formula with its real maximum HP (levels and gear raise it), scaled by the
## share of it that is left, so a hurt commander counts less. 0 at 0 HP.
## `hp` replaces current_hp during a battle, where the commander's HP is in its stack.
static func commander_power(commander: CommanderState, rules: RulesConfig, hp: int = -1) -> float:
	if commander == null or commander.type == null:
		push_error("PowerRating.commander_power: needs a commander with a stat block")
		return 0.0
	if hp < 0:
		hp = commander.current_hp
	if hp <= 0:
		return 0.0
	var max_hp := commander.get_max_hp(rules)
	return creature_power(BaseStats.raise(commander.type, commander), rules) \
		* sqrt(float(max_hp) / commander.type.hp) * hp / max_hp


## The multiplier bonus the commander's skills and deck give the army. A tier below 1 (an empty deck)
## adds nothing.
static func hero_bonus(commander: CommanderState, average_card_tier: float, rules: RulesConfig) -> float:
	if commander == null or rules == null:
		push_error("PowerRating.hero_bonus: needs a commander and rules")
		return 0.0
	return rules.hero_bonus_sp_kn_weight * (commander.get_spell_power() + commander.get_knowledge()) \
		+ rules.hero_bonus_skill_weight * commander.skills.learned.size() \
		+ rules.hero_bonus_tier_weight * maxf(0.0, average_card_tier - 1.0)


## Whole player army, for a battle in `arena`: every stack, and the strongest champions that fit the hero places there.
## `slotted_by_champion`: champion type id -> number of slotted cards (missing = 0). `allies`: stacks that friendly
## factions send to that battle (FactionAllies).
static func army_power(army: Army, commander: CommanderState, average_card_tier: float,
		slotted_by_champion: Dictionary[StringName, int], rules: RulesConfig,
		arena: StringName = Ids.ARENA_OVERWORLD, allies: Array[StackState] = []) -> float:
	if army == null or commander == null or rules == null:
		push_error("PowerRating.army_power: needs an army, a commander and rules")
		return 0.0
	var units: Array[float] = []
	for stack: StackState in army.stacks + allies:
		units.append(stack_power(BaseStats.make_unit(stack, commander, rules), rules))
	var heroes: Array[float] = []
	for champion in army.champions:
		heroes.append(champion_power(BaseStats.make_unit(champion, commander, rules),
			int(slotted_by_champion.get(champion.type.id, 0)), rules))
	heroes.sort()
	heroes.reverse()
	units.append_array(heroes.slice(0, commander.get_hero_places(arena, rules)))
	return combine(units, rules) * (1.0 + hero_bonus(commander, average_card_tier, rules)) + commander_power(commander, rules)


## Power of units that fight together: a little less than their sum, the more so the more units share it.
static func combine(powers: Array[float], rules: RulesConfig) -> float:
	var total := 0.0
	for power in powers:
		total += pow(power, rules.power_combine_exponent)
	return pow(total, 1.0 / rules.power_combine_exponent)


## Power of an enemy group as one side of a battle (it has no commander).
static func group_power(stacks: Array[StackState], rules: RulesConfig) -> float:
	var powers: Array[float] = []
	for stack in stacks:
		powers.append(stack_power(stack, rules))
	return combine(powers, rules)


## Plain sum of stack_power, for shares and for creatures that are killed one by one. For who wins, see group_power.
static func stacks_power(stacks: Array[StackState], rules: RulesConfig) -> float:
	var total := 0.0
	for stack in stacks:
		total += stack_power(stack, rules)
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
