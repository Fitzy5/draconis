extends GutTest
# M13-T1, on hexes since 2026-12-25: walking and stamina (ROADMAP 4b.4.10). Acceptance:
#   - a path goes from tile centre to tile centre and a step costs the same in all 6 directions;
#   - costs follow terrain (half of each of the two tiles);
#   - paths go around objects and impassable terrain;
#   - daily stamina = 10 + 5 + 1 * clamp(slowest stack MOV - 4, -2, 2);
#   - a path is cut at the last affordable tile;
#   - entering an enemy zone stops the path;
#   - maps and saves that still have float positions load, with everything on tile centres.
# Numbers come from data/rules/default_rules.tres [PLACEHOLDER]: road 0.75 (M16-T1; 0.5 before the road map), grass 1, forest 2, swamp 3 per step,
# water and mountain impassable; a click within 0.6 of an object means it; enemy zones 1.5.
# Maps are rows of letters: g grass, f forest, s swamp, w water, m mountain, r road. Tile (x, y) is column x
# of row y; its centre is (x + 0.5, y + 0.5) in even rows and (x + 1, y + 0.5) in odd ones.

const LETTERS := {
	"g": Ids.TERRAIN_GRASS, "f": Ids.TERRAIN_FOREST, "s": Ids.TERRAIN_SWAMP,
	"w": Ids.TERRAIN_WATER, "m": Ids.TERRAIN_MOUNTAIN, "r": Ids.TERRAIN_ROAD,
}
const EPS := 0.0001

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules


func _tiles(rows: Array[String]) -> Dictionary[Vector2i, StringName]:
	var tiles: Dictionary[Vector2i, StringName] = {}
	for y in rows.size():
		for x in rows[y].length():
			tiles[Vector2i(x, y)] = LETTERS[rows[y][x]]
	return tiles


func _nav(rows: Array[String]) -> OverworldNav:
	var nav := OverworldNav.new()
	assert_true(nav.setup(Vector2i(rows[0].length(), rows.size()), _tiles(rows), _rules), "nav builds")
	return nav


func _grass(width: int, height: int) -> Array[String]:
	var rows: Array[String] = []
	for y in height:
		rows.append("g".repeat(width))
	return rows


## A world from rows of letters with the party at `start` and `stamina` to spend.
func _world(rows: Array[String], start: Vector2, stamina: float = 30.0) -> OverworldState:
	var world := OverworldState.new()
	assert_true(world.setup_map(rows[0].length(), rows.size(), _tiles(rows), _rules), "test map is valid")
	assert_true(world.place_party_at(start), "party placed")
	world.stamina = stamina
	return world


func _centres(tiles: Array[Vector2i]) -> PackedVector2Array:
	var points := PackedVector2Array()
	for tile in tiles:
		points.append(OverworldState.tile_centre(tile))
	return points


