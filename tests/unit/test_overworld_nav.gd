extends GutTest
# M13-T1: free movement and stamina (ROADMAP 4b.4.10) and overworld map format v2. Acceptance:
#   - a path in a straight diagonal line on open grass costs its length;
#   - costs follow terrain (length inside each tile x that tile's cost);
#   - paths go around objects and impassable terrain;
#   - daily stamina = 10 + 5 + 1 * clamp(slowest stack MOV - 4, -2, 2);
#   - a path is cut at the last affordable point;
#   - entering an enemy zone stops the path;
#   - map v2 keeps the terrain rows and gives objects float positions.
# Numbers come from data/rules/default_rules.tres [PLACEHOLDER]: road 0.75 (M16-T1; 0.5 before the road map), grass 1, forest 2, swamp 3 per unit,
# water and mountain impassable; 2 nav cells per unit; objects are circles of radius 0.6; enemy zones 1.5.
# Maps are rows of letters: g grass, f forest, s swamp, w water, m mountain, r road. Tile (x, y) is column x
# of row y and covers x..x+1, y..y+1 in world units.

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


func _length(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## Closest any segment of the path comes to a point.
func _closest(path: PackedVector2Array, point: Vector2) -> float:
	var best := INF
	for i in range(1, path.size()):
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i]).distance_to(point))
	return best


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
	assert_eq(_rules.nav_cells_per_unit, 2)
	assert_almost_eq(_rules.object_radius, 0.6, EPS)
	assert_almost_eq(_rules.enemy_zone_radius, 1.5, EPS)
	assert_eq([_rules.stamina_base, _rules.stamina_horse, _rules.stamina_per_mov, _rules.stamina_mov_pivot,
		_rules.stamina_mov_clamp], [10, 5, 1, 4, 2])
	assert_true(_rules.is_passable(Ids.TERRAIN_ROAD))


