extends GutTest
# M17-T2: what the two dungeon files and the castle's garrison must hold (ROADMAP 4c.5.1).

const DUNGEONS: Array[StringName] = [&"dungeon_01", &"dungeon_02"]

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _layout(dungeon_id: StringName) -> DungeonData:
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	assert_true(layout.is_valid(), "%s: %s" % [dungeon_id, layout.errors])
	return layout


func test_each_dungeon_ends_in_a_boss_that_can_be_walked_to_and_fought() -> void:
	var rewards: Dictionary[StringName, bool] = {}
	for dungeon_id in DUNGEONS:
		var layout := _layout(dungeon_id)
		var boss := layout.get_boss()
		assert_false(boss.is_empty(), "%s has a boss" % dungeon_id)
		assert_eq(layout.encounters.back(), boss, "the boss is the last fight")
		var reachable := layout.reachable_cells()
		for encounter in layout.encounters:
			assert_true(reachable.has(encounter["cell"]), "%s can be walked to" % encounter["id"])
			for unit_id: StringName in EnemyArmy.ids_from(encounter):
				var unit := _content.units.get_by_id(unit_id) as UnitTypeData
				assert_not_null(unit, "unit %s" % unit_id)
				if unit != null:
					assert_true(unit.size <= _content.rules.max_dungeon_unit_size, "%s fits underground" % unit_id)
		var gear := _content.gear.get_by_id(boss["boss"]["gear"]) as GearData
		var card := _content.cards.get_by_id(boss["boss"]["card"]) as CardData
		assert_eq(gear.tier if gear != null else 0, 3, "%s gives tier 3 gear" % dungeon_id)
		assert_eq(card.rarity if card != null else &"", &"rare", "%s gives a rare card" % dungeon_id)
		rewards[boss["boss"]["gear"]] = true
	assert_eq(rewards.size(), DUNGEONS.size(), "each boss gives its own item")


func test_the_ember_mine_is_a_bigger_place_of_its_own() -> void:
	var mine := _layout(&"dungeon_02")
	assert_between(mine.rooms.size(), 4, 6)
	assert_eq(mine.encounters.size(), 4, "3 fights and a boss")
	assert_ne(mine.walls, _layout(&"dungeon_01").walls)


func test_the_castle_lord_leads_the_garrison() -> void:
	var lord := _content.units.get_by_id(&"castle_lord") as UnitTypeData
	assert_not_null(lord)
	assert_eq(lord.size, 2)
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	for object: Dictionary in game.overworld.objects.values():
		if object["type"] == Ids.OBJECT_RED_CASTLE:
			assert_eq(int(object[EnemyArmy.KEY].get("castle_lord", 0)), 1)
