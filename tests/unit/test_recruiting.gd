extends GutTest
# M12-T3: recruiting at the base (ROADMAP 4b.4.12).
# - The stock starts at one week of growth and grows on day 8, 15, 22, ...
# - Buying spends gold and availability and merges into the army; the 7-stack cap applies.
# - A refused purchase changes nothing: gold, availability and army are compared before and after.
# Most tests use a small catalog with round numbers; the last ones use the real data files.


var _units: DataCatalog
var _rules: RulesConfig
var _army: Army
var _world: OverworldState
var _base: Recruiting


func before_each():
	_units = DataCatalog.new()
	_add_type(&"swordsman", 40, 12)
	_add_type(&"dragon", 2500, 1)
	_add_type(&"goblin", 20, 0) # an enemy: never sold
	_add_type(&"knight", 0, 0, Ids.UNIT_KIND_CHAMPION)
	assert_eq(_units.errors, PackedStringArray())
	_rules = RulesConfig.new()
	_rules.army_max_stacks = 7
	_rules.growth_interval_days = 7
	_army = Army.new()
	_world = OverworldState.new()
	_world.add_resource(Ids.RESOURCE_GOLD, 1000)
	_base = Recruiting.new()
	_base.setup(_units)


func _add_type(id: StringName, cost: int, growth: int, kind: StringName = Ids.UNIT_KIND_CREATURE) -> UnitTypeData:
	var t := UnitTypeData.new()
	t.id = id
	t.display_name = String(id).capitalize()
	t.kind = kind
	t.hp = 10
	t.dmg_min = 1
	t.dmg_max = 3
	t.ini = 8
	t.gold_cost = cost
	t.weekly_growth = growth
	_units.add_resource(t, UnitTypeData)
	return t


func _buy(type_id: StringName, amount: int) -> ActionResult:
	return _base.buy(type_id, amount, _army, _world, _units, _rules)


func _gold() -> int:
	return _world.get_resource(Ids.RESOURCE_GOLD)


## Everything a purchase may change, as plain values.
func _snapshot() -> Dictionary:
	var stacks := {}
	for stack in _army.stacks:
		stacks[stack.type.id] = [stack.count, stack.start_count, stack.top_hp]
	return {"resources": _world.resources.duplicate(), "available": _base.available.duplicate(),
		"last_growth_day": _base.last_growth_day, "stacks": stacks, "champions": _army.champions.size()}


func _assert_refused(type_id: StringName, amount: int, error: StringName) -> void:
	var before := _snapshot()
	var result := _buy(type_id, amount)
	assert_false(result.ok, "%s x%d should be refused" % [type_id, amount])
	assert_eq(result.error, error)
	assert_eq(result.events, [] as Array[Dictionary])
	assert_eq(_snapshot(), before, "a refused purchase changes nothing")


# --- Starting stock and price ---------------------------------------------------------------------

func test_setup_stocks_one_week_of_every_type_for_sale():
	assert_eq(_base.available, {&"swordsman": 12, &"dragon": 1} as Dictionary[StringName, int],
		"no goblins (growth 0) and no champions")
	assert_eq(_base.last_growth_day, 1)


func test_setup_again_starts_over():
	_buy(&"swordsman", 5)
	_base.on_new_day(8, _units, _rules)
	_base.setup(_units)
	assert_eq(_base.available, {&"swordsman": 12, &"dragon": 1} as Dictionary[StringName, int])
	assert_eq(_base.last_growth_day, 1)


func test_price_is_gold_cost_times_amount():
	var swordsman := _units.get_by_id(&"swordsman") as UnitTypeData
	assert_eq(Recruiting.price(swordsman, 1), 40)
	assert_eq(Recruiting.price(swordsman, 12), 480)
	assert_eq(Recruiting.price(swordsman, 0), 0)


func test_price_rejects_a_missing_type_and_a_negative_amount():
	assert_eq(Recruiting.price(null, 1), 0)
	assert_push_error("Recruiting.price")
	assert_eq(Recruiting.price(_units.get_by_id(&"swordsman") as UnitTypeData, -1), 0)
	assert_push_error("Recruiting.price")


# --- Buying ---------------------------------------------------------------------------------------