func test_rules_reject_missing_or_bad_free_movement_numbers() -> void:
	var problems := "\n".join(RulesConfig.new().validate())
	for fragment in ["move_costs is empty", "nav_cells_per_unit", "object_radius", "enemy_zone_radius",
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
	assert_almost_eq(nav.cost_at(Vector2(1.99, 0.01)), 2.0, EPS, "forest")
	assert_almost_eq(nav.cost_at(Vector2(2.5, 0.5)), 3.0, EPS, "swamp")
	assert_almost_eq(nav.cost_at(Vector2(3.5, 0.5)), 0.75, EPS, "road")
	assert_eq(nav.cost_at(Vector2(4.5, 0.5)), -1.0, "water is impassable")
	assert_eq(nav.cost_at(Vector2(5.5, 0.5)), -1.0, "mountain is impassable")
	assert_eq(nav.cost_at(Vector2(-0.1, 0.5)), -1.0, "off the map")
	assert_eq(nav.cost_at(Vector2(0.5, 1.0)), -1.0, "y = 1 is past the last row")


func test_setup_refuses_unknown_terrain() -> void:
	var nav := OverworldNav.new()
	var tiles: Dictionary[Vector2i, StringName] = {Vector2i(0, 0): &"lava"}
	assert_false(nav.setup(Vector2i(1, 1), tiles, _rules))
	assert_push_error("has no known terrain")


# --- Straight lines and terrain costs ----------------------------------------------------------------------

func test_straight_diagonal_on_open_grass_costs_its_length() -> void:
	var nav := _nav(_grass(12, 8))
	var from := Vector2(0.5, 0.5)
	var to := Vector2(9.3, 6.1)
	var path := nav.find_path(from, to, PackedVector2Array())
	assert_eq(path, PackedVector2Array([from, to]), "one straight segment, at any angle")
	assert_almost_eq(nav.path_cost(path), from.distance_to(to), EPS, "sqrt(8.8^2 + 5.6^2) = 10.4307")
	assert_almost_eq(nav.path_cost(path), 10.4307, EPS)


func test_segment_cost_is_length_inside_each_tile_times_its_cost() -> void:
	# Rows "gff" / "ggf". Segment (0.5, 0.25) -> (2.5, 1.75), direction (2, 1.5), length 2.5.
	# It crosses x = 1 at t = 0.25, y = 1 at t = 0.5 and x = 2 at t = 0.75, so it spends:
	#   t 0 .. 0.25 in (0, 0) grass, 0.25 .. 0.5 in (1, 0) forest, 0.5 .. 0.75 in (1, 1) grass,
	#   0.75 .. 1 in (2, 1) forest  ->  2.5 * (0.25 * 1 + 0.25 * 2 + 0.25 * 1 + 0.25 * 2) = 2.5 * 1.5 = 3.75.
	var nav := _nav(["gff", "ggf"])
	assert_almost_eq(nav.segment_cost(Vector2(0.5, 0.25), Vector2(2.5, 1.75)), 3.75, EPS)
	# Through the corner (2, 1) exactly: (0.5, 0.25) -> (2.5, 1.25) has t 0 .. 0.25 in grass, 0.25 .. 0.75 in
	# (1, 0) forest and 0.75 .. 1 in (2, 1) forest; touching the corner adds nothing: sqrt(5) * 1.75.
	assert_almost_eq(nav.segment_cost(Vector2(0.5, 0.25), Vector2(2.5, 1.25)), sqrt(5.0) * 1.75, EPS)
	# Along one row: grass 0.5 + forest 1 * 2 + swamp 1 * 3 + road 0.5 * 0.75 = 5.875.
	var row := _nav(["gfsr"])
	var path := PackedVector2Array([Vector2(0.5, 0.5), Vector2(3.5, 0.5)])
	assert_almost_eq(row.path_cost(path), 5.875, EPS)
	assert_almost_eq(row.path_cost(PackedVector2Array([Vector2(0.5, 0.5), Vector2(1.5, 0.5), Vector2(3.5, 0.5)])),
		5.875, EPS, "splitting a segment does not change its cost")
	assert_eq(row.path_cost(PackedVector2Array([Vector2(0.5, 0.5)])), 0.0, "a single point costs nothing")


func test_path_across_impassable_terrain_has_no_cost() -> void:
	var nav := _nav(["gwg"])
	assert_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(2.5, 0.5)), -1.0)
	assert_eq(nav.path_cost(PackedVector2Array([Vector2(0.5, 0.5), Vector2(2.5, 0.5)])), -1.0)
	assert_eq(nav.segment_cost(Vector2(0.5, 0.5), Vector2(3.5, 0.5)), -1.0, "leaving the map")


func test_path_takes_the_road_when_it_is_cheaper_than_the_swamp() -> void:
	# Straight along row 0 crosses the swamp: 0.5 + 1 + 3 + 1 + 0.5 = 6. Dropping onto the road below costs
	# at most 0.875 + 4 * 0.75 + 0.875 = 4.75.
	var nav := _nav(["ggsgg", "rrrrr"])
	var from := Vector2(0.5, 0.5)
	var to := Vector2(4.5, 0.5)
	assert_almost_eq(nav.path_cost(PackedVector2Array([from, to])), 6.0, EPS, "the straight line")
	var path := nav.find_path(from, to, PackedVector2Array())
	assert_eq(path[0], from)
	assert_eq(path[path.size() - 1], to)
	assert_lt(nav.path_cost(path), 4.75 + EPS, "goes by the road")
	assert_gt(nav.path_cost(path), 3.0, "the road alone costs 4 * 0.75")


