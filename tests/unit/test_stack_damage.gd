extends GutTest
# M9-T3: stack damage, retaliation and ranged shots (ROADMAP 4b.4.2).
#   damage = max(1, round(count * attack * pct_mods * ranged_mult * (1 - resistance / 100)))
# Numbers come from data/rules/default_rules.tres.

var _rules: RulesConfig


func before_each():
	_rules = load(Content.DEFAULT_RULES_PATH)


func _type(id: StringName, atk: float = 3.0, resistance: int = 0, hp: int = 10) -> UnitTypeData:
	var t := UnitTypeData.new()
	t.id = id
	t.display_name = String(id).capitalize()
	t.hp = hp
	t.atk = atk
	t.add_physical_resistance(resistance)
	t.ini = 8
	t.mov = 4
	t.tier = 1
	t.gold_cost = 10
	t.weekly_growth = 5
	return t


func _ranged_type(id: StringName, attack_range: int = 6, shots: int = 10, atk: float = 3.0) -> UnitTypeData:
	var t := _type(id, atk)
	t.attack_range = attack_range
	t.shots = shots
	return t


func _stack(t: UnitTypeData, count: int, side: StringName = Ids.SIDE_HERO) -> StackState:
	return StackState.from_type(1 if side == Ids.SIDE_HERO else 2, t, side, count)


## Goblins with the trait Strike Back.
func _enemy(count: int = 50, resistance: int = 0, hp: int = 10) -> StackState:
	var goblins := _stack(_type(&"goblin", 3.0, resistance, hp), count, Ids.SIDE_ENEMY)
	goblins.perks[SkillData.PERK_STRIKE_BACK] = 100
	return goblins


func _amount(attacker: StackState, target: StackState, adjacent: bool = false,
		pct: float = 1.0) -> int:
	target.has_retaliated = true # only the hit itself
	return Damage.resolve_stack_attack(attacker, target, 1, adjacent, pct, 1.0, _rules).attack.amount


# --- Data -----------------------------------------------------------------------------------------

func test_rules_file_has_the_stack_numbers():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	assert_almost_eq(rules.shooter_adjacent_multiplier, 0.5, 0.0001)
	assert_eq(" | ".join(rules.validate()), "")


# --- Hand-calculated cases ------------------------------------------------------------------------

func test_case_01_the_sketch_of_camilo():
	# 5 soldiers with attack 5 against 5 soldiers with 20 HP: 25 damage, one falls and the next loses 5 HP.
	var target := _enemy(5, 0, 20)
	var hit := Damage.resolve_stack_attack(_stack(_type(&"swordsman", 5.0), 5), target, 1, false, 1.0, 1.0, _rules)
	assert_eq([hit.attack.amount, hit.killed, target.count, target.top_hp], [25, 1, 4, 15])
	# With 50 slash resistance 12.5 is left, 13 in whole HP: nobody falls.
	target = _enemy(5, 50, 20)
	hit = Damage.resolve_stack_attack(_stack(_type(&"swordsman", 5.0), 5), target, 1, false, 1.0, 1.0, _rules)
	assert_eq([hit.attack.amount, hit.killed, target.count, target.top_hp], [13, 0, 5, 7])


func test_case_02_attack_keeps_one_decimal():
	# 10 * 3.6 = 36
	assert_eq(_amount(_stack(_type(&"swordsman", 3.6), 10), _enemy(50)), 36)


func test_case_05_shot_within_range_is_full_damage():
	# 10 * 3 = 30, as far as the range goes
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, false, _rules), 1.0, 0.0001)
	assert_eq(Damage.resolve_stack_attack(bowmen, _enemy(), 6, false, 1.0, 1.0, _rules).attack.amount, 30)


func test_case_06_shot_beyond_range_is_refused():
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_true(Damage.can_attack_at(bowmen, 6))
	assert_false(Damage.can_attack_at(bowmen, 7))
	var goblins := _enemy()
	assert_false(Damage.resolve_stack_attack(bowmen, goblins, 7, false, 1.0, 1.0, _rules).valid)
	assert_push_error("the target is 7 tiles away, out of range (6)")
	assert_eq([goblins.get_total_hp(), bowmen.shots_left], [500, 10], "nothing happened")


