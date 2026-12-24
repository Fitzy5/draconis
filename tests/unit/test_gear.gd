extends GutTest
# M17-T3: commander gear (ROADMAP 4c.5.4). Acceptance:
#   - the 12 items have the 4c.5.4 values;
#   - equipping, swapping and removing change stats exactly and never leave a bonus behind; losing HP gear never kills;
#   - the banner reaches every stack in battle and the power rating;
#   - a chest gives its item; gear and the HP it allows survive save and load.

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _commander(item_ids: Array[StringName] = []) -> CommanderState:
	var commander := CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	for item_id in item_ids:
		commander.gear.add_item(_content.gear.get_by_id(item_id) as GearData)
	return commander


## [max HP, ATK, DEF, INI, SP, KN] as battle and cards see them.
func _stats(commander: CommanderState) -> Array[int]:
	var stack := commander.make_battle_stack(1, _rules)
	return [commander.get_max_hp(_rules), stack.get_stat(Ids.STAT_ATK), stack.get_stat(Ids.STAT_DEF),
		stack.get_stat(Ids.STAT_INI), commander.get_spell_power(), commander.get_knowledge()]


func test_the_12_items_have_their_values():
	var expected: Dictionary[StringName, Dictionary] = {
		&"iron_sword": {&"atk": 2}, &"rune_blade": {&"atk": 3, &"spell_power": 1}, &"dragon_lance": {&"atk": 6, &"ini": 2},
		&"chain_mail": {&"hp": 40}, &"plate_armor": {&"hp": 60, &"def": 3}, &"red_aegis": {&"hp": 100, &"def": 5},
		&"banner_of_haste": {&"ini": 1}, &"banner_of_iron": {&"def": 2}, &"banner_of_war": {&"atk": 3},
		&"old_tome": {&"spell_power": 1}, &"fire_orb": {&"spell_power": 2}, &"crown_of_stars": {&"spell_power": 4},
	}
	var items := _content.gear.get_all().filter(func(item: GearData) -> bool: return not item.is_army_item())
	assert_eq(items.size(), expected.size())
	for item_id in expected:
		assert_eq(Dictionary((_content.gear.get_by_id(item_id) as GearData).bonuses), expected[item_id], item_id)


func test_equip_swap_and_remove_change_stats_exactly():
	var commander := _commander([&"iron_sword", &"dragon_lance", &"red_aegis", &"crown_of_stars", &"banner_of_war"])
	assert_eq(_stats(commander), [250, 4, 4, 9, 2, 2], "bare")
	assert_true(commander.equip_gear(&"iron_sword", _rules))
	assert_eq(_stats(commander), [250, 6, 4, 9, 2, 2])
	assert_false(commander.equip_gear(&"iron_sword", _rules), "already worn")
	assert_false(commander.equip_gear(&"fire_orb", _rules), "not owned")
	for item_id: StringName in [&"dragon_lance", &"red_aegis", &"crown_of_stars", &"banner_of_war"]:
		assert_true(commander.equip_gear(item_id, _rules))
	assert_eq(_stats(commander), [350, 10, 9, 11, 6, 2], "the sword's bonus is gone, the banner is not the commander's")
	assert_eq(commander.gear.get_bag().map(func(item: GearData) -> StringName: return item.id), [&"iron_sword"])
	assert_eq(commander.current_hp, 250, "HP gear raises only the maximum")
	# Taking HP gear off: a full bar comes down to the new maximum, a low one stays.
	commander.current_hp = 350
	assert_true(commander.unequip_gear(Ids.GEAR_ARMOR, _rules))
	assert_eq(commander.current_hp, 250)
	commander.equip_gear(&"red_aegis", _rules)
	commander.current_hp = 1
	for slot in Ids.GEAR_SLOTS:
		assert_true(commander.unequip_gear(slot, _rules))
		assert_false(commander.unequip_gear(slot, _rules), "already empty")
	assert_eq(commander.current_hp, 1)
	assert_eq(_stats(commander), [250, 4, 4, 9, 2, 2], "nothing left behind")


