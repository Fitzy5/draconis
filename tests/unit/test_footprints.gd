extends GutTest
# M10-T1: multi-tile footprints (ROADMAP 4b.2 and 4b.4.1).
#   Units take 1x1, 2x2 or 3x3 tiles (SIZE). A unit's footprint is the SIZE x SIZE square whose top-left tile is
#   its anchor. Battle grids are about 2.5x the old area: 16x13 on the overworld, 10x8 in dungeons (from rules).
#   - 2x2 and 3x3 units path only where the whole footprint fits.
#   - Adjacency and range are measured between footprints (1 = sharing an edge).
#   - Flying units ignore walls and units on the way but must land on free tiles.
#   - Allies can be passed but not ended on, enemies block [PLACEHOLDER, as in v1].
# Map legend in comments and in _map(): . floor, # wall, 2/3 = tile costing 2/3, E enemy tile (impassable),
# A ally tile (occupied). Hand counts are written next to each test.

var _rules: RulesConfig

const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func before_all():
	_rules = Content.load_default().rules


## A hand-drawn map. Returns [grid, impassable, occupied].
func _map(rows: Array[String]) -> Array:
	var grid := Grid.new(rows[0].length(), rows.size())
	var impassable: Dictionary[Vector2i, bool] = {}
	var occupied: Dictionary[Vector2i, bool] = {}
	for y in rows.size():
		for x in rows[y].length():
			var tile := Vector2i(x, y)
			match rows[y][x]:
				"#":
					grid.set_blocked(tile, true)
				"2", "3":
					grid.set_cost(tile, int(rows[y][x]))
				"E":
					impassable[tile] = true
				"A":
					occupied[tile] = true
	return [grid, impassable, occupied]


func _tiles(tiles: Array[Vector2i]) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in tiles:
		result[tile] = true
	return result


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


# --- Independent reference rules (written without Grid footprint methods) ----------------------------------

func _square(anchor: Vector2i, size: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(anchor.y, anchor.y + size):
		for x in range(anchor.x, anchor.x + size):
			result.append(Vector2i(x, y))
	return result


func _on_grid(grid: Grid, anchor: Vector2i, size: int) -> bool:
	for tile: Vector2i in _square(anchor, size):
		if tile.x < 0 or tile.y < 0 or tile.x >= grid.width or tile.y >= grid.height:
			return false
	return true


func _hits(anchor: Vector2i, size: int, tiles: Dictionary[Vector2i, bool], own: Array[Vector2i]) -> bool:
	for tile: Vector2i in _square(anchor, size):
		if tiles.has(tile) and not own.has(tile):
			return true
	return false


func _walls_under(grid: Grid, anchor: Vector2i, size: int) -> bool:
	for tile: Vector2i in _square(anchor, size):
		if grid.is_blocked(tile):
			return true
	return false


## Cost of one anchor step by the rules in the header, or -1 when not allowed.
func _ref_step(grid: Grid, current: Vector2i, next: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool], own: Array[Vector2i]) -> int:
	if not _on_grid(grid, next, size):
		return -1
	if flying:
		return 1
	if _walls_under(grid, next, size) or _hits(next, size, impassable, own):
		return -1
	var old := _square(current, size)
	var cost := 1
	for tile: Vector2i in _square(next, size):
		if not old.has(tile):
			cost = maxi(cost, grid.get_cost(tile))
	return cost


func _ref_can_land(grid: Grid, anchor: Vector2i, size: int, impassable: Dictionary[Vector2i, bool],
		occupied: Dictionary[Vector2i, bool], own: Array[Vector2i]) -> bool:
	return (_on_grid(grid, anchor, size) and not _walls_under(grid, anchor, size)
		and not _hits(anchor, size, impassable, own) and not _hits(anchor, size, occupied, own))


## Cheapest cost to every anchor by repeated relaxation (Bellman-Ford): slow but obviously correct.
func _naive_anchor_costs(grid: Grid, from: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool]) -> Dictionary[Vector2i, int]:
	var own := _square(from, size)
	var cost: Dictionary[Vector2i, int] = {from: 0}
	var changed := true
	while changed:
		changed = false
		for anchor: Vector2i in cost.keys():
			for step: Vector2i in STEPS:
				var next := anchor + step
				var step_cost := _ref_step(grid, anchor, next, size, flying, impassable, own)
				if step_cost < 0:
					continue
				var new_cost: int = cost[anchor] + step_cost
				if not cost.has(next) or new_cost < cost[next]:
					cost[next] = new_cost
					changed = true
	return cost


