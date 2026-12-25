extends GutTest
# M5-T1: overworld state logic, ROADMAP section 2 "Overworld": the terrain map, map objects, resources and End Day.
# The party's free movement and its costs (M13-T1) are in test_overworld_nav.gd.
#   - only terrain with a cost in the rules can be walked on;
#   - map objects are checked when added;
#   - End Day sets the army's daily stamina.
# Maps are written as rows of letters: g grass, f forest, s swamp, w water, m mountain.
# Tile (x, y) is column x of row y.

const LETTERS := {
	"g": Ids.TERRAIN_GRASS, "f": Ids.TERRAIN_FOREST, "s": Ids.TERRAIN_SWAMP,
	"w": Ids.TERRAIN_WATER, "m": Ids.TERRAIN_MOUNTAIN,
}

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _tiles(rows: Array[String]) -> Dictionary[Vector2i, StringName]:
	var tiles: Dictionary[Vector2i, StringName] = {}
	for y in rows.size():
		for x in rows[y].length():
			tiles[Vector2i(x, y)] = LETTERS[rows[y][x]]
	return tiles


## A map from rows of letters with the party on `start` and `stamina` to spend.
func _world(rows: Array[String], start := Vector2i.ZERO, stamina := 20, rules: RulesConfig = null) -> OverworldState:
	var world := OverworldState.new()
	assert_true(world.setup_map(rows[0].length(), rows.size(), _tiles(rows), rules if rules else _rules),
		"test map should be valid")
	assert_true(world.place_party(start), "party start should be passable")
	world.stamina = stamina
	return world


## An army with one stack of 10 per type id, in order (no champions).
func _army(type_ids: Array[StringName]) -> Army:
	var army := Army.new()
	for type_id in type_ids:
		assert_true(army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 10, _rules))
	return army


