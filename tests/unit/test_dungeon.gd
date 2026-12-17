extends GutTest
## M6-T1: dungeon layout files (DungeonData), DungeonState, and GameState.enter_dungeon / leave_dungeon.
## All headless, no scenes.

const DUNGEON_PATH := "res://data/dungeons/dungeon_01.json"
const SEED := 606

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _layout() -> DungeonData:
	var layout := DungeonData.load_file(DUNGEON_PATH)
	assert_true(layout.is_valid(), "dungeon_01 should be valid: %s" % [layout.errors])
	return layout


func _new_game() -> GameState:
	var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), SEED)
	assert_not_null(game, "new game builds")
	return game


func _entrance(game: GameState) -> int:
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			return object_id
	fail_test("the map has no dungeon entrance")
	return -1


## A small valid layout as JSON; `rows` and `rooms` can be swapped for broken ones.
func _json(rows: Array, rooms: Array = [{"name": "Hall", "rect": [1, 1, 3, 1]}], extra: Dictionary = {}) -> String:
	var data := {"id": "test_dungeon", "display_name": "Test", "cell_size": 2.0, "wall_height": 3.0,
		"start_facing": "north", "rooms": rooms, "rows": rows}
	data.merge(extra, true)
	return JSON.stringify(data)


const GOOD_ROWS := ["#####", "#X.S#", "#####"]


# --- the dungeon_01 file ---

func test_dungeon_01_is_valid_and_has_three_rooms() -> void:
	var layout := _layout()
	assert_eq(layout.id, &"dungeon_01")
	assert_ne(layout.display_name, "")
	assert_eq(layout.rooms.size(), 3, "three placeholder rooms")
	assert_gt(layout.cell_size, 0.0)
	assert_gt(layout.wall_height, 2.0, "walls taller than the player")


func test_dungeon_01_rooms_are_joined_and_start_and_exit_are_inside_rooms() -> void:
	var layout := _layout()
	var reachable := layout.reachable_cells()
	for room in layout.rooms:
		var rect: Rect2i = room["rect"]
		var floor_cells := 0
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if not layout.is_wall(Vector2i(x, y)):
					floor_cells += 1
					assert_true(reachable.has(Vector2i(x, y)), "%s cell %s reachable from the start" % [room["name"], Vector2i(x, y)])
		assert_gt(floor_cells, 4, "%s is a room, not a cupboard" % room["name"])
	assert_ne(layout.room_at(layout.start_cell), -1, "start in a room")
	assert_false(layout.exits.is_empty(), "has an exit")
	for cell in layout.exits:
		assert_ne(layout.room_at(cell), -1, "exit in a room")
		assert_false(cell == layout.start_cell, "the player does not start on the exit")
	# The three rooms are separate areas: each room's cells are not inside another.
	for i in layout.rooms.size():
		for j in range(i + 1, layout.rooms.size()):
			assert_false((layout.rooms[i]["rect"] as Rect2i).intersects(layout.rooms[j]["rect"]))


func test_dungeon_01_border_is_all_wall() -> void:
	var layout := _layout()
	for x in layout.width:
		assert_true(layout.is_wall(Vector2i(x, 0)) and layout.is_wall(Vector2i(x, layout.height - 1)))
	for y in layout.height:
		assert_true(layout.is_wall(Vector2i(0, y)) and layout.is_wall(Vector2i(layout.width - 1, y)))


func test_path_for_finds_the_file() -> void:
	assert_eq(DungeonData.path_for(&"dungeon_01"), DUNGEON_PATH)
	assert_true(FileAccess.file_exists(DungeonData.path_for(&"dungeon_01")))


func test_every_overworld_entrance_has_a_valid_dungeon_file() -> void:
	var game := _new_game()
	var found := 0
	for object_id: int in game.overworld.objects:
		var dungeon_id := game.get_dungeon_entrance(object_id)
		if dungeon_id == &"":
			continue
		found += 1
		var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
		assert_true(layout.is_valid(), "%s loads: %s" % [dungeon_id, layout.errors])
	assert_gt(found, 0, "the map has a dungeon entrance")


