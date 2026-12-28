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


func _item(id: StringName) -> GearData:
	return _content.gear.get_by_id(id) as GearData


func _set_gold(amount: int) -> void:
	_game.overworld.resources[Ids.RESOURCE_GOLD] = amount


func test_the_town_hall_opens_buildings_and_more_gold() -> void:
	assert_eq(_game.settlement.levels, {Ids.BUILDING_TOWN_HALL: 1, Ids.BUILDING_BARRACKS: 1} as Dictionary[StringName, int])
	assert_eq(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).error, ActionResult.ERR_NOT_ENOUGH_GOLD)
	_set_gold(100000)
	assert_eq(_game.build(Ids.BUILDING_TEMPLE, _content).error, ActionResult.ERR_TOWN_LEVEL)
	assert_true(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).ok)
	assert_eq(_game.build(Ids.BUILDING_ARCANE_TOWER, _content).error, ActionResult.ERR_TOWN_LEVEL, "no level above the town's")
	assert_eq(_game.on_new_day(_content), _rules.town_income[0])
	var gold := _game.overworld.get_resource(Ids.RESOURCE_GOLD)
	assert_true(_game.build(Ids.BUILDING_TOWN_HALL, _content).ok)
	var hall := _content.buildings.get_by_id(Ids.BUILDING_TOWN_HALL) as BuildingData
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), gold - hall.prices[1])
	assert_true(_game.build(Ids.BUILDING_TEMPLE, _content).ok)
	assert_eq(_game.on_new_day(_content), _rules.town_income[1])
	assert_true(_game.build(Ids.BUILDING_TOWN_HALL, _content).ok)
	assert_eq(_game.build(Ids.BUILDING_TOWN_HALL, _content).error, ActionResult.ERR_NOT_AVAILABLE, "three levels")


func test_the_barracks_opens_units_to_recruit() -> void:
	_set_gold(100000)
	_game.overworld.place_party(_game.overworld.objects[_game.find_base()]["tile"])
	var open := func() -> Array: return _game.recruiting.available.keys().filter(
		func(id: StringName) -> bool: return _game.is_unlocked(_content.units.get_by_id(id) as UnitTypeData))
	assert_eq_deep(open.call().map(func(id: StringName) -> String: return id), ["bowman", "swordsman"])
	assert_eq(_game.recruit(&"griffin", 1, _content).error, ActionResult.ERR_BARRACKS_LEVEL)
	_game.settlement.levels[Ids.BUILDING_BARRACKS] = 2
	assert_true(_game.recruit(&"griffin", 1, _content).ok)
	assert_eq(_game.recruit(&"dragon", 1, _content).error, ActionResult.ERR_BARRACKS_LEVEL)


func test_the_barracks_improves_the_tier_of_a_stack_for_gold() -> void:
	var stack := _game.army.find_stack(&"swordsman")
	var plain := BaseStats.make_unit(stack, _game.commander, _rules)
	_set_gold(100000)
	assert_eq(_game.improve_tier(&"swordsman", _content).error, ActionResult.ERR_OUT_OF_RANGE)
	_game.overworld.place_party(_game.overworld.objects[_game.find_base()]["tile"])
	var cost := UnitTiers.next_price(stack, _rules)
	_set_gold(cost - 1)
	assert_eq(_game.improve_tier(&"swordsman", _content).error, ActionResult.ERR_NOT_ENOUGH_GOLD)
	_set_gold(cost)
	assert_true(_game.improve_tier(&"swordsman", _content).ok)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), 0)
	assert_eq(stack.barracks_tier, 2)
	var better := BaseStats.make_unit(stack, _game.commander, _rules)
	assert_eq(better.type.hp, roundi(plain.type.hp * (1.0 + _rules.unit_tier_stat_percent / 100.0)))
	assert_eq(better.top_hp, better.type.hp)
	assert_gt(better.type.atk, plain.type.atk)
	assert_eq(better.type.ini, plain.type.ini + _rules.unit_tier_ini)
	assert_eq(better.get_level(_rules), plain.get_level(_rules), "a tier is not a level")
	assert_eq(_game.improve_tier(&"swordsman", _content).error, ActionResult.ERR_BARRACKS_LEVEL)


