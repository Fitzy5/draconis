extends GutTest
# M5-T1: overworld state logic, ROADMAP section 2 "Overworld" and the M5-T1 acceptance:
#   - tile map with terrain costs;
#   - the party moves along a path and spends stamina;
#   - it cannot move with too little stamina (the path is cut at the last affordable tile);
#   - End Day refills stamina and eats food; starvation damage applies;
#   - picking up a resource pile adds to resources and removes the pile.
# Numbers come from data/rules/default_rules.tres [PLACEHOLDER]:
#   grass 1, forest 2, swamp 3, water and mountain impassable; 20 stamina per day;
#   1 food per hero per day; no food = lose 10% of max HP (rounded, at least 1).
# Party of 6 (ROADMAP section 2 "Starting stats"), unit ids 1..6 in this order:
#   Knight HP 40, Archer 28, Mage 22, Cleric 30, Rogue 26, Shaman 26.
# Maps are written as rows of letters: g grass, f forest, s swamp, w water, m mountain.
# Tile (x, y) is column x of row y. Paths are written as lists of tiles, party tile first.

const PARTY_IDS: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]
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


func _party() -> Array[UnitState]:
	var party: Array[UnitState] = []
	for i in PARTY_IDS.size():
		party.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(PARTY_IDS[i]), Ids.SIDE_HERO))
	return party


func _hp(party: Array[UnitState]) -> Array[int]:
	var hp: Array[int] = []
	for hero in party:
		hp.append(hero.current_hp)
	return hp


func _events_of(result: ActionResult, type: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event in result.events:
		if event["type"] == type:
			found.append(event)
	return found


func _pile(world: OverworldState, tile: Vector2i, resource: StringName, amount: int) -> int:
	return world.add_object(Ids.OBJECT_RESOURCE_PILE, tile, {"resource": resource, "amount": amount})


func _snapshot(world: OverworldState) -> Dictionary:
	return {"tile": world.party_tile, "stamina": world.stamina, "day": world.day,
		"resources": world.resources.duplicate(), "objects": world.objects.duplicate(true)}


# --- Rule numbers used below come from data -----------------------------------------------------------------

func test_default_rules_hold_the_roadmap_numbers():
	assert_eq(_rules.terrain_costs[Ids.TERRAIN_GRASS], 1)
	assert_eq(_rules.terrain_costs[Ids.TERRAIN_FOREST], 2)
	assert_eq(_rules.terrain_costs[Ids.TERRAIN_SWAMP], 3)
	assert_false(_rules.is_passable(Ids.TERRAIN_WATER), "water impassable")
	assert_false(_rules.is_passable(Ids.TERRAIN_MOUNTAIN), "mountain impassable")
	assert_eq(_rules.stamina_per_day, 20)
	assert_eq(_rules.food_per_hero_per_day, 1)
	assert_almost_eq(_rules.starvation_hp_fraction, 0.1, 0.0001)
	assert_eq(_rules.max_party_size, PARTY_IDS.size(), "party of 6")


# --- Tile map with terrain costs ----------------------------------------------------------------------------

func test_setup_map_gives_each_tile_its_terrain_cost():
	var world := _world(["gfswm"])
	assert_eq(world.grid.width, 5)
	assert_eq(world.grid.height, 1)
	assert_eq(world.terrain[Vector2i(1, 0)], Ids.TERRAIN_FOREST)
	assert_eq(world.get_tile_cost(Vector2i(0, 0)), 1, "grass")
	assert_eq(world.get_tile_cost(Vector2i(1, 0)), 2, "forest")
	assert_eq(world.get_tile_cost(Vector2i(2, 0)), 3, "swamp")
	assert_eq(world.get_tile_cost(Vector2i(3, 0)), -1, "water impassable")
	assert_eq(world.get_tile_cost(Vector2i(4, 0)), -1, "mountain impassable")
	assert_false(world.is_passable(Vector2i(3, 0)))
	assert_eq(world.get_tile_cost(Vector2i(5, 0)), -1, "outside the map")
	assert_eq(world.get_tile_cost(Vector2i(-1, 0)), -1, "outside the map")


func test_setup_map_copies_the_terrain():
	var tiles := _tiles(["gg"])
	var world := OverworldState.new()
	assert_true(world.setup_map(2, 1, tiles, _rules))
	tiles[Vector2i(0, 0)] = Ids.TERRAIN_WATER
	assert_eq(world.terrain[Vector2i(0, 0)], Ids.TERRAIN_GRASS, "later changes to the input don't leak in")
	assert_true(world.is_passable(Vector2i(0, 0)))


func test_terrain_costs_follow_the_rules_data():
	var rules: RulesConfig = _rules.duplicate()
	rules.terrain_costs = {Ids.TERRAIN_GRASS: 2, Ids.TERRAIN_WATER: 5} as Dictionary[StringName, int]
	var world := _world(["gwf"], Vector2i.ZERO, 20, rules)
	assert_eq(world.get_tile_cost(Vector2i(0, 0)), 2)
	assert_eq(world.get_tile_cost(Vector2i(1, 0)), 5, "water passable when the data gives it a cost")
	assert_eq(world.get_tile_cost(Vector2i(2, 0)), -1, "forest impassable when the data leaves it out")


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


func test_setup_map_rejects_a_terrain_cost_below_one():
	var rules: RulesConfig = _rules.duplicate()
	rules.terrain_costs = {Ids.TERRAIN_GRASS: 0} as Dictionary[StringName, int]
	var world := OverworldState.new()
	assert_false(world.setup_map(1, 1, _tiles(["g"]), rules))
	assert_push_error("must cost at least 1")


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
	assert_eq(world.party_tile, Vector2i(0, 0))


# --- Paths and the path preview -----------------------------------------------------------------------------

func test_straight_path_over_grass():
	var world := _world(["gggg"])
	var preview := world.preview_path(Vector2i(3, 0))
	assert_eq(preview["path"], [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)] as Array[Vector2i])
	# 3 grass tiles entered: 1 + 1 + 1 = 3. The start tile is free.
	assert_eq(preview["cost"], 3)
	assert_eq(preview["affordable_steps"], 3)


