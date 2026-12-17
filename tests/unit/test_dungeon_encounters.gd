extends GutTest
## M6-T2: dungeon encounters in the layout file (DungeonData.encounters) and the battle handoff through
## GameState.begin_dungeon_encounter / apply_combat_result. All headless, no scenes.

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")
const DUNGEON_PATH := "res://data/dungeons/dungeon_01.json"
const SEED := 616

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _layout() -> DungeonData:
	var layout := DungeonData.load_file(DUNGEON_PATH)
	assert_true(layout.is_valid(), "dungeon_01 should be valid: %s" % [layout.errors])
	return layout


## A new game standing inside dungeon_01.
func _game_in_dungeon(layout: DungeonData) -> GameState:
	var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), SEED)
	assert_not_null(game)
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) == layout.id:
			game.overworld.place_party(game.overworld.objects[object_id]["tile"])
			assert_true(game.enter_dungeon(object_id, layout), "entered")
			return game
	fail_test("no entrance to %s" % layout.id)
	return game


## A small valid layout (7x5, start west, exit east-west) with `encounters` added.
func _json(encounters: Variant) -> String:
	return JSON.stringify({"id": "test_dungeon", "display_name": "Test", "cell_size": 2.0, "wall_height": 3.0,
		"start_facing": "east", "rooms": [{"name": "Hall", "rect": [1, 1, 5, 3]}],
		"rows": ["#######", "#S....#", "#.....#", "#X....#", "#######"], "encounters": encounters})


func _expect_error(encounters: Variant, fragment: String) -> void:
	var layout := DungeonData.parse(_json(encounters))
	assert_false(layout.is_valid(), "should be refused: %s" % [encounters])
	assert_string_contains("; ".join(layout.errors), fragment)


# --- the data ---

func test_dungeon_01_has_enemies_in_rooms_with_known_ids() -> void:
	var layout := _layout()
	assert_gt(layout.encounters.size(), 0, "the crypt has enemies")
	var rooms_with_enemies := {}
	for encounter in layout.encounters:
		var cell: Vector2i = encounter["cell"]
		assert_false(layout.is_wall(cell), "%s stands on floor" % encounter["id"])
		assert_ne(layout.room_at(cell), -1, "%s stands in a room" % encounter["id"])
		rooms_with_enemies[layout.room_at(cell)] = true
		for enemy_id: StringName in encounter["enemies"]:
			assert_true(_content.enemies.has_id(enemy_id), "%s: enemy '%s' exists" % [encounter["id"], enemy_id])
		assert_gt(float(encounter["radius"]), 0.5, "a zone the player can walk into")
	assert_false(rooms_with_enemies.has(layout.room_at(layout.start_cell)), "no enemies in the Entry Hall")


func test_layout_without_encounters_is_still_valid() -> void:
	var data := JSON.parse_string(_json([])) as Dictionary
	data.erase("encounters")
	var layout := DungeonData.parse(JSON.stringify(data))
	assert_true(layout.is_valid(), "%s" % [layout.errors])
	assert_eq(layout.encounters.size(), 0)


func test_reads_encounters() -> void:
	var layout := DungeonData.parse(_json([{"id": "rats", "cell": [4, 2], "enemies": ["goblin", "wolf"], "radius": 1.2}]))
	assert_true(layout.is_valid(), "%s" % [layout.errors])
	assert_eq(layout.encounters.size(), 1)
	var encounter := layout.get_encounter(&"rats")
	assert_eq(encounter["id"], &"rats")
	assert_eq(encounter["cell"], Vector2i(4, 2))
	assert_eq(encounter["enemies"], [&"goblin", &"wolf"] as Array[StringName])
	assert_almost_eq(float(encounter["radius"]), 1.2, 0.0001)
	assert_eq(layout.encounter_position(&"rats"), layout.cell_to_world(Vector2i(4, 2)))
	assert_true(layout.get_encounter(&"nope").is_empty())
	assert_eq(layout.encounter_position(&"nope"), Vector3.ZERO)


func test_rejects_bad_encounters() -> void:
	_expect_error("goblins", "encounters must be a list")
	_expect_error([3], "must be an object")
	_expect_error([{"cell": [4, 2], "enemies": ["goblin"], "radius": 1.0}], "needs an id")
	_expect_error([{"id": "a", "cell": [4, 2], "enemies": ["goblin"], "radius": 1.0},
		{"id": "a", "cell": [5, 2], "enemies": ["goblin"], "radius": 1.0}], "listed twice")
	_expect_error([{"id": "a", "cell": [4], "enemies": ["goblin"], "radius": 1.0}], "needs a cell")
	_expect_error([{"id": "a", "cell": [6, 2], "enemies": ["goblin"], "radius": 1.0}], "must be floor")
	_expect_error([{"id": "a", "cell": [1, 3], "enemies": ["goblin"], "radius": 0.5}], "start or an exit")
	_expect_error([{"id": "a", "cell": [4, 2], "enemies": [], "radius": 1.0}], "list of enemy ids")
	_expect_error([{"id": "a", "cell": [4, 2], "enemies": ["goblin", 7], "radius": 1.0}], "list of enemy ids")
	_expect_error([{"id": "a", "cell": [4, 2], "enemies": ["goblin"], "radius": 0}], "radius")
	_expect_error([{"id": "a", "cell": [4, 2], "enemies": ["goblin"], "radius": 3.0}], "radius") # 1.5 cells = 3 m
	_expect_error([{"id": "a", "cell": [2, 1], "enemies": ["goblin"], "radius": 1.5}], "reaches the start")


