extends GutTest
# M9-T4: power rating (ROADMAP 4b.4.8). Every expected number below is worked out by hand from:
#   offense        = avg(DMG) * (1 + 0.05 * ATK) * (INI / 10) * ranged_f(1.4) * trait_f(flying 1.2, multi_strike 1.3)
#   defense        = HP / (1 - physical resistance / 100)
#   creature_power = round(10 * sqrt(offense * defense) * (1 + 0.1 * abilities))
#   stack_power    = creature_power * total_HP / HP
#   champion_power = stack_power * (1 + 0.1 * slotted cards)
#   commander      = creature_power * sqrt(max_hp / type.hp) * current_hp / max_hp
#   hero_bonus     = 0.01 * (SP + KN) + 0.03 * abilities + 0.05 * (avg card tier - 1)
#   army_power     = combine(stacks, champions) * (1 + hero_bonus) + commander
#   combine        = plain sum with exponent 1, which all tests but its own use
# Stat blocks are the 4b.5 roster numbers (the data files come in M9-T5, so the types are built here).
# The weights are fixed in before_each, so that a new fit of the numbers in data/ (tools/fit_power.py) changes no test.

const RULES_PATH := "res://data/rules/default_rules.tres"
const EPS := 0.001

var rules: RulesConfig


func before_each():
	rules = load(RULES_PATH).duplicate()
	rules.power_combine_exponent = 1.0
	rules.hero_bonus_sp_kn_weight = 0.01
	rules.hero_bonus_skill_weight = 0.03
	rules.hero_bonus_tier_weight = 0.05
	rules.threat_weak_below = 0.5
	rules.threat_even_below = 0.9
	rules.threat_strong_below = 1.3


func _type(id: StringName, hp: int, atk: int, resistance: int, dmg_min: int, dmg_max: int, ini: int,
		kind: StringName = Ids.UNIT_KIND_CREATURE) -> UnitTypeData:
	var t := UnitTypeData.new()
	t.id = id
	t.display_name = String(id).capitalize()
	t.kind = kind
	t.hp = hp
	t.atk = atk
	t.add_physical_resistance(resistance)
	t.dmg_min = dmg_min
	t.dmg_max = dmg_max
	t.ini = ini
	t.mov = 4
	return t


func _ability(id: StringName) -> AbilityData:
	var a := AbilityData.new()
	a.id = id
	return a


# Swordsman: 12 HP, ATK 5, resistance 26, DMG 2-4, INI 8, melee, 1 ability (Shield Wall, lesser).
# offense = 3 * 1.25 * 0.8 = 3.0; defense = 12 / 0.74 = 16.216; sqrt(48.649) = 6.9749
# power = round(10 * 6.9749 * 1.1) = round(76.724) = 77
func _swordsman() -> UnitTypeData:
	var t := _type(&"swordsman", 12, 5, 26, 2, 4, 8)
	t.abilities.append(_ability(&"shield_wall_lesser"))
	return t


# Bowman: 8 HP, ATK 6, resistance 13, DMG 2-3, INI 9, RNG 8 / 10 shots, no ability.
# offense = 2.5 * 1.3 * 0.9 * 1.4 = 4.095; defense = 8 / 0.87 = 9.195; sqrt(37.655) = 6.1364
# power = round(61.364) = 61
func _bowman() -> UnitTypeData:
	var t := _type(&"bowman", 8, 6, 13, 2, 3, 9)
	t.attack_range = 8
	t.shots = 10
	return t


# Hydra: 140 HP, ATK 15, resistance 41, DMG 18-26, INI 6, multi_strike + no_retaliation (no factor listed = 1.0).
# offense = 22 * 1.75 * 0.6 * 1.3 = 30.03; defense = 140 / 0.59 = 237.29; sqrt(7125.8) = 84.415
# power = round(844.15) = 844
func _hydra() -> UnitTypeData:
	var t := _type(&"hydra", 140, 15, 41, 18, 26, 6)
	t.size = 3
	t.traits = [Ids.TRAIT_MULTI_STRIKE, Ids.TRAIT_NO_RETALIATION]
	return t


# Dragon: 220 HP, ATK 20, resistance 47, DMG 30-45, INI 11, flying, 1 ability (Fire Breath).
# offense = 37.5 * 2.0 * 1.1 * 1.2 = 99; defense = 220 / 0.53 = 415.09; sqrt(41094) = 202.717
# power = round(2027.17 * 1.1) = round(2229.9) = 2230
func _dragon() -> UnitTypeData:
	var t := _type(&"dragon", 220, 20, 47, 30, 45, 11)
	t.size = 3
	t.element = Ids.DAMAGE_FIRE
	t.traits = [Ids.TRAIT_FLYING]
	t.abilities.append(_ability(&"fire_breath"))
	return t