## Checks an anchor path step by step with the reference rules and returns its cost (-1 if invalid).
func _check_path(grid: Grid, path: Array[Vector2i], from: Vector2i, to: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool], occupied: Dictionary[Vector2i, bool]) -> int:
	if path.is_empty() or path[0] != from or path[path.size() - 1] != to:
		assert_true(false, "path %s should run from %s to %s" % [path, from, to])
		return -1
	var own := _square(from, size)
	var total := 0
	for i in range(1, path.size()):
		var delta := path[i] - path[i - 1]
		if absi(delta.x) + absi(delta.y) != 1:
			assert_true(false, "step %d %s -> %s is not one tile" % [i, path[i - 1], path[i]])
			return -1
		var step_cost := _ref_step(grid, path[i - 1], path[i], size, flying, impassable, own)
		if step_cost < 0:
			assert_true(false, "step %d to %s: footprint size %d cannot pass there" % [i, path[i], size])
			return -1
		total += step_cost
	if from != to:
		assert_true(_ref_can_land(grid, to, size, impassable, occupied, own), "path ends on a free footprint")
	return total


## Random grid 4..16 x 4..13, about 15% walls, costs 1..3, a few enemy and ally tiles.
func _random_map(rng: Rng) -> Array:
	var grid := Grid.new(rng.roll(4, 16), rng.roll(4, 13))
	var impassable: Dictionary[Vector2i, bool] = {}
	var occupied: Dictionary[Vector2i, bool] = {}
	for y in grid.height:
		for x in grid.width:
			var tile := Vector2i(x, y)
			var roll := rng.roll(1, 100)
			if roll <= 15:
				grid.set_blocked(tile, true)
			elif roll <= 20:
				impassable[tile] = true
			elif roll <= 25:
				occupied[tile] = true
			else:
				grid.set_cost(tile, rng.roll(1, 3))
	return [grid, impassable, occupied]


# --- Grid sizes from rules ----------------------------------------------------------------------------------

func test_rules_give_16x13_overworld_and_10x8_dungeon_v2_battle_grids():
	assert_eq(_rules.get_battle_grid_size(Ids.ARENA_OVERWORLD), Vector2i(16, 13), "4b.2: overworld 16x13")
	assert_eq(_rules.get_battle_grid_size(Ids.ARENA_DUNGEON), Vector2i(10, 8), "4b.2: dungeon 10x8")
	# About 2.5x the old area: 208 / 80 = 2.6 and 80 / 30 = 2.67.
	assert_eq(16 * 13, 208)
	assert_eq(10 * 8, 80)


func test_v1_grid_sizes_are_unchanged():
	assert_eq(_rules.get_combat_grid_size(Ids.ARENA_OVERWORLD), Vector2i(10, 8))
	assert_eq(_rules.get_combat_grid_size(Ids.ARENA_DUNGEON), Vector2i(6, 5))


func test_missing_v2_grid_size_fails_validation():
	assert_eq(_rules.validate(), PackedStringArray(), "default rules are valid")
	var rules: RulesConfig = _rules.duplicate()
	rules.battle_grid_dungeon = Vector2i(10, 0)
	var problems := rules.validate()
	assert_eq(problems.size(), 1)
	if problems.size() == 1:
		assert_string_contains(problems[0], "battle_grid_dungeon")


func test_unknown_arena_is_an_error():
	assert_eq(_rules.get_battle_grid_size(&"moon"), Vector2i.ZERO)
	assert_push_error("unknown arena 'moon'")


