extends GutTest
# Equipment for heroes: who can wear it, what it changes, where it is found, and the save. And the commander, who does not
# fight any more.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = AllChampions.with_places(_content.rules)
	_rules.crit_chance = 0.0


func _type(id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(id) as UnitTypeData


func _hero(id: StringName) -> StackState:
	return StackState.from_type(-1, _type(id), Ids.SIDE_HERO, 1)


## A commander who has found these items.
func _commander(item_ids: Array[StringName]) -> CommanderState:
	var commander := CommanderState.create(_type(&"commander"), _rules)
	for item_id in item_ids:
		assert_true(commander.hero_gear.add_item(_content.hero_gear.get_by_id(item_id) as HeroGearData), item_id)
	return commander


## The commander (unit 1) with one hero (2) beside an enemy stack (3) of one creature, and another far away (4).
func _battle(commander: CommanderState, hero: StackState) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = commander
	var placement := BattleState.Placement.new()
	placement.source = hero
	placement.anchor = Vector2i(2, 0)
	config.placements.append(placement)
	config.enemies = [StackState.from_type(-1, _type(&"goblin"), Ids.SIDE_ENEMY, 1),
		StackState.from_type(-1, _type(&"goblin"), Ids.SIDE_ENEMY, 50)]
	config.rng = Rng.new()
	config.rules = _rules
	config.collection = CardCollection.new()
	config.collection.add_card(&"spark")
	config.cards = _content.cards
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config))
	battle.stacks[3].anchor = Vector2i(3, 0)
	assert_true(battle.start().ok)
	return battle


func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 100:
		if battle.active_unit_id == unit_id:
			return
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	fail_test("unit %d gets no turn" % unit_id)


func test_a_hero_wears_what_its_class_can_and_only_while_worn_it_counts():
	var commander := _commander([&"winter_edge", &"dragon_lance", &"dragonhide_cloak", &"cinder_bow"])
	var knight := _hero(&"knight")
	var bare := BaseStats.raise(knight.type, commander)
	var ranger := _hero(&"archer")
	assert_false(commander.equip_hero_gear(&"cinder_bow", knight, _rules), "a Ranger's")
	assert_false(commander.equip_hero_gear(&"red_thread", knight, _rules), "not found yet")
	assert_true(commander.equip_hero_gear(&"dragonhide_cloak", knight, _rules))
	assert_false(commander.equip_hero_gear(&"dragonhide_cloak", ranger, _rules), "somebody wears it")
	assert_true(commander.equip_hero_gear(&"dragon_lance", knight, _rules))
	assert_true(commander.unequip_hero_gear(&"dragon_lance", knight))
	assert_true(commander.equip_hero_gear(&"winter_edge", knight, _rules))
	assert_eq(commander.hero_gear.get_bag().map(func(item: HeroGearData) -> StringName: return item.id),
		[&"dragon_lance", &"cinder_bow"])
	var raised := BaseStats.raise(knight.type, commander)
	assert_eq([raised.hp - bare.hp, raised.atk - bare.atk, raised.ini - bare.ini], [40, 2, 0])
	assert_eq(raised.get_resistance(Ids.DAMAGE_BLUNT) - bare.get_resistance(Ids.DAMAGE_BLUNT), 15)
	var unit := BaseStats.make_unit(knight, commander, _rules)
	assert_eq([unit.get_element(_rules), unit.get_element_share(_rules)], [Ids.DAMAGE_COLD, _rules.element_share])
	assert_eq(BaseStats.raise(ranger.type, commander), ranger.type, "nothing for anybody else")
	knight.top_hp = raised.hp
	assert_true(commander.unequip_hero_gear(&"dragonhide_cloak", knight))
	assert_eq(knight.top_hp, bare.hp, "never above the maximum")
	assert_eq(knight.type.get_resistance(Ids.DAMAGE_BLUNT), _type(&"knight").get_resistance(Ids.DAMAGE_BLUNT))


func test_the_red_thread_brings_mana_and_the_staff_makes_class_powers_cheaper():
	var commander := _commander([&"red_thread", &"deep_well_staff"])
	var knight := _hero(&"knight")
	assert_true(commander.equip_hero_gear(&"red_thread", knight, _rules))
	var battle := _battle(commander, knight)
	_run_to(battle, 2)
	battle.deck.mana = 1
	battle.stacks[3].top_hp = 1
	assert_true(battle.apply_action(CombatAction.attack(2, 3)).ok)
	assert_true(battle.stacks[3].is_dead())
	assert_eq(battle.deck.mana, 2)
	# The staff: Iria's own ability keeps its price.
	var mage := _hero(&"mage")
	commander.hero_ranks.xp[&"mage"] = mage.type.hero_classes[0].rank_xp[HeroClassData.POWER_RANK - 1]
	var before := BaseStats.raise(mage.type, commander).abilities.map(func(ability: AbilityData) -> int: return ability.mana_cost)
	assert_true(commander.equip_hero_gear(&"deep_well_staff", mage, _rules))
	var after := BaseStats.raise(mage.type, commander).abilities.map(func(ability: AbilityData) -> int: return ability.mana_cost)
	assert_eq(after, [before[0], before[1] - 1])
	# In battle it can really use the power, and pays the lower price.
	battle = _battle(commander, mage)
	_run_to(battle, 2)
	battle.deck.mana = after[1]
	var used := battle.apply_action(CombatAction.ability(2, mage.type.hero_classes[0].power.id, 3))
	assert_true(used.ok, used.error)
	assert_eq(battle.deck.mana, 0)
	assert_true(used.events.any(func(event: Dictionary) -> bool: return event["type"] == BattleState.EVENT_DAMAGED))