func test_paths_go_around_impassable_terrain() -> void:
	# A water wall in column 2 with a gap in the last row.
	var rows: Array[String] = ["ggwgg", "ggwgg", "ggwgg", "ggwgg", "ggggg"]
	var nav := _nav(rows)
	var from := Vector2(0.5, 0.5)
	var to := Vector2(4.5, 0.5)
	var path := nav.find_path(from, to, PackedVector2Array())
	assert_gt(path.size(), 2, "not a straight line")
	assert_eq(path[0], from)
	assert_eq(path[path.size() - 1], to)
	for i in range(1, path.size()):
		assert_gt(nav.segment_cost(path[i - 1], path[i]), 0.0, "segment %d stays on passable ground" % i)
	# Shortest way: (0.5, 0.5) -> corner (2, 4) -> corner (3, 4) -> (4.5, 0.5) = 2 * sqrt(1.5^2 + 3.5^2) + 1 = 8.616.
	assert_gt(nav.path_cost(path), 8.6, "has to go down to the gap and back up")
	assert_lt(nav.path_cost(path), 13.0, "and does it without wandering")
	var walled := _nav(["ggwgg", "ggwgg"])
	assert_eq(walled.find_path(from, to, PackedVector2Array()), PackedVector2Array(), "no way through")
	assert_eq(nav.find_path(from, Vector2(2.5, 0.5), PackedVector2Array()), PackedVector2Array(),
		"a point in the water cannot be reached")


func test_paths_go_around_objects_except_the_target() -> void:
	var nav := _nav(_grass(10, 5))
	var from := Vector2(1.0, 2.5)
	var to := Vector2(9.0, 2.5)
	var rock := Vector2(5.0, 2.5)
	var path := nav.find_path(from, to, PackedVector2Array([rock]))
	assert_gt(path.size(), 2, "bends around the object")
	assert_gt(_closest(path, rock), 0.6 - EPS, "never inside the object's circle")
	assert_gt(nav.path_cost(path), 8.0, "longer than the straight line")
	assert_lt(nav.path_cost(path), 8.6, "but only a little")
	var to_rock := nav.find_path(from, rock, PackedVector2Array())
	assert_eq(to_rock, PackedVector2Array([from, rock]), "the clicked object is left out of the obstacles")
	assert_eq(nav.find_path(from, rock + Vector2(0.3, 0.0), PackedVector2Array([rock])), PackedVector2Array(),
		"a point inside another object's circle cannot be reached")
	var away := nav.find_path(rock + Vector2(0.2, 0.0), to, PackedVector2Array([rock]))
	assert_eq(away, PackedVector2Array([rock + Vector2(0.2, 0.0), to]), "walking off an object you stand on")


func test_the_party_can_always_walk_on_from_beside_an_object() -> void:
	var nav := _nav(_grass(12, 12))
	var stone := Vector2(6.5, 6.0)
	for turn in 72:
		var beside := stone + Vector2.from_angle(TAU * turn / 72.0) * 0.65
		for corner: Vector2 in [Vector2(1.2, 1.2), Vector2(10.8, 1.2), Vector2(1.2, 10.8), Vector2(10.8, 10.8)]:
			var path := nav.find_path(beside, corner, PackedVector2Array([stone]))
			assert_false(path.is_empty(), "from %s to %s" % [beside, corner])
			assert_true(_closest(path, stone) > _rules.object_radius - EPS, "round the stone from %s to %s" % [beside, corner])


func test_path_threads_between_two_objects_two_units_apart() -> void:
	var nav := _nav(_grass(9, 5))
	var from := Vector2(4.5, 0.5)
	var to := Vector2(4.5, 4.5)
	var obstacles := PackedVector2Array([Vector2(3.5, 2.5), Vector2(5.5, 2.5)])
	var path := nav.find_path(from, to, obstacles)
	assert_eq(path, PackedVector2Array([from, to]), "the gap is 0.8 wide: a straight line fits")
	for centre in obstacles:
		assert_gt(_closest(path, centre), 0.6 - EPS)


func test_path_to_the_own_point_is_that_point() -> void:
	var nav := _nav(_grass(3, 3))
	assert_eq(nav.find_path(Vector2(1.2, 1.7), Vector2(1.2, 1.7), PackedVector2Array()),
		PackedVector2Array([Vector2(1.2, 1.7)]))


