extends GutTest
# Equipment of the commander and what it does for anyone (ROADMAP 4c.5.4):
#   - the bonuses are a percentage of the wearer's own stats, so weak and strong units gain alike;
#   - equipping, swapping and removing change stats exactly and never leave a bonus behind; losing HP gear never kills;
#   - the banner reaches every stack in battle and the power rating;
#   - gear and the HP it allows survive save and load.

var _content: Content
var _rules: RulesConfig
var _game: GameState


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func before_each():
	_game = GameState.new_game(_content, [], 1)


func _item(id: StringName) -> GearData:
	return _content.gear.get_by_id(id) as GearData


func _find(item_ids: Array[StringName]) -> void:
	for item_id in item_ids:
		_game.army.add_gear(_item(item_id))


func _equip(item_id: StringName, instead_of: GearData = null) -> bool:
	return _game.equip_item(&"commander", _item(item_id), _rules, instead_of)


## [max HP, resistance to slash, INI, SP, KN] as battle and cards see them.
func _stats(commander: CommanderState) -> Array[int]:
	var stack := commander.make_battle_stack(1, _rules)
	return [commander.get_max_hp(_rules), stack.get_resistance(Ids.DAMAGE_SLASH),
		stack.get_stat(Ids.STAT_INI), commander.get_spell_power(), commander.get_knowledge()]


func test_a_percentage_helps_weak_and_strong_units_alike():
	assert_eq(_content.gear.get_all().size(), 34)
	var weapons: Array[GearData] = [_item(&"masterwork_weapons"), _item(&"plate_harness")]
	for unit_id: StringName in [&"goblin", &"griffin", &"dragon", &"knight", &"commander"]:
		var type := _content.units.get_by_id(unit_id) as UnitTypeData
		assert_true(weapons[0].fits(type) and weapons[1].fits(type), "%s can wear it" % unit_id)
		var raised := GearState.raise(type, type, type, weapons)
		assert_eq([raised.atk, raised.hp], [snappedf(type.atk * 1.5, 0.1), type.hp + roundi(type.hp * 0.2)], unit_id)
		assert_eq(raised.get_resistance(Ids.DAMAGE_SLASH) - type.get_resistance(Ids.DAMAGE_SLASH), 11, "points")
		assert_eq([raised.mov, raised.ini], [type.mov, type.ini])
	assert_eq(GearState.total([_item(&"plate_harness")], Ids.STAT_HP, 1), 1, "never nothing")


func test_equip_swap_and_remove_change_stats_exactly():
	var commander := _game.commander
	_find([&"old_tome", &"red_aegis", &"crown_of_stars", &"banner_of_haste"])
	assert_eq(_stats(commander), [250, 10, 9, 2, 2], "bare")
	assert_true(_equip(&"old_tome"))
	assert_eq(_stats(commander), [250, 10, 9, 3, 2])
	assert_false(_equip(&"old_tome"), "already worn")
	assert_false(_equip(&"fire_orb"), "not owned")
	assert_true(_equip(&"red_aegis"))
	assert_true(_equip(&"banner_of_haste"))
	assert_false(_equip(&"crown_of_stars"), "no slot is free")
	commander.spell_power = 10
	assert_true(_equip(&"crown_of_stars", _item(&"old_tome")), "in the place of the tome")
	assert_eq(_stats(commander), [325, 25, 9, 16, 2], "the tome's bonus is gone, the banner is not the commander's")
	assert_eq(_game.army.gear_bag, {_item(&"old_tome"): 1} as Dictionary[GearData, int])
	assert_eq(commander.current_hp, 250, "HP gear raises only the maximum")
	# Taking HP gear off: a full bar comes down to the new maximum, a low one stays.
	commander.current_hp = 325
	assert_true(_game.unequip_item(&"commander", _item(&"red_aegis"), _rules))
	assert_eq(commander.current_hp, 250)
	_equip(&"red_aegis")
	commander.current_hp = 1
	for item: GearData in _game.get_worn(&"commander"):
		assert_true(_game.unequip_item(&"commander", item, _rules))
		assert_false(_game.unequip_item(&"commander", item, _rules), "not worn any more")
	assert_eq(commander.current_hp, 1)
	assert_eq(_stats(commander), [250, 10, 9, 10, 2], "nothing left behind")