func test_footprints_fit_the_corners_of_the_16x13_grid():
	var size := _rules.get_battle_grid_size(Ids.ARENA_OVERWORLD)
	var grid := Grid.new(size.x, size.y)
	# Last anchor for size S is (16 - S, 13 - S).
	assert_true(grid.footprint_fits(Vector2i(15, 12), 1))
	assert_true(grid.footprint_fits(Vector2i(14, 11), 2))
	assert_true(grid.footprint_fits(Vector2i(13, 10), 3))
	assert_false(grid.footprint_fits(Vector2i(15, 11), 2), "2x2 at x=15 sticks out to x=16")
	assert_false(grid.footprint_fits(Vector2i(14, 12), 2), "2x2 at y=12 sticks out to y=13")
	assert_false(grid.footprint_fits(Vector2i(14, 10), 3))
	assert_false(grid.footprint_fits(Vector2i(-1, 0), 1))
	# Anchors where a 3x3 fits on an empty 16x13 grid: 14 x 11 = 154.
	var count := 0
	for y in grid.height:
		for x in grid.width:
			if grid.footprint_fits(Vector2i(x, y), 3):
				count += 1
	assert_eq(count, 154)


func test_footprints_on_the_10x8_dungeon_grid():
	var size := _rules.get_battle_grid_size(Ids.ARENA_DUNGEON)
	var grid := Grid.new(size.x, size.y)
	assert_true(grid.footprint_fits(Vector2i(7, 5), 3))
	assert_false(grid.footprint_fits(Vector2i(8, 5), 3))
	assert_false(grid.footprint_fits(Vector2i(7, 6), 3))


# --- Footprint tiles and fit --------------------------------------------------------------------------------

func test_footprint_tiles_row_by_row():
	var grid := Grid.new(16, 13)
	assert_eq(grid.footprint_tiles(Vector2i(4, 5), 1), [Vector2i(4, 5)] as Array[Vector2i])
	assert_eq(grid.footprint_tiles(Vector2i(4, 5), 2),
		[Vector2i(4, 5), Vector2i(5, 5), Vector2i(4, 6), Vector2i(5, 6)] as Array[Vector2i])
	assert_eq(grid.footprint_tiles(Vector2i(0, 0), 3), [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
		Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
		Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)] as Array[Vector2i])


func test_footprint_does_not_fit_over_any_wall():
	var grid := Grid.new(6, 6)
	grid.set_blocked(Vector2i(3, 3), true)
	# Every 2x2 anchor that covers (3, 3): (2,2) (3,2) (2,3) (3,3). Every 3x3: x and y in 1..3.
	for y in 5:
		for x in 5:
			var covers := x >= 2 and x <= 3 and y >= 2 and y <= 3
			assert_eq(grid.footprint_fits(Vector2i(x, y), 2), not covers, "2x2 at %s" % Vector2i(x, y))
	for y in 4:
		for x in 4:
			var covers := x >= 1 and y >= 1
			assert_eq(grid.footprint_fits(Vector2i(x, y), 3), not covers, "3x3 at %s" % Vector2i(x, y))
	assert_true(grid.footprint_in_bounds(Vector2i(2, 2), 2), "in bounds ignores walls")


# --- Distance, adjacency and range between footprints -------------------------------------------------------

func test_footprint_distance_hand_cases():
	var grid := Grid.new(16, 13)
	# 2x2 at (2,2) covers x 2..3, y 2..3.
	assert_eq(grid.footprint_distance(Vector2i(2, 2), 2, Vector2i(4, 2), 1), 1, "right edge touches (4,2)")
	assert_eq(grid.footprint_distance(Vector2i(2, 2), 2, Vector2i(4, 3), 1), 1, "right edge touches (4,3)")
	assert_eq(grid.footprint_distance(Vector2i(2, 2), 2, Vector2i(4, 4), 1), 2, "corner only: 2, like a diagonal")
	assert_eq(grid.footprint_distance(Vector2i(2, 2), 2, Vector2i(1, 1), 1), 2)
	assert_eq(grid.footprint_distance(Vector2i(2, 2), 2, Vector2i(3, 3), 1), 0, "inside: overlap")
	# 3x3 at (5,5) covers 5..7; 2x2 at (8,6) covers x 8..9: adjacent. At (9,6): one tile gap.
	assert_eq(grid.footprint_distance(Vector2i(5, 5), 3, Vector2i(8, 6), 2), 1)
	assert_eq(grid.footprint_distance(Vector2i(5, 5), 3, Vector2i(9, 6), 2), 2)
	# 3x3 at (0,0) and 3x3 at (10,8): gap x = 10 - 2 = 8, gap y = 8 - 2 = 6 -> 14.
	assert_eq(grid.footprint_distance(Vector2i(0, 0), 3, Vector2i(10, 8), 3), 14)
	# Size 1 matches distance().
	assert_eq(grid.footprint_distance(Vector2i(1, 2), 1, Vector2i(5, 7), 1), grid.distance(Vector2i(1, 2), Vector2i(5, 7)))


