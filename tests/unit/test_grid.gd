extends GutTest
# M2-T1: combat grid and pathfinding (ROADMAP section 1 and 2).
#   Combat is turn-based on a square grid [PLACEHOLDER for hex], the same system everywhere:
#   overworld battles use a 10x8 grid, dungeon battles a smaller 6x5 grid (sizes from data/rules).
#   A unit moves up to MOV tiles. Allies can be passed through but not ended on; enemies block
#   [PLACEHOLDER]. Attack range RNG counts steps ignoring obstacles (1 = melee, adjacent only).
# Tiles are Vector2i(x, y). Hand counts and hand-drawn maps are written next to each test.
# Map legend in comments: S start, G goal, # wall, A ally (no_stop), E enemy (impassable), 3 = cost-3 tile.

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _overworld_grid() -> Grid:
	var size := _rules.get_combat_grid_size(Ids.ARENA_OVERWORLD)
	return Grid.new(size.x, size.y)


func _dungeon_grid() -> Grid:
	var size := _rules.get_combat_grid_size(Ids.ARENA_DUNGEON)
	return Grid.new(size.x, size.y)


func _hero(unit_id: int, id: StringName) -> UnitState:
	return UnitState.from_data(unit_id, _content.heroes.get_by_id(id), Ids.SIDE_HERO)


func _tiles(tiles: Array[Vector2i]) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in tiles:
		result[tile] = true
	return result


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## Checks a path is walkable: right ends, every step one tile in a straight line, never into a wall
## or an impassable tile. Written without Grid.neighbors so it checks Pathfinding independently.
func _assert_valid_path(grid: Grid, path: Array[Vector2i], from: Vector2i, to: Vector2i,
		impassable: Dictionary[Vector2i, bool] = {}) -> void:
	assert_false(path.is_empty(), "path from %s to %s should exist" % [from, to])
	if path.is_empty():
		return
	assert_eq(path[0], from, "path starts at the unit")
	assert_eq(path[path.size() - 1], to, "path ends at the goal")
	for i in range(1, path.size()):
		var step := path[i] - path[i - 1]
		assert_eq(absi(step.x) + absi(step.y), 1, "step %d %s -> %s is one tile" % [i, path[i - 1], path[i]])
		assert_true(grid.in_bounds(path[i]), "step %d stays on the grid" % i)
		assert_false(grid.is_blocked(path[i]), "step %d does not enter a wall" % i)
		assert_false(impassable.has(path[i]), "step %d does not enter an enemy tile" % i)


## Cheapest cost from `from` to every tile, by repeated relaxation (Bellman-Ford). Slow but obviously
## correct; used to check that A* and reachable_tiles find the cheapest costs on random maps.
func _naive_costs(grid: Grid, from: Vector2i, impassable: Dictionary[Vector2i, bool]) -> Dictionary[Vector2i, int]:
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var cost: Dictionary[Vector2i, int] = {from: 0}
	var changed := true
	while changed:
		changed = false
		for tile: Vector2i in cost.keys():
			for step: Vector2i in steps:
				var next := tile + step
				if not grid.in_bounds(next) or grid.is_blocked(next) or impassable.has(next):
					continue
				var new_cost: int = cost[tile] + grid.get_cost(next)
				if not cost.has(next) or new_cost < cost[next]:
					cost[next] = new_cost
					changed = true
	return cost


## Random grid: 3..12 x 3..12, about 20% walls, costs 1..3.
func _random_grid(rng: Rng) -> Grid:
	var grid := Grid.new(rng.roll(3, 12), rng.roll(3, 12))
	for y in grid.height:
		for x in grid.width:
			var tile := Vector2i(x, y)
			if rng.chance(0.2):
				grid.set_blocked(tile, true)
			else:
				grid.set_cost(tile, rng.roll(1, 3))
	return grid


func _random_tile(rng: Rng, grid: Grid) -> Vector2i:
	return Vector2i(rng.roll(0, grid.width - 1), rng.roll(0, grid.height - 1))


# --- Grid size (one system, two arenas) ---------------------------------------------------------------------

func test_rules_data_gives_10x8_overworld_and_6x5_dungeon_battle_grids():
	assert_eq(_rules.get_combat_grid_size(Ids.ARENA_OVERWORLD), Vector2i(10, 8))
	assert_eq(_rules.get_combat_grid_size(Ids.ARENA_DUNGEON), Vector2i(6, 5))