func _events_of(result: ActionResult, event_type: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event in result.events:
		if event["type"] == event_type:
			found.append(event)
	return found


# --- Rules and the cost field ------------------------------------------------------------------------------

func test_free_movement_numbers_come_from_the_rules_file() -> void:
	assert_eq(_rules.validate(), PackedStringArray(), "default rules still validate")
	assert_almost_eq(_rules.move_costs[Ids.TERRAIN_ROAD], 0.75, EPS)
	assert_almost_eq(_rules.move_costs[Ids.TERRAIN_GRASS], 1.0, EPS)
	assert_almost_eq(_rules.move_costs[Ids.TERRAIN_FOREST], 2.0, EPS)
	assert_almost_eq(_rules.move_costs[Ids.TERRAIN_SWAMP], 3.0, EPS)
	assert_false(_rules.move_costs.has(Ids.TERRAIN_WATER), "water has no cost: impassable")
	assert_false(_rules.move_costs.has(Ids.TERRAIN_MOUNTAIN), "mountain has no cost: impassable")
	assert_almost_eq(_rules.object_radius, 0.6, EPS)
	assert_almost_eq(_rules.enemy_zone_radius, 1.5, EPS)
	assert_eq([_rules.stamina_base, _rules.stamina_horse, _rules.stamina_per_mov, _rules.stamina_mov_pivot,
		_rules.stamina_mov_clamp], [10, 5, 1, 4, 2])
	assert_true(_rules.is_passable(Ids.TERRAIN_ROAD))


func test_rules_reject_missing_or_bad_free_movement_numbers() -> void:
	var problems := "\n".join(RulesConfig.new().validate())
	for fragment in ["move_costs is empty", "object_radius", "enemy_zone_radius",
			"stamina_base"]:
		assert_string_contains(problems, fragment)
	var rules: RulesConfig = _rules.duplicate()
	rules.move_costs = {Ids.TERRAIN_GRASS: 0.0, &"lava": 1.0} as Dictionary[StringName, float]
	rules.stamina_horse = -1
	problems = "\n".join(rules.validate())
	assert_string_contains(problems, "move_costs: grass must cost above 0")
	assert_string_contains(problems, "move_costs: unknown terrain 'lava'")
	assert_string_contains(problems, "stamina_horse must not be negative")


func test_cost_field_follows_terrain_and_ends_at_the_map_edge() -> void:
	var nav := _nav(["gfsrwm"])
	assert_almost_eq(nav.cost_at(Vector2(0.5, 0.5)), 1.0, EPS, "grass")
	assert_almost_eq(nav.cost_at(Vector2(1.9, 0.6)), 2.0, EPS, "forest")
	assert_almost_eq(nav.cost_at(Vector2(2.5, 0.5)), 3.0, EPS, "swamp")
	assert_almost_eq(nav.cost_at(Vector2(3.5, 0.5)), 0.75, EPS, "road")
	assert_eq(nav.cost_at(Vector2(4.5, 0.5)), -1.0, "water is impassable")
	assert_eq(nav.cost_at(Vector2(5.5, 0.5)), -1.0, "mountain is impassable")
	assert_eq(nav.cost_at(Vector2(-0.1, 0.5)), -1.0, "off the map")
	assert_eq(nav.cost_at(Vector2(0.5, 1.5)), -1.0, "past the last row")


func test_setup_refuses_unknown_terrain() -> void:
	var nav := OverworldNav.new()
	var tiles: Dictionary[Vector2i, StringName] = {Vector2i(0, 0): &"lava"}
	assert_false(nav.setup(Vector2i(1, 1), tiles, _rules))
	assert_push_error("has no known terrain")


# --- Paths and terrain costs ----------------------------------------------------------------------

func test_a_step_costs_the_same_in_all_6_directions() -> void:
	var nav := _nav(_grass(12, 8))
	for middle: Vector2i in [Vector2i(5, 4), Vector2i(5, 3)]:
		var from := OverworldState.tile_centre(middle)
		for step: Vector2i in Hex.STEPS[middle.y & 1]:
			var path := nav.find_path(from, OverworldState.tile_centre(middle + step), PackedVector2Array())
			assert_eq(path, _centres([middle, middle + step]))
			assert_almost_eq(nav.path_cost(path), 1.0, EPS)
	# 5 rows down move up to 2.5 tiles sideways for free: from x = 0.5 to 9, 6 more steps.
	var far := nav.find_path(Vector2(0.5, 0.5), Vector2(9.0, 5.5), PackedVector2Array())
	assert_eq(far.size(), 12, "every tile on the way")
	assert_almost_eq(nav.path_cost(far), 11.0, EPS)


func test_a_step_costs_half_of_each_of_its_two_tiles() -> void:
	# Along one row: grass 0.5 + forest 1 * 2 + swamp 1 * 3 + road 0.5 * 0.75 = 5.875.
	var row := _nav(["gfsr"])
	assert_almost_eq(row.path_cost(_centres([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)])), 5.875, EPS)
	assert_almost_eq(row.path_cost(PackedVector2Array([Vector2(0.5, 0.5), Vector2(3.5, 0.5)])), 5.875, EPS,
		"splitting a line does not change its cost")
	assert_eq(row.path_cost(PackedVector2Array([Vector2(0.5, 0.5)])), 0.0, "a single point costs nothing")
	# To the row below: from grass (0, 0) to forest (0, 1), and halfway there only the grass half.
	var nav := _nav(["gg", "fg"])
	assert_almost_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(1.0, 1.5)), 1.5, EPS)
	assert_almost_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(0.75, 1.0)), 0.5, EPS)


func test_path_across_impassable_terrain_has_no_cost() -> void:
	var nav := _nav(["gwg"])
	assert_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(2.5, 0.5)), -1.0)
	assert_eq(nav.path_cost(PackedVector2Array([Vector2(0.5, 0.5), Vector2(2.5, 0.5)])), -1.0)
	assert_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(3.5, 0.5)), -1.0, "leaving the map")