func test_path_leaves_the_forest_for_the_road_and_avoids_an_object() -> void:
	# A forest band in the middle with a road along the bottom row and an object at (5, 1.5).
	var rows: Array[String] = ["gggffffggg", "gggffffggg", "gggffffggg", "rrrrrrrrrr"]
	var nav := _nav(rows)
	var from := Vector2(0.5, 0.5)
	var to := Vector2(9.5, 0.5)
	var path := nav.find_path(from, to, PackedVector2Array([Vector2(5.0, 1.5)]))
	assert_false(path.is_empty())
	# Straight along row 0: 2.5 grass + 4 forest * 2 + 2.5 grass = 13 (it passes 1 from the object, allowed).
	assert_almost_eq(nav.path_cost(PackedVector2Array([from, to])), 13.0, EPS)
	# Straight down to the road edge, along it, straight up: 2.5 + 9 * 0.75 + 2.5 = 11.75. The path does better.
	assert_lt(nav.path_cost(path), 11.75)
	assert_gt(_closest(path, Vector2(5.0, 1.5)), 0.6 - EPS)


# --- Cutting a path at the stamina left ---------------------------------------------------------------------

func test_cut_path_stops_at_the_last_affordable_point_on_grass() -> void:
	var nav := _nav(_grass(12, 3))
	var path := PackedVector2Array([Vector2(0.5, 1.5), Vector2(10.5, 1.5)])
	var cut := nav.cut_path(path, 4.0)
	assert_eq(cut.size(), 2)
	assert_almost_eq(cut[1].x, 4.5, EPS, "4 stamina walks 4 units of grass")
	assert_almost_eq(cut[1].y, 1.5, EPS)
	assert_eq(nav.cut_path(path, 10.0), path, "a budget that pays for it all keeps the whole path")
	assert_eq(nav.cut_path(path, 25.0), path)
	assert_eq(nav.cut_path(path, 0.0), PackedVector2Array([path[0]]), "no stamina: only the start")


func test_cut_path_inside_a_dearer_tile_and_a_later_segment() -> void:
	# "gfg": from (0.5, 0.5) east. 1.5 stamina pays 0.5 of grass (0.5) and then 1.0 / 2 = 0.5 units of forest.
	var nav := _nav(["gfgg"])
	var cut := nav.cut_path(PackedVector2Array([Vector2(0.5, 0.5), Vector2(3.5, 0.5)]), 1.5)
	assert_almost_eq(cut[cut.size() - 1].x, 1.5, EPS)
	assert_almost_eq(nav.path_cost(cut), 1.5, EPS, "spends exactly the budget")
	# Two segments: (0.5, 0.5) -> (0.5, 0.9) costs 0.4; then east, 0.5 more grass and 0.6 / 2 = 0.3 into forest.
	var bent := PackedVector2Array([Vector2(0.5, 0.5), Vector2(0.5, 0.9), Vector2(3.5, 0.9)])
	cut = nav.cut_path(bent, 1.5)
	assert_eq(cut.size(), 3, "keeps the first segment, cuts the second")
	assert_almost_eq(cut[2].x, 1.3, EPS)
	assert_almost_eq(cut[2].y, 0.9, EPS)


func test_a_path_cut_short_through_the_corner_of_a_mountain_can_still_be_walked() -> void:
	# Found by tools/simulate_run.gd (M19-T1): the way to this group touches the mountain corner at (44, 33). Cut at the
	# group's zone it cost -1 after rounding, so the party could not take a step towards it, on any day.
	var world := OverworldState.new()
	assert_true(OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_02")).apply_to(world, _rules))
	assert_true(world.place_party_at(Vector2(40.25, 33.75)))
	world.stamina = 30.0
	var group := Vector2(47.6, 32.4) # stood on the map until the story encounters came (M22-T9)
	assert_ne(world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(47, 32), {"enemies": [&"wolf"], "pos": group}), -1)
	assert_gt(world.preview_path_to(group)["cost"], 0.0)
	assert_true(world.move_party_to(group).ok)
	assert_almost_eq(world.party_pos.distance_to(group), _rules.enemy_zone_radius, 0.001, "walked up to the zone")


# --- Enemy zones --------------------------------------------------------------------------------------------