func test_overworld_battle_grid_bounds():
	var grid := _overworld_grid()
	assert_eq(grid.width, 10)
	assert_eq(grid.height, 8)
	for tile: Vector2i in [Vector2i(0, 0), Vector2i(9, 0), Vector2i(0, 7), Vector2i(9, 7), Vector2i(4, 3)]:
		assert_true(grid.in_bounds(tile), "%s is on the 10x8 grid" % tile)
	for tile: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(10, 0), Vector2i(0, 8), Vector2i(10, 8)]:
		assert_false(grid.in_bounds(tile), "%s is off the 10x8 grid" % tile)


func test_dungeon_battle_grid_bounds():
	var grid := _dungeon_grid()
	assert_eq(grid.width, 6)
	assert_eq(grid.height, 5)
	for tile: Vector2i in [Vector2i(0, 0), Vector2i(5, 0), Vector2i(0, 4), Vector2i(5, 4)]:
		assert_true(grid.in_bounds(tile), "%s is on the 6x5 grid" % tile)
	for tile: Vector2i in [Vector2i(6, 0), Vector2i(0, 5), Vector2i(6, 4), Vector2i(9, 7)]:
		assert_false(grid.in_bounds(tile), "%s is off the 6x5 grid (but would be on 10x8)" % tile)


func test_any_size_grid_works_including_one_tile_and_empty():
	var big := Grid.new(40, 40)
	assert_true(big.in_bounds(Vector2i(39, 39)))
	assert_false(big.in_bounds(Vector2i(40, 39)))
	var single := Grid.new(1, 1)
	assert_true(single.in_bounds(Vector2i.ZERO))
	assert_eq(single.neighbors(Vector2i.ZERO), [] as Array[Vector2i])
	var empty := Grid.new()
	assert_false(empty.in_bounds(Vector2i.ZERO))
	assert_true(empty.is_blocked(Vector2i.ZERO), "every tile of an empty grid is outside it")


# --- Blocked tiles and costs -------------------------------------------------------------------------------

func test_blocked_tiles_can_be_set_and_cleared():
	var grid := _dungeon_grid()
	assert_false(grid.is_blocked(Vector2i(2, 2)), "tiles start clear")
	grid.set_blocked(Vector2i(2, 2), true)
	assert_true(grid.is_blocked(Vector2i(2, 2)))
	assert_false(grid.is_blocked(Vector2i(2, 1)), "only that tile is blocked")
	grid.set_blocked(Vector2i(2, 2), false)
	assert_false(grid.is_blocked(Vector2i(2, 2)))


func test_tiles_outside_the_grid_count_as_blocked():
	var grid := _dungeon_grid()
	assert_true(grid.is_blocked(Vector2i(-1, 0)))
	assert_true(grid.is_blocked(Vector2i(6, 0)))
	assert_true(grid.is_blocked(Vector2i(0, 5)))


func test_tile_cost_defaults_to_1_and_can_be_changed():
	var grid := _overworld_grid()
	assert_eq(grid.get_cost(Vector2i(3, 3)), 1)
	grid.set_cost(Vector2i(3, 3), 3)
	assert_eq(grid.get_cost(Vector2i(3, 3)), 3)
	assert_eq(grid.get_cost(Vector2i(3, 4)), 1, "only that tile changed")
	grid.set_cost(Vector2i(3, 3), 1)
	assert_eq(grid.get_cost(Vector2i(3, 3)), 1)


# --- Neighbours, distance and range ------------------------------------------------------------------------

func test_neighbors_are_the_four_sides_inside_the_grid():
	var grid := _dungeon_grid()
	assert_eq(grid.neighbors(Vector2i(2, 2)),
		[Vector2i(3, 2), Vector2i(2, 3), Vector2i(1, 2), Vector2i(2, 1)] as Array[Vector2i], "middle: 4, no diagonals")
	assert_eq(grid.neighbors(Vector2i(0, 0)), [Vector2i(1, 0), Vector2i(0, 1)] as Array[Vector2i], "corner: 2")
	assert_eq(grid.neighbors(Vector2i(5, 2)),
		[Vector2i(5, 3), Vector2i(4, 2), Vector2i(5, 1)] as Array[Vector2i], "right edge: 3")


func test_neighbors_include_blocked_tiles():
	var grid := _dungeon_grid()
	grid.set_blocked(Vector2i(3, 2), true)
	assert_has(grid.neighbors(Vector2i(2, 2)), Vector2i(3, 2), "callers decide what blocked means")