func test_path_takes_the_road_when_it_is_cheaper_than_the_swamp() -> void:
	# Straight along row 0 crosses the swamp: 0.5 + 1 + 3 + 1 + 0.5 = 6. By the road below: down 0.875, 3 steps of 0.75, up 0.875.
	var nav := _nav(["ggsgg", "rrrrr"])
	var path := nav.find_path(Vector2(0.5, 0.5), Vector2(4.5, 0.5), PackedVector2Array())
	assert_almost_eq(nav.path_cost(PackedVector2Array([Vector2(0.5, 0.5), Vector2(4.5, 0.5)])), 6.0, EPS, "the straight line")
	assert_eq(path, _centres([Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 0)]))
	assert_almost_eq(nav.path_cost(path), 4.0, EPS)


func test_paths_go_around_impassable_terrain() -> void:
	# A water wall in column 2 with a gap in the last row.
	var rows: Array[String] = ["ggwgg", "ggwgg", "ggwgg", "ggwgg", "ggggg"]
	var nav := _nav(rows)
	var from := Vector2(0.5, 0.5)
	var to := Vector2(4.5, 0.5)
	var path := nav.find_path(from, to, PackedVector2Array())
	assert_eq(path[0], from)
	assert_eq(path[path.size() - 1], to)
	for i in range(1, path.size()):
		assert_gt(nav.segment_cost(path[i - 1], path[i]), 0.0, "segment %d stays on passable ground" % i)
	# 4 rows down to the gap at x = 2.5 (they give 2 tiles sideways), 1 step past the wall and 4 rows up again.
	assert_almost_eq(nav.path_cost(path), 9.0, EPS, "down to the gap and back up")
	var walled := _nav(["ggwgg", "ggwgg"])
	assert_eq(walled.find_path(from, to, PackedVector2Array()), PackedVector2Array(), "no way through")
	assert_eq(nav.find_path(from, Vector2(2.5, 0.5), PackedVector2Array()), PackedVector2Array(),
		"a point in the water cannot be reached")


func test_paths_go_around_objects_except_the_target() -> void:
	var nav := _nav(_grass(10, 5))
	var from := Vector2(1.5, 2.5)
	var to := Vector2(8.5, 2.5)
	var rock := Vector2(5.5, 2.5)
	var path := nav.find_path(from, to, PackedVector2Array([rock]))
	assert_false(path.has(rock), "not over the object's tile")
	assert_almost_eq(nav.path_cost(path), 8.0, EPS, "one step more than the 7 of the straight way")
	assert_eq(nav.find_path(from, rock, PackedVector2Array()).size(), 5, "the clicked object is left out of the obstacles")
	assert_eq(nav.find_path(from, rock + Vector2(0.3, 0.0), PackedVector2Array([rock])), PackedVector2Array(),
		"the tile of another object cannot be reached")
	assert_eq(nav.find_path(rock, to, PackedVector2Array([rock])).size(), 4, "walking off an object you stand on")
	assert_eq(nav.find_path(from, to, PackedVector2Array()).size(), 8, "and nothing stays closed for the next path")


func test_the_party_can_always_walk_on_from_beside_an_object() -> void:
	var nav := _nav(_grass(12, 12))
	var stone := Vector2i(6, 6)
	for step: Vector2i in Hex.STEPS[0]:
		for corner: Vector2i in [Vector2i(1, 1), Vector2i(10, 1), Vector2i(1, 10), Vector2i(10, 10)]:
			var path := nav.find_path(OverworldState.tile_centre(stone + step), OverworldState.tile_centre(corner), _centres([stone]))
			assert_false(path.is_empty(), "from %s to %s" % [stone + step, corner])
			assert_false(path.has(OverworldState.tile_centre(stone)), "round the stone from %s to %s" % [stone + step, corner])


func test_path_threads_between_two_objects_two_units_apart() -> void:
	var nav := _nav(_grass(9, 5))
	var path := nav.find_path(Vector2(4.5, 0.5), Vector2(4.5, 4.5), PackedVector2Array([Vector2(3.5, 2.5), Vector2(5.5, 2.5)]))
	assert_true(path.has(Vector2(4.5, 2.5)), "through the tile between them")
	assert_eq(path.size(), 5)