func test_entering_an_enemy_zone_stops_the_path() -> void:
	var nav := _nav(_grass(12, 5))
	var path := PackedVector2Array([Vector2(0.5, 2.5), Vector2(10.5, 2.5)])
	var stop := nav.stop_at_zone(path, PackedVector2Array([Vector2(7.0, 2.5)]), _rules)
	assert_eq(stop["index"], 0)
	var stopped: PackedVector2Array = stop["path"]
	assert_eq(stopped.size(), 2)
	assert_almost_eq(stopped[1].x, 5.5, EPS, "1.5 before the group's centre")
	assert_almost_eq(stopped[1].y, 2.5, EPS)


func test_zones_off_the_path_or_around_the_start_do_not_stop_it() -> void:
	var nav := _nav(_grass(12, 6))
	var path := PackedVector2Array([Vector2(0.5, 0.5), Vector2(10.5, 0.5)])
	var far := nav.stop_at_zone(path, PackedVector2Array([Vector2(5.0, 4.5)]), _rules)
	assert_eq(far["index"], -1)
	assert_eq(far["path"], path, "the whole path")
	var around_start := nav.stop_at_zone(path, PackedVector2Array([Vector2(1.0, 0.5)]), _rules)
	assert_eq(around_start["index"], -1, "the party may walk out of a zone it is already in")


func test_the_first_zone_along_the_path_wins() -> void:
	var nav := _nav(_grass(12, 6))
	var path := PackedVector2Array([Vector2(0.5, 0.5), Vector2(0.5, 5.5), Vector2(10.5, 5.5)])
	# Zone 0 is on the second segment, zone 1 on the first: zone 1 is entered first.
	var zones := PackedVector2Array([Vector2(5.0, 5.5), Vector2(1.5, 3.0)])
	var stop := nav.stop_at_zone(path, zones, _rules)
	assert_eq(stop["index"], 1)
	var stopped: PackedVector2Array = stop["path"]
	assert_eq(stopped.size(), 2)
	# Entry: x = 0.5 is 1.0 from the centre's x, so dy = sqrt(1.5^2 - 1) = 1.1180 above y = 3.
	assert_almost_eq(stopped[1].y, 3.0 - sqrt(1.25), EPS)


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

func test_party_position_follows_tiles_and_points() -> void:
	var world := _world(_grass(6, 6), Vector2(2.25, 3.75))
	assert_eq(world.party_pos, Vector2(2.25, 3.75))
	assert_eq(world.get_party_tile(), Vector2i(2, 3), "the tile under the point")
	assert_true(world.place_party(Vector2i(4, 1)))
	assert_eq(world.party_pos, Vector2(4.5, 1.5), "a tile puts the party on its centre")
	var walled := _world(["gw"], Vector2(0.5, 0.5))
	assert_false(walled.place_party_at(Vector2(1.5, 0.5)))
	assert_push_error("not on passable terrain")
	assert_eq(walled.party_pos, Vector2(0.5, 0.5), "unchanged")


func test_move_in_a_straight_diagonal_spends_its_length() -> void:
	var world := _world(_grass(10, 10), Vector2(1.5, 1.5), 30.0)
	var target := Vector2(5.5, 4.5) # 4 across, 3 down: 5 units
	var preview := world.preview_path_to(target)
	assert_eq(preview["path"], PackedVector2Array([Vector2(1.5, 1.5), target]))
	assert_almost_eq(preview["cost"], 5.0, EPS)
	assert_eq(world.party_pos, Vector2(1.5, 1.5), "a preview changes nothing")
	var result := world.move_party_to(target)
	assert_true(result.ok)
	assert_eq(world.party_pos, target)
	assert_eq(world.get_party_tile(), Vector2i(5, 4))
	assert_almost_eq(world.stamina, 25.0, EPS)
	var moved := _events_of(result, OverworldState.EVENT_PARTY_MOVED)
	assert_eq(moved.size(), 1)
	assert_eq(moved[0]["from"], Vector2(1.5, 1.5))
	assert_eq(moved[0]["to"], target)
	assert_almost_eq(moved[0]["cost"], 5.0, EPS)
	assert_eq(result.events.size(), 1, "nothing else happened")


