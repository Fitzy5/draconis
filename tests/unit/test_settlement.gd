extends GutTest
# The buildings of the base, and the equipment for creature stacks that one of them sells.

var _content: Content
var _rules: RulesConfig
var _game: GameState


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 5)


func _item(id: StringName) -> ArmyGearData:
	return _content.army_gear.get_by_id(id) as ArmyGearData


func _set_gold(amount: int) -> void:
	_game.overworld.resources[Ids.RESOURCE_GOLD] = amount


func test_a_new_game_has_the_barracks_and_gold_buys_the_rest() -> void:
	assert_eq(_game.settlement.built, [Ids.BUILDING_BARRACKS] as Array[StringName])
	_set_gold(5000)
	assert_eq(_game.buy_upgrade(&"swordsman", &"weapons", _content).error, ActionResult.ERR_NOT_BUILT)
	assert_eq(_game.buy_army_gear(&"honed_weapons", &"swordsman", _content).error, ActionResult.ERR_NOT_BUILT)
	var forge := _content.buildings.get_by_id(Ids.BUILDING_FORGE) as BuildingData
	_set_gold(forge.price - 1)
	assert_eq(_game.build(forge.id, _content).error, ActionResult.ERR_NOT_ENOUGH_GOLD)
	_set_gold(forge.price + 5000)
	assert_true(_game.build(forge.id, _content).ok)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), 5000)
	assert_eq(_game.build(forge.id, _content).error, ActionResult.ERR_NOT_AVAILABLE, "only once")
	assert_true(_game.buy_upgrade(&"swordsman", &"weapons", _content).ok)


func test_levels_open_places_and_the_equipment_of_a_lost_stack_comes_back() -> void:
	_game.settlement.built.append(Ids.BUILDING_EQUIPMENT_SHOP)
	_set_gold(20000)
	var army := _game.army
	var stack := army.find_stack(&"swordsman")
	var places: Array[int] = []
	for level in [1, 4, 5, 9, 10]:
		stack.xp = (level - 1) * _rules.unit_battles_per_level
		places.append(stack.get_gear_places(_rules))
	assert_eq(places, [1, 1, 2, 2, 3] as Array[int])
	stack.xp = 0.0
	assert_eq(_game.buy_army_gear(&"honed_weapons", &"swordsman", _content).events[0]["worn_by"], &"swordsman")
	assert_eq(_game.buy_army_gear(&"padded_jackets", &"swordsman", _content).events[0]["worn_by"], &"", "no place yet: the bag")
	assert_true(_game.buy_army_gear(&"tempered_weapons", &"swordsman", _content).ok)
	assert_eq(stack.gear, [_item(&"honed_weapons")] as Array[ArmyGearData])
	assert_false(army.equip_gear(&"swordsman", _item(&"tempered_weapons"), _rules))
	stack.xp = 4 * _rules.unit_battles_per_level
	assert_true(army.equip_gear(&"swordsman", _item(&"tempered_weapons"), _rules), "a second weapon fits the second slot")
	assert_eq(army.gear_bag, {_item(&"padded_jackets"): 1} as Dictionary[ArmyGearData, int])
	army.set_creature_count(&"swordsman", 0)
	assert_eq(army.gear_bag.size(), 3, "all in the bag")


func test_worn_equipment_raises_the_stack_and_sleeps_with_its_level() -> void:
	var stack := _game.army.find_stack(&"swordsman")
	var plain := BaseStats.make_unit(stack, _game.commander, _rules)
	stack.gear = [_item(&"honed_weapons"), _item(&"padded_jackets")]
	var weapons := _item(&"honed_weapons").get_bonus(Ids.STAT_ATK)
	var armor := _item(&"padded_jackets")
	for level in [1, 5]:
		stack.xp = (level - 1) * _rules.unit_battles_per_level
		var raised := BaseStats.make_unit(stack, _game.commander, _rules)
		var is_open: bool = level == 5
		assert_eq(raised.type.atk, plain.type.atk + weapons)
		assert_eq(raised.get_resistance(Ids.DAMAGE_SLASH),
			plain.get_resistance(Ids.DAMAGE_SLASH) + (armor.get_bonus(Ids.STAT_RESIST) if is_open else 0))
		assert_eq(raised.type.hp, roundi(plain.type.hp * (1.0 + (armor.get_bonus(Ids.STAT_HP_PCT) if is_open else 0) / 100.0)))
		assert_eq(raised.top_hp, raised.type.hp)


func test_a_save_from_before_the_buildings_keeps_its_forge() -> void:
	_game.commander.upgrades.set_level(&"swordsman", _content.upgrades.get_by_id(&"armor") as UpgradePathData, 1)
	var data := SaveSystem.to_dict(_game)
	data.erase("settlement")
	assert_eq(SaveSystem.from_dict(data, _content).state.settlement.built,
		[Ids.BUILDING_BARRACKS, Ids.BUILDING_FORGE] as Array[StringName])