func _events_of(result: ActionResult, type: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event in result.events:
		if event["type"] == type:
			found.append(event)
	return found


func _encounter(world: OverworldState, tile: Vector2i) -> int:
	return world.add_object(Ids.OBJECT_ENCOUNTER, tile, {"encounter_id": &"goblin_toll"})


func _snapshot(world: OverworldState) -> Dictionary:
	return {"pos": world.party_pos, "stamina": world.stamina, "day": world.day,
		"resources": world.resources.duplicate(), "objects": world.objects.duplicate(true)}


# --- Terrain map ----------------------------------------------------------------------------------------------

func test_setup_map_blocks_terrain_without_a_cost():
	var world := _world(["gfswm"])
	assert_eq(world.grid.width, 5)
	assert_eq(world.grid.height, 1)
	assert_eq(world.terrain[Vector2i(1, 0)], Ids.TERRAIN_FOREST)
	for x in 3:
		assert_true(world.is_passable(Vector2i(x, 0)), String(world.terrain[Vector2i(x, 0)]))
	assert_false(world.is_passable(Vector2i(3, 0)), "water impassable")
	assert_false(world.is_passable(Vector2i(4, 0)), "mountain impassable")
	assert_false(world.is_passable(Vector2i(5, 0)), "outside the map")
	assert_false(world.is_passable(Vector2i(-1, 0)), "outside the map")


func test_setup_map_copies_the_terrain():
	var tiles := _tiles(["gg"])
	var world := OverworldState.new()
	assert_true(world.setup_map(2, 1, tiles, _rules))
	tiles[Vector2i(0, 0)] = Ids.TERRAIN_WATER
	assert_eq(world.terrain[Vector2i(0, 0)], Ids.TERRAIN_GRASS, "later changes to the input don't leak in")
	assert_true(world.is_passable(Vector2i(0, 0)))


func test_passable_terrain_follows_the_rules_data():
	var rules: RulesConfig = _rules.duplicate()
	rules.move_costs = {Ids.TERRAIN_GRASS: 2.0, Ids.TERRAIN_WATER: 5.0} as Dictionary[StringName, float]
	var world := _world(["gwf"], Vector2i.ZERO, 20, rules)
	assert_true(world.is_passable(Vector2i(1, 0)), "water passable when the data gives it a cost")
	assert_false(world.is_passable(Vector2i(2, 0)), "forest impassable when the data leaves it out")


func test_setup_map_rejects_a_missing_tile():
	var world := OverworldState.new()
	var tiles := _tiles(["gg", "gg"])
	tiles.erase(Vector2i(1, 1))
	assert_false(world.setup_map(2, 2, tiles, _rules))
	assert_push_error("has no terrain")
	assert_null(world.grid, "nothing changed")


func test_setup_map_rejects_a_tile_outside_the_map():
	var world := OverworldState.new()
	assert_false(world.setup_map(1, 2, _tiles(["gg", "gg"]), _rules))
	assert_push_error("outside the 1x2 map")


func test_setup_map_rejects_unknown_terrain():
	var world := OverworldState.new()
	var tiles := _tiles(["gg"])
	tiles[Vector2i(1, 0)] = &"lava"
	assert_false(world.setup_map(2, 1, tiles, _rules))
	assert_push_error("unknown terrain 'lava'")


func test_setup_map_rejects_an_empty_size_and_missing_rules():
	var world := OverworldState.new()
	var no_tiles: Dictionary[Vector2i, StringName] = {}
	assert_false(world.setup_map(0, 3, no_tiles, _rules))
	assert_push_error("at least 1x1")
	assert_false(world.setup_map(1, 1, _tiles(["g"]), null))
	assert_push_error("needs a RulesConfig")


func test_setup_map_clears_objects_of_the_old_map():
	var world := _world(["ggg"])
	_encounter(world, Vector2i(2, 0))
	assert_true(world.setup_map(3, 1, _tiles(["ggg"]), _rules))
	assert_true(world.objects.is_empty())


func test_party_cannot_be_placed_on_impassable_tiles():
	var world := _world(["gw"])
	assert_false(world.place_party(Vector2i(1, 0)))
	assert_push_error("not passable")
	assert_false(world.place_party(Vector2i(4, 0)))
	assert_push_error("not passable")
	assert_eq(world.party_pos, Vector2(0.5, 0.5))


# --- Map objects --------------------------------------------------------------------------------------------

func test_add_object_and_find_it_by_tile():
	var world := _world(["gggg"])
	var encounter := _encounter(world, Vector2i(2, 0))
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(3, 0), {"enemies": [&"goblin", &"wolf"]})
	assert_eq(encounter, 1, "ids start at 1")
	assert_eq(group, 2)
	assert_eq(world.get_object_at(Vector2i(2, 0)), encounter)
	assert_eq(world.get_object_at(Vector2i(3, 0)), group)
	assert_eq(world.get_object_at(Vector2i(1, 0)), -1)
	assert_eq(world.objects[encounter], {"type": Ids.OBJECT_ENCOUNTER, "tile": Vector2i(2, 0),
		"encounter_id": &"goblin_toll"})
	assert_eq(world.objects[group]["enemies"], [&"goblin", &"wolf"])


func test_add_object_rejects_bad_objects():
	var world := _world(["ggw"])
	_encounter(world, Vector2i(1, 0))
	assert_eq(world.add_object(&"castle", Vector2i(0, 0)), -1)
	assert_push_error("unknown object type 'castle'")
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0)), -1)
	assert_push_error("not passable")
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(1, 0)), -1)
	assert_push_error("already has object")
	assert_eq(world.add_object(Ids.OBJECT_ENCOUNTER, Vector2i(0, 0), {"encounter_id": ""}), -1)
	assert_push_error("needs a 'encounter_id'")
	assert_eq(world.add_object(Ids.OBJECT_LANDMARK, Vector2i(0, 0), {"landmark_id": "farm", "name": "Farm"}), -1)
	assert_push_error("needs a 'text'")
	assert_eq(world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(0, 0), {"enemies": []}), -1)
	assert_push_error("non-empty 'enemies'")
	assert_eq(world.add_object(Ids.OBJECT_DUNGEON_ENTRANCE, Vector2i(0, 0)), -1)
	assert_push_error("needs a 'dungeon_id'")
	assert_eq(world.objects.size(), 1, "only the first one was added")