func test_buy_spends_gold_and_availability_and_adds_a_stack():
	var result := _buy(&"swordsman", 5)
	assert_true(result.ok)
	assert_eq(_gold(), 800, "1000 - 5 * 40")
	assert_eq(_base.available[&"swordsman"], 7, "12 - 5")
	assert_eq(_base.available[&"dragon"], 1, "other types are untouched")
	assert_eq(_army.stacks.size(), 1)
	assert_eq(_army.find_stack(&"swordsman").count, 5)
	assert_eq(result.events, [{"type": Recruiting.EVENT_CREATURES_RECRUITED, "unit_type": &"swordsman",
		"amount": 5, "cost": 200, "gold_left": 800, "available_left": 7, "stack_count": 5}] as Array[Dictionary])


func test_buy_merges_into_the_stack_of_that_type():
	_army.add_creatures(_units.get_by_id(&"swordsman") as UnitTypeData, 30, _rules)
	var result := _buy(&"swordsman", 5)
	assert_true(result.ok)
	assert_eq(_army.stacks.size(), 1)
	assert_eq(_army.find_stack(&"swordsman").count, 35)
	assert_eq(_army.find_stack(&"swordsman").start_count, 35)
	assert_eq(result.events[0]["stack_count"], 35)


func test_buy_only_spends_gold():
	_world.add_resource(Ids.RESOURCE_FOOD, 9)
	_world.add_resource(Ids.RESOURCE_WOOD, 4)
	assert_true(_buy(&"swordsman", 1).ok)
	assert_eq(_world.get_resource(Ids.RESOURCE_FOOD), 9)
	assert_eq(_world.get_resource(Ids.RESOURCE_WOOD), 4)


func test_buy_everything_available_then_nothing_is_left():
	assert_true(_buy(&"swordsman", 12).ok)
	assert_eq(_base.available[&"swordsman"], 0)
	_assert_refused(&"swordsman", 1, ActionResult.ERR_NOT_AVAILABLE)


func test_buy_with_exactly_enough_gold():
	_world.add_resource(Ids.RESOURCE_GOLD, -800)
	assert_true(_buy(&"swordsman", 5).ok, "200 gold buys 5 at 40")
	assert_eq(_gold(), 0)


func test_buy_one_gold_short_is_refused():
	_world.add_resource(Ids.RESOURCE_GOLD, -801)
	_assert_refused(&"swordsman", 5, ActionResult.ERR_NOT_ENOUGH_GOLD)


func test_buy_more_than_available_is_refused():
	_world.add_resource(Ids.RESOURCE_GOLD, 100000)
	_assert_refused(&"swordsman", 13, ActionResult.ERR_NOT_AVAILABLE)


func test_buy_zero_or_negative_is_refused():
	_assert_refused(&"swordsman", 0, ActionResult.ERR_INVALID_ACTION)
	_assert_refused(&"swordsman", -3, ActionResult.ERR_INVALID_ACTION)


func test_buy_what_the_base_does_not_sell_is_refused():
	for type_id: StringName in [&"unicorn", &"goblin", &"knight"]:
		_assert_refused(type_id, 1, ActionResult.ERR_INVALID_TARGET)


func test_buy_a_type_missing_from_the_stock_is_refused():
	_base.available.erase(&"swordsman")
	_assert_refused(&"swordsman", 1, ActionResult.ERR_NOT_AVAILABLE)


func test_buy_an_eighth_stack_is_refused_but_a_merge_still_works():
	for i in 6:
		_army.add_creatures(_add_type(StringName("filler_%d" % i), 10, 1), 1, _rules)
	assert_true(_buy(&"swordsman", 1).ok, "the 7th stack fits")
	assert_eq(_army.stacks.size(), 7)
	_world.add_resource(Ids.RESOURCE_GOLD, 5000)
	_assert_refused(&"dragon", 1, ActionResult.ERR_ARMY_FULL)
	assert_true(_buy(&"swordsman", 2).ok, "a full army can still grow a stack it has")
	assert_eq(_army.find_stack(&"swordsman").count, 3)
	assert_eq(_army.stacks.size(), 7)


func test_champions_do_not_count_toward_the_cap():
	_rules.army_max_stacks = 1
	assert_true(_army.add_champion(_units.get_by_id(&"knight") as UnitTypeData))
	assert_true(_buy(&"swordsman", 1).ok)


