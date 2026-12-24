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


# --- Phase 2 footprints (ROADMAP 4b.2). A unit of size S covers the S x S square whose top-left tile is its
# anchor (Grid.footprint_tiles); these searches move anchors one tile at a time.
# `impassable` = tiles the mover may not cross (in battle: enemy units); `occupied` = tiles it may cross but not
# end on (allied units) [PLACEHOLDER rule, as in v1]. Tiles of the mover's own start footprint are ignored in
# both, so callers may pass every unit's tiles.
# Walking: every anchor on the way, the end included, must fit the whole footprint (Grid.footprint_fits) and
# touch no impassable tile. A step costs the highest Grid.get_cost() among the tiles the footprint newly enters
# (for size 1 that is the cost of the tile, as in find_path).
# Flying: walls and units on the way are ignored, only the footprint must stay on the grid; each step costs 1
# [PLACEHOLDER: flyers ignore terrain cost]. The landing anchor must fit free like a walker's.
# Every unit lands on a free footprint: it fits, and touches no impassable and no occupied tile.
# Ties are broken as in find_path, so paths are reproducible.


## Cheapest anchor path for a size x size unit, both ends included. Empty when there is none, or when the
## footprint cannot land at `to_anchor`. `from_anchor` == `to_anchor` gives [from_anchor].
## The start footprint must be on the grid; `size` must be at least 1.
static func find_path_sized(grid: Grid, from_anchor: Vector2i, to_anchor: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool] = {}, occupied: Dictionary[Vector2i, bool] = {}) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not _check_sized_start(grid, from_anchor, size, "find_path_sized"):
		return path
	if from_anchor == to_anchor:
		path.append(from_anchor)
		return path
	var own := _own_tiles(grid, from_anchor, size)
	if not _can_land(grid, to_anchor, size, impassable, occupied, own):
		return path

	var cost_so_far: Dictionary[Vector2i, int] = {from_anchor: 0}
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var done: Dictionary[Vector2i, bool] = {}
	var open: Array[Array] = []
	var counter := 0
	var start_estimate := grid.distance(from_anchor, to_anchor)
	_heap_push(open, [start_estimate, start_estimate, counter, from_anchor])

	while not open.is_empty():
		var current: Vector2i = _heap_pop(open)[3]
		if done.has(current):
			continue
		if current == to_anchor:
			return _rebuild(came_from, from_anchor, to_anchor)
		done[current] = true
		for next: Vector2i in grid.neighbors(current):
			if done.has(next):
				continue
			var step := _step_cost(grid, current, next, size, flying, impassable, own)
			if step < 0:
				continue
			var new_cost: int = cost_so_far[current] + step
			if cost_so_far.has(next) and new_cost >= cost_so_far[next]:
				continue
			cost_so_far[next] = new_cost
			came_from[next] = current
			var remaining := grid.distance(next, to_anchor)
			counter += 1
			_heap_push(open, [new_cost + remaining, remaining, counter, next])
	return path


## Every anchor a size x size unit can land on within `max_cost`, mapped to its cost. Excludes `from_anchor`.
## Paths follow the same rules as find_path_sized. The start footprint must be on the grid, `size` at least 1
## and `max_cost` not negative.
static func reachable_anchors(grid: Grid, from_anchor: Vector2i, size: int, max_cost: int, flying: bool,
		impassable: Dictionary[Vector2i, bool] = {}, occupied: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, int]:
	var result: Dictionary[Vector2i, int] = {}
	if not _check_sized_start(grid, from_anchor, size, "reachable_anchors"):
		return result
	if max_cost < 0:
		push_error("Pathfinding.reachable_anchors: max_cost must not be negative (got %d)" % max_cost)
		return result
	var own := _own_tiles(grid, from_anchor, size)

	# Dijkstra limited to max_cost.
	var cost_so_far: Dictionary[Vector2i, int] = {from_anchor: 0}
	var done: Dictionary[Vector2i, bool] = {}
	var open: Array[Array] = []
	var counter := 0
	_heap_push(open, [0, 0, counter, from_anchor])

	while not open.is_empty():
		var current: Vector2i = _heap_pop(open)[3]
		if done.has(current):
			continue
		done[current] = true
		if current != from_anchor and _can_land(grid, current, size, impassable, occupied, own):
			result[current] = cost_so_far[current]
		for next: Vector2i in grid.neighbors(current):
			if done.has(next):
				continue
			var step := _step_cost(grid, current, next, size, flying, impassable, own)
			if step < 0:
				continue
			var new_cost: int = cost_so_far[current] + step
			if new_cost > max_cost:
				continue
			if cost_so_far.has(next) and new_cost >= cost_so_far[next]:
				continue
			cost_so_far[next] = new_cost
			counter += 1
			_heap_push(open, [new_cost, 0, counter, next])
	return result