func test_distance_counts_steps_without_diagonals():
	var grid := _overworld_grid()
	assert_eq(grid.distance(Vector2i(2, 2), Vector2i(2, 2)), 0)
	assert_eq(grid.distance(Vector2i(2, 2), Vector2i(3, 2)), 1)
	assert_eq(grid.distance(Vector2i(2, 2), Vector2i(3, 3)), 2, "diagonal = 2 steps")
	assert_eq(grid.distance(Vector2i(0, 0), Vector2i(9, 7)), 16)
	assert_eq(grid.distance(Vector2i(9, 7), Vector2i(0, 0)), 16, "same both ways")


func test_distance_ignores_walls():
	var grid := _overworld_grid()
	for y in range(0, 7):
		grid.set_blocked(Vector2i(4, y), true)
	assert_eq(grid.distance(Vector2i(3, 0), Vector2i(5, 0)), 2)


func test_range_1_melee_hits_only_the_four_sides():
	# Knight RNG 1 at (4,3):    . X .
	#                           X K X
	#                           . X .
	var grid := _overworld_grid()
	var knight := _hero(1, &"knight")
	var reach := knight.get_stat(Ids.STAT_ATTACK_RANGE)
	assert_eq(reach, 1)
	var at := Vector2i(4, 3)
	for target: Vector2i in [Vector2i(5, 3), Vector2i(3, 3), Vector2i(4, 4), Vector2i(4, 2)]:
		assert_true(grid.is_in_range(at, target, reach), "%s is adjacent" % target)
	for target: Vector2i in [Vector2i(5, 4), Vector2i(3, 2), Vector2i(6, 3), Vector2i(4, 1)]:
		assert_false(grid.is_in_range(at, target, reach), "%s is 2 steps away" % target)
	assert_false(grid.is_in_range(at, at, reach), "a unit is never in range of its own tile")
	assert_eq(grid.tiles_in_range(at, reach),
		[Vector2i(4, 2), Vector2i(3, 3), Vector2i(5, 3), Vector2i(4, 4)] as Array[Vector2i])


func test_range_4_ranged_reaches_exactly_four_steps():
	var grid := _overworld_grid()
	var archer := _hero(2, &"archer")
	var reach := archer.get_stat(Ids.STAT_ATTACK_RANGE)
	assert_eq(reach, 4)
	var at := Vector2i(1, 1)
	assert_true(grid.is_in_range(at, Vector2i(5, 1), reach), "4 steps right")
	assert_true(grid.is_in_range(at, Vector2i(3, 3), reach), "2 right + 2 down = 4")
	assert_true(grid.is_in_range(at, Vector2i(2, 1), reach), "adjacent is in range too")
	assert_false(grid.is_in_range(at, Vector2i(6, 1), reach), "5 steps right")
	assert_false(grid.is_in_range(at, Vector2i(4, 3), reach), "3 right + 2 down = 5")


func test_range_4_shoots_over_walls():
	var grid := _overworld_grid()
	grid.set_blocked(Vector2i(3, 1), true)
	assert_true(grid.is_in_range(Vector2i(1, 1), Vector2i(5, 1), 4), "range ignores obstacles")


func test_tiles_in_range_4_counts():
	var grid := _overworld_grid()
	# A full diamond of radius 4 has 2*4*5 = 40 tiles around its centre. From (4,3) on 10x8 only (4,-1)
	# falls off the top (x stays in 0..8), so 39.
	var tiles := grid.tiles_in_range(Vector2i(4, 3), 4)
	assert_eq(tiles.size(), 39)
	assert_does_not_have(tiles, Vector2i(4, 3), "centre excluded")
	for tile: Vector2i in tiles:
		assert_true(grid.in_bounds(tile))
		assert_between(grid.distance(Vector2i(4, 3), tile), 1, 4)
	# From the corner (0,0) of the 6x5 dungeon grid: x+y = 1, 2, 3, 4 gives 2 + 3 + 4 + 5 = 14 tiles.
	assert_eq(_dungeon_grid().tiles_in_range(Vector2i(0, 0), 4).size(), 14)


func test_tiles_in_range_zero_or_negative_is_empty():
	var grid := _dungeon_grid()
	assert_eq(grid.tiles_in_range(Vector2i(2, 2), 0).size(), 0)
	assert_eq(grid.tiles_in_range(Vector2i(2, 2), -1).size(), 0)


