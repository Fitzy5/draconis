extends GutTest
# M5-T1: overworld state logic, ROADMAP section 2 "Overworld": the terrain map, map objects, resources and End Day.
# The party's free movement and its costs (M13-T1) are in test_overworld_nav.gd.
#   - only terrain with a cost in the rules can be walked on;
#   - map objects are checked when added; a resource pile adds to resources and leaves the map;
#   - End Day sets the army's daily stamina and feeds the creature stacks; running out of food costs nothing.
# Numbers come from data/rules/default_rules.tres [PLACEHOLDER]: 1 food per creature stack per day.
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


func _pile(world: OverworldState, tile: Vector2i, resource: StringName, amount: int) -> int:
	return world.add_object(Ids.OBJECT_RESOURCE_PILE, tile, {"resource": resource, "amount": amount})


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
	_pile(world, Vector2i(2, 0), Ids.RESOURCE_GOLD, 10)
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
	var pile := _pile(world, Vector2i(2, 0), Ids.RESOURCE_WOOD, 5)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(3, 0), {"enemies": [&"goblin", &"wolf"]})
	assert_eq(pile, 1, "ids start at 1")
	assert_eq(group, 2)
	assert_eq(world.get_object_at(Vector2i(2, 0)), pile)
	assert_eq(world.get_object_at(Vector2i(3, 0)), group)
	assert_eq(world.get_object_at(Vector2i(1, 0)), -1)
	assert_eq(world.objects[pile], {"type": Ids.OBJECT_RESOURCE_PILE, "tile": Vector2i(2, 0),
		"resource": Ids.RESOURCE_WOOD, "amount": 5})
	assert_eq(world.objects[group]["enemies"], [&"goblin", &"wolf"])


func test_add_object_rejects_bad_objects():
	var world := _world(["ggw"])
	_pile(world, Vector2i(1, 0), Ids.RESOURCE_GOLD, 1)
	assert_eq(world.add_object(&"castle", Vector2i(0, 0)), -1)
	assert_push_error("unknown object type 'castle'")
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0)), -1)
	assert_push_error("not passable")
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(1, 0)), -1)
	assert_push_error("already has object")
	assert_eq(world.add_object(Ids.OBJECT_RESOURCE_PILE, Vector2i(0, 0), {"resource": &"iron", "amount": 3}), -1)
	assert_push_error("known 'resource'")
	assert_eq(world.add_object(Ids.OBJECT_RESOURCE_PILE, Vector2i(0, 0), {"resource": Ids.RESOURCE_FOOD, "amount": 0}), -1)
	assert_push_error("at least 1")
	assert_eq(world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(0, 0), {"enemies": []}), -1)
	assert_push_error("non-empty 'enemies'")
	assert_eq(world.add_object(Ids.OBJECT_DUNGEON_ENTRANCE, Vector2i(0, 0)), -1)
	assert_push_error("needs a 'dungeon_id'")
	assert_eq(world.add_object(Ids.OBJECT_CARD_PICKUP, Vector2i(0, 0)), -1)
	assert_push_error("needs a 'card_id'")
	assert_eq(world.objects.size(), 1, "only the first pile was added")


func test_remove_object():
	var world := _world(["ggg"])
	var town := world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0))
	assert_true(world.remove_object(town))
	assert_eq(world.get_object_at(Vector2i(2, 0)), -1)
	assert_false(world.remove_object(town), "already gone")
	assert_false(world.remove_object(99))
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 0)), 1, "the tile is free again")


# --- Resource piles -----------------------------------------------------------------------------------------

func test_resources_start_at_zero():
	var world := OverworldState.new()
	for resource in Ids.RESOURCES:
		assert_eq(world.get_resource(resource), 0, String(resource))
	assert_eq(world.resources.size(), 3, "gold, food and wood")


func test_each_resource_goes_to_its_own_total():
	var world := _world(["gggg"], Vector2i.ZERO, 20)
	_pile(world, Vector2i(1, 0), Ids.RESOURCE_GOLD, 50)
	_pile(world, Vector2i(2, 0), Ids.RESOURCE_FOOD, 6)
	_pile(world, Vector2i(3, 0), Ids.RESOURCE_WOOD, 3)
	for x in [1, 2, 3]:
		assert_true(world.move_party_to(Vector2(x + 0.5, 0.5)).ok)
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 50)
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 6)
	assert_eq(world.get_resource(Ids.RESOURCE_WOOD), 3)
	assert_true(world.objects.is_empty())