func test_melee_adjacency_between_a_3x3_and_single_tiles():
	var grid := Grid.new(16, 13)
	# Tiles adjacent (distance 1) to a 3x3 at (5,5): 3 on each side = 12.
	var adjacent := 0
	for y in grid.height:
		for x in grid.width:
			if grid.is_footprint_in_range(Vector2i(5, 5), 3, Vector2i(x, y), 1, 1):
				adjacent += 1
	assert_eq(adjacent, 12)
	assert_false(grid.is_footprint_in_range(Vector2i(5, 5), 3, Vector2i(6, 6), 1, 5), "overlap is never in range")


func test_ranged_range_between_footprints():
	var grid := Grid.new(16, 13)
	# A 1x1 shooter at (0,6), a 3x3 at (6,5): gap x = 6 - 0 = 6, y overlaps -> 6.
	assert_eq(grid.footprint_distance(Vector2i(0, 6), 1, Vector2i(6, 5), 3), 6)
	assert_true(grid.is_footprint_in_range(Vector2i(0, 6), 1, Vector2i(6, 5), 3, 6))
	assert_false(grid.is_footprint_in_range(Vector2i(0, 6), 1, Vector2i(7, 5), 3, 6))
	# The same anchors measured from the Dragon's anchor tile alone would be 6 + 1 = 7: the footprint counts.
	assert_eq(grid.distance(Vector2i(0, 6), Vector2i(6, 5)), 7)


func test_footprint_distance_matches_closest_tile_pair_on_random_footprints():
	var grid := Grid.new(16, 13)
	var rng := _rng(1001)
	for i in 300:
		var size_a := rng.roll(1, 3)
		var size_b := rng.roll(1, 3)
		var a := Vector2i(rng.roll(0, 16 - size_a), rng.roll(0, 13 - size_a))
		var b := Vector2i(rng.roll(0, 16 - size_b), rng.roll(0, 13 - size_b))
		var best := 1 << 30
		for ta: Vector2i in _square(a, size_a):
			for tb: Vector2i in _square(b, size_b):
				best = mini(best, absi(ta.x - tb.x) + absi(ta.y - tb.y))
		assert_eq(grid.footprint_distance(a, size_a, b, size_b), best, "%s s%d vs %s s%d" % [a, size_a, b, size_b])
		assert_eq(grid.footprint_distance(b, size_b, a, size_a), best, "symmetric")


# --- Walking: the whole footprint must fit ------------------------------------------------------------------

func test_a_one_wide_gap_lets_1x1_through_but_not_2x2():
	var m := _map([
		"......",
		"......",
		"###.##",
		"......",
		"......",
	])
	var grid: Grid = m[0]
	var path1 := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 4), 1, false)
	assert_eq(_check_path(grid, path1, Vector2i(0, 0), Vector2i(0, 4), 1, false, {}, {}), 10, "3 right, 4 down through the gap, 3 left")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 3), 2, false), [] as Array[Vector2i],
		"2x2 cannot squeeze through a 1-wide gap")
	assert_true(Pathfinding.reachable_anchors(grid, Vector2i(0, 0), 2, 99, false).keys().all(
		func(a: Vector2i) -> bool: return a.y == 0), "2x2 stays above the wall (anchors only at y=0)")


func test_a_two_wide_gap_lets_2x2_through_but_not_3x3():
	var m := _map([
		"........",
		"........",
		"........",
		"###..###",
		"........",
		"........",
		"........",
	])
	var grid: Grid = m[0]
	# 2x2 from (0,0) to (0,4): anchor x must be 3 to pass rows 3; 3 right, 4 down, 3 left = 10 steps.
	var path2 := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 4), 2, false)
	assert_eq(_check_path(grid, path2, Vector2i(0, 0), Vector2i(0, 4), 2, false, {}, {}), 10)
	assert_true(path2.has(Vector2i(3, 3)), "the anchor passes the gap at (3, 3)")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 4), 3, false), [] as Array[Vector2i])
	assert_false(Pathfinding.reachable_anchors(grid, Vector2i(0, 0), 3, 99, false).keys().any(
		func(a: Vector2i) -> bool: return a.y >= 1), "3x3 never gets past the wall")