func test_path_cost_adds_each_entered_tile():
	# Row: g f s g. Entering forest 2 + swamp 3 + grass 1 = 6.
	var world := _world(["gfsg"])
	var preview := world.preview_path(Vector2i(3, 0))
	assert_eq(preview["cost"], 6)
	assert_eq((preview["path"] as Array).size(), 4)


func test_path_takes_the_cheaper_detour():
	# g s s g   Straight along row 0: swamp 3 + swamp 3 + grass 1 = 7.
	# g g g g   Detour: down 1, right 1 + 1 + 1, up 1 = 5. Cheaper, so it is taken.
	var world := _world(["gssg", "gggg"])
	var preview := world.preview_path(Vector2i(3, 0))
	assert_eq(preview["cost"], 5)
	assert_eq(preview["path"], [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1),
		Vector2i(3, 0)] as Array[Vector2i])


func test_fewer_tiles_win_when_they_cost_less():
	# g f g     Straight: forest 2 + grass 1 = 3 over 2 steps.
	# g g g     Detour: 4 grass tiles = 4. The straight way is cheaper.
	var world := _world(["gfg", "ggg"])
	var preview := world.preview_path(Vector2i(2, 0))
	assert_eq(preview["cost"], 3)
	assert_eq(preview["path"], [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i])


func test_paths_go_around_water_and_mountains():
	# g m g     Mountain and water block the middle column except the bottom row,
	# g w g     so the path goes down 2, right 2, up 2 = 6 grass tiles.
	# g g g
	var world := _world(["gmg", "gwg", "ggg"])
	var preview := world.preview_path(Vector2i(2, 0))
	assert_eq(preview["cost"], 6)
	assert_eq((preview["path"] as Array).size(), 7)
	for tile: Vector2i in preview["path"]:
		assert_true(world.is_passable(tile), "path never touches water or mountain (%s)" % tile)


func test_no_path_to_water_mountain_or_outside():
	var world := _world(["ggw", "gmg"])
	assert_eq((world.preview_path(Vector2i(2, 0))["path"] as Array).size(), 0, "water")
	assert_eq((world.preview_path(Vector2i(1, 1))["path"] as Array).size(), 0, "mountain")
	assert_eq((world.preview_path(Vector2i(5, 5))["path"] as Array).size(), 0, "outside")
	assert_eq(world.preview_path(Vector2i(2, 0))["cost"], 0)
	assert_eq(world.preview_path(Vector2i(2, 0))["affordable_steps"], 0)


