extends GutTest
# M9-T3: stack damage, retaliation and ranged shots (ROADMAP 4b.4.2).
#   base   = count * roll (roll in [DMG_MIN, DMG_MAX])
#   mod    = clamp(1 + 0.05 * (ATK - DEF), 0.3, 3.0)
#   damage = max(1, round(base * mod * resist * ranged_mult * pct_mods * crit))
# Numbers come from data/rules/default_rules.tres. Hand-calculated cases use DMG_MIN == DMG_MAX so the
# damage roll is fixed, and force the 5% crit roll off (or on) with a copy of the rules. Every case still
# runs through a seeded Rng, and one case checks a real damage range against a replayed seed.

const SEED := 9301


var _rules: RulesConfig ## Default rules, crit never happens.
var _crit_rules: RulesConfig ## Default rules, crit always happens.


func before_each():
	var base: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	_rules = base.duplicate()
	_rules.crit_chance = 0.0
	_crit_rules = base.duplicate()
	_crit_rules.crit_chance = 1.0


func _rng() -> Rng:
	var rng := Rng.new()
	rng.set_seed(SEED)
	return rng


func _type(id: StringName, atk: int = 5, def: int = 5, dmg: int = 3, hp: int = 10) -> UnitTypeData:
	var t := UnitTypeData.new()
	t.id = id
	t.display_name = String(id).capitalize()
	t.hp = hp
	t.atk = atk
	t.def = def
	t.dmg_min = dmg
	t.dmg_max = dmg
	t.ini = 8
	t.mov = 4
	t.tier = 1
	t.gold_cost = 10
	t.weekly_growth = 5
	return t


func _ranged_type(id: StringName, attack_range: int = 6, shots: int = 10, dmg: int = 3) -> UnitTypeData:
	var t := _type(id, 5, 5, dmg)
	t.attack_range = attack_range
	t.shots = shots
	return t


func _stack(t: UnitTypeData, count: int, side: StringName = Ids.SIDE_HERO) -> StackState:
	return StackState.from_type(1 if side == Ids.SIDE_HERO else 2, t, side, count)


func _enemy(count: int = 50, def: int = 5, hp: int = 10) -> StackState:
	return _stack(_type(&"goblin", 5, def, 3, hp), count, Ids.SIDE_ENEMY)


func _amount(attacker: StackState, target: StackState, distance: int = 1, adjacent: bool = false,
		pct: float = 1.0, rules: RulesConfig = null) -> int:
	var r := rules if rules != null else _rules
	return Damage.roll_stack_attack(attacker, target, distance, adjacent, pct, _rng(), r).amount


# --- Data -----------------------------------------------------------------------------------------

func test_rules_file_has_the_stack_numbers():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	assert_almost_eq(rules.stack_atk_weight, 0.05, 0.0001)
	assert_almost_eq(rules.stack_mod_min, 0.3, 0.0001)
	assert_almost_eq(rules.stack_mod_max, 3.0, 0.0001)
	assert_almost_eq(rules.long_range_multiplier, 0.5, 0.0001)
	assert_almost_eq(rules.shooter_adjacent_multiplier, 0.5, 0.0001)
	assert_eq(" | ".join(rules.validate()), "")


func test_rules_reject_inverted_stack_mod_clamp():
	var rules: RulesConfig = _rules.duplicate()
	rules.stack_mod_min = 3.0
	rules.stack_mod_max = 0.3
	assert_string_contains(" | ".join(rules.validate()), "stack_mod_min")


# --- Hand-calculated cases ------------------------------------------------------------------------

func test_case_01_equal_atk_def_is_count_times_roll():
	# 10 * 3 * mod 1.0 = 30
	assert_eq(_amount(_stack(_type(&"swordsman", 5), 10), _enemy(50, 5)), 30)


func test_case_02_atk_advantage_adds_five_percent_per_point():
	# ATK 10 vs DEF 4: mod = 1 + 0.05 * 6 = 1.3; 10 * 3 * 1.3 = 39
	assert_almost_eq(Damage.stack_attack_mod(10, 4, _rules), 1.3, 0.0001)
	assert_eq(_amount(_stack(_type(&"swordsman", 10), 10), _enemy(50, 4)), 39)