func test_stamina_is_a_float_on_the_road() -> void:
	var world := _world(["ggggg", "rrrrr"], Vector2(0.5, 1.5), 10.0)
	assert_true(world.move_party_to(Vector2(3.5, 1.5)).ok)
	assert_almost_eq(world.stamina, 7.75, EPS, "3 units of road cost 2.25")


func test_move_is_cut_at_the_last_affordable_point() -> void:
	var world := _world(["gggggfffff"], Vector2(0.5, 0.5), 6.0)
	var target := Vector2(9.5, 0.5)
	var preview := world.preview_path_to(target)
	assert_almost_eq(preview["cost"], 4.5 + 4.5 * 2.0, EPS, "4.5 grass + 4.5 forest")
	var affordable: PackedVector2Array = preview["affordable"]
	assert_almost_eq(affordable[affordable.size() - 1].x, 5.75, EPS, "4.5 grass, then 1.5 / 2 into the forest")
	var result := world.move_party_to(target)
	assert_true(result.ok)
	assert_almost_eq(world.party_pos.x, 5.75, EPS)
	assert_eq(world.stamina, 0.0)
	var stopped := _events_of(result, OverworldState.EVENT_MOVE_STOPPED)
	assert_eq(stopped.size(), 1)
	assert_eq(stopped[0]["target"], target)
	assert_eq(world.move_party_to(target).error, ActionResult.ERR_NOT_ENOUGH_STAMINA, "nothing left")


func test_entering_an_enemy_zone_stops_the_move_and_names_the_group() -> void:
	var world := _world(_grass(14, 5), Vector2(0.5, 2.5), 30.0)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(8, 2), {"enemies": [&"goblin"]})
	var result := world.move_party_to(Vector2(13.5, 2.5)) # walking past it, straight through its zone
	assert_true(result.ok)
	var zone := _events_of(result, OverworldState.EVENT_ENEMY_ZONE_ENTERED)
	assert_eq(zone.size(), 1)
	assert_eq(zone[0]["object_id"], group)
	assert_lt(world.party_pos.distance_to(Vector2(8.5, 2.5)), 1.5 + EPS, "inside the zone")
	assert_gt(world.party_pos.distance_to(Vector2(8.5, 2.5)), 1.5 - 0.01, "at its edge")
	assert_almost_eq(world.stamina, 30.0 - world.party_pos.distance_to(Vector2(0.5, 2.5)), EPS)


func test_clicking_an_enemy_group_walks_to_its_zone() -> void:
	var world := _world(_grass(12, 5), Vector2(0.5, 2.5), 30.0)
	var group := world.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(8, 2), {"enemies": [&"wolf"],
		"pos": Vector2(8.25, 2.5)})
	var preview := world.preview_path_to(Vector2(8.4, 2.6)) # within 0.6 of the group: the group is the target
	assert_eq(preview["object_id"], group)
	assert_eq(preview["target"], Vector2(8.25, 2.5))
	assert_eq(preview["zone_object_id"], group)
	var path: PackedVector2Array = preview["path"]
	assert_almost_eq(path[path.size() - 1].x, 6.75, EPS, "stops 1.5 before the group")


func test_clicking_an_encounter_walks_around_other_objects_and_onto_it() -> void:
	var world := _world(_grass(12, 5), Vector2(1.0, 2.5), 30.0)
	var rock := world.add_object(Ids.OBJECT_TOWN, Vector2i(5, 2), {"pos": Vector2(5.0, 2.5)})
	var encounter := world.add_object(Ids.OBJECT_ENCOUNTER, Vector2i(9, 2), {"encounter_id": &"goblin_toll",
		"pos": Vector2(9.0, 2.5)})
	var preview := world.preview_path_to(Vector2(9.2, 2.4))
	assert_eq(preview["object_id"], encounter)
	var path: PackedVector2Array = preview["path"]
	assert_gt(_closest(path, world.get_object_pos(rock)), 0.6 - EPS, "goes around the town")
	var result := world.move_party_to(Vector2(9.2, 2.4))
	assert_true(result.ok)
	assert_eq(world.party_pos, Vector2(9.0, 2.5), "on the encounter")
	var reached := _events_of(result, OverworldState.EVENT_OBJECT_REACHED)
	assert_eq(reached.size(), 1)
	assert_eq(reached[0]["object_id"], encounter)
	assert_true(world.objects.has(encounter), "it stays until its fight is won")
	assert_almost_eq(world.stamina, 30.0 - _length(path), EPS, "grass all the way: cost = length")


