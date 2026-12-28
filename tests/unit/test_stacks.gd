extends GutTest
# M9-T2: unit types, stacks and the army (ROADMAP 4b.4.1, 4b.2, 4b.4.13).
# - Damage comes off the total HP: the top creature first, then whole creatures.
#   Hand-checked cases below use a type with 10 HP per creature, so a full stack of 5 has 50 HP.
# - Healing restores top_hp first, then revives this battle's losses, never above the starting count.
# - The army merges same-type stacks and refuses a stack past army_max_stacks (7 in data).
# - UnitTypeData.validate follows data/README.md "Unit types".

const RULES_PATH := "res://data/rules/default_rules.tres"


func _type(id: StringName, hp: int = 10, kind: StringName = Ids.UNIT_KIND_CREATURE, mov: int = 4) -> UnitTypeData:
	var t := UnitTypeData.new()
	t.id = id
	t.display_name = String(id).capitalize()
	t.kind = kind
	t.hp = hp
	t.atk = 5
	t.ini = 8
	t.mov = mov
	t.tier = 1
	t.gold_cost = 10 if kind == Ids.UNIT_KIND_CREATURE else 0
	t.weekly_growth = 5 if kind == Ids.UNIT_KIND_CREATURE else 0
	return t


func _stack(count: int, hp: int = 10) -> StackState:
	return StackState.from_type(1, _type(&"swordsman", hp), Ids.SIDE_HERO, count)


func _rules(max_stacks: int) -> RulesConfig:
	var rules := RulesConfig.new()
	rules.army_max_stacks = max_stacks
	return rules


# --- StackState: creation -------------------------------------------------------------------------

func test_from_type_makes_a_full_stack():
	var s := _stack(5)
	assert_eq(s.count, 5)
	assert_eq(s.top_hp, 10)
	assert_eq(s.start_count, 5)
	assert_eq(s.get_total_hp(), 50, "(5 - 1) * 10 + 10")
	assert_false(s.is_dead())


func test_from_type_fills_shots_from_the_type():
	var t := _type(&"crossbowman")
	t.attack_range = 6
	t.shots = 12
	var s := StackState.from_type(2, t, Ids.SIDE_ENEMY, 3)
	assert_eq(s.shots_left, 12)
	assert_eq(s.side, Ids.SIDE_ENEMY)
	assert_eq(s.unit_id, 2)


func test_from_type_refuses_bad_input():
	assert_null(StackState.from_type(1, null, Ids.SIDE_HERO, 3))
	assert_push_error("needs a unit type")
	assert_null(StackState.from_type(1, _type(&"a"), Ids.SIDE_HERO, 0))
	assert_push_error("count must be at least 1")
	assert_null(StackState.from_type(1, _type(&"a"), &"nobody", 3))
	assert_push_error("unknown side")
	assert_null(StackState.from_type(1, _type(&"knight", 110, Ids.UNIT_KIND_CHAMPION), Ids.SIDE_HERO, 2))
	assert_push_error("always has count 1")


# --- StackState: damage (hand-checked, 10 HP per creature) ----------------------------------------

func test_damage_hits_the_top_creature_first():
	var s := _stack(5)
	assert_eq(s.take_damage(3), 0, "no creature dies")
	assert_eq(s.count, 5)
	assert_eq(s.top_hp, 7)
	assert_eq(s.get_total_hp(), 47)


func test_exact_kill_of_one_creature():
	var s := _stack(5)
	assert_eq(s.take_damage(10), 1, "exactly one creature")
	assert_eq(s.count, 4)
	assert_eq(s.top_hp, 10, "next creature is untouched")


func test_exact_kill_of_a_wounded_top_creature():
	var s := _stack(5)
	s.take_damage(3) # top 7
	assert_eq(s.take_damage(7), 1)
	assert_eq(s.count, 4)
	assert_eq(s.top_hp, 10)


func test_damage_through_a_wounded_top_into_whole_creatures():
	var s := _stack(5)
	s.take_damage(3) # total 47
	# 47 - 12 = 35 -> count ceil(35 / 10) = 4, top 35 - 30 = 5.
	assert_eq(s.take_damage(12), 1)
	assert_eq(s.count, 4)
	assert_eq(s.top_hp, 5)
	# 35 - 26 = 9 -> count 1, top 9.
	assert_eq(s.take_damage(26), 3)
	assert_eq(s.count, 1)
	assert_eq(s.top_hp, 9)