# --- cell and world math ---

func test_cells_and_world_positions_round_trip() -> void:
	var layout := DungeonData.parse(_json(GOOD_ROWS))
	assert_true(layout.is_valid(), "%s" % [layout.errors])
	assert_eq(layout.cell_to_world(Vector2i(3, 1)), Vector3(7.0, 0.0, 3.0), "centre of cell (3, 1) with 2 m cells")
	assert_eq(layout.world_to_cell(Vector3(7.0, 1.7, 3.0)), Vector2i(3, 1))
	assert_eq(layout.world_to_cell(Vector3(6.01, 0.0, 2.01)), Vector2i(3, 1), "near the corner")
	assert_eq(layout.world_to_cell(Vector3(5.99, 0.0, 3.0)), Vector2i(2, 1), "just west")
	assert_eq(layout.start_cell, Vector2i(3, 1))
	assert_eq(layout.start_position(), Vector3(7.0, 0.0, 3.0))
	assert_true(layout.is_exit(Vector2i(1, 1)))
	assert_false(layout.is_exit(Vector2i(2, 1)))
	assert_true(layout.is_wall(Vector2i(0, 1)))
	assert_true(layout.is_wall(Vector2i(-1, -1)), "outside counts as wall")
	assert_false(layout.is_wall(Vector2i(2, 1)))


func test_start_facing_sets_the_yaw() -> void:
	var expected := {"north": 0.0, "west": PI / 2.0, "south": PI, "east": -PI / 2.0}
	for facing: String in expected:
		var layout := DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 3, 1]}], {"start_facing": facing}))
		assert_true(layout.is_valid())
		assert_almost_eq(layout.start_yaw, float(expected[facing]), 0.0001, facing)
		# Godot looks along -z rotated by the yaw: check the direction too.
		var look := Basis(Vector3.UP, layout.start_yaw) * Vector3.FORWARD
		var want: Vector3 = {"north": Vector3(0, 0, -1), "west": Vector3(-1, 0, 0), "south": Vector3(0, 0, 1),
			"east": Vector3(1, 0, 0)}[facing]
		assert_almost_eq(look.distance_to(want), 0.0, 0.0001, "%s looks the right way" % facing)


func test_room_at() -> void:
	var layout := _layout()
	for i in layout.rooms.size():
		assert_eq(layout.room_at((layout.rooms[i]["rect"] as Rect2i).position), i)
	assert_eq(layout.room_at(Vector2i(0, 0)), -1)


# --- bad files never crash ---

func _expect_error(layout: DungeonData, fragment: String) -> void:
	assert_false(layout.is_valid(), "should be rejected (%s)" % fragment)
	var joined := "; ".join(layout.errors)
	assert_string_contains(joined, fragment)


func test_rejects_bad_json_and_missing_file() -> void:
	_expect_error(DungeonData.parse("{not json"), "invalid JSON")
	_expect_error(DungeonData.parse("[1, 2]"), "top level")
	_expect_error(DungeonData.load_file("res://data/dungeons/nope.json"), "file not found")


func test_rejects_bad_fields() -> void:
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 3, 1]}], {"cell_size": 0})), "cell_size")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 3, 1]}], {"wall_height": "high"})), "wall_height")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 3, 1]}], {"start_facing": "up"})), "start_facing")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 3, 1]}], {"id": ""})), "id must not be empty")


func test_rejects_bad_layouts() -> void:
	_expect_error(DungeonData.parse(_json(["#####", "#X.S", "#####"])), "row 1 has 4 letters")
	_expect_error(DungeonData.parse(_json(["#####", "#X?S#", "#####"])), "unknown letter")
	_expect_error(DungeonData.parse(_json(["#####", "#X..#", "#####"])), "exactly one start")
	_expect_error(DungeonData.parse(_json(["#####", "#SXS#", "#####"])), "exactly one start")
	_expect_error(DungeonData.parse(_json(["#####", "#..S#", "#####"])), "at least one exit")
	_expect_error(DungeonData.parse(_json(["#####", "X..S#", "#####"])), "border")
	_expect_error(DungeonData.parse(_json(["#######", "#X#.S.#", "#######"], [{"name": "Hall", "rect": [1, 1, 5, 1]}])),
		"cannot be reached")