func test_recruits_pay_for_the_tier_of_the_stack_they_join() -> void:
	_game.overworld.place_party(_game.overworld.objects[_game.find_base()]["tile"])
	var type := _content.units.get_by_id(&"swordsman") as UnitTypeData
	_game.army.find_stack(&"swordsman").barracks_tier = 3
	_set_gold(1000)
	assert_true(_game.recruit(&"swordsman", 5, _content).ok)
	var each := Recruiting.price(type, 1, _rules) + UnitTiers.step_price(type, 2, _rules) + UnitTiers.step_price(type, 3, _rules)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), 1000 - 5 * each)
	assert_eq(_game.army.find_stack(&"swordsman").barracks_tier, 3)


func test_the_tier_of_a_stack_survives_a_save() -> void:
	_game.army.find_stack(&"swordsman").barracks_tier = 3
	var data := SaveSystem.to_dict(_game)
	assert_eq(SaveSystem.from_dict(data, _content).state.army.find_stack(&"swordsman").barracks_tier, 3)
	data["army"]["stacks"][0].erase("tier")
	assert_eq(SaveSystem.from_dict(data, _content).state.army.stacks[0].barracks_tier, 1, "an older save")
	data["army"]["stacks"][0]["tier"] = 9
	assert_false(SaveSystem.from_dict(data, _content).ok)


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
		assert_eq(_item(item_id).tier, 1, "the level of the town")
	assert_true(_game.buy_item(stock[0], _content).ok)
	assert_eq(_game.buy_item(stock[0], _content).error, ActionResult.ERR_NOT_AVAILABLE, "sold")
	assert_eq(_game.army.gear_bag.size(), 1)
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
	assert_true(_game.equip_item(&"swordsman", _item(&"honed_weapons"), _rules))
	assert_eq(stack.gear, [_item(&"honed_weapons")] as Array[GearData])
	assert_false(_game.equip_item(&"swordsman", _item(&"tempered_weapons"), _rules))
	stack.xp = 4 * _rules.unit_battles_per_level
	assert_true(_game.equip_item(&"swordsman", _item(&"tempered_weapons"), _rules), "a second weapon fits the second slot")
	assert_eq(army.gear_bag, {_item(&"padded_jackets"): 1} as Dictionary[GearData, int])
	army.set_creature_count(&"swordsman", 0)
	assert_eq(army.gear_bag.size(), 3, "all in the bag")


func test_worn_equipment_raises_the_stack_and_sleeps_with_its_level() -> void:
	var stack := _game.army.find_stack(&"swordsman")
	var plain := BaseStats.make_unit(stack, _game.commander, _rules)
	stack.gear = [_item(&"honed_weapons"), _item(&"padded_jackets")]
	var weapons := stack.type.atk * _item(&"honed_weapons").get_bonus(Ids.STAT_ATK) / 100.0
	assert_gt(weapons, 0.0)
	var armor := _item(&"padded_jackets")
	for level in [1, 5]:
		stack.xp = (level - 1) * _rules.unit_battles_per_level
		var raised := BaseStats.make_unit(stack, _game.commander, _rules)
		var is_open: bool = level == 5
		assert_almost_eq(raised.type.atk, snappedf(plain.type.atk + weapons, 0.1), 0.0001, "ATK is kept to one decimal")
		assert_eq(raised.get_resistance(Ids.DAMAGE_SLASH),
			plain.get_resistance(Ids.DAMAGE_SLASH) + (armor.get_bonus(Ids.STAT_RESIST) if is_open else 0))
		assert_eq(raised.type.hp, roundi(plain.type.hp * (1.0 + (armor.get_bonus(Ids.STAT_HP) if is_open else 0) / 100.0)))
		assert_eq(raised.top_hp, raised.type.hp)


func test_a_save_from_before_the_town_hall_still_loads() -> void:
	var data := SaveSystem.to_dict(_game)
	data["settlement"] = {"built": ["barracks", "forge", "equipment_shop"]}
	data["commander"]["upgrades"] = {"swordsman": {"weapons": 2}}
	var loaded := SaveSystem.from_dict(data, _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.settlement.levels, {Ids.BUILDING_TOWN_HALL: 1, Ids.BUILDING_BARRACKS: 1, Ids.BUILDING_EQUIPMENT_SHOP: 1} as Dictionary[StringName, int])