func test_2x2_cannot_end_half_over_a_wall_or_off_the_grid():
	var m := _map([
		".....",
		"...#.",
		".....",
	])
	var grid: Grid = m[0]
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(2, 0), 2, false), [] as Array[Vector2i], "covers the wall")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(4, 0), 2, false), [] as Array[Vector2i], "sticks out")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 2), 2, false), [] as Array[Vector2i], "sticks out")
	# Reachable 2x2 anchors on this 5x3 map: x 0..3, y 0..1, minus those covering (3,1): (2,0),(3,0),(2,1),(3,1).
	# Left: (0,0) start, (1,0), (0,1), (1,1).
	var reach := Pathfinding.reachable_anchors(grid, Vector2i(0, 0), 2, 99, false)
	assert_eq(reach, {Vector2i(1, 0): 1, Vector2i(0, 1): 1, Vector2i(1, 1): 2} as Dictionary[Vector2i, int])


func test_a_step_costs_the_dearest_tile_the_footprint_enters():
	var m := _map([
		"..3...",
		"..2...",
	])
	var grid: Grid = m[0]
	# 2x2 from (0,0) to (1,0): enters (2,0)=3 and (2,1)=2 -> 3. Then to (2,0): enters (3,0),(3,1) = 1.
	var path := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(2, 0), 2, false)
	assert_eq(path, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i])
	assert_eq(_check_path(grid, path, Vector2i(0, 0), Vector2i(2, 0), 2, false, {}, {}), 4)
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i(0, 0), 2, 4, false),
		{Vector2i(1, 0): 3, Vector2i(2, 0): 4} as Dictionary[Vector2i, int])


# --- Units: enemies block, allies can be passed but not ended on --------------------------------------------

func test_one_enemy_tile_blocks_the_whole_2x2_footprint():
	var m := _map([
		"......",
		"......",
		"...E..",
		"......",
		"......",
	])
	var grid: Grid = m[0]
	var enemies: Dictionary[Vector2i, bool] = m[1]
	# 3x3 from (0,1) to (3,1): every 3x3 anchor in x 1..3, y 0..2 covers (3,2); the map is 5 tall so y is 0..2:
	# no way round.
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 1), Vector2i(3, 1), 3, false, enemies), [] as Array[Vector2i])
	# 2x2 from (0,2) to (4,2): anchors with x 2..3 and y 1..2 cover the enemy. Cheapest: 1 down to y=3 (rows
	# 3..4), 4 across, 1 up = 6 (over the top would be 2 + 4 + 2 = 8).
	var path := Pathfinding.find_path_sized(grid, Vector2i(0, 2), Vector2i(4, 2), 2, false, enemies)
	assert_eq(_check_path(grid, path, Vector2i(0, 2), Vector2i(4, 2), 2, false, enemies, {}), 6)
	assert_true(path.has(Vector2i(2, 3)) and path.has(Vector2i(3, 3)), "goes under the enemy")


func test_2x2_passes_over_allies_but_does_not_end_on_them():
	var m := _map([
		"......",
		"..A...",
		"......",
	])
	var grid: Grid = m[0]
	var allies: Dictionary[Vector2i, bool] = m[2]
	var path := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(3, 0), 2, false, {}, allies)
	assert_eq(_check_path(grid, path, Vector2i(0, 0), Vector2i(3, 0), 2, false, {}, allies), 3, "straight over the ally")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(2, 0), 2, false, {}, allies), [] as Array[Vector2i],
		"cannot end over the ally")
	var reach := Pathfinding.reachable_anchors(grid, Vector2i(0, 0), 2, 99, false, {}, allies)
	for anchor: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]:
		assert_false(reach.has(anchor), "%s covers the ally" % anchor)
	assert_eq(reach.get(Vector2i(3, 0), -1), 3)