func test_one_hp_left():
	var s := _stack(5)
	assert_eq(s.take_damage(49), 4)
	assert_eq(s.count, 1)
	assert_eq(s.top_hp, 1)
	assert_eq(s.get_total_hp(), 1)
	assert_false(s.is_dead())


func test_exact_kill_of_the_whole_stack():
	var s := _stack(5)
	assert_eq(s.take_damage(50), 5)
	assert_true(s.is_dead())
	assert_eq(s.count, 0)
	assert_eq(s.top_hp, 0)
	assert_eq(s.get_total_hp(), 0)


func test_overkill_never_goes_below_zero():
	var s := _stack(5)
	assert_eq(s.take_damage(80), 5, "only the 5 creatures it had")
	assert_true(s.is_dead())
	assert_eq(s.get_total_hp(), 0)
	assert_eq(s.take_damage(10), 0, "a dead stack loses nothing more")
	assert_eq(s.count, 0)


func test_zero_or_negative_damage_changes_nothing():
	var s := _stack(5)
	assert_eq(s.take_damage(0), 0)
	assert_eq(s.take_damage(-5), 0)
	assert_eq(s.get_total_hp(), 50)


func test_single_creature_stack_with_odd_hp():
	# A champion-like single unit: 110 HP, count 1.
	var s := StackState.from_type(1, _type(&"knight", 110, Ids.UNIT_KIND_CHAMPION), Ids.SIDE_HERO, 1)
	assert_eq(s.take_damage(37), 0)
	assert_eq(s.top_hp, 73)
	assert_eq(s.take_damage(73), 1)
	assert_true(s.is_dead())


# --- StackState: healing -------------------------------------------------------------------------

func test_heal_restores_top_hp_first():
	var s := _stack(5)
	s.take_damage(3) # top 7
	assert_eq(s.heal(2), 2)
	assert_eq(s.count, 5)
	assert_eq(s.top_hp, 9)


func test_heal_revives_creatures_lost_in_this_battle():
	var s := _stack(5)
	s.take_damage(25) # total 25: count 3, top 5
	assert_eq(s.count, 3)
	assert_eq(s.top_hp, 5)
	# +12 -> total 37: count 4, top 7.
	assert_eq(s.heal(12), 12)
	assert_eq(s.count, 4)
	assert_eq(s.top_hp, 7)


func test_heal_never_revives_above_the_starting_count():
	var s := _stack(5)
	s.take_damage(25) # total 25
	assert_eq(s.heal(100), 25, "only back up to 5 * 10")
	assert_eq(s.count, 5)
	assert_eq(s.top_hp, 10)
	assert_eq(s.heal(10), 0, "a full stack takes no healing")
	assert_eq(s.count, 5)


func test_heal_does_nothing_on_a_dead_stack_or_with_no_amount():
	var s := _stack(2)
	s.take_damage(20)
	assert_eq(s.heal(15), 0)
	assert_true(s.is_dead())
	var t := _stack(2)
	t.take_damage(5)
	assert_eq(t.heal(0), 0)
	assert_eq(t.heal(-3), 0)
	assert_eq(t.get_total_hp(), 15)


func test_battle_copy_starts_at_the_current_count():
	# An army stack of 3 goes into battle: healing can bring it back to 3, never to more.
	var army_stack := _stack(3)
	var copy := army_stack.copy_for_battle()
	assert_eq(copy.start_count, 3)
	copy.take_damage(15) # total 15: count 2, top 5
	assert_eq(copy.heal(40), 15)
	assert_eq(copy.count, 3)
	assert_eq(copy.top_hp, 10)


