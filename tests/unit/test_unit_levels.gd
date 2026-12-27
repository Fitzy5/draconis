extends GutTest
# Unit levels, the traits picked at them, and mass and concentrated attacks.

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.unit_battles_per_level = 4.0 # of its own, so that balancing the pace does not touch these tests


func _type(id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(id) as UnitTypeData


func _stack(id: StringName, count: int, battles: float, side := Ids.SIDE_HERO) -> StackState:
	var stack := StackState.from_type(-1, _type(id), side, count)
	stack.xp = battles
	return stack


func _trait(id: StringName) -> UnitTraitData:
	return _content.unit_traits.get_by_id(id) as UnitTraitData


## Fills the picks up to the last level, the last one with this trait.
func _master(stack: StackState, id: StringName) -> void:
	stack.traits.resize(_rules.unit_max_level - 2)
	stack.traits.fill(_trait(&"cold_resistance"))
	stack.traits.append(_trait(id))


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
	for id: StringName in [&"quick", &"fire_edge", &"tough_hide", &"tough_hide", &"hard_strikes", &"quick", &"regrowth", &"fire_edge", &"mass"]:
		stack.traits.append(_trait(id))
	assert_eq(stack.get_shape(_rules), Ids.SHAPE_MASS)
	army.add_creatures(_type(&"swordsman"), 10, _rules)
	assert_eq([stack.xp, stack.get_level(_rules), stack.get_shape(_rules)], [24.0, 7, &""])
	assert_almost_eq(stack.get_element_share(_rules), 0.25, 0.0001, "the second tier sleeps with its level")
	stack.xp = 36.0
	assert_eq([stack.get_shape(_rules), stack.has_open_trait(_rules)], [Ids.SHAPE_MASS, false], "won back, nothing to pick again")
	stack.xp = 24.0
	army.set_creature_count(&"swordsman", 5)
	assert_eq(stack.xp, 24.0, "losses do not change the average")


func test_every_level_up_offers_three_traits_and_the_last_one_only_the_rarest() -> void:
	var rng := Rng.new()
	rng.set_seed(3)
	var bow := _stack(&"bowman", 10, 36.0)
	while bow.has_open_trait(_rules):
		UnitTraits.roll_offer(bow, _content.unit_traits, [], rng, _rules)
		var ids := bow.trait_offer.map(func(unit_trait: UnitTraitData) -> StringName: return unit_trait.id)
		assert_eq(ids.size(), 3)
		if bow.traits.size() == 8:
			assert_true(ids.has(&"mass") and ids.has(&"concentrated"), "%s" % [ids])
			assert_true(bow.trait_offer.all(func(unit_trait: UnitTraitData) -> bool:
				return unit_trait.rarity == Ids.RARITY_LEGENDARY))
		for unit_trait in bow.trait_offer:
			assert_eq(ids.count(unit_trait.id), 1, "never twice in one offer")
			assert_lt(bow.traits.count(unit_trait), unit_trait.get_max_tier())
		# The common ones first, so that the shapes are still open at the last level.
		bow.traits.append(bow.trait_offer.reduce(func(best: UnitTraitData, other: UnitTraitData) -> UnitTraitData:
			return other if Ids.TRAIT_RARITIES.find(other.rarity) < Ids.TRAIT_RARITIES.find(best.rarity) else best))
		bow.trait_offer.clear()
	bow.traits.assign([_trait(&"fire_edge"), _trait(&"mass"), _trait(&"quick"), _trait(&"quick"), _trait(&"quick")])
	var left := UnitTraits.possible(bow, _content.unit_traits)
	for id: StringName in [&"cold_edge", &"heart_of_winter", &"concentrated", &"mass", &"quick"]:
		assert_false(left.has(_trait(id)), "%s: one element, one shape, no tier above the last" % id)
	assert_true(left.has(_trait(&"fire_edge")))


func test_traits_change_the_battle_copy_and_a_free_mage_tower_brings_its_element() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 5)
	var source := _stack(&"swordsman", 10, 36.0)
	var plain := BaseStats.make_unit(source, game.commander, _rules)
	for id: StringName in [&"tough_hide", &"tough_hide", &"fire_resistance", &"quick", &"hard_strikes", &"strike_back", &"fire_edge"]:
		source.traits.append(_trait(id))
	var unit := BaseStats.make_unit(source, game.commander, _rules)
	assert_eq([unit.type.hp, unit.type.ini], [roundi(plain.type.hp * 1.1), plain.type.ini + 1])
	assert_eq([unit.get_resistance(Ids.DAMAGE_FIRE), plain.get_resistance(Ids.DAMAGE_FIRE)], [10, 0])
	assert_eq([unit.get_element(_rules), unit.get_perk(SkillData.PERK_STRIKE_BACK)], [Ids.DAMAGE_FIRE, 50])
	assert_almost_eq(unit.get_attack(), snappedf(plain.get_attack() * 1.1, 0.1), 0.0001, "a level-up raises the attack itself")
	assert_eq(unit.get_damage_multiplier(), 1.0, "and not the total")
	assert_gt(PowerRating.stack_power(unit, _rules), PowerRating.stack_power(plain, _rules) * 1.1)

	assert_eq(game.overworld.get_taught_elements(_rules), [] as Array[StringName])
	game.overworld.free_settlements(&"buried_miners")
	assert_eq(game.overworld.get_taught_elements(_rules), [Ids.DAMAGE_FIRE] as Array[StringName])
	var seen := {false: 0, true: 0}
	for is_free: bool in seen:
		var taught: Array[StringName] = []
		if is_free:
			taught.append(Ids.DAMAGE_FIRE)
		game.rng.set_seed(7)
		for i in 400:
			var stack := _stack(&"swordsman", 10, 32.0)
			stack.traits.assign([_trait(&"quick"), _trait(&"quick"), _trait(&"quick"), _trait(&"long_legs"), _trait(&"long_legs"), _trait(&"strike_back"), _trait(&"strike_back")])
			UnitTraits.roll_offer(stack, _content.unit_traits, taught, game.rng, _rules)
			seen[is_free] += int(stack.trait_offer.has(_trait(&"fire_edge")))
	assert_gt(seen[true], roundi(seen[false] * 1.3), "%s" % [seen])