func test_no_path_to_a_walled_in_tile():
	# The grass at (2, 1) is ringed by mountains.
	var world := _world(["gwmw", "gmgm", "gwmw"])
	assert_true(world.is_passable(Vector2i(2, 1)))
	assert_eq((world.preview_path(Vector2i(2, 1))["path"] as Array).size(), 0)


func test_preview_of_the_party_tile_is_just_that_tile():
	var world := _world(["gg"])
	var preview := world.preview_path(Vector2i(0, 0))
	assert_eq(preview["path"], [Vector2i(0, 0)] as Array[Vector2i])
	assert_eq(preview["cost"], 0)
	assert_eq(preview["affordable_steps"], 0)


func test_preview_counts_affordable_steps():
	# Row g g f s g: entering costs 1, 2, 3, 1 (running total 1, 3, 6, 7).
	var world := _world(["ggfsg"], Vector2i.ZERO, 4)
	var preview := world.preview_path(Vector2i(4, 0))
	assert_eq(preview["cost"], 7, "whole path")
	assert_eq(preview["affordable_steps"], 2, "4 stamina pays 1 + 2 = 3; the swamp would make 6")
	world.stamina = 6
	assert_eq(world.preview_path(Vector2i(4, 0))["affordable_steps"], 3)
	world.stamina = 7
	assert_eq(world.preview_path(Vector2i(4, 0))["affordable_steps"], 4, "exactly enough")
	world.stamina = 0
	assert_eq(world.preview_path(Vector2i(4, 0))["affordable_steps"], 0)


func test_preview_changes_nothing():
	var world := _world(["gggg"], Vector2i.ZERO, 2)
	var before := _snapshot(world)
	world.preview_path(Vector2i(3, 0))
	assert_eq(_snapshot(world), before)


func test_paths_are_the_same_every_time():
	var rows: Array[String] = ["ggggg", "gfgfg", "ggggg", "gsgsg", "ggggg"]
	var first: Array[Vector2i] = _world(rows).preview_path(Vector2i(4, 4))["path"]
	for i in 5:
		assert_eq(_world(rows).preview_path(Vector2i(4, 4))["path"], first)


func test_path_across_a_40_by_40_map():
	var rows: Array[String] = []
	for y in 40:
		rows.append("g".repeat(40))
	var world := _world(rows, Vector2i.ZERO, 200)
	var preview := world.preview_path(Vector2i(39, 39))
	# Manhattan distance 39 + 39 = 78 grass tiles; 79 tiles with the start.
	assert_eq(preview["cost"], 78)
	assert_eq((preview["path"] as Array).size(), 79)


# --- Moving spends stamina ----------------------------------------------------------------------------------

func test_move_walks_the_path_and_spends_stamina():
	# Row g g f s: entering costs 1 + 2 + 3 = 6 from 20.
	var world := _world(["ggfs"], Vector2i.ZERO, 20)
	var result := world.move_party(Vector2i(3, 0))
	assert_true(result.ok)
	assert_eq(world.party_tile, Vector2i(3, 0))
	assert_eq(world.stamina, 14, "20 - 6")
	var steps := _events_of(result, OverworldState.EVENT_PARTY_STEP)
	assert_eq(steps.size(), 3, "one event per tile")
	assert_eq(steps[0], {"type": OverworldState.EVENT_PARTY_STEP, "from": Vector2i(0, 0), "to": Vector2i(1, 0),
		"cost": 1, "stamina_left": 19})
	assert_eq(steps[1]["to"], Vector2i(2, 0))
	assert_eq(steps[1]["cost"], 2)
	assert_eq(steps[1]["stamina_left"], 17)
	assert_eq(steps[2]["to"], Vector2i(3, 0))
	assert_eq(steps[2]["cost"], 3)
	assert_eq(steps[2]["stamina_left"], 14)
	assert_eq(_events_of(result, OverworldState.EVENT_MOVE_CUT).size(), 0, "not cut")