# --- A* path ---------------------------------------------------------------------------------------------

func test_straight_path_on_an_open_grid():
	var grid := _overworld_grid()
	var path := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(5, 0))
	assert_eq(path, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)] as Array[Vector2i])
	assert_eq(Pathfinding.path_cost(grid, path), 5)


func test_path_to_own_tile_is_just_that_tile():
	var grid := _dungeon_grid()
	assert_eq(Pathfinding.find_path(grid, Vector2i(2, 2), Vector2i(2, 2)), [Vector2i(2, 2)] as Array[Vector2i])
	assert_eq(Pathfinding.path_cost(grid, [Vector2i(2, 2)] as Array[Vector2i]), 0)


func test_path_goes_around_a_wall_by_the_shortest_way():
	# 10x8, wall down column 4 from y=0 to y=6, gap at (4,7):
	#   S . . . # . . . . G      y=0
	#   . . . . # . . . . .      ...
	#   . . . . . . . . . .      y=7 (gap)
	# Shortest: 7 down, 9 across, 7 up = 23 steps, 24 tiles, through the gap.
	var grid := _overworld_grid()
	for y in range(0, 7):
		grid.set_blocked(Vector2i(4, y), true)
	var path := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(9, 0))
	_assert_valid_path(grid, path, Vector2i(0, 0), Vector2i(9, 0))
	assert_eq(path.size(), 24)
	assert_eq(Pathfinding.path_cost(grid, path), 23)
	assert_has(path, Vector2i(4, 7), "goes through the gap")


func test_path_picks_the_cheaper_detour_over_expensive_tiles():
	# 5x2. Row 0 has three cost-3 tiles (like swamp); row 1 is cost 1.
	#   S 3 3 3 G        straight: 3 + 3 + 3 + 1 = 10
	#   . . . . .        detour:   1 (down) + 4 (across) + 1 (up) = 6
	var grid := Grid.new(5, 2)
	for x in range(1, 4):
		grid.set_cost(Vector2i(x, 0), 3)
	var path := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(4, 0))
	assert_eq(path, [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1),
		Vector2i(4, 1), Vector2i(4, 0)] as Array[Vector2i])
	assert_eq(Pathfinding.path_cost(grid, path), 6)


func test_path_takes_expensive_tiles_when_that_is_cheapest():
	# Same map but the detour row costs 3 too: straight is 10, the detour 3 + 12 + 1 = 16.
	var grid := Grid.new(5, 2)
	for x in range(1, 4):
		grid.set_cost(Vector2i(x, 0), 3)
	for x in range(0, 5):
		grid.set_cost(Vector2i(x, 1), 3)
	var path := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(4, 0))
	assert_eq(path, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)] as Array[Vector2i])
	assert_eq(Pathfinding.path_cost(grid, path), 10)


func test_no_path_when_the_goal_is_walled_in():
	# 6x5, goal (4,2) boxed in by walls on its four sides.
	var grid := _dungeon_grid()
	for wall: Vector2i in [Vector2i(5, 2), Vector2i(3, 2), Vector2i(4, 1), Vector2i(4, 3)]:
		grid.set_blocked(wall, true)
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(4, 2)).size(), 0)


func test_no_path_to_a_wall_or_off_the_grid():
	var grid := _dungeon_grid()
	grid.set_blocked(Vector2i(3, 3), true)
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(3, 3)).size(), 0, "goal is a wall")
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(6, 0)).size(), 0, "goal off the grid")


func test_path_goes_around_an_enemy():
	# 6x5 dungeon grid, enemy at (2,2) between S (0,2) and G (4,2): 4 steps straight, 6 around.
	var grid := _dungeon_grid()
	var enemies := _tiles([Vector2i(2, 2)])
	var path := Pathfinding.find_path(grid, Vector2i(0, 2), Vector2i(4, 2), enemies)
	_assert_valid_path(grid, path, Vector2i(0, 2), Vector2i(4, 2), enemies)
	assert_eq(Pathfinding.path_cost(grid, path), 6)


func test_enemies_can_close_a_corridor():
	# 5x1 corridor: S . E . G
	var grid := Grid.new(5, 1)
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(4, 0), _tiles([Vector2i(2, 0)])).size(), 0)