# Knight champion: 110 HP, ATK 12, resistance 41, DMG 10-14, INI 8, Shield Wall.
# offense = 12 * 1.6 * 0.8 = 15.36; defense = 110 / 0.59 = 186.44; sqrt(2863.7) = 53.514
# power = round(535.14 * 1.1) = round(588.65) = 589
func _knight() -> UnitTypeData:
	var t := _type(&"knight", 110, 12, 41, 10, 14, 8, Ids.UNIT_KIND_CHAMPION)
	t.abilities.append(_ability(&"shield_wall"))
	return t


# Commander (4b.4.5): 250 HP, ATK 4, resistance 17, DMG 4-8, INI 9, no abilities.
# offense = 6 * 1.2 * 0.9 = 6.48; defense = 250 / 0.83 = 301.2; sqrt(1951.8) = 44.179
# power = round(442.79) = 442
func _commander(current_hp: int = 250, level: int = 1, sp: int = 2, kn: int = 2) -> CommanderState:
	var c := CommanderState.new()
	c.type = _type(&"commander", 250, 4, 17, 4, 8, 9, Ids.UNIT_KIND_COMMANDER)
	c.current_hp = current_hp
	c.level = level
	c.spell_power = sp
	c.knowledge = kn
	return c


func _stack(t: UnitTypeData, count: int, side: StringName = Ids.SIDE_HERO) -> StackState:
	return StackState.from_type(1, t, side, count)


# --- Data -----------------------------------------------------------------------------------------

func test_the_numbers_in_data_are_usable():
	assert_eq((load(RULES_PATH) as RulesConfig).validate(), PackedStringArray(), "default_rules.tres is valid")


func test_validate_reports_missing_and_bad_power_weights():
	var bad: RulesConfig = rules.duplicate()
	bad.power_scale = 0.0
	bad.power_ini_divisor = 0.0
	bad.threat_even_below = 2.0
	bad.power_trait_factors = {&"swimming": 1.1}
	var text := "\n".join(bad.validate())
	assert_string_contains(text, "power_scale")
	assert_string_contains(text, "power_ini_divisor")
	assert_string_contains(text, "threat thresholds must rise")
	assert_string_contains(text, "unknown trait 'swimming'")


# --- Creature power: 4 roster types ---------------------------------------------------------------

func test_creature_power_swordsman():
	assert_eq(PowerRating.creature_power(_swordsman(), rules), 77)


func test_creature_power_bowman_ranged():
	assert_eq(PowerRating.creature_power(_bowman(), rules), 61)


func test_creature_power_hydra_multi_strike():
	assert_eq(PowerRating.creature_power(_hydra(), rules), 844)


func test_creature_power_dragon_flying_with_ability():
	assert_eq(PowerRating.creature_power(_dragon(), rules), 2230)


func test_abilities_add_ten_percent_each():
	# Swordsman with no ability: round(69.714) = 70 (the "about 70" in 4b.4.8).
	var t := _swordsman()
	t.abilities.clear()
	assert_eq(PowerRating.creature_power(t, rules), 70)
	# Dragon without Fire Breath: round(2027.17) = 2027.
	var d := _dragon()
	d.abilities.clear()
	assert_eq(PowerRating.creature_power(d, rules), 2027)


func test_flying_and_multi_strike_multiply_together():
	# Hydra with flying too: offense = 30.03 * 1.2 = 36.036; sqrt(36.036 * 237.29) = 92.472 -> 925.
	var t := _hydra()
	t.traits.append(Ids.TRAIT_FLYING)
	assert_eq(PowerRating.creature_power(t, rules), 925)


# --- Stack power ----------------------------------------------------------------------------------

func test_full_stack_power_is_count_times_creature_power():
	assert_almost_eq(PowerRating.stack_power(_stack(_swordsman(), 30), rules), 2310.0, EPS, "77 * 30")
	assert_almost_eq(PowerRating.stack_power(_stack(_bowman(), 20), rules), 1220.0, EPS, "61 * 20")
	assert_almost_eq(PowerRating.stack_power(_stack(_dragon(), 2), rules), 4460.0, EPS, "2230 * 2")