func test_move_with_exactly_enough_stamina_reaches_the_target():
	var world := _world(["gfs"], Vector2i.ZERO, 5)
	assert_true(world.move_party(Vector2i(2, 0)).ok)
	assert_eq(world.party_tile, Vector2i(2, 0))
	assert_eq(world.stamina, 0, "2 + 3 = 5 spent")


func test_move_follows_the_previewed_path():
	var world := _world(["gssg", "gggg"], Vector2i.ZERO, 20)
	var preview := world.preview_path(Vector2i(3, 0))
	var result := world.move_party(Vector2i(3, 0))
	var walked: Array[Vector2i] = [Vector2i(0, 0)]
	for step in _events_of(result, OverworldState.EVENT_PARTY_STEP):
		walked.append(step["to"])
	assert_eq(walked, preview["path"])
	assert_eq(world.stamina, 20 - int(preview["cost"]))


func test_moves_add_up_over_a_day():
	var world := _world(["gggggggggg"], Vector2i.ZERO, 20)
	assert_true(world.move_party(Vector2i(4, 0)).ok)
	assert_true(world.move_party(Vector2i(1, 0)).ok)
	# 4 steps right then 3 steps left = 7.
	assert_eq(world.stamina, 13)
	assert_eq(world.party_tile, Vector2i(1, 0))


# --- Not enough stamina: the path is cut at the last affordable tile ----------------------------------------

func test_move_is_cut_at_the_last_affordable_tile():
	# Row g g f s g: entering costs 1, 2, 3, 1 (running total 1, 3, 6, 7). With 4 stamina the party pays
	# 1 + 2 = 3, stands on (2, 0) with 1 left, and cannot pay the swamp's 3.
	var world := _world(["ggfsg"], Vector2i.ZERO, 4)
	var result := world.move_party(Vector2i(4, 0))
	assert_true(result.ok, "a cut move still moves")
	assert_eq(world.party_tile, Vector2i(2, 0))
	assert_eq(world.stamina, 1)
	assert_eq(_events_of(result, OverworldState.EVENT_PARTY_STEP).size(), 2)
	var cuts := _events_of(result, OverworldState.EVENT_MOVE_CUT)
	assert_eq(cuts.size(), 1)
	assert_eq(cuts[0], {"type": OverworldState.EVENT_MOVE_CUT, "stopped_at": Vector2i(2, 0),
		"target": Vector2i(4, 0), "next_step_cost": 3, "stamina_left": 1})
	assert_eq(result.events.back()["type"], OverworldState.EVENT_MOVE_CUT, "cut is the last event")


func test_cut_matches_the_preview():
	var world := _world(["gfgsgfgg"], Vector2i.ZERO, 7)
	var preview := world.preview_path(Vector2i(7, 0))
	world.move_party(Vector2i(7, 0))
	var expected_tile: Vector2i = preview["path"][preview["affordable_steps"]]
	assert_eq(world.party_tile, expected_tile)


