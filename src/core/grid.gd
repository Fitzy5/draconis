class_name Grid
extends RefCounted
## A rectangular tile grid: size, blocked tiles and per-tile movement cost. Used for the battle
## grid (cost 1 everywhere) and by OverworldState (cost from terrain).
## Square grid [PLACEHOLDER]: only neighbors() and distance() know the shape, so a hex grid can
## replace this class without changing callers. Units are not stored here: occupancy is passed
## to Pathfinding by the caller.
## Implemented in M2-T1.

var width: int = 0
var height: int = 0
var _blocked: Dictionary[Vector2i, bool] = {}
var _costs: Dictionary[Vector2i, int] = {} ## Tiles not listed cost 1.


func _init(grid_width: int = 0, grid_height: int = 0) -> void:
	width = grid_width
	height = grid_height


func in_bounds(tile: Vector2i) -> bool:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.in_bounds (done in M2-T1) got %s" % tile)
	return false


func set_blocked(tile: Vector2i, blocked: bool) -> void:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.set_blocked (done in M2-T1) got %s %s" % [tile, blocked])


## True for walls/impassable terrain and for tiles outside the grid.
func is_blocked(tile: Vector2i) -> bool:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.is_blocked (done in M2-T1) got %s" % tile)
	return true


func set_cost(tile: Vector2i, cost: int) -> void:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.set_cost (done in M2-T1) got %s %d" % [tile, cost])


## Cost to enter the tile.
func get_cost(tile: Vector2i) -> int:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.get_cost (done in M2-T1) got %s" % tile)
	return 0


## In-bounds tiles one step away (4 directions on the square grid).
func neighbors(tile: Vector2i) -> Array[Vector2i]:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.neighbors (done in M2-T1) got %s" % tile)
	return []


## Steps between two tiles ignoring obstacles (Manhattan on the square grid). Used for attack range.
func distance(from: Vector2i, to: Vector2i) -> int:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.distance (done in M2-T1) got %s %s" % [from, to])
	return 0


## In-bounds tiles within `max_distance` of center (center excluded).
func tiles_in_range(center: Vector2i, max_distance: int) -> Array[Vector2i]:
	# STUB M1-T1 -> M2-T1
	push_error("STUB M1-T1: Grid.tiles_in_range (done in M2-T1) got %s %d" % [center, max_distance])
	return []
