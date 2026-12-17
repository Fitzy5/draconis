class_name DungeonData
extends RefCounted
## Reads a dungeon layout file (data/dungeons/<id>.json) and answers questions about it: which cells
## are walls, where the player starts, which cells are exits, and how cells map to 3D positions.
## Read-only game data: never saved (saves keep only the dungeon id in DungeonState).
## Nothing in here touches a Node, so it is tested headless.
##
## Format (JSON):
##   {"id": same as the file name, "display_name": shown in the HUD,
##    "cell_size": metres per cell (> 0), "wall_height": metres (> 0),
##    "start_facing": "north" | "east" | "south" | "west" (where the player looks on entering),
##    "rooms": [{"name": String, "rect": [x, y, width, height]}, ...] (named areas, for the HUD and later tasks),
##    "rows": [height strings of width letters; row y, column x = cell (x, y)]}
## Letters: '#' wall, '.' floor, 'S' floor where the player starts (exactly one), 'X' exit floor (at least one).
## Cell (x, y) covers world x in [x, x+1) * cell_size and world z in [y, y+1) * cell_size, floor at y = 0:
## +x is east and +y (world +z) is south, as on the overworld.
## Rules checked on load: every row the same length; only known letters; the outer border is all wall (no way
## out of the map); one start, at least one exit; every floor cell reachable from the start; each room inside
## the map, at least one floor cell, no two rooms overlapping; the start and every exit inside a room.

const WALL := "#"
const FLOOR := "."
const START := "S"
const EXIT := "X"
const LETTERS := [WALL, FLOOR, START, EXIT]
const DUNGEON_DIR := "res://data/dungeons"
## Yaw (radians, Godot's rotation.y) for each facing. Yaw 0 looks along -z, which is north here.
const FACING_YAW: Dictionary[String, float] = {
	"north": 0.0, "west": PI / 2.0, "south": PI, "east": -PI / 2.0,
}

var id: StringName = &""
var display_name: String = ""
var width: int = 0
var height: int = 0
var cell_size: float = 0.0
var wall_height: float = 0.0
var start_cell := Vector2i.ZERO
var start_yaw: float = 0.0
var walls: Dictionary[Vector2i, bool] = {} ## Wall cells (every cell not in here is floor).
var exits: Array[Vector2i] = []
var rooms: Array[Dictionary] = [] ## Each: {"name": String, "rect": Rect2i}
var errors := PackedStringArray() ## Why the file could not be read. Empty when it is fine.


## File path of a dungeon id.
static func path_for(dungeon_id: StringName) -> String:
	return "%s/%s.json" % [DUNGEON_DIR, dungeon_id]


## Reads a dungeon file. Check is_valid() afterwards: a bad file never crashes, it fills `errors`.
static func load_file(path: String) -> DungeonData:
	if not FileAccess.file_exists(path):
		var missing := DungeonData.new()
		missing.errors.append("%s: file not found" % path)
		return missing
	var dungeon := parse(FileAccess.get_file_as_string(path))
	for i in dungeon.errors.size():
		dungeon.errors[i] = "%s: %s" % [path, dungeon.errors[i]]
	if dungeon.is_valid() and dungeon.id != StringName(path.get_file().get_basename()):
		dungeon.errors.append("%s: id '%s' must match the file name" % [path, dungeon.id])
	return dungeon


static func parse(json_text: String) -> DungeonData:
	var dungeon := DungeonData.new()
	var json := JSON.new()
	if json.parse(json_text) != OK:
		dungeon.errors.append("invalid JSON (line %d): %s" % [json.get_error_line(), json.get_error_message()])
		return dungeon
	if typeof(json.data) != TYPE_DICTIONARY:
		dungeon.errors.append("top level must be an object")
		return dungeon
	dungeon._read(json.data)
	return dungeon


func is_valid() -> bool:
	return errors.is_empty()


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## True for a wall, and for any cell outside the map.
func is_wall(cell: Vector2i) -> bool:
	return not in_bounds(cell) or walls.has(cell)


func is_exit(cell: Vector2i) -> bool:
	return exits.has(cell)


## Centre of a cell on the floor (y = 0).
func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * cell_size, 0.0, (cell.y + 0.5) * cell_size)


## The cell a world position stands in (outside the map gives a cell outside the map).
func world_to_cell(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / cell_size), floori(position.z / cell_size))


## Where the player stands on entering: the centre of the start cell.
func start_position() -> Vector3:
	return cell_to_world(start_cell)


## Index of the room a cell is in, or -1 (corridors are in no room).
func room_at(cell: Vector2i) -> int:
	for i in rooms.size():
		if (rooms[i]["rect"] as Rect2i).has_point(cell):
			return i
	return -1