func test_case_07_shooter_with_adjacent_enemy_is_half():
	# Enemy next to the shooter: 10 * 3 * 0.5 = 15
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_eq(_amount(bowmen, _enemy(), true), 15)


func test_case_10_percent_mods_multiply():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	# Battle Hymn +20%: 30 * 1.2 = 36
	assert_eq(_amount(swordsmen, _enemy(), false, 1.2), 36)
	# Hymn on the attacker and Dread on it: 30 * 1.2 * 0.8 = 28.8 -> 29
	assert_eq(_amount(swordsmen, _enemy(), false, 1.2 * 0.8), 29)


func test_case_11_physical_type_and_element():
	# 10 * 3 = 30 blunt, and the element adds 25% of it; each part meets its own weakness or resistance.
	var mages_type := _type(&"battle_mage")
	mages_type.damage_type = Ids.DAMAGE_BLUNT
	mages_type.element = Ids.DAMAGE_FIRE
	var mages := _stack(mages_type, 10)
	assert_eq(_amount(mages, _enemy()), 38, "30 + 7.5")
	var target := _enemy()
	target.type.resistances = {Ids.DAMAGE_FIRE: -50, Ids.DAMAGE_BLUNT: 50, Ids.DAMAGE_SLASH: -50}
	assert_eq(_amount(mages, target), 26, "30 * 0.5 + 7.5 * 1.5 = 26.25; the slash weakness does not count")
	assert_eq(_amount(_stack(_type(&"swordsman"), 10), target), 45, "30 * 1.5, no element")
	target.type.resistances = {Ids.DAMAGE_FIRE: 20, Ids.DAMAGE_BLUNT: 100}
	assert_eq(_amount(mages, target), 6, "immune to blunt: only 7.5 * 0.8 of fire")
	target.type.resistances = {Ids.DAMAGE_FIRE: 100, Ids.DAMAGE_BLUNT: 120}
	assert_eq(_amount(mages, target), 0, "immune to both: nothing, not even the smallest hit")


func test_damage_types_land_one_after_the_other():
	# 10 * 3 = 30 slash, half resisted: 15 off 50 HP, one dead. Then 7.5 fire, weak: 11.25 -> 11 off the 35 left, one more.
	var dragons := _type(&"dragon")
	dragons.element = Ids.DAMAGE_FIRE
	var target := _enemy(5)
	target.has_retaliated = true
	target.type.resistances = {Ids.DAMAGE_SLASH: 50, Ids.DAMAGE_FIRE: -50}
	var outcome := Damage.resolve_stack_attack(_stack(dragons, 10), target, 1, false, 1.0, 1.0, _rules)
	assert_eq(outcome.attack.losses.map(func(loss: Damage.Loss) -> Array: return [loss.hp_lost, loss.hp_left, loss.killed]),
		[[15, 35, 1], [11, 24, 1]])
	assert_eq([outcome.attack.amount, outcome.killed], [26, 2])
	# Dead from the first type: the second has nothing left to hit.
	var lone := _enemy(1)
	assert_eq(Damage.resolve_stack_attack(_stack(dragons, 10), lone, 1, false, 1.0, 1.0, _rules).attack.losses.size(), 1)


func test_case_12_never_below_one():
	# 1 * 1 * 0.4 = 0.4 -> round 0 -> at least 1
	var lone := _stack(_type(&"peasant", 1.0), 1)
	assert_eq(_amount(lone, _enemy(50, 60)), 1)


func test_case_13_everything_together():
	# 20 bowmen with attack 2.6, target weak 1.5, enemy next to them 0.5, +20%: 20 * 2.6 * 1.5 * 0.5 * 1.2 = 46.8 -> 47
	var target := _enemy(50)
	target.type.resistances = {Ids.DAMAGE_SLASH: -50}
	assert_eq(_amount(_stack(_ranged_type(&"bowman", 8, 10, 2.6), 20), target, true, 1.2), 47)


