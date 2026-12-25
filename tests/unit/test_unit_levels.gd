extends GutTest
# Unit levels, magic weapons, and mass and concentrated attacks.

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


func _type(id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(id) as UnitTypeData


func _stack(id: StringName, count: int, battles: float, side := Ids.SIDE_HERO) -> StackState:
	var stack := StackState.from_type(-1, _type(id), side, count)
	stack.xp = battles
	return stack


func test_battles_give_levels_and_recruits_take_them_away() -> void:
	var army := Army.new()
	army.add_creatures(_type(&"swordsman"), 20, _rules)
	var stack := army.find_stack(&"swordsman")
	var levels: Array[int] = []
	for battles: float in [0.0, 3.0, 4.0, 16.0, 35.0, 36.0, 500.0]:
		stack.xp = battles
		levels.append(stack.get_level(_rules))
	assert_eq(levels, [1, 1, 2, 5, 9, 10, 10] as Array[int])
	stack.xp = 36.0
	assert_eq(stack.get_shape(_rules), Ids.SHAPE_MASS)
	army.add_creatures(_type(&"swordsman"), 10, _rules)
	assert_eq([stack.xp, stack.get_level(_rules), stack.get_shape(_rules)], [24.0, 7, &""])
	army.set_creature_count(&"swordsman", 5)
	assert_eq(stack.xp, 24.0, "losses do not change the average")


func test_a_magic_item_is_sold_by_a_free_settlement_and_used_from_level_5() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 5)
	game.overworld.resources[Ids.RESOURCE_GOLD] = 1000
	assert_eq(game.buy_magic(Ids.MAGIC_WEAPON, &"swordsman", Ids.DAMAGE_FIRE, _content).error, ActionResult.ERR_NOT_AVAILABLE)
	game.overworld.free_settlements(&"buried_miners")
	assert_true(game.buy_magic(Ids.MAGIC_WEAPON, &"swordsman", Ids.DAMAGE_FIRE, _content).ok)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), 600)
	assert_eq(game.buy_magic(Ids.MAGIC_WEAPON, &"swordsman", Ids.DAMAGE_COLD, _content).error, ActionResult.ERR_NOT_AVAILABLE)
	var target := _stack(&"griffin", 10, 0.0, Ids.SIDE_ENEMY) # 15 against slash, nothing against fire
	for case: Array in [[15.0, &"", 0.85], [16.0, Ids.DAMAGE_FIRE, 1.1]]:
		var unit := BaseStats.make_unit(_stack(&"swordsman", 10, case[0]), game.commander)
		assert_eq(unit.get_element(_rules), case[1])
		assert_almost_eq(Damage.type_multiplier(unit, target, _rules), float(case[2]), 0.0001)
	game.overworld.resources[Ids.RESOURCE_GOLD] = 400
	assert_true(game.buy_magic(Ids.MAGIC_ARMOR, &"swordsman", Ids.DAMAGE_FIRE, _content).ok)
	assert_eq(BaseStats.make_unit(_stack(&"swordsman", 10, 15.0), game.commander).get_resistance(Ids.DAMAGE_FIRE, _rules), 0)
	assert_eq(BaseStats.make_unit(_stack(&"swordsman", 10, 16.0), game.commander).get_resistance(Ids.DAMAGE_FIRE, _rules), 20)


func test_an_immune_unit_takes_nothing_and_the_rest_of_the_hit_still_counts() -> void:
	var target := StackState.from_type(-1, _type(&"goblin").duplicate() as UnitTypeData, Ids.SIDE_ENEMY, 50)
	target.type.resistances = {Ids.DAMAGE_PIERCING: 100} as Dictionary[StringName, int]
	var bow := _stack(&"bowman", 10, 36.0)
	assert_eq(Damage.expected_stack_damage(bow, target, false, 1.0, _rules), 0.0)
	bow.shape = Ids.SHAPE_CONCENTRATED
	assert_eq(Damage.expected_stack_damage(bow, target, false, 1.0, _rules), 0.0, "concentrated cannot break an immunity")
	var rng := Rng.new()
	rng.set_seed(1)
	assert_eq(Damage.roll_stack_attack(bow, target, false, 1.0, rng, _rules).amount, 0)
	target.type.resistances[Ids.DAMAGE_PIERCING] = 120
	assert_almost_eq(Damage.type_multiplier(_stack(&"dragon", 1, 0.0), target, _rules), 1.25, 0.0001, "slash and fire get through")


func test_mass_hits_the_others_in_the_cone_and_concentrated_hits_harder() -> void:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_type(&"commander"), _rules)
	config.commander_anchor = Vector2i(0, 11)
	var placement := BattleState.Placement.new()
	placement.source = _stack(&"swordsman", 20, 36.0)
	placement.anchor = Vector2i(1, 5)
	config.placements.append(placement)
	for i in 3:
		config.enemies.append(_stack(&"goblin", 200, 0.0, Ids.SIDE_ENEMY))
	config.rng = Rng.new()
	config.rng.set_seed(1)
	config.rules = _rules
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	var sword := battle.stacks[2]
	sword.anchor = Vector2i(5, 5)
	battle.stacks[3].anchor = Vector2i(6, 5) # east: the target
	battle.stacks[4].anchor = Vector2i(6, 6) # south east: in the cone
	battle.stacks[5].anchor = Vector2i(4, 5) # behind the attacker
	var full := battle.stacks[4].get_total_hp()
	battle._do_attack(sword, battle.stacks[3])
	var hit := full - battle.stacks[3].get_total_hp()
	assert_gt(hit, 0)
	assert_eq(full - battle.stacks[4].get_total_hp(), roundi(hit * _rules.cone_share), "half for the one in the cone")
	assert_eq(battle.stacks[5].get_total_hp(), full, "nothing behind")

	var bow := _stack(&"bowman", 10, 36.0)
	assert_true(bow.can_pick_shape(_rules))
	var plain := Damage.expected_stack_damage(bow, sword, false, 1.0, _rules)
	bow.shape = Ids.SHAPE_CONCENTRATED
	assert_gte(Damage.expected_stack_damage(bow, sword, false, 1.0, _rules), plain * 1.25)
	assert_almost_eq(Damage.expected_stack_damage(bow, sword, false, 1.0, _rules, true), plain, 0.0001, "not when it strikes back")