func test_banner_reaches_every_deployed_unit_and_the_power_rating():
	var army := Army.new()
	army.add_creatures(_content.units.get_by_id(&"swordsman") as UnitTypeData, 30, _rules)
	army.add_creatures(_content.units.get_by_id(&"bowman") as UnitTypeData, 20, _rules)
	army.add_champion(_content.units.get_by_id(&"knight") as UnitTypeData)
	var stat_of: Dictionary[StringName, StringName] = {&"banner_of_haste": &"ini", &"banner_of_iron": &"def", &"banner_of_war": &"atk"}
	for banner_id in stat_of:
		var commander := _commander([banner_id, &"dragon_lance"])
		var bare := PowerRating.army_power(army, commander, 0.0, {}, _rules)
		commander.equip_gear(banner_id, _rules)
		var with_banner := PowerRating.army_power(army, commander, 0.0, {}, _rules)
		assert_gt(with_banner, bare, "%s counts in the army's power" % banner_id)
		commander.equip_gear(&"dragon_lance", _rules)
		var power := PowerRating.army_power(army, commander, 0.0, {}, _rules)
		assert_gt(power, with_banner, "so does the commander's weapon")
		var config := BattleState.Setup.new()
		config.commander = commander
		config.rules = _rules
		config.rng = Rng.new()
		var row := 0
		for source: StackState in army.stacks + army.champions:
			var placement := BattleState.Placement.new()
			placement.source = source
			placement.anchor = Vector2i(0, row)
			row += source.type.size
			config.placements.append(placement)
		config.enemies = [StackState.from_type(-1, _content.units.get_by_id(&"swordsman") as UnitTypeData, Ids.SIDE_ENEMY, 5)]
		var battle := BattleState.new()
		assert_true(battle.setup(config))
		assert_almost_eq(AutoCombat.player_power(battle), power, 0.001, "auto combat uses the same power")
		assert_true(battle.start().ok)
		var item := _content.gear.get_by_id(banner_id) as GearData
		var stat := stat_of[banner_id]
		for stack: StackState in battle.stacks.values():
			stack.set_auras({}) # only the banner here, not the traits of the units beside it (4g)
			var raised := stack.side == Ids.SIDE_HERO and stack.unit_id != battle.commander_unit_id
			assert_eq(stack.get_stat(stat) - stack.get_unraised_stat(stat), item.get_bonus(stat) if raised else 0,
				"%s on %s, %s" % [banner_id, stack.type.id, stack.side])
			assert_eq(battle.timeline.get_ini(stack.unit_id), stack.get_stat(Ids.STAT_INI))
	assert_eq((_content.units.get_by_id(&"swordsman") as UnitTypeData).atk, 5, "the definitions are untouched")


func test_a_chest_gives_its_item_once():
	var game := GameState.new_game(_content, [], 1)
	var here := game.overworld.get_party_tile()
	var there := here + Vector2i.RIGHT
	for tile in [here, there]:
		game.overworld.remove_object(game.overworld.get_object_at(tile))
	var chest := game.overworld.add_object(Ids.OBJECT_GEAR_CHEST, here, {"gear_id": "fire_orb"})
	var far := game.overworld.add_object(Ids.OBJECT_GEAR_CHEST, there, {"gear_id": "old_tome"})
	assert_null(game.open_chest(far, _content), "the party is not on it")
	assert_eq(game.open_chest(chest, _content).id, &"fire_orb")
	assert_null(game.open_chest(chest, _content), "gone from the map")
	assert_eq(game.commander.gear.owned.size(), 1)
	assert_true(game.overworld.objects.has(far))


func test_worn_gear_and_its_hp_survive_save_and_load():
	var game := GameState.new_game(_content, [], 1)
	for item_id: StringName in [&"red_aegis", &"rune_blade", &"iron_sword", &"banner_of_iron"]:
		game.commander.gear.add_item(_content.gear.get_by_id(item_id) as GearData)
	for item_id: StringName in [&"red_aegis", &"rune_blade", &"banner_of_iron"]:
		assert_true(game.commander.equip_gear(item_id, _rules))
	game.commander.current_hp = 340 # above the 250 without the armor
	var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.commander.current_hp, 340)
	assert_eq(_stats(loaded.state.commander), _stats(game.commander))
	assert_eq(loaded.state.commander.gear.equipped, game.commander.gear.equipped)
	assert_eq(loaded.state.commander.gear.get_bag(), game.commander.gear.get_bag())


func test_a_card_pedestal_gives_its_card_once():
	var game := GameState.new_game(_content, [], 1)
	var here := game.overworld.get_party_tile()
	game.overworld.remove_object(game.overworld.get_object_at(here))
	var pedestal := game.overworld.add_object(Ids.OBJECT_CARD_PICKUP, here, {"card_id": "haste"})
	var before := game.collection.get_instance_ids().size()
	assert_eq(game.collect_card(pedestal, _content).id, &"haste")
	assert_null(game.collect_card(pedestal, _content), "gone from the map")
	assert_eq(game.collection.get_instance_ids().size(), before + 1)
