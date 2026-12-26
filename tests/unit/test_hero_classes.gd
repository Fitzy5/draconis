extends GutTest
# The five hero classes, their ranks and powers, and the minibosses built from two classes each.

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _new_game() -> GameState:
	return GameState.new_game(_content, GameState.default_starter_cards(_content), 1)


func test_every_hero_has_one_of_five_classes_that_ends_draconic() -> void:
	assert_eq("\n".join(_content.errors), "")
	assert_eq(_content.classes.get_ids(), [&"cleric", &"knight", &"ranger", &"rogue", &"wizard"] as Array[StringName])
	assert_eq((_content.classes.get_by_id(&"wizard") as HeroClassData).rank_names,
		PackedStringArray(["Wizard", "High Wizard", "Arch Wizard", "High Arch Wizard", "Draconic Wizard"]))
	for hero_class: HeroClassData in _content.classes.get_all():
		assert_string_starts_with(hero_class.rank_names[-1], "Draconic ")
		assert_string_starts_with(hero_class.ultimate.display_name, "Draconic ")
	for type: UnitTypeData in _content.units.get_all():
		if type.kind == Ids.UNIT_KIND_CHAMPION:
			assert_eq(type.hero_classes.size(), 1, type.id)


func test_a_rank_raises_stats_and_brings_the_powers() -> void:
	var game := _new_game()
	var iria := _content.units.get_by_id(&"mage") as UnitTypeData
	var wizard := iria.hero_classes[0]
	assert_same(BaseStats.raise(iria, game.commander), iria, "rank 1 changes nothing")
	game.commander.hero_ranks.xp[&"mage"] = wizard.rank_xp[2]
	var arch := BaseStats.raise(iria, game.commander)
	assert_eq([arch.get_class_title(), arch.mag, arch.abilities], ["Arch Wizard", iria.mag + 2, iria.abilities + [wizard.power]])
	game.commander.hero_ranks.xp[&"mage"] = wizard.rank_xp[4]
	var draconic := BaseStats.raise(iria, game.commander)
	assert_eq([draconic.get_class_title(), draconic.hp, draconic.abilities], ["Draconic Wizard", 90, iria.abilities + [wizard.power, wizard.ultimate]])
	var stack := StackState.from_type(1, draconic, Ids.SIDE_HERO, 1)
	assert_eq(BattleCards.ability_amount(wizard.ultimate, stack, _content.rules), 10 + 6 * 9, "the whole MAG, without the cap of 5")
	assert_eq(iria.abilities.size(), 1, "the definition stays as it was")


func test_a_victory_trains_those_who_fought_and_half_as_much_the_others() -> void:
	var game := _new_game()
	game.army.add_champion(_content.units.get_by_id(&"knight") as UnitTypeData)
	var odell := game.army.get_champion(&"cleric")
	var cleric := odell.type.hero_classes[0]
	game.commander.hero_ranks.xp[&"cleric"] = cleric.rank_xp[1] - 1
	var result := BattleState.Result.new()
	result.outcome = Ids.SIDE_HERO
	result.commander_hp = 100
	result.champion_hp[&"cleric"] = 40
	result.killed_enemy_power = 1000.0
	var object_id: int = game.overworld.objects.keys().filter(func(id: int) -> bool:
		return game.overworld.objects[id].get("guard") == "g1")[0]
	game.pending_encounter = {"source": GameState.SOURCE_OVERWORLD, "id": object_id}
	var loot := game.apply_battle_result(result, _content)
	assert_eq(game.commander.hero_ranks.xp[&"cleric"], cleric.rank_xp[1] - 1 + loot.xp)
	assert_eq(game.commander.hero_ranks.xp[&"knight"], roundi(loot.xp / 2.0))
	assert_eq(loot.promoted, [&"cleric"] as Array[StringName])
	assert_eq(odell.top_hp, 40 + BaseStats.max_hp(odell.type, game.commander) - odell.type.hp, "the new HP is there at once")


func test_hero_xp_is_saved_and_older_saves_get_a_share() -> void:
	var game := _new_game()
	game.commander.xp = 7000
	game.commander.hero_ranks.xp[&"cleric"] = 3210
	var data := SaveSystem.to_dict(game)
	assert_eq(SaveSystem.from_dict(data, _content).state.commander.hero_ranks.xp[&"cleric"], 3210)
	data["commander"].erase("hero_xp")
	assert_eq(SaveSystem.from_dict(data, _content).state.commander.hero_ranks.xp[&"cleric"], 3500)


func test_minibosses_have_the_ranks_and_powers_of_two_classes_and_lead_their_fights() -> void:
	var armies: Array[Dictionary] = [(_content.encounters.get_by_id(&"old_captain") as EncounterData).army]
	for object: Dictionary in _new_game().overworld.objects.values():
		if object.get("guard") in ["l3", "l4"]:
			armies.append(object[EnemyArmy.KEY])
	var ids: Array[StringName] = [&"captain_harl", &"general_varga", &"chancellor_merrin"]
	for i in ids.size():
		var boss := _content.units.get_by_id(ids[i]) as UnitTypeData
		assert_eq(boss.hero_classes.size(), 2)
		var powers: Array[AbilityData] = []
		for c in 2:
			powers.append_array(boss.hero_classes[c].get_powers(boss.class_ranks[c]))
		assert_eq(boss.abilities, powers)
		assert_eq(int(armies[i].get(ids[i], 0)), 1, "%s leads" % ids[i])
	assert_eq((_content.units.get_by_id(&"chancellor_merrin") as UnitTypeData).get_class_title(), "Draconic Wizard and Arch Cleric")