func test_rejects_bad_rooms() -> void:
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [])), "at least one room")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [0, 0, 5, 3]}])), "inside the walls")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "", "rect": [1, 1, 3, 1]}])), "needs a name")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1]}])), "needs a rect")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "A", "rect": [1, 1, 2, 1]}, {"name": "B", "rect": [2, 1, 2, 1]}])),
		"overlaps")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [1, 1, 1, 1]}])), "start (3, 1) must be inside a room")
	_expect_error(DungeonData.parse(_json(GOOD_ROWS, [{"name": "Hall", "rect": [2, 1, 2, 1]}])), "exit (1, 1) must be inside a room")
	var rock := ["#####", "#X.S#", "#####", "#####", "#####"] # 5 rows; room over solid rock in rows 2..3
	_expect_error(DungeonData.parse(_json(rock, [{"name": "Hall", "rect": [1, 1, 3, 1]}, {"name": "Rock", "rect": [1, 2, 3, 2]}])),
		"has no floor")


func test_load_file_wants_the_id_to_match_the_file_name() -> void:
	var path := "user://test_dungeon_wrong_id.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(_json(GOOD_ROWS))
	file.close()
	_expect_error(DungeonData.load_file(path), "must match the file name")
	DirAccess.remove_absolute(path)


# --- DungeonState ---

func test_enter_sets_every_field_and_clears_defeated() -> void:
	var dungeon := DungeonState.new()
	dungeon.mark_encounter_defeated(&"old")
	dungeon.enter(&"dungeon_01", Vector2i(28, 2), Vector3(10.5, 0.0, 31.5), 1.25)
	assert_eq(dungeon.dungeon_id, &"dungeon_01")
	assert_eq(dungeon.entrance_tile, Vector2i(28, 2))
	assert_eq(dungeon.player_position, Vector3(10.5, 0.0, 31.5))
	assert_almost_eq(dungeon.player_yaw, 1.25, 0.0001)
	assert_eq(dungeon.defeated_encounters.size(), 0)
	assert_false(dungeon.is_encounter_defeated(&"old"))


func test_encounters_are_marked_once() -> void:
	var dungeon := DungeonState.new()
	dungeon.enter(&"dungeon_01", Vector2i.ZERO, Vector3.ZERO, 0.0)
	assert_false(dungeon.is_encounter_defeated(&"bats"))
	dungeon.mark_encounter_defeated(&"bats")
	dungeon.mark_encounter_defeated(&"bats")
	assert_true(dungeon.is_encounter_defeated(&"bats"))
	assert_false(dungeon.is_encounter_defeated(&"rats"))
	assert_eq(dungeon.defeated_encounters, [&"bats"] as Array[StringName])


func test_set_player_pose_wraps_the_yaw() -> void:
	var dungeon := DungeonState.new()
	dungeon.set_player_pose(Vector3(1, 0, 2), TAU + 0.5)
	assert_eq(dungeon.player_position, Vector3(1, 0, 2))
	assert_almost_eq(dungeon.player_yaw, 0.5, 0.0001)


# --- GameState: entering and leaving ---

func test_enter_dungeon_from_its_entrance() -> void:
	var game := _new_game()
	var entrance := _entrance(game)
	var tile: Vector2i = game.overworld.objects[entrance]["tile"]
	assert_eq(game.get_dungeon_entrance(entrance), &"dungeon_01")
	assert_true(game.overworld.place_party(tile))
	var layout := _layout()
	var stamina := game.overworld.stamina
	assert_true(game.enter_dungeon(entrance, layout))
	assert_eq(game.location, GameState.Location.DUNGEON)
	assert_not_null(game.dungeon)
	assert_eq(game.dungeon.dungeon_id, &"dungeon_01")
	assert_eq(game.dungeon.entrance_tile, tile)
	assert_eq(game.dungeon.player_position, layout.start_position())
	assert_almost_eq(game.dungeon.player_yaw, layout.start_yaw, 0.0001)
	assert_eq(game.overworld.stamina, stamina, "entering costs nothing")
	assert_true(game.overworld.objects.has(entrance), "the entrance stays on the map")


