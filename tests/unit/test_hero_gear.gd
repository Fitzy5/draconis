extends GutTest
# Equipment on heroes: what it changes, special pieces, where it is found, and the save. And the commander's attacks.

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


func _item(id: StringName) -> GearData:
	return _content.gear.get_by_id(id) as GearData


## A game with this hero in the army and these items in the bag.
func _game_with(hero_ids: Array[StringName], item_ids: Array[StringName]) -> GameState:
	var game := GameState.new_game(_content, [], 5)
	for hero_id in hero_ids:
		game.army.add_champion(_type(hero_id))
	for item_id in item_ids:
		game.army.add_gear(_item(item_id))
	return game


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


func test_equipment_counts_only_for_its_wearer_and_only_while_worn():
	var game := _game_with([&"knight", &"archer"], [&"winter_edge", &"dragon_lance", &"dragonhide_cloak", &"banner_of_war"])
	var commander := game.commander
	var knight := game.army.get_champion(&"knight")
	var archer := game.army.get_champion(&"archer")
	var bare := BaseStats.raise(knight.type, commander)
	assert_false(game.equip_item(&"knight", _item(&"banner_of_war"), _rules), "only for the commander")
	assert_false(game.equip_item(&"swordsman", _item(&"winter_edge"), _rules), "not for soldiers")
	assert_false(game.equip_item(&"knight", _item(&"red_thread"), _rules), "not found yet")
	assert_true(game.equip_item(&"knight", _item(&"dragonhide_cloak"), _rules))
	assert_false(game.equip_item(&"archer", _item(&"dragonhide_cloak"), _rules), "there is only one, and somebody wears it")
	assert_true(game.equip_item(&"knight", _item(&"dragon_lance"), _rules))
	assert_true(game.unequip_item(&"knight", _item(&"dragon_lance"), _rules))
	assert_true(game.equip_item(&"knight", _item(&"winter_edge"), _rules))
	assert_eq(game.army.gear_bag, {_item(&"banner_of_war"): 1, _item(&"dragon_lance"): 1} as Dictionary[GearData, int])
	var raised := BaseStats.raise(knight.type, commander)
	assert_eq([raised.hp, raised.atk, raised.ini], [bare.hp + roundi(bare.hp * 0.35), bare.atk + roundi(bare.atk * 0.2), bare.ini])
	assert_eq(raised.get_resistance(Ids.DAMAGE_BLUNT) - bare.get_resistance(Ids.DAMAGE_BLUNT), 10)
	var unit := BaseStats.make_unit(knight, commander, _rules)
	assert_eq([unit.get_element(_rules), unit.get_element_share(_rules)], [Ids.DAMAGE_COLD, _rules.element_share])
	assert_eq(BaseStats.raise(archer.type, commander), archer.type, "nothing for anybody else")
	knight.top_hp = raised.hp
	assert_true(game.unequip_item(&"knight", _item(&"dragonhide_cloak"), _rules))
	assert_eq(knight.top_hp, bare.hp, "never above the maximum")
	assert_eq(knight.type.get_resistance(Ids.DAMAGE_BLUNT), _type(&"knight").get_resistance(Ids.DAMAGE_BLUNT))


func test_the_red_thread_brings_mana_and_the_staff_makes_class_powers_cheaper():
	var game := _game_with([&"knight", &"mage"], [&"red_thread", &"deep_well_staff"])
	var commander := game.commander
	assert_true(game.equip_item(&"knight", _item(&"red_thread"), _rules))
	var battle := _battle(commander, game.army.get_champion(&"knight"))
	_run_to(battle, 2)
	battle.deck.mana = 1
	battle.stacks[3].top_hp = 1
	assert_true(battle.apply_action(CombatAction.attack(2, 3)).ok)
	assert_true(battle.stacks[3].is_dead())
	assert_eq(battle.deck.mana, 2)
	# The staff: Iria's own ability keeps its price.
	var mage := game.army.get_champion(&"mage")
	commander.hero_ranks.xp[&"mage"] = mage.type.hero_classes[0].rank_xp[HeroClassData.POWER_RANK - 1]
	var before := BaseStats.raise(mage.type, commander).abilities.map(func(ability: AbilityData) -> int: return ability.mana_cost)
	assert_true(game.equip_item(&"mage", _item(&"deep_well_staff"), _rules))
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


func test_special_pieces_are_found_once_and_common_ones_never_run_out():
	var game := _game_with([&"knight"], [])
	for i in 600:
		EncounterRewards.give_gear(EncounterRewards.pick_gear(1 + i % 3, game, _content), game, GameState.Loot.new())
	for item: GearData in _content.gear.get_all():
		assert_true(game.army.gear_bag.has(item), "%s is found" % item.id)
		if item.is_unique():
			assert_eq(game.army.gear_bag[item], 1, item.id)
	assert_true(game.equip_item(&"commander", _item(&"red_thread"), _rules))
	assert_true(ItemPool.is_taken(_item(&"red_thread"), game), "worn counts too")


func test_equipment_survives_the_save_also_one_with_equipment_for_heroes_apart():
	var game := _game_with([&"knight"], [&"padded_coat", &"swift_feather"])
	var knight := game.army.get_champion(&"knight")
	assert_true(game.equip_item(&"knight", _item(&"padded_coat"), _rules))
	knight.top_hp = BaseStats.max_hp(knight.type, game.commander)
	var data := SaveSystem.to_dict(game)
	var loaded := SaveSystem.from_json(JSON.stringify(data), _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq([loaded.state.commander.gear.worn, loaded.state.army.gear_bag], [game.commander.gear.worn, game.army.gear_bag])
	data["army"]["gear_bag"] = {}
	data["commander"]["gear"] = {"owned": ["dragon_lance", "old_tome"], "equipped": {"weapon": "dragon_lance", "relic": "old_tome"}}
	data["commander"]["hero_gear"] = {"owned": ["padded_coat", "swift_feather"], "worn": {"padded_coat": "knight"}}
	loaded = SaveSystem.from_json(JSON.stringify(data), _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.get_worn(&"knight"), [_item(&"padded_coat")] as Array[GearData])
	assert_eq(loaded.state.get_worn(&"commander"), [_item(&"dragon_lance"), _item(&"old_tome")] as Array[GearData])
	assert_eq(loaded.state.army.gear_bag, {_item(&"swift_feather"): 1} as Dictionary[GearData, int])
	assert_eq(loaded.state.army.get_champion(&"knight").top_hp, knight.top_hp, "with the HP of the coat")


func test_the_commander_attacks_and_strikes_back():
	var battle := _battle(_game_with([], []).commander, _hero(&"knight"))
	battle.stacks[3].anchor = battle.stacks[1].anchor + Vector2i(2, 0)
	assert_eq(battle.get_distance(battle.stacks[1], battle.stacks[3]), 1)
	_run_to(battle, 1)
	var enemy_hp := battle.stacks[3].get_total_hp()
	assert_true(battle.apply_action(CombatAction.attack(1, 3)).ok)
	assert_lt(battle.stacks[3].get_total_hp(), enemy_hp)
	_run_to(battle, 3)
	enemy_hp = battle.stacks[3].get_total_hp()
	assert_true(battle.apply_action(CombatAction.attack(3, 1)).ok)
	assert_lt(battle.stacks[3].get_total_hp(), enemy_hp, "it strikes back")