func test_the_movers_own_tiles_never_block_it():
	var grid := Grid.new(6, 4)
	# Caller passes every unit's tiles, the mover's 2x2 at (1,1) included.
	var own := _tiles(grid.footprint_tiles(Vector2i(1, 1), 2))
	var path := Pathfinding.find_path_sized(grid, Vector2i(1, 1), Vector2i(2, 1), 2, false, own, own)
	assert_eq(path, [Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i], "a 2x2 slides one tile into its own old tiles")
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i(1, 1), 2, 1, false, own, own).size(), 4)


# --- Flying -------------------------------------------------------------------------------------------------

func test_flyer_crosses_a_wall_line_that_stops_walkers():
	var m := _map([
		"........",
		"........",
		"########",
		"........",
		"........",
	])
	var grid: Grid = m[0]
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 3), 2, false), [] as Array[Vector2i])
	var path := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(0, 3), 2, true)
	assert_eq(_check_path(grid, path, Vector2i(0, 0), Vector2i(0, 3), 2, true, {}, {}), 3, "straight over the wall")


func test_flyer_ignores_units_and_terrain_cost_on_the_way():
	var m := _map([
		"..E3...",
		"..A3...",
		"..E3...",
	])
	var grid: Grid = m[0]
	var enemies: Dictionary[Vector2i, bool] = m[1]
	var allies: Dictionary[Vector2i, bool] = m[2]
	# Walker 1x1 from (0,1) to (6,1): the column x=2 is all units, x=2 has an ally in the middle it can pass
	# over, then x=3 costs 3: 1 + 1 + 3 + 1 + 1 + 1 = 8.
	var walk := Pathfinding.find_path_sized(grid, Vector2i(0, 1), Vector2i(6, 1), 1, false, enemies, allies)
	assert_eq(_check_path(grid, walk, Vector2i(0, 1), Vector2i(6, 1), 1, false, enemies, allies), 8)
	# 2x2 walker: every column-2 anchor touches an enemy -> no path. Flyer: 5 steps at 1 each.
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(5, 0), 2, false, enemies, allies), [] as Array[Vector2i])
	var fly := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(5, 0), 2, true, enemies, allies)
	assert_eq(_check_path(grid, fly, Vector2i(0, 0), Vector2i(5, 0), 2, true, enemies, allies), 5)


func test_flyer_must_land_on_free_tiles():
	var m := _map([
		"......",
		"..#...",
		"....E.",
		"A.....",
	])
	var grid: Grid = m[0]
	var enemies: Dictionary[Vector2i, bool] = m[1]
	var allies: Dictionary[Vector2i, bool] = m[2]
	for target: Vector2i in [Vector2i(2, 1), Vector2i(1, 0), Vector2i(4, 2), Vector2i(3, 1), Vector2i(0, 2), Vector2i(5, 0)]:
		assert_eq(Pathfinding.find_path_sized(grid, Vector2i(4, 0), target, 2, true, enemies, allies), [] as Array[Vector2i],
			"2x2 flyer cannot land at %s (wall, enemy, ally or off the grid)" % target)
	var reach := Pathfinding.reachable_anchors(grid, Vector2i(4, 0), 2, 99, true, enemies, allies)
	# Free 2x2 anchors (x 0..4, y 0..2), start (4,0) left out: (0,0), (3,0), (0,1), (1,2), (2,2). The rest
	# cover the wall (2,1), the enemy (4,2) or the ally (0,3).
	assert_eq(reach.keys().size(), 5)
	for anchor: Vector2i in [Vector2i(0, 0), Vector2i(3, 0), Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 2)]:
		assert_true(reach.has(anchor), "can land at %s" % anchor)
		assert_eq(reach.get(anchor, -1), grid.distance(Vector2i(4, 0), anchor), "flight cost is straight distance")


# --- Size 1 keeps the v1 rules ------------------------------------------------------------------------------