func test_enter_dungeon_refuses_and_changes_nothing() -> void:
	var game := _new_game()
	var entrance := _entrance(game)
	var tile: Vector2i = game.overworld.objects[entrance]["tile"]
	var layout := _layout()
	# Party not on the entrance.
	assert_ne(game.overworld.party_tile, tile)
	assert_false(game.enter_dungeon(entrance, layout))
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_null(game.dungeon)
	game.overworld.place_party(tile)
	# Not an entrance.
	var not_entrance := -1
	for object_id: int in game.overworld.objects:
		if object_id != entrance:
			not_entrance = object_id
			break
	assert_false(game.enter_dungeon(not_entrance, layout))
	# Wrong or broken layout.
	assert_false(game.enter_dungeon(entrance, DungeonData.parse(_json(GOOD_ROWS))), "layout of another dungeon")
	assert_false(game.enter_dungeon(entrance, DungeonData.parse("{")), "broken layout")
	assert_false(game.enter_dungeon(entrance, null))
	# A battle pending.
	game.pending_encounter = {"source": GameState.SOURCE_OVERWORLD, "id": 1}
	assert_false(game.enter_dungeon(entrance, layout))
	game.pending_encounter = {}
	# A wiped party.
	for hero in game.party:
		hero.take_damage(hero.current_hp)
	assert_false(game.enter_dungeon(entrance, layout))
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_null(game.dungeon)
	assert_push_error_count(7)


func test_enter_twice_is_refused() -> void:
	var game := _new_game()
	var entrance := _entrance(game)
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(game.enter_dungeon(entrance, _layout()))
	var first := game.dungeon
	assert_false(game.enter_dungeon(entrance, _layout()), "already inside")
	assert_same(game.dungeon, first)
	assert_push_error_count(1)


func test_leave_dungeon_returns_to_the_entrance_tile() -> void:
	var game := _new_game()
	var entrance := _entrance(game)
	var tile: Vector2i = game.overworld.objects[entrance]["tile"]
	game.overworld.place_party(tile)
	assert_true(game.enter_dungeon(entrance, _layout()))
	game.dungeon.set_player_pose(Vector3(50.0, 0.0, 10.0), 2.0)
	var day := game.overworld.day
	var stamina := game.overworld.stamina
	assert_true(game.leave_dungeon())
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_null(game.dungeon)
	assert_eq(game.overworld.party_tile, tile, "back on the entrance tile")
	assert_eq(game.overworld.day, day)
	assert_eq(game.overworld.stamina, stamina)


func test_leave_dungeon_refused_outside_a_dungeon_or_during_a_battle() -> void:
	var game := _new_game()
	assert_false(game.leave_dungeon(), "not in a dungeon")
	var entrance := _entrance(game)
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(game.enter_dungeon(entrance, _layout()))
	game.pending_encounter = {"source": GameState.SOURCE_DUNGEON, "id": &"bats"}
	assert_false(game.leave_dungeon(), "battle pending")
	assert_eq(game.location, GameState.Location.DUNGEON)
	assert_not_null(game.dungeon)
	assert_push_error_count(2)


func test_a_dungeon_battle_uses_the_dungeon_arena_after_entering() -> void:
	var game := _new_game()
	var entrance := _entrance(game)
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(game.enter_dungeon(entrance, _layout()))
	var setup := game.begin_encounter(&"bats", [&"goblin"] as Array[StringName], _content)
	assert_not_null(setup)
	assert_eq(setup.arena, Ids.ARENA_DUNGEON)
	game.cancel_encounter()