func test_battle_copy_is_independent_and_refills_shots():
	var t := _type(&"crossbowman")
	t.attack_range = 6
	t.shots = 12
	var original := StackState.from_type(4, t, Ids.SIDE_HERO, 6)
	original.shots_left = 2
	original.has_retaliated = true
	original.set_modifier(&"rally", Ids.STAT_ATK, 2)
	var copy := original.copy_for_battle()
	assert_eq(copy.unit_id, 4)
	assert_eq(copy.type, t)
	assert_eq(copy.count, 6)
	assert_eq(copy.top_hp, 10)
	assert_eq(copy.shots_left, 12, "shots full")
	assert_false(copy.has_retaliated)
	assert_false(copy.has_modifier(&"rally"), "no modifiers carried over")
	assert_eq(copy.get_stat(Ids.STAT_ATK), 5)
	copy.take_damage(25)
	assert_eq(original.count, 6, "damage to the copy never reaches the army")
	assert_eq(original.get_total_hp(), 60)


# --- StackState: stats and modifiers -------------------------------------------------------------

func test_get_stat_reads_the_type_and_applies_modifiers():
	var s := _stack(5)
	assert_eq(s.get_stat(Ids.STAT_ATK), 5)
	assert_eq(s.get_stat(Ids.STAT_RESIST), 0)
	assert_eq(s.get_stat(Ids.STAT_INI), 8)
	assert_eq(s.get_stat(Ids.STAT_MOV), 4)
	assert_eq(s.get_stat(Ids.STAT_ATTACK_RANGE), 1)
	s.set_modifier(&"battle_cry", Ids.STAT_ATK, 3) # 5 + 3 = 8
	s.set_modifier(&"haste", Ids.STAT_INI, 0, 1.5) # 8 * 1.5 = 12
	assert_eq(s.get_stat(Ids.STAT_ATK), 8)
	assert_eq(s.get_stat(Ids.STAT_INI), 12)
	s.set_modifier(&"battle_cry", Ids.STAT_ATK, 1)
	assert_eq(s.get_stat(Ids.STAT_ATK), 6, "same source and stat replaces, never stacks")
	s.set_modifier(&"sunder", Ids.STAT_MOV, -10)
	assert_eq(s.get_stat(Ids.STAT_MOV), 0, "never below 0")
	s.remove_modifier(&"battle_cry")
	s.remove_modifier(&"haste")
	s.remove_modifier(&"sunder")
	assert_eq(s.get_stat(Ids.STAT_ATK), 5)
	assert_eq(s.get_stat(Ids.STAT_INI), 8)
	assert_eq(s.get_stat(Ids.STAT_RESIST), 0)


func test_set_modifier_refuses_unknown_stats_and_negative_mults():
	var s := _stack(5)
	s.set_modifier(&"x", &"mag", 3)
	assert_push_error("unknown stack stat")
	s.set_modifier(&"x", Ids.STAT_ATK, 0, -1.0)
	assert_push_error("must not be negative")
	assert_false(s.has_modifier(&"x"))


# --- UnitTypeData --------------------------------------------------------------------------------

func test_type_helpers():
	var t := _type(&"crossbowman")
	t.attack_range = 6
	t.shots = 12
	t.traits.assign([Ids.TRAIT_MULTI_STRIKE])
	t.resistances = {Ids.DAMAGE_FIRE: 50}
	assert_true(t.is_ranged())
	assert_false(_type(&"swordsman").is_ranged())
	assert_true(t.has_trait(Ids.TRAIT_MULTI_STRIKE))
	assert_false(t.has_trait(Ids.TRAIT_FLYING))
	assert_eq(t.get_resistance(Ids.DAMAGE_FIRE), 50)
	assert_eq(t.get_resistance(Ids.DAMAGE_COLD), 0)


func test_valid_types_have_no_problems():
	assert_eq(_type(&"swordsman").validate(), PackedStringArray())
	var champion := _type(&"mage", 60, Ids.UNIT_KIND_CHAMPION)
	champion.mag = 4
	champion.attack_range = 7
	champion.shots = 12
	champion.damage_type = Ids.DAMAGE_BLUNT
	champion.element = Ids.DAMAGE_FIRE
	assert_eq(champion.validate(), PackedStringArray())


func _problems_contain(t: UnitTypeData, text: String) -> void:
	var joined := "\n".join(t.validate())
	assert_string_contains(joined, text)