func test_bosses_always_give_equipment_somebody_can_wear_and_each_item_comes_once():
	var game := GameState.new_game(_content, [], 5)
	var fitting := _content.hero_gear.get_all().filter(func(item: HeroGearData) -> bool:
		return game.army.champions.any(func(hero: StackState) -> bool: return item.fits(hero.type)))
	var count := _content.hero_gear.get_all().size()
	for i in count:
		var loot := GameState.Loot.new()
		EncounterRewards.roll_hero_gear(1, true, game, _content, loot)
		assert_eq(loot.hero_gear_ids.size(), 1)
		if i < fitting.size():
			assert_true(fitting.has(_content.hero_gear.get_by_id(loot.hero_gear_ids[0])), "what the army can use comes first")
	assert_eq(game.commander.hero_gear.owned.size(), count)
	var last := GameState.Loot.new()
	EncounterRewards.roll_hero_gear(1, true, game, _content, last)
	assert_eq(last.hero_gear_ids.size(), 0, "nothing is left")
	var found := 0
	for i in 1000:
		game.commander.hero_gear = HeroGearState.new()
		var loot := GameState.Loot.new()
		EncounterRewards.roll_hero_gear(1, false, game, _content, loot)
		found += loot.hero_gear_ids.size()
	assert_almost_eq(found / 1000.0, _content.rules.hero_gear_chance, 0.04, "any other fight")


func test_equipment_survives_the_save_and_the_commanders_old_weapon_goes_to_the_heroes():
	var game := GameState.new_game(_content, [], 1)
	game.army.add_champion(_type(&"knight"))
	var knight := game.army.get_champion(&"knight")
	for item_id: StringName in [&"padded_coat", &"swift_feather"]:
		game.commander.hero_gear.add_item(_content.hero_gear.get_by_id(item_id) as HeroGearData)
	assert_true(game.commander.equip_hero_gear(&"padded_coat", knight, _rules))
	knight.top_hp = BaseStats.max_hp(knight.type, game.commander)
	var data: Dictionary = SaveSystem.to_dict(game)
	data["commander"]["gear"] = {"owned": ["dragon_lance", "old_tome"], "equipped": {"weapon": "dragon_lance", "relic": "old_tome"}}
	var loaded := SaveSystem.from_json(JSON.stringify(data), _content)
	assert_true(loaded.ok, loaded.error)
	var gear := loaded.state.commander.hero_gear
	assert_eq(gear.owned.map(func(item: HeroGearData) -> StringName: return item.id),
		[&"dragon_lance", &"padded_coat", &"swift_feather"])
	assert_eq(gear.wearers, {&"padded_coat": &"knight"} as Dictionary[StringName, StringName])
	assert_eq(loaded.state.army.get_champion(&"knight").top_hp, knight.top_hp, "with the HP of the coat")
	assert_eq(loaded.state.commander.gear.equipped.map(func(item: GearData) -> StringName: return item.id), [&"old_tome"])


func test_the_commander_never_attacks_and_never_strikes_back():
	var battle := _battle(_commander([]), _hero(&"knight"))
	battle.stacks[3].anchor = battle.stacks[1].anchor + Vector2i(2, 0)
	assert_eq(battle.get_distance(battle.stacks[1], battle.stacks[3]), 1)
	_run_to(battle, 1)
	assert_eq(battle.get_attack_targets(1), [] as Array[int])
	assert_eq(battle.apply_action(CombatAction.attack(1, 3)).error, ActionResult.ERR_INVALID_ACTION)
	_run_to(battle, 3)
	var enemy_hp := battle.stacks[3].get_total_hp()
	var hp := battle.stacks[1].get_total_hp()
	assert_true(battle.apply_action(CombatAction.attack(3, 1)).ok)
	assert_lt(battle.stacks[1].get_total_hp(), hp, "but it can be hit")
	assert_eq(battle.stacks[3].get_total_hp(), enemy_hp)
	# Alone it plays its cards once more, and then the battle is lost instead of going on for ever.
	battle.deal_damage(battle.stacks[2], 10000)
	for i in 100:
		if battle.is_battle_over:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.outcome, Ids.SIDE_ENEMY)
