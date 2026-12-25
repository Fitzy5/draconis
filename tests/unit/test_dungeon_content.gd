extends GutTest
# What the 5 big places (M28-T8, ROADMAP 4j.4) and the castle's garrison (M17-T2) must hold.

const BIG_PLACES: Dictionary[StringName, StringName] = {&"dungeon_01": &"war_song", &"hollow_tower": &"chain_lightning",
	&"sunken_town": &"ruin", &"dungeon_02": &"healing_rain", &"burnt_town": &"firestorm"}

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _layout(dungeon_id: StringName) -> DungeonData:
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	assert_true(layout.is_valid(), "%s: %s" % [dungeon_id, layout.errors])
	return layout


func test_each_big_place_holds_what_the_plan_asks() -> void:
	for dungeon_id in BIG_PLACES:
		var layout := _layout(dungeon_id)
		assert_eq(layout.chest["card"], BIG_PLACES[dungeon_id])
		assert_eq((_content.cards.get_by_id(layout.chest["card"]) as CardData).rarity, &"rare")
		assert_eq([layout.size, layout.switches.size(), layout.doors.size()], [&"big", 3, 2], String(dungeon_id))
		assert_between(layout.rooms.size(), 8, 10)
		assert_between(layout.encounters.size(), 4, 5)
		assert_false(layout.shortcut.is_empty(), "%s has a shortcut" % dungeon_id)
		assert_eq(layout.encounters.back(), layout.get_boss(), "the boss is the last fight")
		for encounter in layout.encounters:
			for unit_id: StringName in EnemyArmy.ids_from(encounter):
				var unit := _content.units.get_by_id(unit_id) as UnitTypeData
				assert_true(unit != null and unit.size <= _content.rules.max_dungeon_unit_size, "%s fits" % unit_id)


func test_the_treasure_lies_behind_the_boss_and_one_switch_behind_a_fight() -> void:
	for dungeon_id in BIG_PLACES:
		var layout := _layout(dungeon_id)
		var shortcut: Array[Vector2i] = [layout.shortcut["cell"]]
		# A group in the mouth of a passage closes it.
		var past_boss := layout.reachable_cells(shortcut + ([layout.get_boss()["cell"]] as Array[Vector2i]))
		assert_false(past_boss.has(layout.chest["cell"]), "%s: no way round the boss" % dungeon_id)
		var guarded := false
		for encounter in layout.encounters:
			var before := layout.reachable_cells(shortcut + ([encounter["cell"]] as Array[Vector2i]))
			for entry in layout.switches:
				guarded = guarded or not before.has(entry["cell"])
		assert_true(guarded, "%s: a switch behind a fight" % dungeon_id)


func test_a_dungeon_cleared_before_it_had_a_chest_stays_done() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	var layout := _layout(&"dungeon_02")
	game.progress.mark_dungeon_cleared(layout.id)
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) == layout.id:
			game.overworld.place_party(game.overworld.objects[object_id]["tile"])
			assert_true(game.enter_dungeon(object_id, layout))
	assert_null(game.open_chest(layout, _content), "no second spell")
	for encounter in layout.encounters:
		assert_true(game.dungeon.is_encounter_defeated(encounter["id"]))


func test_the_castle_lord_leads_the_garrison() -> void:
	var lord := _content.units.get_by_id(&"castle_lord") as UnitTypeData
	assert_not_null(lord)
	assert_eq(lord.size, 2)
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	for object: Dictionary in game.overworld.objects.values():
		if object["type"] == Ids.OBJECT_RED_CASTLE:
			assert_eq(int(object[EnemyArmy.KEY].get("castle_lord", 0)), 1)