func test_case_14_stat_modifiers_count():
	# +1 attack on 3: 10 * 4 = 40
	var swordsmen := _stack(_type(&"swordsman"), 10)
	swordsmen.set_modifier(&"battle_cry", Ids.STAT_ATK, 1)
	assert_eq(_amount(swordsmen, _enemy()), 40)


func test_expected_damage_is_the_hit_before_rounding():
	assert_almost_eq(Damage.expected_stack_damage(_stack(_type(&"swordsman", 5.0), 5), _enemy(5, 50), false, 1.0, _rules), 12.5, 0.0001)
	var bowmen := _stack(_ranged_type(&"bowman", 6), 10)
	assert_almost_eq(Damage.expected_stack_damage(bowmen, _enemy(), true, 1.0, _rules), 15.0, 0.0001)


func test_bad_input_is_refused():
	var dead := _enemy(1)
	dead.take_damage(100)
	assert_eq(_amount(_stack(_type(&"swordsman"), 10), dead), 0)
	assert_push_error("target stack is dead")
	assert_eq(_amount(_stack(_type(&"swordsman"), 10), _enemy(), false, -1.0), 0)
	assert_push_error("pct_mods must not be negative")


# --- Retaliation ----------------------------------------------------------------------------------

func test_melee_target_strikes_back_with_creatures_it_has_left():
	# 10 swordsmen hit 5 goblins (50 HP) for 30: 3 die, 2 left (20 HP).
	# The 2 strike back: 2 * 3 = 6 on the swordsmen (100 HP -> 94: count 10, top_hp 4).
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var goblins := _enemy(5)
	var outcome := Damage.resolve_stack_attack(swordsmen, goblins, 1, false, 1.0, 1.0, _rules)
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
	var outcome := Damage.resolve_stack_attack(swordsmen, _enemy(5), 1, false, 1.0, 0.8, _rules)
	assert_eq(outcome.retaliation.amount, 5)


func test_retaliation_only_once_until_its_own_next_turn():
	var goblins := _enemy(50)
	var first := Damage.resolve_stack_attack(_stack(_type(&"swordsman"), 10), goblins, 1, false, 1.0, 1.0, _rules)
	var second := Damage.resolve_stack_attack(_stack(_type(&"knight"), 10), goblins, 1, false, 1.0, 1.0, _rules)
	assert_true(first.retaliated)
	assert_false(second.retaliated, "already struck back this cycle")
	assert_eq(second.retaliation.amount, 0)
	goblins.clear_retaliation() # the goblins' own turn
	var third := Damage.resolve_stack_attack(_stack(_type(&"swordsman"), 10), goblins, 1, false, 1.0, 1.0, _rules)
	assert_true(third.retaliated, "strikes back again after its own turn")


func test_nobody_strikes_back_without_the_trait():
	var goblins := _enemy(50)
	goblins.perks.clear()
	var swordsmen := _stack(_type(&"swordsman"), 10)
	assert_false(Damage.can_retaliate(goblins, swordsmen))
	assert_false(Damage.resolve_stack_attack(swordsmen, goblins, 1, false, 1.0, 1.0, _rules).retaliated)
	assert_eq(swordsmen.get_total_hp(), 100)


func test_killed_target_does_not_strike_back():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var goblins := _enemy(2) # 20 HP, takes 30
	var outcome := Damage.resolve_stack_attack(swordsmen, goblins, 1, false, 1.0, 1.0, _rules)
	assert_eq(outcome.killed, 2)
	assert_true(goblins.is_dead())
	assert_false(outcome.retaliated)
	assert_eq(swordsmen.get_total_hp(), 100)


func test_shots_are_never_struck_back():
	var bowmen := _stack(_ranged_type(&"bowman"), 10)
	var goblins := _enemy(50)
	var outcome := Damage.resolve_stack_attack(bowmen, goblins, 1, true, 1.0, 1.0, _rules)
	assert_true(outcome.was_shot)
	assert_false(outcome.retaliated)
	assert_false(goblins.has_retaliated)
	assert_eq(bowmen.get_total_hp(), 100)