func test_case_03_mod_clamps_at_0_3():
	# ATK 0 vs DEF 20: 1 - 1.0 = 0.0 -> clamped to 0.3; 10 * 3 * 0.3 = 9
	assert_almost_eq(Damage.stack_attack_mod(0, 20, _rules), 0.3, 0.0001)
	assert_almost_eq(Damage.stack_attack_mod(0, 100, _rules), 0.3, 0.0001)
	assert_eq(_amount(_stack(_type(&"swordsman", 0), 10), _enemy(50, 20)), 9)


func test_case_04_mod_clamps_at_3_0():
	# ATK 60 vs DEF 0: 1 + 3.0 = 4.0 -> clamped to 3.0; 10 * 3 * 3.0 = 90
	assert_almost_eq(Damage.stack_attack_mod(60, 0, _rules), 3.0, 0.0001)
	assert_almost_eq(Damage.stack_attack_mod(40, 0, _rules), 3.0, 0.0001, "exactly 1 + 2.0")
	assert_eq(_amount(_stack(_type(&"swordsman", 60), 10), _enemy(50, 0)), 90)


func test_case_05_shot_within_range_is_full_damage():
	# RNG 6, distance 6: 10 * 3 = 30
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, 6, false, _rules), 1.0, 0.0001)
	assert_eq(_amount(bowmen, _enemy(), 6), 30)


func test_case_06_shot_beyond_range_is_half():
	# RNG 6, distance 7: 10 * 3 * 0.5 = 15
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, 7, false, _rules), 0.5, 0.0001)
	assert_eq(_amount(bowmen, _enemy(), 7), 15)


func test_case_07_shooter_with_adjacent_enemy_is_half():
	# distance 3 (in range), enemy next to the shooter: 10 * 3 * 0.5 = 15
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_eq(_amount(bowmen, _enemy(), 3, true), 15)
	# A shot at an adjacent target is also "enemy adjacent": same half.
	assert_eq(_amount(bowmen, _enemy(), 1, true), 15)


func test_case_08_long_range_and_adjacent_both_apply():
	# 10 * 3 * 0.5 * 0.5 = 7.5 -> round half away from zero = 8
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, 9, true, _rules), 0.25, 0.0001)
	assert_eq(_amount(bowmen, _enemy(), 9, true), 8)


func test_case_09_crit_is_one_and_a_half():
	# 10 * 3 * 1.5 = 45
	var result := Damage.roll_stack_attack(_stack(_type(&"swordsman"), 10), _enemy(), 1, false, 1.0, _rng(), _crit_rules)
	assert_true(result.crit)
	assert_true(result.hit, "stacks have no miss roll")
	assert_eq(result.amount, 45)


func test_case_10_percent_mods_multiply():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	# Battle Hymn +20%: 30 * 1.2 = 36
	assert_eq(_amount(swordsmen, _enemy(), 1, false, 1.2), 36)
	# Hymn on the attacker and Dread on it: 30 * 1.2 * 0.8 = 28.8 -> 29
	assert_eq(_amount(swordsmen, _enemy(), 1, false, 1.2 * 0.8), 29)


func test_case_11_resistance_and_weakness():
	var mages_type := _type(&"battle_mage", 5, 5, 3)
	mages_type.damage_type = Ids.DAMAGE_FIRE
	var mages := _stack(mages_type, 10)
	var resists := _enemy()
	resists.type.resistances = {Ids.DAMAGE_FIRE: 0.5}
	var weak := _enemy()
	weak.type = _type(&"mummy")
	weak.type.resistances = {Ids.DAMAGE_FIRE: 1.5, Ids.DAMAGE_PHYSICAL: 0.5}
	assert_eq(_amount(mages, resists), 15, "10 * 3 * 0.5")
	assert_eq(_amount(mages, weak), 45, "10 * 3 * 1.5; the physical resistance does not count for fire")


func test_case_12_never_below_one():
	# 1 * 1 * 0.3 = 0.3 -> round 0 -> at least 1
	var lone := _stack(_type(&"peasant", 0, 5, 1), 1)
	assert_eq(_amount(lone, _enemy(50, 20)), 1)


