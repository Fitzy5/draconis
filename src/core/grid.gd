class_name Grid
extends RefCounted
## A grid of hexes (Hex): size, blocked tiles and per-tile movement cost. Used for the battle
## grid (cost 1 everywhere; 16x13 on the overworld and 10x8 in dungeons; sizes in RulesConfig) and by
## OverworldState (size and blocked tiles). Units are not stored here: occupancy is passed to Pathfinding by the caller.
## Tiles are Vector2i(x, y) with 0 <= x < width and 0 <= y < height.

## Footprints as steps from the anchor, by size and by the row of the anchor (even, odd), row by row.
const _FOOTPRINTS: Dictionary[int, Array] = {
	1: [[Vector2i.ZERO], [Vector2i.ZERO]],
	2: [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]],
	3: [[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1)],
		[Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]],
}
const MAX_SIZE := 3 ## The biggest footprint.

var width: int = 0
var height: int = 0
var _blocked: Dictionary[Vector2i, bool] = {}
var _costs: Dictionary[Vector2i, int] = {} ## Tiles not listed cost 1.


func _init(grid_width: int = 0, grid_height: int = 0) -> void:
	if grid_width < 0 or grid_height < 0:
		push_error("Grid: size must not be negative (got %d x %d)" % [grid_width, grid_height])
	width = maxi(grid_width, 0)
	height = maxi(grid_height, 0)


func in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < width and tile.y < height


## Marks a tile as a wall/impassable (true) or clear (false). The tile must be in bounds.
func set_blocked(tile: Vector2i, blocked: bool) -> void:
	if not in_bounds(tile):
		push_error("Grid.set_blocked: tile %s is outside the %d x %d grid" % [tile, width, height])
		return
	if blocked:
		_blocked[tile] = true
	else:
		_blocked.erase(tile)


## True for walls/impassable terrain and for tiles outside the grid.
func is_blocked(tile: Vector2i) -> bool:
	return not in_bounds(tile) or _blocked.has(tile)


## Sets the cost to enter a tile. Must be at least 1 (use set_blocked for impassable tiles), so
## Pathfinding can use distance() as a lower bound of the cost.
func set_cost(tile: Vector2i, cost: int) -> void:
	if not in_bounds(tile):
		push_error("Grid.set_cost: tile %s is outside the %d x %d grid" % [tile, width, height])
		return
	if cost < 1:
		push_error("Grid.set_cost: cost must be at least 1 (got %d for %s); use set_blocked for impassable tiles" % [cost, tile])
		return
	if cost == 1:
		_costs.erase(tile)
	else:
		_costs[tile] = cost


## Cost to enter the tile (1 unless set_cost changed it). The tile must be in bounds.
func get_cost(tile: Vector2i) -> int:
	if not in_bounds(tile):
		push_error("Grid.get_cost: tile %s is outside the %d x %d grid" % [tile, width, height])
		return 0
	return _costs.get(tile, 1)


## False while every tile costs 1.
func has_costs() -> bool:
	return not _costs.is_empty()


## In-bounds tiles one step away, in the order of Hex.STEPS (east first, then clockwise).
## Blocked tiles are included; callers check is_blocked().
func neighbors(tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for step: Vector2i in Hex.STEPS[tile.y & 1]:
		var next := tile + step
		if in_bounds(next):
			result.append(next)
	return result


## Steps between two tiles ignoring obstacles. Used for attack range.
func distance(from: Vector2i, to: Vector2i) -> int:
	return Hex.distance(from, to)


# --- Footprints. The tiles a unit covers, by its size: 1 = its anchor; 2 = three tiles in a triangle (the anchor, the
# one east of it and the one below both); 3 = seven tiles (the anchor and all its neighbours).


## The tiles of a footprint at `anchor`, row by row (y, then x). Tiles outside the grid are
## included: footprint_fits() tells whether they are all usable. `size` is 1 to MAX_SIZE.
func footprint_tiles(anchor: Vector2i, size: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _check_size(size, "footprint_tiles"):
		return result
	for step: Vector2i in _FOOTPRINTS[size][anchor.y & 1]:
		result.append(anchor + step)
	return result


## How many tiles a unit of this size covers.
static func tile_count(size: int) -> int:
	return _FOOTPRINTS[size][0].size() if _check_size(size, "tile_count") else 0


## True when every tile of the footprint is in bounds and not blocked.
func footprint_fits(anchor: Vector2i, size: int) -> bool:
	if not _check_size(size, "footprint_fits"):
		return false
	for step: Vector2i in _FOOTPRINTS[size][anchor.y & 1]:
		if is_blocked(anchor + step):
			return false
	return true


## True when every tile of the footprint is on the grid (walls allowed). Flying units need only this on the way.
func footprint_in_bounds(anchor: Vector2i, size: int) -> bool:
	if not _check_size(size, "footprint_in_bounds"):
		return false
	for step: Vector2i in _FOOTPRINTS[size][anchor.y & 1]:
		if not in_bounds(anchor + step):
			return false
	return true


## Shortest distance() between any tile of one footprint and any tile of the other (1 = adjacent, 0 = they
## overlap). -1 (and an error) for a bad size.
func footprint_distance(anchor_a: Vector2i, size_a: int, anchor_b: Vector2i, size_b: int) -> int:
	if not _check_size(size_a, "footprint_distance") or not _check_size(size_b, "footprint_distance"):
		return -1
	# Size 3 is everything within 1 step of its anchor, so only the triangle needs its tiles compared.
	var closer := int(size_a == 3) + int(size_b == 3)
	var best := Hex.distance(anchor_a, anchor_b)
	if size_a == 2 or size_b == 2:
		var tiles_a: Array = _FOOTPRINTS[2 if size_a == 2 else 1][anchor_a.y & 1]
		var tiles_b: Array = _FOOTPRINTS[2 if size_b == 2 else 1][anchor_b.y & 1]
		for a: Vector2i in tiles_a:
			for b: Vector2i in tiles_b:
				best = mini(best, Hex.distance(anchor_a + a, anchor_b + b))
	return maxi(0, best - closer)


## In-bounds tiles within `max_distance` steps of a footprint, the footprint itself left out, in row order. Blocked tiles
## are included: range ignores obstacles.
func tiles_around(anchor: Vector2i, size: int, max_distance: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in height:
		for x in width:
			var steps := footprint_distance(anchor, size, Vector2i(x, y), 1)
			if steps >= 1 and steps <= max_distance:
				result.append(Vector2i(x, y))
	return result


## The point in the middle of a footprint, in the units of Hex.
static func footprint_center(anchor: Vector2i, size: int) -> Vector2:
	if size != 2: # the anchor is the middle
		return Hex.center(anchor)
	return Hex.center(anchor) + Vector2(0.5, Hex.RADIUS * 0.5)


static func _check_size(size: int, method: String) -> bool:
	if _FOOTPRINTS.has(size):
		return true
	push_error("Grid.%s: size must be 1 to %d (got %d)" % [method, MAX_SIZE, size])
	return false