func test_pick_up_a_pile_the_party_stands_on():
	var world := _world(["gg"], Vector2i(1, 0))
	var pile := _pile(world, Vector2i(1, 0), Ids.RESOURCE_GOLD, 25)
	var result := world.pick_up(pile)
	assert_true(result.ok)
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 25)
	assert_false(world.objects.has(pile))
	assert_eq(result.events.size(), 1)
	var again := world.pick_up(pile)
	assert_false(again.ok, "a pile is picked up once")
	assert_eq(again.error, ActionResult.ERR_INVALID_TARGET)
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 25, "not added twice")


func test_pick_up_fails_away_from_the_pile_or_on_other_objects():
	var world := _world(["ggg"])
	var pile := _pile(world, Vector2i(2, 0), Ids.RESOURCE_FOOD, 5)
	var town := world.add_object(Ids.OBJECT_TOWN, Vector2i(0, 0))
	var before := _snapshot(world)
	assert_eq(world.pick_up(pile).error, ActionResult.ERR_OUT_OF_RANGE, "party is not on the pile")
	assert_eq(world.pick_up(town).error, ActionResult.ERR_INVALID_TARGET, "a town is not a pile")
	assert_eq(world.pick_up(42).error, ActionResult.ERR_INVALID_TARGET, "no such object")
	assert_eq(_snapshot(world), before, "nothing changed")


func test_add_resource_never_goes_below_zero():
	var world := OverworldState.new()
	assert_true(world.add_resource(Ids.RESOURCE_GOLD, 30))
	assert_true(world.add_resource(Ids.RESOURCE_GOLD, -10))
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 20)
	assert_false(world.add_resource(Ids.RESOURCE_GOLD, -21))
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 20, "unchanged")
	assert_false(world.add_resource(&"iron", 5))
	assert_push_error("unknown resource 'iron'")


# --- End Day: stamina and food ----------------------------------------------------------------------------------

func test_end_day_sets_the_daily_stamina_and_counts_the_day():
	var world := _world(["g"], Vector2i.ZERO, 7)
	world.add_resource(Ids.RESOURCE_FOOD, 100)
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


func test_each_creature_stack_eats_one_food():
	var world := _world(["g"])
	world.add_resource(Ids.RESOURCE_FOOD, 10)
	var army := _army([&"swordsman", &"bowman", &"acolyte"] as Array[StringName])
	army.add_champion(_content.units.get_by_id(&"knight") as UnitTypeData)
	var result := world.end_day(army, _rules)
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 7, "3 stacks; champions do not eat")
	assert_eq(_events_of(result, OverworldState.EVENT_FOOD_EATEN), [{"type": OverworldState.EVENT_FOOD_EATEN,
		"eaten": 3, "food_left": 7, "hungry_stacks": [] as Array[StringName]}] as Array[Dictionary])


func test_running_out_of_food_costs_no_troops():
	var world := _world(["g"])
	world.add_resource(Ids.RESOURCE_FOOD, 2)
	var army := _army([&"swordsman", &"bowman", &"acolyte"] as Array[StringName])
	var result := world.end_day(army, _rules)
	assert_eq(_events_of(result, OverworldState.EVENT_FOOD_EATEN)[0]["hungry_stacks"], [&"acolyte"] as Array[StringName],
		"fed in army order while food lasts")
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 0)
	for i in 5:
		world.end_day(army, _rules)
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 0, "never negative")
	assert_eq(army.stacks.map(func(stack: StackState) -> Array: return [stack.count, stack.top_hp == stack.type.hp]),
		[[10, true], [10, true], [10, true]], "nobody was lost or hurt")
	assert_eq(world.day, 7, "the days still end")


func test_end_day_numbers_come_from_rules_data():
	var rules: RulesConfig = _rules.duplicate()
	rules.stamina_base = 12
	rules.food_per_stack_per_day = 2
	var world := _world(["g"], Vector2i.ZERO, 3, rules)
	world.add_resource(Ids.RESOURCE_FOOD, 5)
	var result := world.end_day(_army([&"swordsman", &"bowman", &"acolyte"] as Array[StringName]), rules)
	assert_eq(world.stamina, 22.0, "12 + 10")
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 1, "2 stacks ate 2 each; 1 left is not enough for the third")
	assert_eq(_events_of(result, OverworldState.EVENT_FOOD_EATEN)[0]["hungry_stacks"], [&"acolyte"] as Array[StringName])


func test_end_day_rejects_missing_rules_or_army():
	var world := _world(["g"], Vector2i.ZERO, 5)
	var before := _snapshot(world)
	assert_false(world.end_day(Army.new(), null).ok)
	assert_push_error("needs an army and a RulesConfig")
	assert_false(world.end_day(null, _rules).ok)
	assert_push_error("needs an army and a RulesConfig")
	assert_eq(_snapshot(world), before, "nothing changed")