func test_case_13_everything_together():
	# 20 bowmen, roll 2, ATK 9 vs DEF 3 -> mod 1.3, target weak 1.5, beyond range 0.5, +20%, crit 1.5:
	# 20 * 2 * 1.3 * 1.5 * 0.5 * 1.2 * 1.5 = 70.2 -> 70
	var bowman_type := _ranged_type(&"bowman", 8, 10, 2)
	bowman_type.atk = 9
	var target := _enemy(50, 3)
	target.type.resistances = {Ids.DAMAGE_PHYSICAL: 1.5}
	var result := Damage.roll_stack_attack(_stack(bowman_type, 20), target, 10, false, 1.2, _rng(), _crit_rules)
	assert_eq(result.amount, 70)


func test_case_14_stat_modifiers_count():
	# Battle Cry +4 ATK on a 5 ATK stack vs DEF 5: mod 1.2; 10 * 3 * 1.2 = 36
	var swordsmen := _stack(_type(&"swordsman"), 10)
	swordsmen.set_modifier(&"battle_cry", Ids.STAT_ATK, 4)
	assert_eq(_amount(swordsmen, _enemy()), 36)


func test_case_15_seeded_damage_range_replays_exactly():
	# 7 creatures with DMG 2-4: the result must match the same seed's roll, then crit roll, by hand.
	var t := _type(&"skirmisher")
	t.dmg_min = 2
	t.dmg_max = 4
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	var replay := _rng()
	var roll := replay.roll(2, 4)
	var crit := replay.chance(rules.crit_chance)
	var expected := roundi(7 * roll * (rules.crit_multiplier if crit else 1.0))
	var result := Damage.roll_stack_attack(_stack(t, 7), _enemy(), 1, false, 1.0, _rng(), rules)
	assert_eq(result.amount, expected)
	assert_eq(result.crit, crit)
	assert_between(result.amount, 14, 42)


func test_rolls_use_exactly_two_numbers():
	var rng := _rng()
	Damage.roll_stack_attack(_stack(_type(&"swordsman"), 10), _enemy(), 1, false, 1.0, rng, _rules)
	var replay := _rng()
	replay.roll(3, 3)
	replay.chance(0.0)
	assert_eq(rng.get_state(), replay.get_state(), "damage roll then crit roll, nothing else")


func test_expected_damage_uses_the_middle_roll_and_no_crit():
	var t := _type(&"skirmisher")
	t.dmg_min = 2
	t.dmg_max = 4
	# 10 * 3 (middle of 2-4) * 1.0 = 30; a shot beyond range would halve it, but this is melee.
	assert_almost_eq(Damage.expected_stack_damage(_stack(t, 10), _enemy(), 1, false, 1.0, _crit_rules), 30.0, 0.0001)
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.expected_stack_damage(bowmen, _enemy(), 7, false, 1.0, _rules), 15.0, 0.0001)


func test_bad_input_is_refused_without_rolls():
	var rng := _rng()
	var before := rng.get_state()
	var dead := _enemy(1)
	dead.take_damage(100)
	assert_eq(Damage.roll_stack_attack(_stack(_type(&"swordsman"), 10), dead, 1, false, 1.0, rng, _rules).amount, 0)
	assert_push_error("target stack is dead")
	assert_eq(Damage.roll_stack_attack(_stack(_type(&"swordsman"), 10), _enemy(), 1, false, -1.0, rng, _rules).amount, 0)
	assert_push_error("pct_mods must not be negative")
	assert_eq(rng.get_state(), before)


# --- Retaliation ----------------------------------------------------------------------------------

func test_melee_target_strikes_back_with_creatures_it_has_left():
	# 10 swordsmen hit 5 goblins (50 HP) for 30: 3 die, 2 left (20 HP).
	# The 2 strike back: 2 * 3 = 6 on the swordsmen (100 HP -> 94: count 10, top_hp 4).
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var goblins := _enemy(5)
	var outcome := Damage.resolve_stack_attack(swordsmen, goblins, 1, false, 1.0, 1.0, _rng(), _rules)
	assert_true(outcome.valid)
	assert_false(outcome.was_shot)
	assert_eq(outcome.attack.amount, 30)
	assert_eq(outcome.killed, 3)
	assert_eq(goblins.count, 2)
	assert_true(outcome.retaliated)
	assert_eq(outcome.retaliation.amount, 6)
	assert_eq(outcome.retaliation_killed, 0)
	assert_eq(swordsmen.count, 10)
	assert_eq(swordsmen.top_hp, 4)
	assert_true(goblins.has_retaliated)