func test_cannot_move_when_the_first_step_costs_too_much():
	var world := _world(["gs"], Vector2i.ZERO, 2)
	var before := _snapshot(world)
	var result := world.move_party(Vector2i(1, 0))
	assert_false(result.ok)
	assert_eq(result.error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	assert_eq(result.events.size(), 0)
	assert_eq(_snapshot(world), before, "nothing changed")


func test_cannot_move_with_no_stamina():
	var world := _world(["gg"], Vector2i.ZERO, 0)
	var result := world.move_party(Vector2i(1, 0))
	assert_eq(result.error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	assert_eq(world.party_tile, Vector2i(0, 0))
	assert_eq(world.stamina, 0, "never negative")


func test_unreachable_or_own_tile_moves_fail_and_change_nothing():
	var world := _world(["ggw"], Vector2i.ZERO, 20)
	var before := _snapshot(world)
	assert_eq(world.move_party(Vector2i(2, 0)).error, ActionResult.ERR_TILE_UNREACHABLE, "water")
	assert_eq(world.move_party(Vector2i(9, 9)).error, ActionResult.ERR_TILE_UNREACHABLE, "outside")
	assert_eq(world.move_party(Vector2i(0, 0)).error, ActionResult.ERR_INVALID_ACTION, "own tile")
	assert_eq(_snapshot(world), before)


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


func test_paths_go_around_objects():
	# g g g     A town on (1, 0) blocks the straight way to (2, 0); the path goes below it.
	# g g g
	var world := _world(["ggg", "ggg"])
	world.add_object(Ids.OBJECT_TOWN, Vector2i(1, 0))
	var preview := world.preview_path(Vector2i(2, 0))
	assert_eq(preview["cost"], 4)
	assert_false((preview["path"] as Array).has(Vector2i(1, 0)))


func test_walking_into_an_enemy_group_stops_on_it():
	var world := _world(["gggg"], Vector2i.ZERO, 20)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(2, 0), {"enemies": [&"goblin"]})
	var result := world.move_party(Vector2i(2, 0))
	assert_true(result.ok)
	assert_eq(world.party_tile, Vector2i(2, 0))
	assert_eq(world.stamina, 18)
	var reached := _events_of(result, OverworldState.EVENT_OBJECT_REACHED)
	assert_eq(reached, [{"type": OverworldState.EVENT_OBJECT_REACHED, "object_id": group,
		"object_type": Ids.OBJECT_ENEMY_GROUP, "tile": Vector2i(2, 0)}] as Array[Dictionary])
	assert_true(world.objects.has(group), "the group stays until the battle is won")


func test_an_object_behind_another_is_unreachable_in_a_corridor():
	# One-tile corridor: a goblin group on (1, 0) stands in the way of the pile on (2, 0).
	var world := _world(["ggg"])
	world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(1, 0), {"enemies": [&"goblin"]})
	_pile(world, Vector2i(2, 0), Ids.RESOURCE_GOLD, 5)
	assert_eq(world.move_party(Vector2i(2, 0)).error, ActionResult.ERR_TILE_UNREACHABLE)


func test_a_cut_move_does_not_reach_the_object():
	var world := _world(["gggs"], Vector2i.ZERO, 2)
	var pile := _pile(world, Vector2i(3, 0), Ids.RESOURCE_GOLD, 10)
	var result := world.move_party(Vector2i(3, 0))
	assert_eq(world.party_tile, Vector2i(2, 0))
	assert_eq(_events_of(result, OverworldState.EVENT_OBJECT_REACHED).size(), 0)
	assert_true(world.objects.has(pile))
	assert_eq(world.get_resource(Ids.RESOURCE_GOLD), 0)


# --- Resource piles -----------------------------------------------------------------------------------------

func test_resources_start_at_zero():
	var world := OverworldState.new()
	for resource in Ids.RESOURCES:
		assert_eq(world.get_resource(resource), 0, String(resource))
	assert_eq(world.resources.size(), 3, "gold, food and wood")


func test_walking_onto_a_pile_collects_it():
	var world := _world(["ggg"], Vector2i.ZERO, 20)
	world.add_resource(Ids.RESOURCE_WOOD, 4)
	var pile := _pile(world, Vector2i(2, 0), Ids.RESOURCE_WOOD, 7)
	var result := world.move_party(Vector2i(2, 0))
	assert_true(result.ok)
	assert_eq(world.get_resource(Ids.RESOURCE_WOOD), 11, "4 + 7")
	assert_false(world.objects.has(pile), "pile removed")
	assert_eq(world.get_object_at(Vector2i(2, 0)), -1)
	var collected := _events_of(result, OverworldState.EVENT_RESOURCE_COLLECTED)
	assert_eq(collected, [{"type": OverworldState.EVENT_RESOURCE_COLLECTED, "object_id": pile,
		"resource": Ids.RESOURCE_WOOD, "amount": 7, "total": 11}] as Array[Dictionary])
	assert_eq(result.events.back()["type"], OverworldState.EVENT_RESOURCE_COLLECTED, "collected after arriving")


func test_each_resource_goes_to_its_own_total():
	var world := _world(["gggg"], Vector2i.ZERO, 20)
	_pile(world, Vector2i(1, 0), Ids.RESOURCE_GOLD, 50)
	_pile(world, Vector2i(2, 0), Ids.RESOURCE_FOOD, 6)
	_pile(world, Vector2i(3, 0), Ids.RESOURCE_WOOD, 3)
	world.move_party(Vector2i(1, 0))
	world.move_party(Vector2i(2, 0))
	world.move_party(Vector2i(3, 0))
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


