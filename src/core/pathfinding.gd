class_name Pathfinding
extends RefCounted
## A* and reachable-tile search on a Grid. Stateless.
## `impassable`: extra tiles that cannot be entered (in battle: tiles of enemy units).
## `no_stop`: tiles that can be passed through but not ended on (in battle: tiles of allied units)
## [PLACEHOLDER rule: allies can be passed through, enemies cannot].
## Implemented in M2-T1.


## Cheapest path from `from` to `to`, both included. Empty if there is none.
static func find_path(grid: Grid, from: Vector2i, to: Vector2i,
		impassable: Dictionary[Vector2i, bool] = {}) -> Array[Vector2i]:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Pathfinding.find_path (done in M2-T1) got %s %s %s %d" % [grid, from, to, impassable.size()])
	return []


## Total cost of walking a path (the first tile is free).
static func path_cost(grid: Grid, path: Array[Vector2i]) -> int:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Pathfinding.path_cost (done in M2-T1) got %s %d" % [grid, path.size()])
	return 0


## Every tile that can be ended on within `max_cost`, mapped to its cost. Excludes `from`.
static func reachable_tiles(grid: Grid, from: Vector2i, max_cost: int,
		impassable: Dictionary[Vector2i, bool] = {}, no_stop: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, int]:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Pathfinding.reachable_tiles (done in M2-T1) got %s %s %d %d %d" % [
		grid, from, max_cost, impassable.size(), no_stop.size()])
	return {}