func test_bad_moves_fail_and_change_nothing() -> void:
	var world := _world(["ggwgg", "ggwgg"], Vector2(0.5, 0.5), 10.0)
	assert_eq(world.move_party_to(Vector2(0.5, 0.5)).error, ActionResult.ERR_INVALID_ACTION, "own point")
	assert_eq(world.move_party_to(Vector2(4.5, 0.5)).error, ActionResult.ERR_TILE_UNREACHABLE, "behind water")
	assert_eq(world.move_party_to(Vector2(2.5, 0.5)).error, ActionResult.ERR_TILE_UNREACHABLE, "in the water")
	world.stamina = 0.0
	assert_eq(world.move_party_to(Vector2(1.5, 0.5)).error, ActionResult.ERR_NOT_ENOUGH_STAMINA)
	assert_eq(world.party_pos, Vector2(0.5, 0.5))
	assert_eq(world.stamina, 0.0)


func test_object_positions_must_lie_inside_their_tile() -> void:
	var world := _world(_grass(4, 4), Vector2(0.5, 0.5))
	var town := world.add_object(Ids.OBJECT_TOWN, Vector2i(2, 2))
	assert_eq(world.get_object_pos(town), Vector2(2.5, 2.5), "the tile centre by default")
	assert_eq(world.add_object(Ids.OBJECT_TOWN, Vector2i(1, 1), {"pos": Vector2(2.2, 1.5)}), -1)
	assert_push_error("'pos' must be a Vector2 inside tile")
	assert_false(world.objects[town].has("pos"), "v1 entries keep their shape; positions are kept apart")


# --- Map format v2 ------------------------------------------------------------------------------------------

func test_real_map_keeps_its_terrain_rows_and_gives_every_object_a_float_position() -> void:
	var map_data := OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_03"))
	assert_true(map_data.is_valid(), "; ".join(map_data.errors))
	assert_eq(map_data.terrain.size(), 168 * 56, "56 rows of 168 letters")
	assert_eq(map_data.party_start, Vector2i(5, 34))
	assert_eq(map_data.party_start_pos, Vector2(5.5, 34.5))
	var roads := 0
	for tile in map_data.terrain:
		if map_data.terrain[tile] == Ids.TERRAIN_ROAD:
			roads += 1
	assert_gt(roads, 10, "the map has a road")
	var off_centre := 0
	for entry in map_data.objects:
		assert_true(entry.has("pos"), "%s at %s has a pos" % [entry["type"], entry["tile"]])
		var pos: Vector2 = entry["pos"]
		assert_eq(OverworldState.tile_of(pos), entry["tile"], "pos inside its tile")
		if pos != OverworldState.tile_centre(entry["tile"]):
			off_centre += 1
	assert_gt(off_centre, 10, "positions are real floats, not just tile centres")
	var world := OverworldState.new()
	assert_true(map_data.apply_to(world, _rules))
	assert_eq(world.party_pos, Vector2(5.5, 34.5))
	var town := world.object_near(Vector2(7.5, 33.4), 0.01)
	assert_eq(world.objects[town]["type"], Ids.OBJECT_TOWN)


