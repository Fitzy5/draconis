class_name Pathfinding
extends RefCounted
## A* and reachable-tile search on a Grid. Stateless.
## `impassable`: extra tiles that cannot be entered (in battle: tiles of enemy units).
## `no_stop`: tiles that can be passed through but not ended on (in battle: tiles of allied units)
## [PLACEHOLDER rule: allies can be passed through, enemies cannot].
## Walls and impassable terrain are Grid.is_blocked(). Entering a tile costs Grid.get_cost() (at
## least 1), so Grid.distance() never overestimates and A* always returns a cheapest path.
## Ties are broken the same way every time (lowest estimate, then closest to the goal, then the
## order tiles were found, which follows Grid.neighbors()), so a path is reproducible.


## Cheapest path from `from` to `to`, both included. Empty if there is none, or if `to` is
## blocked, impassable or no_stop (a unit cannot end there). `from` == `to` gives [from].
## `from` must be in bounds; it is allowed to be in `impassable` or `no_stop` (the mover stands there).
static func find_path(grid: Grid, from: Vector2i, to: Vector2i,
		impassable: Dictionary[Vector2i, bool] = {}, no_stop: Dictionary[Vector2i, bool] = {}) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not _check_start(grid, from, "find_path"):
		return path
	if from == to:
		path.append(from)
		return path
	if grid.is_blocked(to) or impassable.has(to) or no_stop.has(to):
		return path

	var cost_so_far: Dictionary[Vector2i, int] = {from: 0}
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var done: Dictionary[Vector2i, bool] = {}
	var open: Array[Array] = []
	var counter := 0
	var start_estimate := grid.distance(from, to)
	_heap_push(open, [start_estimate, start_estimate, counter, from])

	while not open.is_empty():
		var current: Vector2i = _heap_pop(open)[3]
		if done.has(current):
			continue
		if current == to:
			return _rebuild(came_from, from, to)
		done[current] = true
		for next: Vector2i in grid.neighbors(current):
			if done.has(next) or grid.is_blocked(next) or impassable.has(next):
				continue
			var new_cost: int = cost_so_far[current] + grid.get_cost(next)
			if cost_so_far.has(next) and new_cost >= cost_so_far[next]:
				continue
			cost_so_far[next] = new_cost
			came_from[next] = current
			var remaining := grid.distance(next, to)
			counter += 1
			_heap_push(open, [new_cost + remaining, remaining, counter, next])
	return path


## Total cost of walking a path (the first tile is free). An empty or one-tile path costs 0.
## Every step must go to a neighbouring tile that is not blocked; otherwise this is a programmer
## error and returns -1.
static func path_cost(grid: Grid, path: Array[Vector2i]) -> int:
	var total := 0
	for i in range(1, path.size()):
		var step := path[i]
		if not grid.neighbors(path[i - 1]).has(step):
			push_error("Pathfinding.path_cost: step %d goes from %s to %s, which are not neighbours" % [i, path[i - 1], step])
			return -1
		if grid.is_blocked(step):
			push_error("Pathfinding.path_cost: step %d enters blocked tile %s" % [i, step])
			return -1
		total += grid.get_cost(step)
	return total


## Every tile that can be ended on within `max_cost`, mapped to its cost. Excludes `from`.
## Paths may cross `no_stop` tiles but never end on them; `impassable` and blocked tiles are never
## entered. `from` must be in bounds and `max_cost` must not be negative.
static func reachable_tiles(grid: Grid, from: Vector2i, max_cost: int,
		impassable: Dictionary[Vector2i, bool] = {}, no_stop: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, int]:
	var result: Dictionary[Vector2i, int] = {}
	if not _check_start(grid, from, "reachable_tiles"):
		return result
	if max_cost < 0:
		push_error("Pathfinding.reachable_tiles: max_cost must not be negative (got %d)" % max_cost)
		return result

	# Dijkstra limited to max_cost.
	var cost_so_far: Dictionary[Vector2i, int] = {from: 0}
	var done: Dictionary[Vector2i, bool] = {}
	var open: Array[Array] = []
	var counter := 0
	_heap_push(open, [0, 0, counter, from])

	while not open.is_empty():
		var current: Vector2i = _heap_pop(open)[3]
		if done.has(current):
			continue
		done[current] = true
		if current != from and not no_stop.has(current):
			result[current] = cost_so_far[current]
		for next: Vector2i in grid.neighbors(current):
			if done.has(next) or grid.is_blocked(next) or impassable.has(next):
				continue
			var new_cost: int = cost_so_far[current] + grid.get_cost(next)
			if new_cost > max_cost:
				continue
			if cost_so_far.has(next) and new_cost >= cost_so_far[next]:
				continue
			cost_so_far[next] = new_cost
			counter += 1
			_heap_push(open, [new_cost, 0, counter, next])
	return result


static func _check_start(grid: Grid, from: Vector2i, method: String) -> bool:
	if grid == null:
		push_error("Pathfinding.%s: grid is null" % method)
		return false
	if not grid.in_bounds(from):
		push_error("Pathfinding.%s: start %s is outside the %d x %d grid" % [method, from, grid.width, grid.height])
		return false
	return true


static func _rebuild(came_from: Dictionary[Vector2i, Vector2i], from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [to]
	var tile := to
	while tile != from:
		tile = came_from[tile]
		path.append(tile)
	path.reverse()
	return path


# Binary min-heap of entries [priority, tie_break, counter, tile], ordered by the first three.

static func _less(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	return a[2] < b[2]


static func _heap_push(heap: Array[Array], entry: Array) -> void:
	heap.append(entry)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if not _less(heap[i], heap[parent]):
			break
		var swap := heap[i]
		heap[i] = heap[parent]
		heap[parent] = swap
		i = parent


static func _heap_pop(heap: Array[Array]) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	var size := heap.size()
	while true:
		var left := 2 * i + 1
		var right := left + 1
		var smallest := i
		if left < size and _less(heap[left], heap[smallest]):
			smallest = left
		if right < size and _less(heap[right], heap[smallest]):
			smallest = right
		if smallest == i:
			break
		var swap := heap[i]
		heap[i] = heap[smallest]
		heap[smallest] = swap
		i = smallest
	return top


# --- Phase 2 footprints (ROADMAP 4b.2). Paths of anchors: every step must fit the whole footprint.
# `occupied` = tiles of other units the mover may not end on; `impassable` = tiles it may not cross
# (enemies). Flying units ignore walls and units on the way but must land where the footprint fits free.


## Cheapest anchor path for a size x size unit, both ends included. Empty when there is none.
static func find_path_sized(grid: Grid, from_anchor: Vector2i, to_anchor: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool] = {}, occupied: Dictionary[Vector2i, bool] = {}) -> Array[Vector2i]:
	# STUB M9-T1 -> M10-T1
	push_error("STUB M9-T1: Pathfinding.find_path_sized (done in M10-T1) %s %s %d %s %d %d" % [grid, from_anchor, to_anchor, size, flying, impassable.size(), occupied.size()])
	return []


## Anchors reachable within max_cost -> cost, for a size x size unit.
static func reachable_anchors(grid: Grid, from_anchor: Vector2i, size: int, max_cost: int, flying: bool,
		impassable: Dictionary[Vector2i, bool] = {}, occupied: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, int]:
	# STUB M9-T1 -> M10-T1
	push_error("STUB M9-T1: Pathfinding.reachable_anchors (done in M10-T1) %s %s %d %d %s %d %d" % [grid, from_anchor, size, max_cost, flying, impassable.size(), occupied.size()])
	return {}