func test_an_immune_unit_takes_nothing_and_the_rest_of_the_hit_still_counts() -> void:
	var target := StackState.from_type(-1, _type(&"goblin").duplicate() as UnitTypeData, Ids.SIDE_ENEMY, 50)
	target.type.resistances = {Ids.DAMAGE_PIERCING: 100} as Dictionary[StringName, int]
	var bow := _stack(&"bowman", 10, 36.0)
	assert_eq(Damage.expected_stack_damage(bow, target, false, 1.0, _rules), 0.0)
	_master(bow, &"concentrated")
	assert_eq(Damage.expected_stack_damage(bow, target, false, 1.0, _rules), 0.0, "concentrated cannot break an immunity")
	assert_eq(Damage.resolve_stack_attack(bow, target, 1, false, 1.0, 1.0, _rules).attack.amount, 0)
	target.type.resistances[Ids.DAMAGE_PIERCING] = 120
	assert_almost_eq(Damage.type_multiplier(_stack(&"dragon", 1, 0.0), target, _rules), 1.25, 0.0001, "slash and fire get through")


func test_mass_hits_the_others_in_the_cone_and_concentrated_hits_harder() -> void:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_type(&"commander"), _rules)
	config.commander_anchor = Vector2i(0, 11)
	var placement := BattleState.Placement.new()
	placement.source = _stack(&"swordsman", 40, 36.0)
	_master(placement.source, &"mass")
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
	var plain := Damage.expected_stack_damage(bow, sword, false, 1.0, _rules)
	_master(bow, &"concentrated")
	assert_gte(Damage.expected_stack_damage(bow, sword, false, 1.0, _rules), plain * 1.25)
	assert_almost_eq(Damage.expected_stack_damage(bow, sword, false, 1.0, _rules, true), plain, 0.0001, "not when it strikes back")
