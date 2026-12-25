extends GutTest
# M28-T4: switches, doors, the treasure chest and the shortcut (ROADMAP 4j.4): the layout check, the rules and the save.

const SEED := 284
const PLACEHOLDER_MAP := "res://data/maps/overworld_02.json" ## It has the entrances of place_small and place_big.

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _layout(dungeon_id: StringName) -> DungeonData:
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	assert_true(layout.is_valid(), "%s: %s" % [dungeon_id, layout.errors])
	return layout


## A new game standing on the entrance of a place. Returns the entrance's object id.
func _go_to(game: GameState, dungeon_id: StringName) -> int:
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) == dungeon_id:
			game.overworld.place_party(game.overworld.objects[object_id]["tile"])
			return object_id
	fail_test("no entrance to %s" % dungeon_id)
	return -1


func test_both_placeholders_load_and_hold_what_the_plan_asks() -> void:
	for dungeon_id: StringName in [&"place_small", &"place_big"]:
		var layout := _layout(dungeon_id)
		var big := dungeon_id == &"place_big"
		assert_eq(layout.size, &"big" if big else &"small")
		assert_eq(layout.switches.size(), 3)
		assert_between(layout.rooms.size(), 8 if big else 4, 10 if big else 4)
		assert_between(layout.encounters.size(), 4 if big else 1, 5 if big else 2)
		assert_false(layout.shortcut.is_empty())
		assert_eq((_content.cards.get_by_id(layout.chest["card"]) as CardData).rarity, &"rare" if big else &"uncommon")
		for encounter in layout.encounters:
			for unit_id: StringName in EnemyArmy.ids_from(encounter):
				assert_true((_content.units.get_by_id(unit_id) as UnitTypeData).size <= _content.rules.max_dungeon_unit_size)


func test_a_place_that_cannot_be_solved_does_not_load() -> void:
	var text := FileAccess.get_file_as_string(DungeonData.path_for(&"place_small"))
	var changes := {
		"never be reached": func(data: Dictionary) -> void: data["switches"][2]["cell"] = [18, 6], # behind its own door
		"behind a door": func(data: Dictionary) -> void: data["chest"]["cell"] = [2, 7],
		"opens nothing": func(data: Dictionary) -> void: data["doors"][0]["switches"].pop_back(),
		"unknown switch": func(data: Dictionary) -> void: data["doors"][0]["switches"].append("moon"),
		"between two walls": func(data: Dictionary) -> void: data["doors"][0]["cell"] = [15, 7],
		"the shortcut can never be opened": func(data: Dictionary) -> void: data["shortcut"]["cell"] = [8, 2],
	}
	for expected: String in changes:
		var data: Dictionary = JSON.parse_string(text)
		(changes[expected] as Callable).call(data)
		var errors := "; ".join(DungeonData.parse(JSON.stringify(data)).errors)
		assert_string_contains(errors, expected)


func test_three_switches_open_the_treasure_and_the_shortcut_opens_from_inside() -> void:
	var layout := _layout(&"place_big")
	var state := DungeonState.new()
	state.enter(layout.id, Vector2i.ZERO, layout.start_position(), 0.0, layout.get_boss())
	var side_door := layout.doors[0]
	var treasure_door := layout.doors[1]
	assert_false(state.press_switch(&"moon", layout))
	assert_true(state.press_switch(&"kitchen", layout))
	assert_false(state.press_switch(&"kitchen", layout), "on for good")
	assert_true(state.is_door_open(side_door))
	assert_true(state.press_switch(&"vault", layout))
	assert_false(state.is_door_open(treasure_door), "two of three")
	assert_true(state.press_switch(&"barracks", layout))
	assert_true(state.is_door_open(treasure_door))
	var door := layout.cell_to_world(layout.shortcut["cell"])
	assert_false(state.open_shortcut(door + Vector3.LEFT, layout), "barred on the entrance's side")
	assert_true(state.open_shortcut(door + Vector3.RIGHT, layout))


func test_the_chest_gives_its_spell_once_and_only_then_do_beaten_enemies_stay_away() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), SEED,
		OverworldMapData.load_file(PLACEHOLDER_MAP))
	var entrance := _go_to(game, &"place_small")
	var layout := _layout(&"place_small")
	assert_null(game.open_chest(layout, _content), "not from the map")
	game.enter_dungeon(entrance, layout)
	game.dungeon.press_switch(&"cellar", layout)
	game.dungeon.mark_encounter_defeated(&"passage_goblins")
	game.leave_dungeon()
	game.enter_dungeon(entrance, layout)
	assert_eq(game.dungeon.place.switches, [&"cellar"] as Array[StringName], "the switch stays on")
	assert_false(game.dungeon.is_encounter_defeated(&"passage_goblins"), "left without the treasure: they are back")
	game.dungeon.mark_encounter_defeated(&"passage_goblins")
	var loot := game.open_chest(layout, _content)
	assert_eq(loot.card_ids, [&"greater_mend"] as Array[StringName])
	assert_true(game.progress.is_dungeon_cleared(&"place_small"))
	assert_null(game.open_chest(layout, _content), "empty now")
	game.leave_dungeon()
	game.enter_dungeon(entrance, layout)
	assert_true(game.dungeon.is_encounter_defeated(&"passage_goblins"))
	assert_false(game.dungeon.is_encounter_defeated(&"guard_skeletons"), "not beaten, so still there")


func test_the_save_keeps_the_puzzle() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), SEED,
		OverworldMapData.load_file(PLACEHOLDER_MAP))
	var layout := _layout(&"place_small")
	game.enter_dungeon(_go_to(game, &"place_small"), layout)
	for entry in layout.switches:
		game.dungeon.press_switch(entry["id"], layout)
	game.dungeon.open_shortcut(layout.cell_to_world(layout.shortcut["inside"]), layout)
	game.dungeon.mark_encounter_defeated(&"guard_skeletons")
	game.open_chest(layout, _content)
	game.leave_dungeon()
	game.enter_dungeon(_go_to(game, &"place_small"), layout)
	var text := SaveSystem.to_json(game)
	var result := SaveSystem.from_json(text, _content)
	assert_true(result.ok, result.error)
	var place := result.state.dungeon.place
	assert_same(place, result.state.progress.get_place(&"place_small"), "one record, inside and on the road")
	assert_eq(place.switches.size(), 3)
	assert_true(place.shortcut_open and place.chest_taken)
	assert_eq(place.beaten, [&"guard_skeletons"] as Array[StringName])
	assert_eq(SaveSystem.to_json(result.state), text)
	assert_false(SaveSystem.from_json(text.replace('"cellar"', '"moon"'), _content).ok, "an unknown switch is refused")
