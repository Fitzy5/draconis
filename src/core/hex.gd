class_name Hex
extends RefCounted
## The shape of the hex grid. Stateless. Tiles stay Vector2i(x, y): x counts along a row, y counts the rows, and every
## odd row lies half a tile further east. The hexes stand on a corner, so a tile has neighbours to the east and west and
## two each in the rows above and below.
## Points are Vector2 (x east, y south) in units of one tile's width; tile (0, 0) touches x = 0 and y = 0.

const RADIUS := 0.57735026919 ## Centre to corner: 1 / sqrt(3).
const ROW_STEP := 0.86602540378 ## From one row to the next: sqrt(3) / 2.

## Steps to the 6 neighbours of a tile in an even and in an odd row: east first, then clockwise.
const STEPS: Array[Array] = [
	[Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1)],
	[Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)],
]


## Steps between two tiles: a step to another row also moves half a tile sideways.
static func distance(from: Vector2i, to: Vector2i) -> int:
	var rows := absi(to.y - from.y)
	var half_tiles := absi((2 * to.x + (to.y & 1)) - (2 * from.x + (from.y & 1)))
	return rows + maxi(0, (half_tiles - rows) >> 1)


static func center(tile: Vector2i) -> Vector2:
	return Vector2(tile.x + 0.5 + 0.5 * (tile.y & 1), tile.y * ROW_STEP + RADIUS)


## The tile a point is on: the one with the nearest centre. May be off the grid.
static func tile_at(point: Vector2) -> Vector2i:
	var best := Vector2i.ZERO
	var best_distance := INF
	var row := floori((point.y - RADIUS) / ROW_STEP)
	for y in [row, row + 1]:
		var tile := Vector2i(floori(point.x - 0.5 * (y & 1)), y)
		var away := center(tile).distance_squared_to(point)
		if away < best_distance:
			best = tile
			best_distance = away
	return best


## The 6 corners around a tile's centre, clockwise from the top.
static func corners() -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, -RADIUS), Vector2(0.5, -RADIUS * 0.5), Vector2(0.5, RADIUS * 0.5),
		Vector2(0.0, RADIUS), Vector2(-0.5, RADIUS * 0.5), Vector2(-0.5, -RADIUS * 0.5)])


## Width and depth of a whole grid.
static func grid_size(columns: int, rows: int) -> Vector2:
	return Vector2(columns + (0.5 if rows > 1 else 0.0), (rows - 1) * ROW_STEP + 2.0 * RADIUS)