func test_banner_reaches_every_deployed_unit_and_the_power_rating():
	var army := Army.new()
	army.add_creatures(_content.units.get_by_id(&"swordsman") as UnitTypeData, 30, _rules)
	army.add_creatures(_content.units.get_by_id(&"bowman") as UnitTypeData, 20, _rules)
	army.add_champion(_content.units.get_by_id(&"knight") as UnitTypeData)
	var stat_of: Dictionary[StringName, StringName] = {&"banner_of_haste": &"ini", &"banner_of_iron": &"resist", &"banner_of_war": &"atk"}
	for banner_id in stat_of:
		var commander := CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
		var item := _item(banner_id)
		var bare := PowerRating.army_power(army, commander, 0.0, _rules)
		commander.gear.set_worn(&"commander", [item])
		var with_banner := PowerRating.army_power(army, commander, 0.0, _rules)
		assert_gt(with_banner, bare, "%s counts in the army's power" % banner_id)
		commander.gear.set_worn(&"commander", [item, _item(&"red_aegis")])
		commander.current_hp = commander.get_max_hp(_rules)
		var power := PowerRating.army_power(army, commander, 0.0, _rules)
		assert_gt(power, with_banner, "so does the commander's armor")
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
		var stat := stat_of[banner_id]
		for stack: StackState in battle.stacks.values():
			stack.set_auras({}) # only the banner here, not the traits of the units beside it (4h)
			var raised := stack.side == Ids.SIDE_HERO and stack.unit_id != battle.commander_unit_id
			var added := stack.get_stat(stat) - stack.get_unraised_stat(stat)
			var expected := maxi(1, roundi(stack.get_unraised_stat(stat) * item.get_bonus(stat) / 100.0))
			if stat == Ids.STAT_ATK: # keeps a decimal
				var own := stack.type.atk if stack.unraised_type == null else stack.unraised_type.atk
				assert_almost_eq(stack.get_attack(), snappedf(own * (1.0 + (item.get_bonus(stat) if raised else 0) / 100.0), 0.1), 0.0001, String(stack.type.id))
				continue
			if stat == Ids.STAT_RESIST: # part of the unit's own numbers
				added = stack.type.get_resistance(Ids.DAMAGE_SLASH) - stack.unraised_type.get_resistance(Ids.DAMAGE_SLASH) if raised else 0
				expected = item.get_bonus(stat)
			assert_eq(added, expected if raised else 0, "%s on %s, %s" % [banner_id, stack.type.id, stack.side])
			assert_eq(battle.timeline.get_ini(stack.unit_id), stack.get_stat(Ids.STAT_INI))
	assert_eq((_content.units.get_by_id(&"swordsman") as UnitTypeData).atk, 3.0, "the definitions are untouched")


func test_worn_gear_and_its_hp_survive_save_and_load():
	_find([&"red_aegis", &"fire_orb", &"old_tome", &"banner_of_iron"])
	for item_id: StringName in [&"red_aegis", &"fire_orb", &"banner_of_iron"]:
		assert_true(_equip(item_id))
	_game.commander.current_hp = 320 # above the 250 without the armor
	var old := SaveSystem.to_dict(_game)
	# From when each kind of unit had its own equipment, and each item its own kind of slot.
	old["army"].erase("gear_bag")
	old["commander"]["gear"] = {"owned": ["red_aegis", "fire_orb", "old_tome", "banner_of_iron"],
		"equipped": {"armor": "red_aegis", "relic": "fire_orb", "banner": "banner_of_iron"}}
	for loaded: SaveSystem.LoadResult in [SaveSystem.from_json(SaveSystem.to_json(_game), _content), SaveSystem.from_dict(old, _content)]:
		assert_true(loaded.ok, loaded.error)
		assert_eq(loaded.state.commander.current_hp, 320)
		assert_eq(_stats(loaded.state.commander), _stats(_game.commander))
		assert_eq(loaded.state.commander.gear.worn, _game.commander.gear.worn)
		assert_eq(loaded.state.army.gear_bag, _game.army.gear_bag)