static func _check_sized_start(grid: Grid, from_anchor: Vector2i, size: int, method: String) -> bool:
	if grid == null:
		push_error("Pathfinding.%s: grid is null" % method)
		return false
	if size < 1:
		push_error("Pathfinding.%s: size must be at least 1 (got %d)" % [method, size])
		return false
	if not grid.footprint_in_bounds(from_anchor, size):
		push_error("Pathfinding.%s: start footprint %s (size %d) is not inside the %d x %d grid"
			% [method, from_anchor, size, grid.width, grid.height])
		return false
	return true


## The mover's own start tiles, which never count as impassable or occupied.
static func _own_tiles(grid: Grid, from_anchor: Vector2i, size: int) -> Dictionary[Vector2i, bool]:
	var own: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in grid.footprint_tiles(from_anchor, size):
		own[tile] = true
	return own


## True when any footprint tile is in `tiles` and is not one of the mover's own start tiles.
static func _touches(grid: Grid, anchor: Vector2i, size: int, tiles: Dictionary[Vector2i, bool],
		own: Dictionary[Vector2i, bool]) -> bool:
	if tiles.is_empty():
		return false
	for tile: Vector2i in grid.footprint_tiles(anchor, size):
		if tiles.has(tile) and not own.has(tile):
			return true
	return false


static func _can_land(grid: Grid, anchor: Vector2i, size: int, impassable: Dictionary[Vector2i, bool],
		occupied: Dictionary[Vector2i, bool], own: Dictionary[Vector2i, bool]) -> bool:
	return (grid.footprint_fits(anchor, size) and not _touches(grid, anchor, size, impassable, own)
		and not _touches(grid, anchor, size, occupied, own))


## Cost of moving the anchor one tile from `current` to `next`, or -1 when the footprint cannot pass there.
static func _step_cost(grid: Grid, current: Vector2i, next: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool], own: Dictionary[Vector2i, bool]) -> int:
	if flying:
		return 1 if grid.footprint_in_bounds(next, size) else -1
	if not grid.footprint_fits(next, size) or _touches(grid, next, size, impassable, own):
		return -1
	var cost := 1
	for tile: Vector2i in grid.footprint_tiles(next, size):
		var dx := tile.x - current.x
		var dy := tile.y - current.y
		var in_old := dx >= 0 and dy >= 0 and dx < size and dy < size
		if not in_old:
			cost = maxi(cost, grid.get_cost(tile))
	return cost


## Cost of walking (or flying) from every anchor to the nearest of `goals`, with no limit on the length, for a
## unit that now stands at `from_anchor` (its own tiles never block). Same step rules as find_path_sized.
## Goals the unit cannot land on are left out, and so are anchors it can never stand at or reach a goal from.
## An anchor in `occupied` is listed when it can be crossed. Used by BattleAI to close in on a far target.
static func costs_to_goals(grid: Grid, goals: Array[Vector2i], from_anchor: Vector2i, size: int, flying: bool,
		impassable: Dictionary[Vector2i, bool] = {}, occupied: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, int]:
	var cost: Dictionary[Vector2i, int] = {}
	if not _check_sized_start(grid, from_anchor, size, "costs_to_goals"):
		return cost
	var own := _own_tiles(grid, from_anchor, size)
	var buckets: Array[Array] = [[]]
	for goal: Vector2i in goals:
		if not cost.has(goal) and _can_land(grid, goal, size, impassable, occupied, own):
			cost[goal] = 0
			buckets[0].append(goal)

	# Dijkstra backwards from the goals, one bucket per total cost (step costs are small whole numbers).
	var current := 0
	while current < buckets.size():
		for anchor: Vector2i in buckets[current]:
			if cost.get(anchor, -1) != current:
				continue # Reached more cheaply after it was queued.
			if not flying and (not grid.footprint_fits(anchor, size) or _touches(grid, anchor, size, impassable, own)):
				cost.erase(anchor)
				continue
			for previous: Vector2i in grid.neighbors(anchor):
				if not grid.footprint_in_bounds(previous, size):
					continue
				var total := current + _step_cost(grid, previous, anchor, size, flying, impassable, own)
				if cost.has(previous) and cost[previous] <= total:
					continue
				cost[previous] = total
				while buckets.size() <= total:
					buckets.append([])
				buckets[total].append(previous)
		current += 1
	return cost