func test_allies_can_be_walked_through():
	# 5x1 corridor: S . A . G -> the ally does not block.
	var grid := Grid.new(5, 1)
	var allies := _tiles([Vector2i(2, 0)])
	var path := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(4, 0), {}, allies)
	assert_eq(path, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)] as Array[Vector2i])


func test_no_path_that_ends_on_an_occupied_tile():
	var grid := _overworld_grid()
	var enemy := Vector2i(5, 3)
	var ally := Vector2i(2, 3)
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 3), enemy, _tiles([enemy]), _tiles([ally])).size(), 0, "enemy tile")
	assert_eq(Pathfinding.find_path(grid, Vector2i(0, 3), ally, _tiles([enemy]), _tiles([ally])).size(), 0, "ally tile")


func test_the_same_search_gives_the_same_path_every_time():
	var grid := _overworld_grid()
	grid.set_blocked(Vector2i(3, 3), true)
	var first := Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(7, 6))
	for i in 5:
		assert_eq(Pathfinding.find_path(grid, Vector2i(0, 0), Vector2i(7, 6)), first)


func test_a_star_finds_the_cheapest_path_on_200_seeded_random_maps():
	# 40 random maps (walls, costs 1..3, a few enemies), 5 start/goal pairs each. A* must agree with
	# the slow relaxation search above on whether a path exists and on its cost.
	var rng := _rng(2101)
	var checked_paths := 0
	var checked_missing := 0
	for map_index in 40:
		var grid := _random_grid(rng)
		var enemies: Dictionary[Vector2i, bool] = {}
		for i in rng.roll(0, 3):
			enemies[_random_tile(rng, grid)] = true
		for pair in 5:
			var from := _random_tile(rng, grid)
			var to := _random_tile(rng, grid)
			grid.set_blocked(from, false)
			enemies.erase(from)
			var naive := _naive_costs(grid, from, enemies)
			var path := Pathfinding.find_path(grid, from, to, enemies)
			if naive.has(to):
				_assert_valid_path(grid, path, from, to, enemies)
				assert_eq(Pathfinding.path_cost(grid, path), naive[to],
					"map %d: cheapest %s -> %s" % [map_index, from, to])
				checked_paths += 1
			else:
				assert_eq(path.size(), 0, "map %d: %s -> %s has no path" % [map_index, from, to])
				checked_missing += 1
	assert_eq(checked_paths + checked_missing, 200)
	assert_gt(checked_paths, 100, "most pairs should be connected")
	assert_gt(checked_missing, 0, "some pairs should be cut off, so that case is checked too")


# --- path_cost -------------------------------------------------------------------------------------------

func test_path_cost_of_an_empty_path_is_0():
	assert_eq(Pathfinding.path_cost(_dungeon_grid(), [] as Array[Vector2i]), 0)


func test_path_cost_rejects_a_jump():
	var path: Array[Vector2i] = [Vector2i(0, 0), Vector2i(2, 0)]
	assert_eq(Pathfinding.path_cost(_dungeon_grid(), path), -1)
	assert_push_error("are not neighbours")


func test_path_cost_rejects_a_step_into_a_wall():
	var grid := _dungeon_grid()
	grid.set_blocked(Vector2i(1, 0), true)
	var path: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	assert_eq(Pathfinding.path_cost(grid, path), -1)
	assert_push_error("enters blocked tile")


# --- Reachable tiles (MOV) --------------------------------------------------------------------------------

func test_reachable_tiles_on_an_open_grid_with_mov_3():
	# Knight MOV 3 at (4,3) on 10x8: a diamond of radius 3 = 2*3*4 = 24 tiles, all on the grid.
	var grid := _overworld_grid()
	var knight := _hero(1, &"knight")
	var mov := knight.get_stat(Ids.STAT_MOV)
	assert_eq(mov, 3)
	var reach := Pathfinding.reachable_tiles(grid, Vector2i(4, 3), mov)
	assert_eq(reach.size(), 24)
	assert_false(reach.has(Vector2i(4, 3)), "own tile excluded")
	for tile: Vector2i in reach:
		assert_eq(reach[tile], grid.distance(Vector2i(4, 3), tile), "%s costs its distance" % tile)
	assert_false(reach.has(Vector2i(4, 7)), "4 steps is beyond MOV 3")