func test_path_to_the_own_tile_ends_on_its_centre() -> void:
	var nav := _nav(_grass(3, 3))
	assert_eq(nav.find_path(Vector2(1.5, 0.5), Vector2(1.6, 0.7), PackedVector2Array()), PackedVector2Array([Vector2(1.5, 0.5)]))
	assert_eq(nav.find_path(Vector2(1.6, 0.7), Vector2(1.5, 0.5), PackedVector2Array()),
		PackedVector2Array([Vector2(1.6, 0.7), Vector2(1.5, 0.5)]), "a group that stopped off the centre")


func test_path_leaves_the_forest_for_the_road_and_avoids_an_object() -> void:
	# A forest band in the middle with a road along the bottom row.
	var nav := _nav(["gggffffggg", "gggffffggg", "gggffffggg", "rrrrrrrrrr"])
	var from := Vector2(0.5, 0.5)
	var to := Vector2(9.5, 0.5)
	# Straight along row 0: 2.5 grass + 4 forest * 2 + 2.5 grass = 13.
	assert_almost_eq(nav.path_cost(PackedVector2Array([from, to])), 13.0, EPS)
	# 3 rows down (2 + 0.875) to x = 2, 6 steps of road to x = 8, 3 rows up.
	assert_almost_eq(nav.path_cost(nav.find_path(from, to, PackedVector2Array())), 2.875 * 2.0 + 6 * 0.75, EPS)
	var path := nav.find_path(from, to, PackedVector2Array([Vector2(5.0, 3.5)])) # tile (4, 3), on the road
	assert_false(path.has(Vector2(5.0, 3.5)))
	assert_almost_eq(nav.path_cost(path), 13.0, EPS, "around the object through the forest is 13.5, so it goes straight")


# --- Cutting a path at the stamina left ---------------------------------------------------------------------

func test_whole_steps_stop_at_the_last_affordable_tile() -> void:
	var nav := _nav(["ggggffgg"])
	var path := nav.find_path(Vector2(0.5, 0.5), Vector2(7.5, 0.5), PackedVector2Array())
	assert_eq(nav.whole_steps(path, 4.0), path.slice(0, 4), "3 of grass; the step into the forest would make 4.5")
	assert_eq(nav.whole_steps(path, 4.5), path.slice(0, 5))
	assert_eq(nav.whole_steps(path, 25.0), path, "a budget that pays for it all keeps the whole path")
	assert_eq(nav.whole_steps(path, 0.0), PackedVector2Array([path[0]]), "no stamina: only the start")


func test_cut_path_stops_exactly_where_the_budget_ends() -> void:
	var nav := _nav(_grass(12, 3))
	var path := PackedVector2Array([Vector2(0.5, 0.5), Vector2(10.5, 0.5)])
	var cut := nav.cut_path(path, 4.0)
	assert_eq(cut.size(), 2)
	assert_almost_eq(cut[1].x, 4.5, EPS, "4 points walk 4 tiles of grass")
	assert_eq(nav.cut_path(path, 10.0), path, "a budget that pays for it all keeps the whole path")
	assert_eq(nav.cut_path(path, 25.0), path)
	assert_eq(nav.cut_path(path, 0.0), PackedVector2Array([path[0]]))


func test_cut_path_inside_a_dearer_tile_and_a_later_segment() -> void:
	# From (0.5, 0.5) east. 1 point pays 0.5 of grass (0.5) and then 0.5 / 2 = 0.25 of forest.
	var nav := _nav(["gfgg", "gggg"])
	var path := nav.find_path(Vector2(0.5, 0.5), Vector2(1.5, 0.5), PackedVector2Array())
	var cut := nav.cut_path(path, 1.0)
	assert_almost_eq(cut[-1].x, 1.25, EPS)
	assert_almost_eq(nav.path_cost(cut), 1.0, EPS, "spends exactly the budget")
	# Down to (0, 1) for 1, then 0.5 of a step to the east.
	cut = nav.cut_path(_centres([Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]), 1.5)
	assert_eq(cut.size(), 3, "keeps the first segment, cuts the second")
	assert_almost_eq(cut[2].x, 1.5, EPS)
	assert_almost_eq(cut[2].y, 1.5, EPS)