func test_size_1_walking_matches_v1_pathfinding_on_random_maps():
	var rng := _rng(4242)
	for i in 60:
		var m := _random_map(rng)
		var grid: Grid = m[0]
		var enemies: Dictionary[Vector2i, bool] = m[1]
		var allies: Dictionary[Vector2i, bool] = m[2]
		var from := Vector2i(rng.roll(0, grid.width - 1), rng.roll(0, grid.height - 1))
		var to := Vector2i(rng.roll(0, grid.width - 1), rng.roll(0, grid.height - 1))
		var budget := rng.roll(0, 12)
		assert_eq(Pathfinding.reachable_anchors(grid, from, 1, budget, false, enemies, allies),
			Pathfinding.reachable_tiles(grid, from, budget, enemies, allies), "map %d reachable" % i)
		var v1 := Pathfinding.find_path(grid, from, to, enemies, allies)
		var v2 := Pathfinding.find_path_sized(grid, from, to, 1, false, enemies, allies)
		if grid.is_blocked(from) or enemies.has(from) or allies.has(from):
			continue # v1 lets the start be anything; the mover's own tile is free in v2.
		assert_eq(Pathfinding.path_cost(grid, v2), Pathfinding.path_cost(grid, v1), "map %d same cost" % i)
		assert_eq(v2.is_empty(), v1.is_empty(), "map %d same existence" % i)


# --- Cheapest paths for every size, walking and flying, against a slow reference ----------------------------

func test_sized_search_matches_slow_reference_on_random_maps():
	var rng := _rng(77)
	var checked_paths := 0
	for i in 45:
		var m := _random_map(rng)
		var grid: Grid = m[0]
		var enemies: Dictionary[Vector2i, bool] = m[1]
		var allies: Dictionary[Vector2i, bool] = m[2]
		var size := 1 + i % 3
		var flying := (i / 3) % 2 == 1
		if size > grid.width or size > grid.height:
			continue
		var from := Vector2i(rng.roll(0, grid.width - size), rng.roll(0, grid.height - size))
		var own := _square(from, size)
		var naive := _naive_anchor_costs(grid, from, size, flying, enemies)
		var budget := rng.roll(0, 15)
		var expected: Dictionary[Vector2i, int] = {}
		for anchor: Vector2i in naive:
			if anchor != from and naive[anchor] <= budget and _ref_can_land(grid, anchor, size, enemies, allies, own):
				expected[anchor] = naive[anchor]
		assert_eq(Pathfinding.reachable_anchors(grid, from, size, budget, flying, enemies, allies), expected,
			"map %d size %d flying %s budget %d" % [i, size, flying, budget])
		# Paths to every anchor of the grid: exist exactly when landable and reachable, at the cheapest cost.
		for y in range(0, grid.height - size + 1):
			for x in range(0, grid.width - size + 1):
				var to := Vector2i(x, y)
				if to == from:
					continue
				var path := Pathfinding.find_path_sized(grid, from, to, size, flying, enemies, allies)
				var should := naive.has(to) and _ref_can_land(grid, to, size, enemies, allies, own)
				assert_eq(not path.is_empty(), should, "map %d path to %s exists" % [i, to])
				if should and not path.is_empty():
					assert_eq(_check_path(grid, path, from, to, size, flying, enemies, allies), naive[to],
						"map %d path to %s is cheapest" % [i, to])
					checked_paths += 1
	assert_gt(checked_paths, 500, "the random maps really exercised paths (%d)" % checked_paths)


func test_paths_are_reproducible():
	var grid := Grid.new(16, 13)
	var first := Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(13, 10), 3, false)
	for i in 5:
		assert_eq(Pathfinding.find_path_sized(grid, Vector2i(0, 0), Vector2i(13, 10), 3, false), first)
	assert_eq(first.size(), 24, "13 + 10 steps + start")


# --- Bad input ----------------------------------------------------------------------------------------------

func test_size_below_1_is_an_error():
	var grid := Grid.new(6, 5)
	assert_eq(grid.footprint_tiles(Vector2i.ZERO, 0), [] as Array[Vector2i])
	assert_push_error("Grid.footprint_tiles: size must be at least 1")
	assert_false(grid.footprint_fits(Vector2i.ZERO, 0))
	assert_push_error("Grid.footprint_fits: size must be at least 1")
	assert_eq(grid.footprint_distance(Vector2i.ZERO, 0, Vector2i.ONE, 1), -1)
	assert_push_error("sizes must be at least 1")
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i.ZERO, Vector2i.ONE, 0, false), [] as Array[Vector2i])
	assert_push_error("find_path_sized: size must be at least 1")
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i.ZERO, -1, 3, false), {} as Dictionary[Vector2i, int])
	assert_push_error("reachable_anchors: size must be at least 1")