func test_same_unit_reaches_less_on_the_smaller_dungeon_grid():
	# Rogue MOV 5 from the corner (0,0): tiles with x+y = 1..5.
	#   10x8: 2 + 3 + 4 + 5 + 6 = 20.   6x5: same but (0,5) is off the grid = 19.
	# Knight MOV 3 on 6x5: 2 + 3 + 4 = 9.
	var rogue := _hero(5, &"rogue")
	var knight := _hero(1, &"knight")
	assert_eq(rogue.get_stat(Ids.STAT_MOV), 5)
	assert_eq(Pathfinding.reachable_tiles(_overworld_grid(), Vector2i.ZERO, rogue.get_stat(Ids.STAT_MOV)).size(), 20)
	assert_eq(Pathfinding.reachable_tiles(_dungeon_grid(), Vector2i.ZERO, rogue.get_stat(Ids.STAT_MOV)).size(), 19)
	assert_eq(Pathfinding.reachable_tiles(_dungeon_grid(), Vector2i.ZERO, knight.get_stat(Ids.STAT_MOV)).size(), 9)


func test_reachable_tiles_respect_walls():
	# 5x1 corridor, MOV 3:  S . # . .   -> only (1,0).
	var grid := Grid.new(5, 1)
	grid.set_blocked(Vector2i(2, 0), true)
	var reach := Pathfinding.reachable_tiles(grid, Vector2i(0, 0), 3)
	assert_eq(reach, {Vector2i(1, 0): 1} as Dictionary[Vector2i, int])


func test_reachable_tiles_respect_tile_costs():
	# 5x1 corridor, MOV 3:  S 2 . . .   -> (1,0) costs 2, (2,0) costs 3, (3,0) would cost 4.
	var grid := Grid.new(5, 1)
	grid.set_cost(Vector2i(1, 0), 2)
	var reach := Pathfinding.reachable_tiles(grid, Vector2i(0, 0), 3)
	assert_eq(reach, {Vector2i(1, 0): 2, Vector2i(2, 0): 3} as Dictionary[Vector2i, int])


func test_an_ally_can_be_passed_but_not_ended_on():
	# 6x1 corridor, MOV 3:  S A . . . .  -> (2,0) and (3,0) reachable through the ally, (1,0) is not a stop.
	var grid := Grid.new(6, 1)
	var reach := Pathfinding.reachable_tiles(grid, Vector2i(0, 0), 3, {}, _tiles([Vector2i(1, 0)]))
	assert_eq(reach, {Vector2i(2, 0): 2, Vector2i(3, 0): 3} as Dictionary[Vector2i, int])


func test_an_enemy_blocks_movement():
	# 6x1 corridor, MOV 3:  S E . . . .  -> nothing reachable.
	var grid := Grid.new(6, 1)
	var reach := Pathfinding.reachable_tiles(grid, Vector2i(0, 0), 3, _tiles([Vector2i(1, 0)]))
	assert_eq(reach.size(), 0)


func test_units_never_end_on_an_occupied_tile():
	# A dungeon battle: the Knight at (1,2) with MOV 3, allies and enemies around it.
	#   . . . . . .
	#   . A . E . .
	#   . K A . E .
	#   . . . . . .
	#   . . . . . .
	var grid := _dungeon_grid()
	var from := Vector2i(1, 2)
	var allies := _tiles([Vector2i(1, 1), Vector2i(2, 2)])
	var enemies := _tiles([Vector2i(3, 1), Vector2i(4, 2)])
	var reach := Pathfinding.reachable_tiles(grid, from, 3, enemies, allies)
	assert_gt(reach.size(), 0)
	for occupied: Vector2i in allies.keys() + enemies.keys():
		assert_false(reach.has(occupied), "%s is occupied and cannot be a destination" % occupied)
		assert_eq(Pathfinding.find_path(grid, from, occupied, enemies, allies).size(), 0,
			"no path ends on %s" % occupied)
	assert_eq(reach.get(Vector2i(3, 2), -1), 2, "walks through the ally at (2,2)")
	# Hand count of tiles 1..3 steps from (1,2) on 6x5, minus the 4 occupied ones:
	#   1 step: (0,2) (1,3)                                   = 2  [(2,2) and (1,1) are allies]
	#   2 steps: (3,2) (1,0) (1,4) (0,1) (2,1) (0,3) (2,3)     = 7
	#   3 steps: (0,0) (2,0) (0,4) (2,4) (3,3)                 = 5  [(4,2) and (3,1) are enemies]
	assert_eq(reach.size(), 14)