func test_the_way_past_a_mountain_corner_can_be_walked() -> void:
	# Found by tools/simulate_run.gd (M19-T1): the way to this group touches the mountain corner at (44, 33). Cut at the
	# group's zone it cost -1 after rounding, so the party could not take a step towards it, on any day.
	var world := OverworldState.new()
	assert_true(OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_02")).apply_to(world, _rules))
	assert_true(world.place_party(Vector2i(40, 33)))
	world.stamina = 30.0
	var group := OverworldState.tile_centre(Vector2i(47, 32)) # stood on the map until the story encounters came (M22-T9)
	assert_ne(world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(47, 32), {"enemies": [&"wolf"]}), -1)
	assert_gt(world.preview_path_to(group)["cost"], 0.0)
	assert_true(world.move_party_to(group).ok)
	assert_eq(Hex.distance(world.get_party_tile(), Vector2i(47, 32)), 1, "walked up to the group")


# --- Enemy zones --------------------------------------------------------------------------------------------

func test_entering_an_enemy_zone_stops_the_path() -> void:
	var nav := _nav(_grass(12, 5))
	var path := nav.find_path(Vector2(0.5, 2.5), Vector2(10.5, 2.5), PackedVector2Array())
	var stop := nav.stop_at_zone(path, PackedVector2Array([Vector2(7.5, 2.5)]), _rules)
	assert_eq(stop["index"], 0)
	assert_eq(stop["path"], path.slice(0, 7), "stops at (6.5, 2.5), the tile next to the group")
	# A group walking up to the party stops exactly on the circle.
	var walked := nav.cut_at_circle(path, Vector2(7.5, 2.5), 1.5)
	assert_almost_eq(walked[-1].x, 6.0, EPS)
	assert_eq(nav.cut_at_circle(path, path[0], 1.5), PackedVector2Array([path[0]]), "there already")


func test_zones_off_the_path_or_around_the_start_do_not_stop_it() -> void:
	var nav := _nav(_grass(12, 6))
	var path := nav.find_path(Vector2(0.5, 0.5), Vector2(10.5, 0.5), PackedVector2Array())
	var far := nav.stop_at_zone(path, PackedVector2Array([Vector2(5.5, 2.5)]), _rules)
	assert_eq(far["index"], -1, "two rows away")
	assert_eq(far["path"], path, "the whole path")
	var around_start := nav.stop_at_zone(path, PackedVector2Array([Vector2(1.0, 1.5)]), _rules)
	assert_eq(around_start["index"], -1, "the party may walk out of a zone it is already in")


func test_the_first_zone_along_the_path_wins() -> void:
	var nav := _nav(_grass(12, 6))
	var path := nav.find_path(Vector2(0.5, 0.5), Vector2(10.5, 0.5), PackedVector2Array())
	var zones := PackedVector2Array([Vector2(8.5, 0.5), Vector2(4.0, 1.5)])
	var stop := nav.stop_at_zone(path, zones, _rules)
	assert_eq(stop["index"], 1)
	assert_eq(stop["path"], path.slice(0, 4), "tile (3, 0) touches (3, 1)")


# --- Daily stamina ------------------------------------------------------------------------------------------

func _army(movs: Array[int], champion_movs: Array[int] = []) -> Army:
	var army := Army.new()
	for mov in movs:
		var stack := StackState.new()
		stack.type = UnitTypeData.new()
		stack.type.mov = mov
		stack.count = 10
		army.stacks.append(stack)
	for mov in champion_movs:
		var champion := StackState.new()
		champion.type = UnitTypeData.new()
		champion.type.mov = mov
		champion.count = 1
		army.champions.append(champion)
	return army


func test_daily_stamina_follows_the_slowest_stack() -> void:
	# 20 base + 10 horse + 2 * clamp(slowest MOV - 4, -2, 2)
	assert_eq(OverworldNav.daily_stamina(_army([4]), _rules), 15, "MOV 4: no change")
	assert_eq(OverworldNav.daily_stamina(_army([5]), _rules), 16)
	assert_eq(OverworldNav.daily_stamina(_army([3]), _rules), 14)
	assert_eq(OverworldNav.daily_stamina(_army([6]), _rules), 17)
	assert_eq(OverworldNav.daily_stamina(_army([9]), _rules), 17, "capped at +2 MOV")
	assert_eq(OverworldNav.daily_stamina(_army([1]), _rules), 13, "capped at -2 MOV")
	assert_eq(OverworldNav.daily_stamina(_army([7, 6, 3, 5]), _rules), 14, "the slowest stack decides")
	assert_eq(OverworldNav.daily_stamina(_army([7], [2]), _rules), 17, "champions do not slow the march")
	assert_eq(OverworldNav.daily_stamina(_army([]), _rules), 15, "no creature stacks: base + horse")