func test_wounded_stack_counts_less():
	# 30 Swordsmen = 360 HP; 20 damage -> 340 HP (29 creatures, top one at 8). 77 * 340 / 12 = 2181.667
	var s := _stack(_swordsman(), 30)
	s.take_damage(20)
	assert_eq(s.count, 29)
	assert_almost_eq(PowerRating.stack_power(s, rules), 2181.667, EPS)
	assert_lt(PowerRating.stack_power(s, rules), 2310.0)
	# One Hydra at 70 of 140 HP: 844 * 70 / 140 = 422.0
	var h := _stack(_hydra(), 1)
	h.take_damage(70)
	assert_almost_eq(PowerRating.stack_power(h, rules), 422.0, EPS)


func test_dead_stack_has_no_power():
	var s := _stack(_bowman(), 3)
	s.take_damage(1000)
	assert_true(s.is_dead())
	assert_almost_eq(PowerRating.stack_power(s, rules), 0.0, EPS)


func test_stacks_power_sums_an_enemy_group():
	# 1 Hydra (844) + 10 Swordsmen (770) = 1614
	var group: Array[StackState] = [_stack(_hydra(), 1, Ids.SIDE_ENEMY), _stack(_swordsman(), 10, Ids.SIDE_ENEMY)]
	assert_almost_eq(PowerRating.stacks_power(group, rules), 1614.0, EPS)
	var empty: Array[StackState] = []
	assert_almost_eq(PowerRating.stacks_power(empty, rules), 0.0, EPS)


# --- Champions ------------------------------------------------------------------------------------

func test_champion_power_with_slotted_cards():
	var knight := _stack(_knight(), 1)
	assert_almost_eq(PowerRating.champion_power(knight, 0, rules), 589.0, EPS)
	assert_almost_eq(PowerRating.champion_power(knight, 2, rules), 706.8, EPS, "589 * 1.2")


func test_wounded_champion_counts_less():
	# Knight at 55 of 110 HP with 1 card: 589 * 0.5 * 1.1 = 323.95
	var knight := _stack(_knight(), 1)
	knight.take_damage(55)
	assert_almost_eq(PowerRating.champion_power(knight, 1, rules), 323.95, EPS)


# --- Commander ------------------------------------------------------------------------------------

func test_commander_power_at_full_hp():
	assert_almost_eq(PowerRating.commander_power(_commander(), rules), 442.0, EPS)


func test_commander_power_scales_with_current_hp():
	assert_almost_eq(PowerRating.commander_power(_commander(125), rules), 221.0, EPS, "442 * 125 / 250")
	# A level-3 commander has 290 HP at most: 442 * sqrt(290 / 250) = 476.049, and half of it at 145 HP.
	assert_almost_eq(PowerRating.commander_power(_commander(290, 3), rules), 476.049, EPS)
	assert_almost_eq(PowerRating.commander_power(_commander(145, 3), rules), 238.024, EPS)
	assert_almost_eq(PowerRating.commander_power(_commander(0), rules), 0.0, EPS)


func test_hero_bonus():
	# SP 2, KN 2, tier 1.5: 0.01 * 4 + 0.05 * 0.5 = 0.065
	assert_almost_eq(PowerRating.hero_bonus(_commander(), 1.5, rules), 0.065, EPS)
	# SP 5, KN 4, tier 2.0: 0.09 + 0.05 = 0.14. The level itself adds nothing.
	assert_almost_eq(PowerRating.hero_bonus(_commander(250, 6, 5, 4), 2.0, rules), 0.14, EPS)
	# An empty deck (tier 0) adds nothing for cards: 0.04
	assert_almost_eq(PowerRating.hero_bonus(_commander(), 0.0, rules), 0.04, EPS)


# --- Army -----------------------------------------------------------------------------------------

func test_army_power_hand_calculated():
	# 30 Swordsmen (2310) + 20 Bowmen (1220) + Knight with 2 cards (706.8) = 4236.8
	# * (1 + 0.065) = 4512.192, + commander 442 = 4954.192
	var army := Army.new()
	assert_true(army.add_creatures(_swordsman(), 30, rules))
	assert_true(army.add_creatures(_bowman(), 20, rules))
	assert_true(army.add_champion(_knight()))
	var slots: Dictionary[StringName, int] = {&"knight": 2}
	assert_almost_eq(PowerRating.army_power(army, _commander(), 1.5, slots, rules), 4954.192, EPS)