# --- End Day: stamina refills, food is eaten, starvation ----------------------------------------------------

func test_end_day_refills_stamina_and_counts_the_day():
	var world := _world(["ggggg"], Vector2i.ZERO, 20)
	world.add_resource(Ids.RESOURCE_FOOD, 100)
	world.move_party(Vector2i(4, 0))
	assert_eq(world.stamina, 16)
	var result := world.end_day(_party(), _rules)
	assert_true(result.ok)
	assert_eq(world.stamina, 20, "refilled to stamina_per_day")
	assert_eq(world.day, 2)
	var started := _events_of(result, OverworldState.EVENT_DAY_STARTED)
	assert_eq(started, [{"type": OverworldState.EVENT_DAY_STARTED, "day": 2, "stamina": 20}] as Array[Dictionary])
	assert_eq(result.events.back()["type"], OverworldState.EVENT_DAY_STARTED, "the new day comes last")


func test_unused_stamina_does_not_carry_over():
	var world := _world(["g"], Vector2i.ZERO, 15)
	world.add_resource(Ids.RESOURCE_FOOD, 100)
	world.end_day(_party(), _rules)
	assert_eq(world.stamina, 20, "reset, not 15 + 20")
	world.stamina = 0
	world.end_day(_party(), _rules)
	assert_eq(world.stamina, 20)
	assert_eq(world.day, 3)


func test_spent_party_can_move_again_after_end_day():
	var world := _world(["gs"], Vector2i.ZERO, 2)
	world.add_resource(Ids.RESOURCE_FOOD, 100)
	assert_eq(world.move_party(Vector2i(1, 0)).error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	world.end_day(_party(), _rules)
	assert_true(world.move_party(Vector2i(1, 0)).ok)
	assert_eq(world.stamina, 17)


func test_a_long_trip_finishes_on_the_next_day():
	# 25 grass tiles east: 20 today, cut, then 5 tomorrow.
	var world := _world(["g".repeat(26)], Vector2i.ZERO, 20)
	world.add_resource(Ids.RESOURCE_FOOD, 100)
	var target := Vector2i(25, 0)
	assert_eq(world.preview_path(target)["affordable_steps"], 20)
	world.move_party(target)
	assert_eq(world.party_tile, Vector2i(20, 0))
	assert_eq(world.stamina, 0)
	world.end_day(_party(), _rules)
	world.move_party(target)
	assert_eq(world.party_tile, target)
	assert_eq(world.stamina, 15)


func test_each_hero_eats_one_food():
	var world := _world(["g"])
	world.add_resource(Ids.RESOURCE_FOOD, 10)
	var party := _party()
	var full_hp := _hp(party)
	var result := world.end_day(party, _rules)
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 4, "10 - 6 heroes")
	assert_eq(_hp(party), full_hp, "fed heroes lose nothing")
	assert_eq(_events_of(result, OverworldState.EVENT_FOOD_EATEN), [{"type": OverworldState.EVENT_FOOD_EATEN,
		"eaten": 6, "food_left": 4, "hungry_heroes": [] as Array[int]}] as Array[Dictionary])
	assert_eq(_events_of(result, OverworldState.EVENT_HERO_STARVED).size(), 0)


func test_no_food_costs_each_hero_ten_percent_of_max_hp():
	var world := _world(["g"])
	var party := _party()
	var result := world.end_day(party, _rules)
	# 10% of max HP, rounded: Knight 40 -> 4, Archer 28 -> 2.8 -> 3, Mage 22 -> 2.2 -> 2,
	# Cleric 30 -> 3, Rogue 26 -> 2.6 -> 3, Shaman 26 -> 3.
	assert_eq(_hp(party), [36, 25, 20, 27, 23, 23] as Array[int])
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 0)
	var starved := _events_of(result, OverworldState.EVENT_HERO_STARVED)
	assert_eq(starved.size(), 6)
	assert_eq(starved[0], {"type": OverworldState.EVENT_HERO_STARVED, "unit_id": 1, "hp_lost": 4, "hp_left": 36,
		"is_down": false})
	assert_eq(_events_of(result, OverworldState.EVENT_FOOD_EATEN)[0]["hungry_heroes"],
		[1, 2, 3, 4, 5, 6] as Array[int])
	assert_eq(world.stamina, 20, "the day still ends")
	assert_eq(world.day, 2)