func test_daily_stamina_numbers_come_from_the_rules() -> void:
	var rules: RulesConfig = _rules.duplicate()
	rules.stamina_base = 12
	rules.stamina_horse = 5
	rules.stamina_per_mov = 3
	rules.stamina_mov_pivot = 5
	rules.stamina_mov_clamp = 1
	assert_eq(OverworldNav.daily_stamina(_army([3]), rules), 12 + 5 - 3)
	assert_eq(OverworldNav.daily_stamina(_army([8]), rules), 12 + 5 + 3)
	assert_eq(OverworldNav.stamina_for_slowest_mov(5, rules), 17)


# --- OverworldState: moving freely --------------------------------------------------------------------------

func test_the_party_stands_on_tile_centres() -> void:
	var world := _world(_grass(6, 6), Vector2(2.3, 3.7))
	assert_eq(world.get_party_tile(), Vector2i(1, 3), "the tile under the point")
	assert_eq(world.party_pos, Vector2(2.0, 3.5))
	assert_true(world.place_party(Vector2i(4, 1)))
	assert_eq(world.party_pos, Vector2(5.0, 1.5), "a tile puts the party on its centre")
	var walled := _world(["gw"], Vector2(0.5, 0.5))
	assert_false(walled.place_party_at(Vector2(1.5, 0.5)))
	assert_push_error("not on passable terrain")
	assert_eq(walled.party_pos, Vector2(0.5, 0.5), "unchanged")


func test_a_move_spends_one_point_a_step_on_grass() -> void:
	var world := _world(_grass(10, 10), Vector2(2.0, 1.5), 30.0)
	var target := Vector2(5.5, 4.5) # 3 rows down give 1.5 of the 3.5 to the side: 5 steps
	var preview := world.preview_path_to(target + Vector2(0.2, -0.2))
	assert_eq(preview["target"], target, "the centre of the clicked tile")
	assert_eq((preview["path"] as PackedVector2Array).size(), 6)
	assert_almost_eq(preview["cost"], 5.0, EPS)
	assert_eq(world.party_pos, Vector2(2.0, 1.5), "a preview changes nothing")
	var result := world.move_party_to(target)
	assert_true(result.ok)
	assert_eq(world.party_pos, target)
	assert_eq(world.get_party_tile(), Vector2i(5, 4))
	assert_almost_eq(world.stamina, 25.0, EPS)
	var moved := _events_of(result, OverworldState.EVENT_PARTY_MOVED)
	assert_eq(moved.size(), 1)
	assert_eq(moved[0]["from"], Vector2(2.0, 1.5))
	assert_eq(moved[0]["to"], target)
	assert_almost_eq(moved[0]["cost"], 5.0, EPS)
	assert_eq(result.events.size(), 1, "nothing else happened")


func test_stamina_is_a_float_on_the_road() -> void:
	var world := _world(["ggggg", "rrrrr"], Vector2(1.0, 1.5), 10.0)
	assert_true(world.move_party_to(Vector2(4.0, 1.5)).ok)
	assert_almost_eq(world.stamina, 7.75, EPS, "3 steps of road cost 2.25")


func test_move_is_cut_at_the_last_affordable_tile() -> void:
	var world := _world(["gggggfffff"], Vector2(0.5, 0.5), 6.0)
	var target := Vector2(9.5, 0.5)
	var preview := world.preview_path_to(target)
	assert_almost_eq(preview["cost"], 4.5 + 4.5 * 2.0, EPS, "4.5 grass + 4.5 forest")
	var affordable: PackedVector2Array = preview["affordable"]
	assert_eq(affordable[-1], Vector2(5.5, 0.5), "4 steps of grass and 1.5 into the forest; the next would cost 2")
	var result := world.move_party_to(target)
	assert_true(result.ok)
	assert_eq(world.party_pos, Vector2(5.5, 0.5))
	assert_eq(world.stamina, 0.5)
	var stopped := _events_of(result, OverworldState.EVENT_MOVE_STOPPED)
	assert_eq(stopped.size(), 1)
	assert_eq(stopped[0]["target"], target)
	assert_eq(world.move_party_to(target).error, ActionResult.ERR_NOT_ENOUGH_STAMINA, "not enough for a step")


