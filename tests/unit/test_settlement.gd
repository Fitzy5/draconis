extends GutTest
# The buildings of the town and what they sell, and the equipment of creature stacks.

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


func test_the_town_hall_opens_buildings_units_and_more_gold() -> void:
	assert_eq(_game.settlement.levels, {Ids.BUILDING_TOWN_HALL: 1} as Dictionary[StringName, int])
	assert_eq(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).error, ActionResult.ERR_NOT_ENOUGH_GOLD)
	_set_gold(100000)
	assert_eq(_game.build(Ids.BUILDING_TEMPLE, _content).error, ActionResult.ERR_TOWN_LEVEL)
	assert_true(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).ok)
	assert_eq(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).error, ActionResult.ERR_TOWN_LEVEL, "no level above the town's")
	_game.overworld.place_party(_game.overworld.objects[_game.find_base()]["tile"])
	assert_eq(_game.recruit(&"cave_bear", 1, _content).error, ActionResult.ERR_TOWN_LEVEL)
	assert_eq(_game.on_new_day(_content), _rules.town_income[0])
	var gold := _game.overworld.get_resource(Ids.RESOURCE_GOLD)
	assert_true(_game.build(Ids.BUILDING_TOWN_HALL, _content).ok)
	var hall := _content.buildings.get_by_id(Ids.BUILDING_TOWN_HALL) as BuildingData
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), gold - hall.prices[1])
	assert_true(_game.build(Ids.BUILDING_TEMPLE, _content).ok)
	assert_true(_game.recruit(&"cave_bear", 1, _content).ok)
	assert_eq(_game.recruit(&"dragon", 1, _content).error, ActionResult.ERR_TOWN_LEVEL)
	assert_eq(_game.on_new_day(_content), _rules.town_income[1])
	assert_true(_game.build(Ids.BUILDING_TOWN_HALL, _content).ok)
	assert_eq(_game.build(Ids.BUILDING_TOWN_HALL, _content).error, ActionResult.ERR_NOT_AVAILABLE, "three levels")


func test_a_building_sells_the_abilities_of_its_trees_up_to_its_level() -> void:
	assert_eq(_game.buy_card(Ids.BUILDING_ARCANE_TOWER, &"fire_bolt", _content).error, ActionResult.ERR_NOT_BUILT)
	_set_gold(100000)
	_game.build(Ids.BUILDING_ARCANE_TOWER, _content)
	var sold := func() -> Array: return _game.get_cards_for_sale(Ids.BUILDING_ARCANE_TOWER, _content).map(
		func(card: CardData) -> StringName: return card.id)
	assert_true(sold.call().has(&"fire_bolt"))
	assert_false(sold.call().has(&"rain_of_arrows"), "tier 2")
	assert_false(sold.call().has(&"spark"), "a starting card")
	assert_eq(_game.buy_card(Ids.BUILDING_ARCANE_TOWER, &"rain_of_arrows", _content).error, ActionResult.ERR_NOT_AVAILABLE)
	var gold := _game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var owned := _game.collection.count_of(&"fire_bolt")
	assert_true(_game.buy_card(Ids.BUILDING_ARCANE_TOWER, &"fire_bolt", _content).ok)
	assert_eq(_game.collection.count_of(&"fire_bolt"), owned + 1)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), gold - _rules.card_prices[0])
	_game.build(Ids.BUILDING_TOWN_HALL, _content)
	_game.build(Ids.BUILDING_ARCANE_TOWER, _content)
	assert_true(sold.call().has(&"rain_of_arrows"))


func test_the_shop_changes_its_random_stock_every_few_days() -> void:
	_set_gold(100000)
	assert_true(_game.build(Ids.BUILDING_EQUIPMENT_SHOP, _content).ok)
	var stock := _game.settlement.stock.duplicate()
	assert_eq(stock.size(), _rules.shop_size)
	for item_id in stock:
		assert_eq(ItemPool.find(item_id, _content).get("tier"), 1, "the level of the town")
	assert_true(_game.buy_item(stock[0], _content).ok)
	assert_eq(_game.buy_item(stock[0], _content).error, ActionResult.ERR_NOT_AVAILABLE, "sold")
	assert_eq(_game.commander.gear.owned.size() + _game.commander.hero_gear.owned.size() + _game.army.gear_bag.size(), 1)
	for day in range(2, 2 + _rules.shop_days):
		_game.overworld.day = day
		_game.on_new_day(_content)
		assert_eq(_game.settlement.stock.size(), _rules.shop_size - (1 if day <= _rules.shop_days else 0), "day %d" % day)


func test_levels_open_places_and_the_equipment_of_a_lost_stack_comes_back() -> void:
	var army := _game.army
	var stack := army.find_stack(&"swordsman")
	var places: Array[int] = []
	for level in [1, 4, 5, 9, 10]:
		stack.xp = (level - 1) * _rules.unit_battles_per_level
		places.append(stack.get_gear_places(_rules))
	assert_eq(places, [1, 1, 2, 2, 3] as Array[int])
	stack.xp = 0.0
	for item_id: StringName in [&"honed_weapons", &"padded_jackets", &"tempered_weapons"]:
		army.add_gear(_item(item_id))
	assert_true(army.equip_gear(&"swordsman", _item(&"honed_weapons"), _rules))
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


func test_a_save_from_before_the_town_hall_still_loads() -> void:
	var data := SaveSystem.to_dict(_game)
	data["settlement"] = {"built": ["barracks", "forge", "equipment_shop"]}
	data["commander"]["upgrades"] = {"swordsman": {"weapons": 2}}
	var loaded := SaveSystem.from_dict(data, _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.settlement.levels, {Ids.BUILDING_TOWN_HALL: 1, Ids.BUILDING_EQUIPMENT_SHOP: 1} as Dictionary[StringName, int])