func test_short_food_feeds_heroes_in_party_order():
	var world := _world(["g"])
	world.add_resource(Ids.RESOURCE_FOOD, 4)
	var party := _party()
	world.end_day(party, _rules)
	# Knight, Archer, Mage and Cleric eat the 4 food; Rogue and Shaman (26 max HP) each lose 3.
	assert_eq(_hp(party), [40, 28, 22, 30, 23, 23] as Array[int])
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 0)


func test_starvation_repeats_every_day_without_food():
	var world := _world(["g"])
	var party := _party()
	for i in 3:
		world.end_day(party, _rules)
	# Knight loses 4 per day: 40 -> 28. Mage loses 2 per day: 22 -> 16.
	assert_eq(party[0].current_hp, 28)
	assert_eq(party[2].current_hp, 16)
	assert_eq(world.day, 4)


func test_starvation_can_down_a_hero():
	var world := _world(["g"])
	var party := _party()
	party[0].current_hp = 3 # Knight would lose 4.
	var result := world.end_day(party, _rules)
	assert_eq(party[0].current_hp, 0)
	assert_true(party[0].is_down)
	assert_eq(_events_of(result, OverworldState.EVENT_HERO_STARVED)[0], {"type": OverworldState.EVENT_HERO_STARVED,
		"unit_id": 1, "hp_lost": 3, "hp_left": 0, "is_down": true})


func test_down_heroes_neither_eat_nor_starve():
	var world := _world(["g"])
	world.add_resource(Ids.RESOURCE_FOOD, 10)
	var party := _party()
	party[1].take_damage(1000) # Archer down.
	world.end_day(party, _rules)
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 5, "5 living heroes ate")
	world = _world(["g"])
	party = _party()
	party[1].take_damage(1000)
	var result := world.end_day(party, _rules)
	assert_eq(party[1].current_hp, 0)
	assert_eq(_events_of(result, OverworldState.EVENT_HERO_STARVED).size(), 5, "only living heroes starve")


func test_end_day_numbers_come_from_rules_data():
	var rules: RulesConfig = _rules.duplicate()
	rules.stamina_per_day = 12
	rules.food_per_hero_per_day = 2
	rules.starvation_hp_fraction = 0.25
	var world := _world(["g"], Vector2i.ZERO, 3, rules)
	world.add_resource(Ids.RESOURCE_FOOD, 7)
	var party := _party()
	world.end_day(party, rules)
	assert_eq(world.stamina, 12)
	# 2 food each: Knight, Archer and Mage eat 6, 1 food is left and is not enough for the Cleric.
	assert_eq(world.get_resource(Ids.RESOURCE_FOOD), 1)
	# 25% of max HP: Cleric 30 -> 7.5 -> 8, Rogue and Shaman 26 -> 6.5 -> 7 (round half away from zero).
	assert_eq(_hp(party), [40, 28, 22, 22, 19, 19] as Array[int])


func test_starvation_damage_is_at_least_one_unless_the_fraction_is_zero():
	var rules: RulesConfig = _rules.duplicate()
	rules.starvation_hp_fraction = 0.01
	var party := _party()
	# 1% of 22 = 0.22 rounds to 0, raised to the minimum of 1.
	assert_eq(OverworldState.starvation_damage(party[2], rules), 1)
	rules.starvation_hp_fraction = 0.0
	assert_eq(OverworldState.starvation_damage(party[2], rules), 0)
	var world := _world(["g"], Vector2i.ZERO, 0, rules)
	world.end_day(party, rules)
	assert_eq(_hp(party), [40, 28, 22, 30, 26, 26] as Array[int], "no starvation when the fraction is 0")


func test_end_day_rejects_missing_rules_or_heroes():
	var world := _world(["g"], Vector2i.ZERO, 5)
	var before := _snapshot(world)
	assert_false(world.end_day(_party(), null).ok)
	assert_push_error("needs a RulesConfig")
	var party := _party()
	party.append(null)
	assert_false(world.end_day(party, _rules).ok)
	assert_push_error("missing hero")
	assert_eq(_snapshot(world), before, "nothing changed")