func test_validate_reports_each_broken_rule():
	var t := _type(&"broken")
	t.id = &""
	t.display_name = " "
	t.kind = &"dragon"
	t.hp = 0
	t.ini = 0
	t.size = 4
	t.damage_type = Ids.DAMAGE_FIRE
	t.element = Ids.DAMAGE_SLASH
	t.tier = 6
	t.ai_profile = &"coward"
	t.traits.assign([&"glowing", Ids.TRAIT_FLYING, Ids.TRAIT_FLYING])
	t.resistances = {&"acid": 50}
	t.mag = 2
	t.atk = -1
	_problems_contain(t, "id is empty")
	_problems_contain(t, "display_name is empty")
	_problems_contain(t, "kind 'dragon'")
	_problems_contain(t, "hp must be at least 1")
	_problems_contain(t, "ini must be at least 1")
	_problems_contain(t, "size must be 1, 2 or 3")
	_problems_contain(t, "damage_type 'fire'")
	_problems_contain(t, "element 'slash'")
	_problems_contain(t, "tier must be 1 to 5")
	_problems_contain(t, "ai_profile 'coward'")
	_problems_contain(t, "unknown trait 'glowing'")
	_problems_contain(t, "'flying' is listed more than once")
	_problems_contain(t, "unknown damage type 'acid'")
	_problems_contain(t, "mag must be 0 unless")
	_problems_contain(t, "atk must be above 0")


func test_validate_checks_shots_range_and_recruiting_by_kind():
	var ranged := _type(&"crossbowman")
	ranged.attack_range = 6
	_problems_contain(ranged, "shots must be at least 1 for a ranged unit")
	var melee := _type(&"swordsman")
	melee.shots = 3
	_problems_contain(melee, "shots must be 0 for a melee unit")
	var no_range := _type(&"swordsman")
	no_range.attack_range = 0
	_problems_contain(no_range, "attack_range must be at least 1")
	var free := _type(&"swordsman")
	free.gold_cost = 0
	_problems_contain(free, "gold_cost must be above 0 for a creature")
	var champion := _type(&"knight", 110, Ids.UNIT_KIND_CHAMPION)
	champion.gold_cost = 50
	_problems_contain(champion, "a champion is never recruited")


# --- Army ----------------------------------------------------------------------------------------

func test_data_caps_the_army_at_7_stacks():
	var rules: RulesConfig = load(RULES_PATH)
	assert_eq(rules.army_max_stacks, 7, "4b.2: up to 7 stacks [PLACEHOLDER]")
	assert_eq(rules.validate(), PackedStringArray())


func test_army_refuses_an_8th_stack():
	var rules: RulesConfig = load(RULES_PATH)
	var army := Army.new()
	for i in 7:
		assert_true(army.add_creatures(_type(StringName("type_%d" % i)), 10, rules), "stack %d fits" % (i + 1))
	assert_eq(army.stacks.size(), 7)
	assert_false(army.add_creatures(_type(&"type_7"), 10, rules), "8th stack refused")
	assert_eq(army.stacks.size(), 7, "nothing changed")
	assert_null(army.find_stack(&"type_7"))
	assert_true(army.add_creatures(_type(&"type_3"), 4, rules), "a full army still merges into a stack it has")
	assert_eq(army.find_stack(&"type_3").count, 14)


func test_army_merges_same_type_stacks():
	var army := Army.new()
	var swordsman := _type(&"swordsman")
	assert_true(army.add_creatures(swordsman, 12, _rules(7)))
	assert_true(army.add_creatures(swordsman, 8, _rules(7)))
	# A second resource with the same id is the same type (saves refer to types by id).
	assert_true(army.add_creatures(_type(&"swordsman"), 4, _rules(7)))
	assert_eq(army.stacks.size(), 1)
	var stack := army.find_stack(&"swordsman")
	assert_eq(stack.count, 24)
	assert_eq(stack.start_count, 24)
	assert_eq(stack.top_hp, 10)
	assert_eq(stack.get_total_hp(), 240)


func test_army_cap_comes_from_rules():
	var army := Army.new()
	assert_true(army.add_creatures(_type(&"a"), 1, _rules(2)))
	assert_true(army.add_creatures(_type(&"b"), 1, _rules(2)))
	assert_false(army.add_creatures(_type(&"c"), 1, _rules(2)))
	assert_eq(army.stacks.size(), 2)