func test_retaliation_uses_the_defenders_percent_mods():
	# Dread on the goblins (0.8): 2 left * 3 * 0.8 = 4.8 -> 5
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var outcome := Damage.resolve_stack_attack(swordsmen, _enemy(5), 1, false, 1.0, 0.8, _rng(), _rules)
	assert_eq(outcome.retaliation.amount, 5)


func test_retaliation_only_once_until_its_own_next_turn():
	var goblins := _enemy(50)
	var first := Damage.resolve_stack_attack(_stack(_type(&"swordsman"), 10), goblins, 1, false, 1.0, 1.0, _rng(), _rules)
	var second := Damage.resolve_stack_attack(_stack(_type(&"knight"), 10), goblins, 1, false, 1.0, 1.0, _rng(), _rules)
	assert_true(first.retaliated)
	assert_false(second.retaliated, "already struck back this cycle")
	assert_eq(second.retaliation.amount, 0)
	goblins.clear_retaliation() # the goblins' own turn
	var third := Damage.resolve_stack_attack(_stack(_type(&"swordsman"), 10), goblins, 1, false, 1.0, 1.0, _rng(), _rules)
	assert_true(third.retaliated, "strikes back again after its own turn")


func test_no_retaliation_attacker_is_never_struck_back():
	var hydra_type := _type(&"hydra")
	hydra_type.traits = [Ids.TRAIT_NO_RETALIATION] as Array[StringName]
	var hydra := _stack(hydra_type, 1)
	var goblins := _enemy(50)
	for i in 3:
		goblins.clear_retaliation()
		var outcome := Damage.resolve_stack_attack(hydra, goblins, 1, false, 1.0, 1.0, _rng(), _rules)
		assert_false(outcome.retaliated)
		assert_false(goblins.has_retaliated, "a no_retaliation hit does not use up the target's strike back")
	assert_false(Damage.can_retaliate(goblins, hydra))
	assert_true(Damage.can_retaliate(goblins, _stack(_type(&"swordsman"), 1)))


func test_killed_target_does_not_strike_back():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var goblins := _enemy(2) # 20 HP, takes 30
	var outcome := Damage.resolve_stack_attack(swordsmen, goblins, 1, false, 1.0, 1.0, _rng(), _rules)
	assert_eq(outcome.killed, 2)
	assert_true(goblins.is_dead())
	assert_false(outcome.retaliated)
	assert_eq(swordsmen.get_total_hp(), 100)


func test_shots_are_never_struck_back():
	var bowmen := _stack(_ranged_type(&"bowman"), 10)
	var goblins := _enemy(50)
	var outcome := Damage.resolve_stack_attack(bowmen, goblins, 1, true, 1.0, 1.0, _rng(), _rules)
	assert_true(outcome.was_shot)
	assert_false(outcome.retaliated)
	assert_false(goblins.has_retaliated)
	assert_eq(bowmen.get_total_hp(), 100)


func test_ranged_defender_strikes_back_in_melee_without_a_shot():
	# Bowmen with shots are hit in melee: they strike back in melee, full damage (no shooter penalty),
	# and keep their shots. 10 swordsmen hit 10 bowmen (100 HP) for 30 -> 7 left; 7 * 3 = 21 back.
	var bowmen := _stack(_ranged_type(&"bowman", 6, 10), 10, Ids.SIDE_ENEMY)
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var outcome := Damage.resolve_stack_attack(swordsmen, bowmen, 1, false, 1.0, 1.0, _rng(), _rules)
	assert_true(outcome.retaliated)
	assert_eq(outcome.retaliation.amount, 21)
	assert_eq(bowmen.shots_left, 10)


func test_retaliation_rolls_follow_the_attack_rolls():
	var rng := _rng()
	Damage.resolve_stack_attack(_stack(_type(&"swordsman"), 10), _enemy(5), 1, false, 1.0, 1.0, rng, _rules)
	var replay := _rng()
	for i in 2:
		replay.roll(3, 3)
		replay.chance(0.0)
	assert_eq(rng.get_state(), replay.get_state(), "attack (2 rolls) then retaliation (2 rolls)")


