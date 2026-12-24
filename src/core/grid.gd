class_name Grid
extends RefCounted
## A rectangular tile grid: size, blocked tiles and per-tile movement cost. Used for the battle
## grid (cost 1 everywhere; 16x13 on the overworld and 10x8 in dungeons; sizes in RulesConfig) and by
## OverworldState (cost from terrain).
## Square grid [PLACEHOLDER]: only neighbors() and distance() know the shape, so a hex grid can
## replace this class without changing callers. Units are not stored here: occupancy is passed
## to Pathfinding by the caller.
## Tiles are Vector2i(x, y) with 0 <= x < width and 0 <= y < height.

## Steps to the 4 neighbours of a square tile, in the order neighbors() returns them.
const _SQUARE_STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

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


## In-bounds tiles one step away (4 directions on the square grid: right, down, left, up).
## Blocked tiles are included; callers check is_blocked().
func neighbors(tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for step: Vector2i in _SQUARE_STEPS:
		var next := tile + step
		if in_bounds(next):
			result.append(next)
	return result


## Steps between two tiles ignoring obstacles (Manhattan on the square grid). Used for attack range.
func distance(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)


## True if `to` is between 1 and `max_distance` steps from `from`, ignoring obstacles.
## Attack range check: range 1 = melee (adjacent tiles only). A unit is never in range of its own tile.
func is_in_range(from: Vector2i, to: Vector2i, max_distance: int) -> bool:
	var steps := distance(from, to)
	return steps >= 1 and steps <= max_distance


## In-bounds tiles within `max_distance` of center (center excluded), in row order (y, then x).
## Blocked tiles are included: range ignores obstacles.
func tiles_in_range(center: Vector2i, max_distance: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in height:
		for x in width:
			var tile := Vector2i(x, y)
			if is_in_range(center, tile, max_distance):
				result.append(tile)
	return result


# --- Phase 2 footprints (ROADMAP 4b.2). A unit of size S covers the S x S square whose top-left tile is its
# anchor. Like neighbors() and distance(), these are the only footprint methods that know the grid is square.


## The tiles of a size x size footprint at `anchor`, row by row (y, then x). Tiles outside the grid are
## included: footprint_fits() tells whether they are all usable. `size` must be at least 1.
func footprint_tiles(anchor: Vector2i, size: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if size < 1:
		push_error("Grid.footprint_tiles: size must be at least 1 (got %d)" % size)
		return result
	for dy in size:
		for dx in size:
			result.append(anchor + Vector2i(dx, dy))
	return result


## True when every tile of the footprint is in bounds and not blocked. `size` must be at least 1.
func footprint_fits(anchor: Vector2i, size: int) -> bool:
	if size < 1:
		push_error("Grid.footprint_fits: size must be at least 1 (got %d)" % size)
		return false
	if not footprint_in_bounds(anchor, size):
		return false
	for tile: Vector2i in footprint_tiles(anchor, size):
		if _blocked.has(tile):
			return false
	return true


## True when every tile of the footprint is on the grid (walls allowed). Flying units need only this on the way.
func footprint_in_bounds(anchor: Vector2i, size: int) -> bool:
	if size < 1:
		push_error("Grid.footprint_in_bounds: size must be at least 1 (got %d)" % size)
		return false
	return anchor.x >= 0 and anchor.y >= 0 and anchor.x + size <= width and anchor.y + size <= height


## Shortest distance() between any tile of one footprint and any tile of the other (1 = adjacent, 0 = they
## overlap). On the square grid: the gap between the two squares on x plus the gap on y, so two footprints
## that touch only at a corner are 2 apart, as two single tiles on a diagonal are. Sizes must be at least 1.
func footprint_distance(anchor_a: Vector2i, size_a: int, anchor_b: Vector2i, size_b: int) -> int:
	if size_a < 1 or size_b < 1:
		push_error("Grid.footprint_distance: sizes must be at least 1 (got %d and %d)" % [size_a, size_b])
		return -1
	var gap_x := maxi(0, maxi(anchor_a.x - (anchor_b.x + size_b - 1), anchor_b.x - (anchor_a.x + size_a - 1)))
	var gap_y := maxi(0, maxi(anchor_a.y - (anchor_b.y + size_b - 1), anchor_b.y - (anchor_a.y + size_a - 1)))
	return gap_x + gap_y


## Distance for attacks: footprint_distance(), but footprints that touch only at a corner are 1 apart too, so melee
## reaches diagonally (camilo, 2026-12-24).
func attack_distance(anchor_a: Vector2i, size_a: int, anchor_b: Vector2i, size_b: int) -> int:
	var steps := footprint_distance(anchor_a, size_a, anchor_b, size_b)
	if steps == 2 and Rect2i(anchor_a, Vector2i.ONE * size_a).grow(1).intersects(Rect2i(anchor_b, Vector2i.ONE * size_b)):
		return 1
	return steps


## is_in_range() between footprints: true when footprint_distance() is between 1 and `max_distance`.
## Range 1 = melee (the footprints share an edge). Overlapping footprints are never in range.
func is_footprint_in_range(anchor_a: Vector2i, size_a: int, anchor_b: Vector2i, size_b: int, max_distance: int) -> bool:
	var steps := footprint_distance(anchor_a, size_a, anchor_b, size_b)
	return steps >= 1 and steps <= max_distance