func test_every_reachable_tile_has_a_path_within_mov():
	var grid := _overworld_grid()
	grid.set_blocked(Vector2i(5, 3), true)
	grid.set_blocked(Vector2i(5, 4), true)
	grid.set_cost(Vector2i(3, 2), 2)
	var from := Vector2i(4, 3)
	var allies := _tiles([Vector2i(3, 3)])
	var enemies := _tiles([Vector2i(4, 1)])
	var rogue := _hero(5, &"rogue")
	var mov := rogue.get_stat(Ids.STAT_MOV)
	var reach := Pathfinding.reachable_tiles(grid, from, mov, enemies, allies)
	assert_gt(reach.size(), 10)
	for tile: Vector2i in reach:
		var path := Pathfinding.find_path(grid, from, tile, enemies, allies)
		_assert_valid_path(grid, path, from, tile, enemies)
		assert_eq(Pathfinding.path_cost(grid, path), reach[tile], "path to %s costs what reachable_tiles says" % tile)
		assert_lte(reach[tile], mov)


func test_reachable_costs_match_the_slow_search_on_seeded_random_maps():
	var rng := _rng(2102)
	for map_index in 30:
		var grid := _random_grid(rng)
		var from := _random_tile(rng, grid)
		grid.set_blocked(from, false)
		var enemies: Dictionary[Vector2i, bool] = {}
		var allies: Dictionary[Vector2i, bool] = {}
		for i in rng.roll(0, 3):
			enemies[_random_tile(rng, grid)] = true
			allies[_random_tile(rng, grid)] = true
		enemies.erase(from)
		allies.erase(from)
		for tile: Vector2i in allies.keys():
			enemies.erase(tile)
		var mov := rng.roll(0, 8)
		var naive := _naive_costs(grid, from, enemies)
		var expected: Dictionary[Vector2i, int] = {}
		for tile: Vector2i in naive:
			if tile != from and not allies.has(tile) and naive[tile] <= mov:
				expected[tile] = naive[tile]
		assert_eq(Pathfinding.reachable_tiles(grid, from, mov, enemies, allies), expected,
			"map %d from %s with MOV %d" % [map_index, from, mov])


func test_mov_0_reaches_nothing():
	assert_eq(Pathfinding.reachable_tiles(_overworld_grid(), Vector2i(4, 3), 0).size(), 0)


# --- Bad input (programmer errors) ---------------------------------------------------------------------------

func test_negative_grid_size_is_an_error():
	var grid := Grid.new(-2, 5)
	assert_push_error("size must not be negative")
	assert_eq(grid.width, 0)
	assert_eq(grid.height, 5)


func test_blocking_a_tile_off_the_grid_is_an_error():
	var grid := _dungeon_grid()
	grid.set_blocked(Vector2i(6, 0), true)
	assert_push_error("outside the 6 x 5 grid")


func test_cost_below_1_is_an_error_and_ignored():
	var grid := _dungeon_grid()
	grid.set_cost(Vector2i(1, 1), 0)
	assert_push_error("cost must be at least 1")
	assert_eq(grid.get_cost(Vector2i(1, 1)), 1)


func test_setting_cost_off_the_grid_is_an_error():
	_dungeon_grid().set_cost(Vector2i(0, 9), 2)
	assert_push_error("Grid.set_cost: tile (0, 9) is outside")


func test_reading_cost_off_the_grid_is_an_error():
	assert_eq(_dungeon_grid().get_cost(Vector2i(-1, 0)), 0)
	assert_push_error("Grid.get_cost: tile (-1, 0) is outside")


func test_search_from_off_the_grid_is_an_error():
	var grid := _dungeon_grid()
	assert_eq(Pathfinding.find_path(grid, Vector2i(-1, 0), Vector2i(1, 0)).size(), 0)
	assert_push_error("find_path: start (-1, 0) is outside")
	assert_eq(Pathfinding.reachable_tiles(grid, Vector2i(6, 0), 3).size(), 0)
	assert_push_error("reachable_tiles: start (6, 0) is outside")


func test_negative_mov_is_an_error():
	assert_eq(Pathfinding.reachable_tiles(_dungeon_grid(), Vector2i.ZERO, -1).size(), 0)
	assert_push_error("max_cost must not be negative")


func test_null_grid_is_an_error():
	assert_eq(Pathfinding.find_path(null, Vector2i.ZERO, Vector2i.ONE).size(), 0)
	assert_push_error("find_path: grid is null")