func test_start_footprint_off_the_grid_is_an_error():
	var grid := Grid.new(6, 5)
	assert_eq(Pathfinding.find_path_sized(grid, Vector2i(5, 0), Vector2i(0, 0), 2, false), [] as Array[Vector2i])
	assert_push_error("find_path_sized: start footprint (5, 0) (size 2) is not inside the 6 x 5 grid")
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i(0, 4), 2, 3, true), {} as Dictionary[Vector2i, int])
	assert_push_error("reachable_anchors: start footprint (0, 4) (size 2) is not inside")


func test_negative_budget_is_an_error():
	var grid := Grid.new(6, 5)
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i.ZERO, 2, -1, false), {} as Dictionary[Vector2i, int])
	assert_push_error("max_cost must not be negative")


func test_zero_budget_reaches_nothing():
	var grid := Grid.new(6, 5)
	assert_eq(Pathfinding.reachable_anchors(grid, Vector2i(1, 1), 2, 0, false), {} as Dictionary[Vector2i, int])


# --- costs_to_goals (M10-T6: the AI walking toward a far target) ----------------------------

func test_costs_to_goals_match_a_forward_search_on_random_maps():
	# From every place the unit can stand, the cheapest forward search to any goal must cost the same.
	var rng := _rng(61)
	var compared := 0
	for i in 60:
		var map := _random_map(rng)
		var grid: Grid = map[0]
		var impassable: Dictionary[Vector2i, bool] = map[1]
		var occupied: Dictionary[Vector2i, bool] = map[2]
		var size := rng.roll(1, 3)
		var flying := rng.chance(0.3)
		var from := Vector2i(rng.roll(0, grid.width - size), rng.roll(0, grid.height - size))
		var goals: Array[Vector2i] = []
		for g in 3:
			goals.append(Vector2i(rng.roll(0, grid.width - 1), rng.roll(0, grid.height - 1)))
		var costs := Pathfinding.costs_to_goals(grid, goals, from, size, flying, impassable, occupied)
		var best := -1
		if _ref_can_stand(grid, from, size):
			var forward := Pathfinding.reachable_anchors(grid, from, size, 10000, flying, impassable, occupied)
			if _ref_can_land(grid, from, size, impassable, occupied, _square(from, size)):
				forward[from] = 0
			for goal: Vector2i in goals:
				if forward.has(goal) and (best == -1 or forward[goal] < best):
					best = forward[goal]
			assert_eq(costs.get(from, -1), best, "map %d, size %d, flying %s, %s to %s" % [i, size, flying, from, goals])
			compared += int(best > 0)
	assert_gt(compared, 15, "enough maps with a way to a goal")


func _ref_can_stand(grid: Grid, anchor: Vector2i, size: int) -> bool:
	return _on_grid(grid, anchor, size) and not _walls_under(grid, anchor, size)


func test_costs_to_goals_by_hand():
	# The 2x2 unit at (0, 0) needs a gap of two rows: only the bottom one is wide enough.
	var map := _map([
		"...#..",
		"......",
		"...#..",
		"......",
		"......"])
	var costs := Pathfinding.costs_to_goals(map[0], [Vector2i(4, 0)] as Array[Vector2i], Vector2i.ZERO, 2, false)
	assert_eq(costs[Vector2i(4, 0)], 0)
	assert_eq(costs[Vector2i(4, 3)], 3)
	assert_eq(costs[Vector2i(0, 0)], 10, "3 down, 4 right, 3 up")
	assert_false(costs.has(Vector2i(2, 0)), "the wall is under this footprint")
	assert_eq(Pathfinding.costs_to_goals(map[0], [Vector2i(4, 0)] as Array[Vector2i], Vector2i.ZERO, 2, true)[Vector2i.ZERO],
		4, "flying goes straight")
	assert_eq(Pathfinding.costs_to_goals(map[0], [Vector2i(3, 0), Vector2i(5, 0)] as Array[Vector2i], Vector2i.ZERO, 2,
		false).size(), 0, "no goal it could stand on")
	assert_eq(Pathfinding.costs_to_goals(map[0], [Vector2i(4, 0)] as Array[Vector2i], Vector2i.ZERO, 2, false, {},
		_tiles([Vector2i(5, 1)])).size(), 0, "an ally stands on the goal")