func test_ranged_defender_strikes_back_in_melee_without_a_shot():
	# Bowmen with shots are hit in melee: they strike back in melee, full damage (no shooter penalty),
	# and keep their shots. 10 swordsmen hit 10 bowmen (100 HP) for 30 -> 7 left; 7 * 3 = 21 back.
	var bowmen := _stack(_ranged_type(&"bowman", 6, 10), 10, Ids.SIDE_ENEMY)
	bowmen.perks[SkillData.PERK_STRIKE_BACK] = 100
	var swordsmen := _stack(_type(&"swordsman"), 10)
	var outcome := Damage.resolve_stack_attack(swordsmen, bowmen, 1, false, 1.0, 1.0, _rules)
	assert_true(outcome.retaliated)
	assert_eq(outcome.retaliation.amount, 21)
	assert_eq(bowmen.shots_left, 10)


# --- Shots ----------------------------------------------------------------------------------------

func test_each_shot_spends_one_until_none_left_then_melee():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 3), 10)
	var goblins := _enemy(500)
	for i in 3:
		assert_true(bowmen.can_shoot())
		assert_true(Damage.can_attack_at(bowmen, 6))
		var shot := Damage.resolve_stack_attack(bowmen, goblins, 6, false, 1.0, 1.0, _rules)
		assert_true(shot.was_shot)
		assert_eq(shot.attack.amount, 30)
		assert_eq(bowmen.shots_left, 2 - i)
	assert_false(bowmen.can_shoot(), "out of shots")
	assert_false(Damage.can_attack_at(bowmen, 2))
	assert_true(Damage.can_attack_at(bowmen, 1))
	assert_almost_eq(Damage.stack_ranged_multiplier(bowmen, true, _rules), 1.0, 0.0001,
		"melee has no ranged multiplier")


func test_out_of_shots_ranged_attack_is_refused():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 1), 10)
	var goblins := _enemy(500)
	Damage.resolve_stack_attack(bowmen, goblins, 4, false, 1.0, 1.0, _rules)
	var hp_before := goblins.get_total_hp()
	var refused := Damage.resolve_stack_attack(bowmen, goblins, 4, false, 1.0, 1.0, _rules)
	assert_push_error("the target is 4 tiles away, out of range (1)")
	assert_false(refused.valid)
	assert_eq(goblins.get_total_hp(), hp_before)
	assert_eq(bowmen.shots_left, 0)


func test_out_of_shots_stack_fights_in_melee_and_is_struck_back():
	# Adjacent enemy, no shots: melee at full damage (no shooter penalty), shots stay at 0, retaliation happens.
	var bowmen := _stack(_ranged_type(&"bowman", 6, 1), 10)
	bowmen.shots_left = 0
	var goblins := _enemy(50)
	var outcome := Damage.resolve_stack_attack(bowmen, goblins, 1, true, 1.0, 1.0, _rules)
	assert_true(outcome.valid)
	assert_false(outcome.was_shot)
	assert_eq(outcome.attack.amount, 30)
	assert_true(outcome.retaliated)
	assert_eq(bowmen.shots_left, 0)


func test_melee_stack_cannot_attack_from_afar():
	var swordsmen := _stack(_type(&"swordsman"), 10)
	assert_false(swordsmen.can_shoot())
	assert_false(Damage.can_attack_at(swordsmen, 2))
	var outcome := Damage.resolve_stack_attack(swordsmen, _enemy(), 2, false, 1.0, 1.0, _rules)
	assert_push_error("the target is 2 tiles away, out of range (1)")
	assert_false(outcome.valid)


func test_shots_refill_in_the_next_battle_copy():
	var bowmen := _stack(_ranged_type(&"bowman", 6, 2), 10)
	bowmen.shots_left = 0
	assert_eq(bowmen.copy_for_battle().shots_left, 2)