func test_buy_without_an_army_fails_loudly():
	var before := _snapshot()
	var result := _base.buy(&"swordsman", 1, null, _world, _units, _rules)
	assert_false(result.ok)
	assert_eq(result.error, ActionResult.ERR_INVALID_ACTION)
	assert_push_error("Recruiting.buy")
	assert_eq(_snapshot(), before)


# --- Weekly growth --------------------------------------------------------------------------------

func test_stock_grows_on_day_8_15_22_and_no_other_day():
	var growth_days: Array[int] = []
	for day in range(2, 30):
		if _base.on_new_day(day, _units, _rules):
			growth_days.append(day)
	assert_eq(growth_days, [8, 15, 22, 29] as Array[int])
	assert_eq(_base.available[&"swordsman"], 60, "12 at the start + 4 * 12")
	assert_eq(_base.available[&"dragon"], 5)
	assert_eq(_base.last_growth_day, 29)


func test_growth_adds_to_what_is_left():
	_buy(&"swordsman", 10)
	assert_false(_base.on_new_day(7, _units, _rules))
	assert_eq(_base.available[&"swordsman"], 2)
	assert_true(_base.on_new_day(8, _units, _rules))
	assert_eq(_base.available[&"swordsman"], 14, "2 left + 12")
	assert_eq(_gold(), 600, "growth is free")


func test_the_same_day_never_grows_twice():
	assert_true(_base.on_new_day(8, _units, _rules))
	assert_false(_base.on_new_day(8, _units, _rules))
	assert_eq(_base.available[&"swordsman"], 24)


func test_a_late_call_adds_every_missed_week_and_keeps_the_calendar():
	assert_true(_base.on_new_day(17, _units, _rules))
	assert_eq(_base.available[&"swordsman"], 36, "days 8 and 15")
	assert_eq(_base.last_growth_day, 15)
	assert_false(_base.on_new_day(21, _units, _rules))
	assert_true(_base.on_new_day(22, _units, _rules))


func test_an_earlier_day_changes_nothing():
	_base.on_new_day(15, _units, _rules)
	var before := _snapshot()
	assert_false(_base.on_new_day(1, _units, _rules))
	assert_eq(_snapshot(), before)


func test_growth_never_adds_types_that_are_not_sold():
	_base.on_new_day(8, _units, _rules)
	assert_false(_base.available.has(&"goblin"))
	assert_false(_base.available.has(&"knight"))


func test_the_interval_comes_from_the_rules():
	_rules.growth_interval_days = 3
	assert_false(_base.on_new_day(3, _units, _rules))
	assert_true(_base.on_new_day(4, _units, _rules))


func test_new_day_without_an_interval_fails_loudly():
	_rules.growth_interval_days = 0
	assert_false(_base.on_new_day(8, _units, _rules))
	assert_push_error("Recruiting.on_new_day")
	assert_string_contains("\n".join(_rules.validate()), "growth_interval_days must be at least 1 (got 0)")


# --- The real data --------------------------------------------------------------------------------

func test_real_data_sells_the_ten_roster_creatures():
	var content := Content.load_default()
	assert_eq(content.errors, PackedStringArray())
	assert_eq(content.rules.growth_interval_days, 7, "4b.4.12 [PLACEHOLDER]")
	var base := Recruiting.new()
	base.setup(content.units)
	var ids: Array[StringName] = []
	ids.assign(base.available.keys())
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(ids, [&"acolyte", &"battle_mage", &"bowman", &"cave_bear", &"dragon", &"griffin", &"hydra",
		&"skirmisher", &"storm_shaman", &"swordsman"] as Array[StringName])
	for type_id in ids:
		assert_eq(base.available[type_id], (content.units.get_by_id(type_id) as UnitTypeData).weekly_growth)


func test_real_data_buying_five_bowmen():
	var content := Content.load_default()
	var base := Recruiting.new()
	base.setup(content.units)
	var army := Army.new()
	for type_id: StringName in content.rules.starter_army:
		army.add_creatures(content.units.get_by_id(type_id) as UnitTypeData, content.rules.starter_army[type_id],
			content.rules)
	var world := OverworldState.new()
	world.add_resource(Ids.RESOURCE_GOLD, 260)
	assert_true(base.buy(&"bowman", 5, army, world, content.units, content.rules).ok)
	assert_eq(army.find_stack(&"bowman").count, 25, "20 at the start + 5")
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 10, "260 - 5 * 50")
	assert_eq(army.stacks.size(), 3)