func test_army_power_counts_wounds_and_missing_slots_as_zero():
	# Swordsmen down to 340 HP (2181.667) + Knight, no slots entry (589) = 2770.667
	# * 1.065 = 2950.76, + commander at 125 HP (221.0) = 3171.76
	var army := Army.new()
	army.add_creatures(_swordsman(), 30, rules)
	army.add_champion(_knight())
	army.find_stack(&"swordsman").take_damage(20)
	var slots: Dictionary[StringName, int] = {}
	assert_almost_eq(PowerRating.army_power(army, _commander(125), 1.5, slots, rules), 3171.76, EPS)


func test_many_small_stacks_count_less_than_one_big_one():
	# With exponent 2 the powers 770 and 844 make sqrt(770^2 + 844^2) = 1142.469; one stack alone keeps its power.
	rules.power_combine_exponent = 2.0
	var hydra := _stack(_hydra(), 1, Ids.SIDE_ENEMY)
	assert_almost_eq(PowerRating.group_power([_stack(_swordsman(), 10, Ids.SIDE_ENEMY), hydra], rules), 1142.469, EPS)
	assert_almost_eq(PowerRating.group_power([hydra], rules), 844.0, EPS)
	var army := Army.new()
	army.add_creatures(_swordsman(), 10, rules)
	army.add_creatures(_hydra(), 1, rules)
	var none: Dictionary[StringName, int] = {}
	assert_almost_eq(PowerRating.army_power(army, _commander(0), 0.0, none, rules), 1142.469 * 1.04, EPS, "the army too")


func test_the_measured_factor_changes_the_power_but_not_what_the_stats_say():
	var bowman := _bowman()
	bowman.power_factor = 2.0
	assert_eq(PowerRating.creature_power(bowman, rules), 123, "round(61.364 * 2)")
	assert_almost_eq(PowerRating.stat_power(bowman, rules), 61.364, EPS, "BattleAI goes by this")


func test_29_swordsmen_about_one_dragon():
	# 4b.4.8: "roughly 32 Swordsmen = 1 Dragon" (with abilities: 2230 / 77 = 29).
	var swordsmen := PowerRating.stack_power(_stack(_swordsman(), 29), rules)
	var dragon := PowerRating.stack_power(_stack(_dragon(), 1), rules)
	assert_almost_eq(swordsmen / dragon, 1.0, 0.01)


# --- Threat labels --------------------------------------------------------------------------------

func test_threat_labels_follow_thresholds():
	assert_eq(PowerRating.threat_label(40.0, 100.0, rules), PowerRating.THREAT_WEAK)
	assert_eq(PowerRating.threat_label(50.0, 100.0, rules), PowerRating.THREAT_EVEN, "0.5 is not under 0.5")
	assert_eq(PowerRating.threat_label(89.0, 100.0, rules), PowerRating.THREAT_EVEN)
	assert_eq(PowerRating.threat_label(90.0, 100.0, rules), PowerRating.THREAT_STRONG)
	assert_eq(PowerRating.threat_label(129.0, 100.0, rules), PowerRating.THREAT_STRONG)
	assert_eq(PowerRating.threat_label(130.0, 100.0, rules), PowerRating.THREAT_DEADLY)


func test_threat_label_with_no_player_power():
	assert_eq(PowerRating.threat_label(10.0, 0.0, rules), PowerRating.THREAT_DEADLY)
	assert_eq(PowerRating.threat_label(0.0, 0.0, rules), PowerRating.THREAT_WEAK)


# --- Weights come from data -----------------------------------------------------------------------

func test_changing_weights_in_rules_changes_power():
	var custom: RulesConfig = rules.duplicate()
	custom.power_scale = 20.0
	assert_eq(PowerRating.creature_power(_bowman(), custom), 123, "round(122.727)")
	custom = rules.duplicate()
	custom.power_ranged_factor = 1.0
	# Bowman offense 2.925: sqrt(2.925 * 9.195) = 5.1861 -> 52
	assert_eq(PowerRating.creature_power(_bowman(), custom), 52)
	custom = rules.duplicate()
	custom.power_trait_factors = {Ids.TRAIT_FLYING: 1.0}
	# Dragon offense 82.5: sqrt(82.5 * 415.09) = 185.06 -> round(1850.6 * 1.1) = 2036
	assert_eq(PowerRating.creature_power(_dragon(), custom), 2036)
	custom = rules.duplicate()
	custom.power_champion_slot_weight = 0.5
	assert_almost_eq(PowerRating.champion_power(_stack(_knight(), 1), 2, custom), 1178.0, EPS, "589 * 2")
	custom = rules.duplicate()
	custom.threat_weak_below = 0.1
	assert_eq(PowerRating.threat_label(40.0, 100.0, custom), PowerRating.THREAT_EVEN)