func test_army_refuses_champions_commanders_and_bad_amounts_as_creatures():
	var army := Army.new()
	assert_false(army.add_creatures(_type(&"knight", 110, Ids.UNIT_KIND_CHAMPION), 1, _rules(7)))
	assert_false(army.add_creatures(_type(&"commander", 300, Ids.UNIT_KIND_COMMANDER), 1, _rules(7)))
	assert_false(army.add_creatures(_type(&"swordsman"), 0, _rules(7)))
	assert_false(army.add_creatures(_type(&"swordsman"), -3, _rules(7)))
	assert_false(army.add_creatures(null, 5, _rules(7)))
	assert_eq(army.stacks.size(), 0)
	army.add_creatures(_type(&"swordsman"), 5, _rules(7))
	assert_false(army.add_creatures(_type(&"swordsman"), 0, _rules(7)), "no merge of 0 either")
	assert_eq(army.find_stack(&"swordsman").count, 5)


func test_champions_are_kept_apart_and_never_merged():
	var army := Army.new()
	var rules := _rules(1)
	assert_true(army.add_creatures(_type(&"swordsman"), 5, rules))
	assert_true(army.add_champion(_type(&"knight", 110, Ids.UNIT_KIND_CHAMPION)))
	assert_true(army.add_champion(_type(&"archer", 70, Ids.UNIT_KIND_CHAMPION)), "champions do not use stack slots")
	assert_false(army.add_champion(_type(&"knight", 110, Ids.UNIT_KIND_CHAMPION)), "one per champion type")
	assert_false(army.add_champion(_type(&"pikeman")), "a creature is not a champion")
	assert_false(army.add_champion(null))
	assert_eq(army.champions.size(), 2)
	assert_eq(army.stacks.size(), 1)
	var knight := army.get_champion(&"knight")
	assert_eq(knight.count, 1)
	assert_eq(knight.top_hp, 110)
	assert_null(army.get_champion(&"mage"))
	assert_null(army.find_stack(&"knight"), "champions are not stacks of the army")


func test_remove_stack_and_find_stack():
	var army := Army.new()
	army.add_creatures(_type(&"a"), 3, _rules(7))
	army.add_creatures(_type(&"b"), 4, _rules(7))
	army.add_creatures(_type(&"c"), 5, _rules(7))
	assert_true(army.remove_stack(&"b"))
	assert_false(army.remove_stack(&"b"), "already gone")
	assert_null(army.find_stack(&"b"))
	assert_eq(army.stacks.map(func(s: StackState) -> StringName: return s.type.id), [&"a", &"c"],
		"others keep their order")


func test_split_and_merge_stacks():
	var army := Army.new()
	var rules := _rules(3)
	army.add_creatures(_type(&"a"), 9, rules)
	army.find_stack(&"a").xp = 4.0
	assert_null(army.split_stack(&"a", 9, rules), "nothing would be left")
	assert_null(army.split_stack(&"b", 1, rules), "no such stack")
	var part := army.split_stack(&"a", 4, rules)
	assert_eq([part.get_deploy_id(), part.count, part.start_count, part.xp], [&"a#2", 4, 4, 4.0])
	assert_eq(army.find_stack(&"a").count, 5)
	assert_eq(army.split_stack(&"a#2", 1, rules).get_deploy_id(), &"a#3")
	assert_null(army.split_stack(&"a", 1, rules), "the army is full")
	army.add_creatures(_type(&"a"), 5, rules)
	assert_eq([army.find_stack(&"a").count, army.find_stack(&"a").xp], [10, 2.0], "recruits join the first one")
	assert_false(army.merge_stacks(&"a", &"a"))
	army.stacks[1].barracks_tier = 2
	assert_false(army.merge_stacks(&"a", &"a#2"), "two tiers")
	army.stacks[1].barracks_tier = 1
	assert_true(army.merge_stacks(&"a", &"a#2"))
	assert_eq([army.stacks.size(), army.find_stack(&"a#2").count], [2, 13])
	assert_almost_eq(army.find_stack(&"a#2").xp, 32.0 / 13.0, 0.001, "the average")
	army.add_creatures(_type(&"a"), 1, rules)
	assert_eq([army.stacks.size(), army.find_stack(&"a#2").count], [2, 14], "recruits join a split stack when it is all there is")