# --- Shots ----------------------------------------------------------------------------------------

func test_each_shot_spends_one_until_none_left_then_melee():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 3), 10)
	var goblins := _enemy(500)
	for i in 3:
		assert_true(bowmen.can_shoot())
		assert_true(Damage.can_attack_at(bowmen, 12))
		var shot := Damage.resolve_stack_attack(bowmen, goblins, 12, false, 1.0, 1.0, _rng(), _rules)
		assert_true(shot.was_shot)
		assert_eq(shot.attack.amount, 15, "beyond RNG: 10 * 3 * 0.5")
		assert_eq(bowmen.shots_left, 2 - i)
	assert_false(bowmen.can_shoot(), "out of shots")
	assert_false(Damage.can_attack_at(bowmen, 12))
	assert_true(Damage.can_attack_at(bowmen, 1))
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, 12, true, _rules), 1.0, 0.0001,
		"melee has no ranged multiplier")


func test_out_of_shots_ranged_attack_is_refused():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 1), 10)
	var goblins := _enemy(500)
	Damage.resolve_stack_attack(bowmen, goblins, 4, false, 1.0, 1.0, _rng(), _rules)
	var hp_before := goblins.get_total_hp()
	var rng := _rng()
	var state_before := rng.get_state()
	var refused := Damage.resolve_stack_attack(bowmen, goblins, 4, false, 1.0, 1.0, rng, _rules)
	assert_push_error("a melee attack needs distance 1")
	assert_false(refused.valid)
	assert_eq(goblins.get_total_hp(), hp_before)
	assert_eq(rng.get_state(), state_before, "a refused attack uses no rolls")
	assert_eq(bowmen.shots_left, 0)


func test_out_of_shots_stack_fights_in_melee_and_is_struck_back():
	# Adjacent enemy, no shots: melee at full damage (no shooter penalty), shots stay at 0, retaliation happens.
	var bowmen := _stack(_ranged_type(&"bowman", 6, 1), 10)
	bowmen.shots_left = 0
	var goblins := _enemy(50)
	var outcome := Damage.resolve_stack_attack(bowmen, goblins, 1, true, 1.0, 1.0, _rng(), _rules)
	assert_true(outcome.valid)
	assert_false(outcome.was_shot)
	assert_eq(outcome.attack.amount, 30)
	assert_true(outcome.retaliated)
	assert_eq(bowmen.shots_left, 0)


func test_melee_stack_cannot_attack_from_afar():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	assert_false(swordsmen.can_shoot())
	assert_false(Damage.can_attack_at(swordsmen, 2))
	var outcome := Damage.resolve_stack_attack(swordsmen, _enemy(), 2, false, 1.0, 1.0, _rng(), _rules)
	assert_push_error("a melee attack needs distance 1")
	assert_false(outcome.valid)


func test_shots_refill_in_the_next_battle_copy():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 2), 10)
	bowmen.shots_left = 0
	assert_eq(bowmen.copy_for_battle().shots_left, 2)


func test_ten_thousand_attacks_stay_in_range_and_crit_at_the_rules_rate():
	# 10 creatures with 2-4 damage: normal 20 to 40, crit (x1.5) 30 to 60.
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	var attacker_type := _type(&"skirmisher")
	attacker_type.dmg_min = 2
	attacker_type.dmg_max = 4
	var attacker := _stack(attacker_type, 10)
	var target := _enemy()
	var rng := _rng()
	var crits := 0
	var bad := []
	for i in 10000:
		var result := Damage.roll_stack_attack(attacker, target, 1, false, 1.0, rng, rules)
		var low := 30 if result.crit else 20
		if result.amount < low or result.amount > low * 2:
			bad.append([i, result.amount])
		crits += int(result.crit)
	assert_eq(bad, [], "out of range")
	assert_between(crits, int(10000 * rules.crit_chance * 0.8), int(10000 * rules.crit_chance * 1.2), "crit rate")
	assert_eq(target.get_total_hp(), 500, "rolling damage does not deal it")