## Floor cells reachable from the start by stepping north, south, east or west.
func reachable_cells() -> Dictionary[Vector2i, bool]:
	var seen: Dictionary[Vector2i, bool] = {start_cell: true}
	var queue: Array[Vector2i] = [start_cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if not is_wall(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen


func _read(data: Dictionary) -> void:
	id = StringName(str(data.get("id", "")))
	if id == &"":
		errors.append("id must not be empty")
	display_name = str(data.get("display_name", ""))
	if display_name == "":
		errors.append("display_name must not be empty")
	cell_size = _read_positive(data, "cell_size")
	wall_height = _read_positive(data, "wall_height")
	var facing := str(data.get("start_facing", ""))
	if not FACING_YAW.has(facing):
		errors.append("start_facing must be one of %s (got '%s')" % [FACING_YAW.keys(), facing])
	else:
		start_yaw = FACING_YAW[facing]
	if not _read_rows(data.get("rows")):
		return
	_read_rooms(data.get("rooms"))
	if not errors.is_empty():
		return
	var reachable := reachable_cells()
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if not is_wall(cell) and not reachable.has(cell):
				errors.append("floor cell %s cannot be reached from the start" % cell)
	if room_at(start_cell) == -1:
		errors.append("the start %s must be inside a room" % start_cell)
	for cell in exits:
		if room_at(cell) == -1:
			errors.append("exit %s must be inside a room" % cell)


func _read_positive(data: Dictionary, key: String) -> float:
	var value: Variant = data.get(key)
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value <= 0:
		errors.append("%s must be a number above 0" % key)
		return 0.0
	return float(value)


## Reads the rows. Returns false when the layout is too broken to check anything else.
func _read_rows(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		errors.append("rows must be a list of strings")
		return false
	var rows: Array = value
	height = rows.size()
	width = str(rows[0]).length()
	if width < 3 or height < 3:
		errors.append("the map must be at least 3x3 (got %dx%d)" % [width, height])
		return false
	var starts: Array[Vector2i] = []
	for y in height:
		var row := str(rows[y])
		if row.length() != width:
			errors.append("row %d has %d letters, row 0 has %d" % [y, row.length(), width])
			continue
		for x in width:
			var letter := row[x]
			var cell := Vector2i(x, y)
			if not LETTERS.has(letter):
				errors.append("row %d column %d: unknown letter '%s' (use %s)" % [y, x, letter, " ".join(LETTERS)])
				continue
			var border := x == 0 or y == 0 or x == width - 1 or y == height - 1
			if letter == WALL:
				walls[cell] = true
			elif border:
				errors.append("cell %s is on the border and must be a wall" % cell)
			if letter == START:
				starts.append(cell)
			elif letter == EXIT:
				exits.append(cell)
	if starts.size() != 1:
		errors.append("the map needs exactly one start 'S' (found %d)" % starts.size())
	else:
		start_cell = starts[0]
	if exits.is_empty():
		errors.append("the map needs at least one exit 'X'")
	return errors.is_empty()


func _read_rooms(value: Variant) -> void:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		errors.append("rooms must be a list with at least one room")
		return
	var raw_rooms: Array = value
	for i in raw_rooms.size():
		var raw: Variant = raw_rooms[i]
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("rooms[%d] must be an object" % i)
			continue
		var room_name := str(raw.get("name", ""))
		var rect_value: Variant = raw.get("rect")
		if room_name == "":
			errors.append("rooms[%d] needs a name" % i)
			continue
		if typeof(rect_value) != TYPE_ARRAY or (rect_value as Array).size() != 4:
			errors.append("room '%s' needs a rect [x, y, width, height]" % room_name)
			continue
		var parts: Array[int] = []
		for part: Variant in rect_value:
			parts.append(int(part) if typeof(part) in [TYPE_INT, TYPE_FLOAT] else -1)
		var rect := Rect2i(parts[0], parts[1], parts[2], parts[3])
		if rect.size.x < 1 or rect.size.y < 1 or rect.position.x < 1 or rect.position.y < 1 \
				or rect.end.x > width - 1 or rect.end.y > height - 1:
			errors.append("room '%s' rect %s must be inside the walls of the %dx%d map" % [room_name, rect, width, height])
			continue
		var has_floor := false
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				has_floor = has_floor or not is_wall(Vector2i(x, y))
		if not has_floor:
			errors.append("room '%s' has no floor" % room_name)
			continue
		for other in rooms:
			if (other["rect"] as Rect2i).intersects(rect):
				errors.append("room '%s' overlaps room '%s'" % [room_name, other["name"]])
		rooms.append({"name": room_name, "rect": rect})