func test_entering_an_enemy_zone_stops_the_move_and_names_the_group() -> void:
	var world := _world(_grass(14, 5), Vector2(0.5, 2.5), 30.0)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(8, 2), {"enemies": [&"goblin"]})
	var result := world.move_party_to(Vector2(13.5, 2.5)) # walking past it, straight through its zone
	assert_true(result.ok)
	var zone := _events_of(result, OverworldState.EVENT_ENEMY_ZONE_ENTERED)
	assert_eq(zone.size(), 1)
	assert_eq(zone[0]["object_id"], group)
	assert_eq(Hex.distance(world.get_party_tile(), Vector2i(8, 2)), 1, "on the first tile next to it")
	assert_almost_eq(world.stamina, 23.0, EPS, "7 steps")


func test_clicking_an_enemy_group_walks_to_its_zone() -> void:
	var world := _world(_grass(12, 5), Vector2(0.5, 2.5), 30.0)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(8, 2), {"enemies": [&"wolf"]})
	var preview := world.preview_path_to(Vector2(8.7, 2.4)) # within 0.6 of the group: the group is the target
	assert_eq(preview["object_id"], group)
	assert_eq(preview["target"], Vector2(8.5, 2.5))
	assert_eq(preview["zone_object_id"], group)
	assert_eq((preview["path"] as PackedVector2Array)[-1], Vector2(7.5, 2.5), "stops next to the group")


func test_clicking_an_encounter_walks_around_other_objects_and_onto_it() -> void:
	var world := _world(_grass(12, 5), Vector2(1.5, 2.5), 30.0)
	var rock := world.add_object(Ids.OBJECT_TOWN, Vector2i(5, 2))
	var encounter := world.add_object(Ids.OBJECT_ENCOUNTER, Vector2i(9, 2), {"encounter_id": &"goblin_toll"})
	var preview := world.preview_path_to(Vector2(9.7, 2.4))
	assert_eq(preview["object_id"], encounter)
	var path: PackedVector2Array = preview["path"]
	assert_false(path.has(world.get_object_pos(rock)), "goes around the town")
	var result := world.move_party_to(Vector2(9.7, 2.4))
	assert_true(result.ok)
	assert_eq(world.party_pos, Vector2(9.5, 2.5), "on the encounter")
	var reached := _events_of(result, OverworldState.EVENT_OBJECT_REACHED)
	assert_eq(reached.size(), 1)
	assert_eq(reached[0]["object_id"], encounter)
	assert_true(world.objects.has(encounter), "it stays until its fight is won")
	assert_almost_eq(world.stamina, 21.0, EPS, "8 steps and one more around the town")


func test_bad_moves_fail_and_change_nothing() -> void:
	var world := _world(["ggwgg", "ggwgg"], Vector2(0.5, 0.5), 10.0)
	assert_eq(world.move_party_to(Vector2(0.5, 0.5)).error, ActionResult.ERR_INVALID_ACTION, "own point")
	assert_eq(world.move_party_to(Vector2(4.5, 0.5)).error, ActionResult.ERR_TILE_UNREACHABLE, "behind water")
	assert_eq(world.move_party_to(Vector2(2.5, 0.5)).error, ActionResult.ERR_TILE_UNREACHABLE, "in the water")
	world.stamina = 0.0
	assert_eq(world.move_party_to(Vector2(1.5, 0.5)).error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	assert_eq(world.party_pos, Vector2(0.5, 0.5))
	assert_eq(world.stamina, 0.0)


# --- Maps ------------------------------------------------------------------------------------------

func test_real_map_reads_and_puts_everything_on_tile_centres() -> void:
	var map_data := OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_03"))
	assert_true(map_data.is_valid(), "; ".join(map_data.errors))
	assert_eq(map_data.terrain.size(), 168 * 56, "56 rows of 168 letters")
	assert_eq(map_data.party_start, Vector2i(5, 34))
	var roads := 0
	for tile in map_data.terrain:
		if map_data.terrain[tile] == Ids.TERRAIN_ROAD:
			roads += 1
	assert_gt(roads, 10, "the map has a road")
	var world := OverworldState.new()
	assert_true(map_data.apply_to(world, _rules))
	assert_eq(world.party_pos, Vector2(5.5, 34.5))
	for object_id: int in world.objects:
		assert_eq(world.get_object_pos(object_id), OverworldState.tile_centre(world.objects[object_id]["tile"]))
	var town := world.object_near(Vector2(8.0, 33.5), 0.01)
	assert_eq(world.objects[town]["type"], Ids.OBJECT_TOWN)
	assert_eq(world.object_near(Vector2(8.0, 34.1), 0.01), town, "anywhere on its tile")


func test_the_pos_of_older_maps_is_ignored() -> void:
	var text := '{"id": "t", "width": 3, "height": 1, "legend": {"g": "grass", "r": "road"}, "rows": ["grg"], ' \
		+ '"party_start": [0, 0], "party_start_pos": [0.7, 0.5], "objects": [{"type": "town", "tile": [2, 0]}, ' \
		+ '{"type": "encounter", "tile": [1, 0], "pos": [1.25, 0.75], "encounter_id": "goblin_toll"}]}'
	var map_data := OverworldMapData.parse(text)
	assert_true(map_data.is_valid(), "; ".join(map_data.errors))
	var world := OverworldState.new()
	assert_true(map_data.apply_to(world, _rules))
	assert_eq(world.party_pos, Vector2(0.5, 0.5))
	var encounter := world.get_object_at(Vector2i(1, 0))
	assert_eq(world.get_object_pos(world.get_object_at(Vector2i(2, 0))), Vector2(2.5, 0.5))
	assert_eq(world.get_object_pos(encounter), Vector2(1.5, 0.5))
	assert_false(world.objects[encounter].has("pos"), "positions are kept apart from the entries")
	assert_eq(world.terrain[Vector2i(1, 0)], Ids.TERRAIN_ROAD)


# --- Saves -----------------------------------------------------------------------------

func _new_game() -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1313)
	assert_not_null(game)
	return game