func test_v1_objects_without_pos_stand_on_the_tile_centre() -> void:
	var text := '{"id": "t", "width": 3, "height": 1, "legend": {"g": "grass", "r": "road"}, "rows": ["grg"], ' \
		+ '"party_start": [0, 0], "objects": [{"type": "town", "tile": [2, 0]}, ' \
		+ '{"type": "encounter", "tile": [1, 0], "pos": [1.25, 0.75], "encounter_id": "goblin_toll"}]}'
	var map_data := OverworldMapData.parse(text)
	assert_true(map_data.is_valid(), "; ".join(map_data.errors))
	assert_eq(map_data.party_start_pos, Vector2(0.5, 0.5), "no party_start_pos: tile centre")
	var world := OverworldState.new()
	assert_true(map_data.apply_to(world, _rules))
	assert_eq(world.get_object_pos(world.get_object_at(Vector2i(2, 0))), Vector2(2.5, 0.5))
	assert_eq(world.get_object_pos(world.get_object_at(Vector2i(1, 0))), Vector2(1.25, 0.75))
	assert_eq(world.terrain[Vector2i(1, 0)], Ids.TERRAIN_ROAD)


func test_map_refuses_positions_outside_their_tile() -> void:
	var head := '{"id": "t", "width": 3, "height": 1, "legend": {"g": "grass"}, "rows": ["ggg"], "party_start": [0, 0]'
	var bad_start := OverworldMapData.parse(head + ', "party_start_pos": [1.5, 0.5]}')
	assert_false(bad_start.is_valid())
	assert_string_contains("; ".join(bad_start.errors), "party_start_pos must be [x, y] inside the party_start tile")
	var not_a_point := OverworldMapData.parse(head + ', "party_start_pos": "here"}')
	assert_false(not_a_point.is_valid())
	var bad_object := OverworldMapData.parse(head + ', "objects": [{"type": "town", "tile": [2, 0], "pos": [0.5, 0.5]}]}')
	assert_true(bad_object.is_valid(), "the file reads; the state checks the object")
	assert_false(bad_object.apply_to(OverworldState.new(), _rules))
	assert_push_error("'pos' must be a Vector2 inside tile")


# --- Saves keep float positions -----------------------------------------------------------------------------

func _new_game() -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1313)
	assert_not_null(game)
	return game


func test_save_round_trip_keeps_party_point_object_points_and_fractional_stamina() -> void:
	var game := _new_game()
	var world := game.overworld
	assert_true(world.move_party_to(world.party_pos + Vector2(1.3, -0.9)).ok, "a free move")
	world.stamina = 7.25
	var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(loaded.ok, loaded.error)
	var w2 := loaded.state.overworld
	assert_eq(w2.party_pos, world.party_pos, "exact float position")
	assert_eq(w2.get_party_tile(), world.get_party_tile())
	assert_eq(w2.stamina, 7.25)
	assert_eq(w2.object_positions, world.object_positions, "every object's float position")
	var data := SaveSystem.to_dict(game)
	assert_eq(data["overworld"]["party_pos"], [world.party_pos.x, world.party_pos.y])
	world.stamina = 20.0
	assert_eq(typeof(SaveSystem.to_dict(game)["overworld"]["stamina"]), TYPE_INT, "whole stamina stays an int")


func test_save_without_positions_uses_the_map_start_and_tile_centres() -> void:
	var game := _new_game()
	var data := SaveSystem.to_dict(game)
	data["overworld"].erase("party_pos")
	for entry: Dictionary in data["overworld"]["objects"]:
		entry.erase("pos")
	var loaded := SaveSystem.from_json(JSON.stringify(data), _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.overworld.party_pos, _new_game().overworld.party_pos, "the map's party start")
	var town := loaded.state.overworld.get_object_at(Vector2i(7, 33))
	assert_eq(loaded.state.overworld.get_object_pos(town), Vector2(7.5, 33.5), "an object without pos: tile centre")


func test_save_with_bad_positions_is_an_error_not_a_crash() -> void:
	var cases := [
		[["overworld", "party_pos"], [1], "overworld.party_pos must be [x, y]"],
		[["overworld", "party_pos"], [0.5, 0.5], "is not on passable terrain"],
		[["overworld", "stamina"], "lots", "overworld.stamina must be a number"],
		[["overworld", "stamina"], -0.5, "overworld.stamina must be a number of at least 0"],
		[["overworld", "objects", 0, "pos"], [0.5, 0.5], "'pos' must be [x, y] inside tile"],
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