func test_remove_object():
	var world := _world(["ggg"])
	var town := world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0))
	assert_true(world.remove_object(town))
	assert_eq(world.get_object_at(Vector2i(2, 0)), -1)
	assert_false(world.remove_object(town), "already gone")
	assert_false(world.remove_object(99))
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0)), 1, "the tile is free again")


# --- Resources ----------------------------------------------------------------------------------------------

func test_resources_start_at_zero():
	var world := OverworldState.new()
	for resource in Ids.RESOURCES:
		assert_eq(world.get_resource(resource), 0, String(resource))
	assert_eq(world.resources.size(), 1, "gold is the only one")


func test_add_resource_never_goes_below_zero():
	var world := OverworldState.new()
	assert_true(world.add_resource(Ids.RESOURCE_GOLD, 30))
	assert_true(world.add_resource(Ids.RESOURCE_GOLD, -10))
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 20)
	assert_false(world.add_resource(Ids.RESOURCE_GOLD, -21))
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 20, "unchanged")
	assert_false(world.add_resource(&"iron", 5))
	assert_push_error("unknown resource 'iron'")


# --- End Day: stamina ----------------------------------------------------------------------------------

func test_end_day_sets_the_daily_stamina_and_counts_the_day():
	var world := _world(["g"], Vector2i.ZERO, 7)
	var army := _army([&"swordsman"] as Array[StringName]) # MOV 4: 20 + 10
	var result := world.end_day(army, _rules)
	assert_true(result.ok)
	assert_eq(world.stamina, 30.0, "set, not 7 + 30")
	assert_eq(world.day, 2)
	var started := _events_of(result, OverworldState.EVENT_DAY_STARTED)
	assert_eq(started, [{"type": OverworldState.EVENT_DAY_STARTED, "day": 2, "stamina": 30}] as Array[Dictionary])
	assert_eq(result.events.back()["type"], OverworldState.EVENT_DAY_STARTED, "the new day comes last")
	world.stamina = 0
	world.end_day(army, _rules)
	assert_eq([world.stamina, world.day], [30.0, 3])


func test_the_slowest_stack_sets_the_next_days_stamina():
	var world := _world(["g"])
	world.end_day(_army([&"griffin"] as Array[StringName]), _rules)
	var fast := world.stamina
	world.end_day(_army([&"griffin", &"skeleton"] as Array[StringName]), _rules)
	assert_lt(world.stamina, fast, "a slow stack joined")
	assert_eq(world.stamina, 28.0, "MOV 3: 30 - 2")


func test_a_long_trip_finishes_on_the_next_day():
	var world := _world(["g".repeat(41)], Vector2i.ZERO, 30)
	var target := Vector2(40.5, 0.5)
	assert_true(world.move_party_to(target).ok)
	assert_almost_eq(world.party_pos.x, 30.5, 0.001, "30 units today")
	assert_eq(world.move_party_to(target).error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	world.end_day(_army([&"swordsman"] as Array[StringName]), _rules)
	assert_true(world.move_party_to(target).ok)
	assert_eq(world.party_pos, target)


func test_end_day_numbers_come_from_rules_data():
	var rules: RulesConfig = _rules.duplicate()
	rules.stamina_base = 12
	var world := _world(["g"], Vector2i.ZERO, 3, rules)
	world.end_day(_army([&"swordsman", &"bowman", &"acolyte"] as Array[StringName]), rules)
	assert_eq(world.stamina, 22.0, "12 + 10")


func test_end_day_rejects_missing_rules_or_army():
	var world := _world(["g"], Vector2i.ZERO, 5)
	var before := _snapshot(world)
	assert_false(world.end_day(Army.new(), null).ok)
	assert_push_error("needs an army and a RulesConfig")
	assert_false(world.end_day(null, _rules).ok)
	assert_push_error("needs an army and a RulesConfig")
	assert_eq(_snapshot(world), before, "nothing changed")