func test_save_round_trip_keeps_positions_and_fractional_stamina() -> void:
	var game := _new_game()
	var world := game.overworld
	assert_true(world.move_party_to(world.party_pos + Vector2(1.3, -0.9)).ok, "a move")
	world.stamina = 7.25
	var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(loaded.ok, loaded.error)
	var w2 := loaded.state.overworld
	assert_eq(w2.party_pos, world.party_pos, "exact position")
	assert_eq(w2.get_party_tile(), world.get_party_tile())
	assert_eq(w2.stamina, 7.25)
	assert_eq(w2.object_positions, world.object_positions, "every object's position")
	var data := SaveSystem.to_dict(game)
	assert_eq(data["overworld"]["party_pos"], [world.party_pos.x, world.party_pos.y])
	world.stamina = 20.0
	assert_eq(typeof(SaveSystem.to_dict(game)["overworld"]["stamina"]), TYPE_INT, "whole stamina stays an int")


func test_save_from_before_the_hexes_loads_on_tile_centres() -> void:
	var data := SaveSystem.to_dict(_new_game())
	for entry: Dictionary in data["overworld"]["objects"]:
		entry["pos"] = [entry["tile"][0] + 0.25, entry["tile"][1] + 0.4]
	data["overworld"]["party_pos"] = [7.1, 30.9] # on tile (7, 30)
	var loaded := SaveSystem.from_json(JSON.stringify(data), _content)
	assert_true(loaded.ok, loaded.error)
	var world := loaded.state.overworld
	assert_eq(world.party_pos, OverworldState.tile_centre(world.get_party_tile()))
	assert_eq(world.get_party_tile(), Vector2i(7, 30))
	var town := world.get_object_at(Vector2i(7, 33))
	assert_eq(world.get_object_pos(town), Vector2(8.0, 33.5))
	assert_false(world.objects[town].has("pos"))
	data["overworld"].erase("party_pos")
	assert_eq(SaveSystem.from_json(JSON.stringify(data), _content).state.overworld.party_pos, Vector2(5.5, 34.5),
		"without a party_pos: the map's party start")


func test_save_with_bad_positions_is_an_error_not_a_crash() -> void:
	var cases := [
		[["overworld", "party_pos"], [1], "overworld.party_pos must be [x, y]"],
		[["overworld", "party_pos"], [0.5, 0.5], "is not on passable terrain"],
		[["overworld", "stamina"], "lots", "overworld.stamina must be a number"],
		[["overworld", "stamina"], -0.5, "overworld.stamina must be a number of at least 0"],
	]
	for case in cases:
		var data := SaveSystem.to_dict(_new_game())
		var node: Variant = data
		var path: Array = case[0]
		for i in path.size() - 1:
			node = node[path[i]]
		node[path[-1]] = case[1]
		var result := SaveSystem.from_json(JSON.stringify(data), _content)
		assert_false(result.ok, "refused: %s = %s" % [path, case[1]])
		assert_string_contains(result.error, case[2])