# --- the battle handoff ---

func test_begin_dungeon_encounter_builds_a_6x5_dungeon_battle_with_the_encounter_enemies() -> void:
	var layout := _layout()
	var game := _game_in_dungeon(layout)
	game.party[0].take_damage(9)
	var encounter: Dictionary = layout.encounters[0]
	var setup := game.begin_dungeon_encounter(encounter["id"], layout, _content)
	assert_not_null(setup)
	assert_eq(setup.arena, Ids.ARENA_DUNGEON)
	var enemy_ids: Array[StringName] = []
	for enemy in setup.enemies:
		enemy_ids.append(enemy.id)
	assert_eq(enemy_ids, encounter["enemies"])
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_DUNGEON, "id": encounter["id"]})
	var combat := CombatState.new()
	assert_true(combat.setup(setup), "fits the dungeon grid")
	assert_eq(Vector2i(combat.grid.width, combat.grid.height), Vector2i(6, 5), "dungeon arena 6x5")
	assert_eq(combat.units[1].current_hp, game.party[0].current_hp, "hurt hero comes in hurt")


func test_every_encounter_of_dungeon_01_fits_the_dungeon_grid_with_a_full_party() -> void:
	var layout := _layout()
	for encounter in layout.encounters:
		var game := _game_in_dungeon(layout)
		var setup := game.begin_dungeon_encounter(encounter["id"], layout, _content)
		assert_not_null(setup, "%s builds" % encounter["id"])
		var combat := CombatState.new()
		assert_true(combat.setup(setup), "%s fits 6 heroes and its enemies on 6x5" % encounter["id"])


func test_victory_marks_the_encounter_and_keeps_the_pose() -> void:
	var layout := _layout()
	var game := _game_in_dungeon(layout)
	var pose := Vector3(48.2, 0.0, 31.7)
	game.dungeon.set_player_pose(pose, 1.25)
	var encounter_id: StringName = layout.encounters[0]["id"]
	var combat := CombatState.new()
	assert_true(combat.setup(game.begin_dungeon_encounter(encounter_id, layout, _content)))
	combat.start()
	ForceBattle.win(combat, {1: 5})
	var hp: Dictionary[int, int] = combat.get_result().hero_hp
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var loot := game.apply_combat_result(combat.get_result(), _content)
	assert_not_null(loot)
	assert_gt(loot.gold, 0)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold + loot.gold)
	assert_true(game.dungeon.is_encounter_defeated(encounter_id), "encounter beaten")
	assert_eq(game.location, GameState.Location.DUNGEON, "still in the dungeon")
	assert_eq(game.dungeon.player_position, pose, "exact position kept")
	assert_almost_eq(game.dungeon.player_yaw, 1.25, 0.0001)
	for hero in game.party:
		assert_eq(hero.current_hp, hp[hero.unit_id], "hero %d HP carried over" % hero.unit_id)
	assert_true(game.pending_encounter.is_empty())
	# The beaten encounter cannot start again; another one can.
	assert_null(game.begin_dungeon_encounter(encounter_id, layout, _content))
	assert_true(game.pending_encounter.is_empty())
	if layout.encounters.size() > 1:
		assert_not_null(game.begin_dungeon_encounter(layout.encounters[1]["id"], layout, _content))
		game.cancel_encounter()
	assert_push_error_count(1)


func test_defeat_leaves_the_encounter_standing() -> void:
	var layout := _layout()
	var game := _game_in_dungeon(layout)
	var encounter_id: StringName = layout.encounters[0]["id"]
	var combat := CombatState.new()
	assert_true(combat.setup(game.begin_dungeon_encounter(encounter_id, layout, _content)))
	combat.start()
	ForceBattle.lose(combat)
	var loot := game.apply_combat_result(combat.get_result(), _content)
	assert_eq(loot.gold, 0)
	assert_false(game.dungeon.is_encounter_defeated(encounter_id))
	assert_true(game.is_party_wiped())


func test_begin_dungeon_encounter_refuses_and_records_nothing() -> void:
	var layout := _layout()
	var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), SEED)
	var encounter_id: StringName = layout.encounters[0]["id"]
	assert_null(game.begin_dungeon_encounter(encounter_id, layout, _content), "not in a dungeon")
	game = _game_in_dungeon(layout)
	assert_null(game.begin_dungeon_encounter(&"ghosts", layout, _content), "unknown encounter")
	assert_null(game.begin_dungeon_encounter(encounter_id, null, _content), "no layout")
	var other := DungeonData.parse(_json([{"id": String(encounter_id), "cell": [4, 2], "enemies": ["wolf"], "radius": 1.0}]))
	assert_true(other.is_valid())
	assert_null(game.begin_dungeon_encounter(encounter_id, other, _content), "layout of another dungeon")
	assert_true(game.pending_encounter.is_empty())
	assert_not_null(game.begin_dungeon_encounter(encounter_id, layout, _content))
	assert_null(game.begin_dungeon_encounter(encounter_id, layout, _content), "already pending")
	game.cancel_encounter()
	game.dungeon.mark_encounter_defeated(encounter_id)
	assert_null(game.begin_encounter(encounter_id, [&"skeleton"] as Array[StringName], _content),
		"begin_encounter refuses a beaten dungeon encounter too")
	assert_true(game.pending_encounter.is_empty())
	assert_push_error_count(6)
