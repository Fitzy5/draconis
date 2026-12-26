class_name DungeonData
extends RefCounted
## Reads a dungeon layout file (data/dungeons/<id>.json) and answers questions about it: which cells
## are walls, where the player starts, which cells are exits, and how cells map to 3D positions.
## Read-only game data: never saved (saves keep only the dungeon id in DungeonState).
## Nothing in here touches a Node, so it is tested headless.
##
## Format (JSON):
##   {"id": same as the file name, "display_name": shown in the HUD,
##    "text": the story shown at the entrance before the player steps in (optional here; every place on the map has one),
##    "cell_size": metres per cell (> 0), "wall_height": metres (> 0),
##    "start_facing": "north" | "east" | "south" | "west" (where the player looks on entering),
##    "rooms": [{"name": String, "rect": [x, y, width, height]}, ...] (named areas, for the HUD and later tasks),
##    "rows": [height strings of width letters; row y, column x = cell (x, y)],
##    "encounters": optional [{"id": String, "cell": [x, y], "enemies": [enemy ids], "radius": metres}, ...]}
## The last fight may add "boss": {"card": card id} (4c.5.1): beating it gives that card and clears the
## dungeon for good. At most one encounter has it. The id is looked up in the catalog when the boss falls
## (GameState), not here.
## In a place with a chest the boss is "boss": true instead: the spell is in the chest.
## The puzzle (M28-T4, ROADMAP 4j.4), all optional, but switches, doors and a shortcut need a chest:
##    "look": one of LOOKS (what it is made of; "crypt" when missing), "size": "small" | "big",
##    "switches": [{"id": String, "cell": [x, y], "side": a facing (the wall it hangs on)}, ...],
##    "doors": [{"id": String, "cell": [x, y], "switches": [ids; the door opens when all of them are on]}, ...],
##    "chest": {"cell": [x, y], "card": card id},
##    "shortcut": {"cell": [x, y]} (a door that opens by hand, from the side that cannot be reached at first).
## Doors and the shortcut fill a floor cell between two walls. Letters: '#' wall, '.' floor, 'S' floor where the player starts (exactly one), 'X' exit floor (at least one).
## Cell (x, y) covers world x in [x, x+1) * cell_size and world z in [y, y+1) * cell_size, floor at y = 0:
## +x is east and +y (world +z) is south, as on the overworld.
## Rules checked on load: every row the same length; only known letters; the outer border is all wall (no way
## out of the map); one start, at least one exit; every floor cell reachable from the start; each room inside
## the map, at least one floor cell, no two rooms overlapping; the start and every exit inside a room.
## Encounters (M6-T2): enemies standing on a floor cell. Walking within `radius` metres of the cell centre
## starts the battle. Each id is unique and not empty; the cell is floor, not the start or an exit; there is at
## least one enemy id (checked against the units catalog by the data tests);
## radius is above 0 and below 1.5 cells; the zone may not reach the start (so entering never starts a fight).
## "round": optional [[x, y], ...], cells the enemies walk to in turn, starting and ending at their own (EnemyWatch). Each
## leg is straight along a row or column over free floor, and as clear of the start as the zone. A boss has none.
## The puzzle: _check_solvable walks it, so a place that loads can always be finished.

const WALL := "#"
const FLOOR := "."
const START := "S"
const EXIT := "X"
const LETTERS := [WALL, FLOOR, START, EXIT]
const DUNGEON_DIR := "res://data/dungeons"
## Yaw (radians, Godot's rotation.y) for each facing. Yaw 0 looks along -z, which is north here.
## Distance kept between an encounter zone and the start cell centre (metres): about a player's width.
const START_CLEARANCE := 1.0
const STEPS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const FACING_STEP: Dictionary[String, Vector2i] = {
	"north": Vector2i.UP, "west": Vector2i.LEFT, "south": Vector2i.DOWN, "east": Vector2i.RIGHT,
}
const LOOKS: Array[StringName] = [&"crypt", &"mine", &"cave", &"town_street", &"tower", &"camp", &"ruin", &"burnt_town"]
const SIZES: Array[StringName] = [&"small", &"big"]
const NO_CELL := Vector2i(-1, -1)
const FACING_YAW: Dictionary[String, float] = {
	"north": 0.0, "west": PI / 2.0, "south": PI, "east": -PI / 2.0,
}

var id: StringName = &""
var display_name: String = ""
var text: String = "" ## The story at the entrance.
var width: int = 0
var height: int = 0
var cell_size: float = 0.0
var wall_height: float = 0.0
var start_cell := Vector2i.ZERO
var start_yaw: float = 0.0
var walls: Dictionary[Vector2i, bool] = {} ## Wall cells (every cell not in here is floor).
var exits: Array[Vector2i] = []
var rooms: Array[Dictionary] = [] ## Each: {"name": String, "rect": Rect2i}
## Each: {"id": StringName, "cell": Vector2i, "enemies": Array[StringName], "radius": float}
## and, when the file has them, "round" (Array[Vector2i]), "army" (EnemyArmy) and "boss" ({"card": StringName}), in file order.
var encounters: Array[Dictionary] = []
var look: StringName = LOOKS[0]
var size: StringName = SIZES[0]
var switches: Array[Dictionary] = [] ## Each: {"id": StringName, "cell": Vector2i, "side": Vector2i}
var doors: Array[Dictionary] = [] ## Each: {"id": StringName, "cell": Vector2i, "switches": Array[StringName]}
var chest: Dictionary = {} ## {"cell": Vector2i, "card": StringName}, or empty.
var shortcut: Dictionary = {} ## {"cell": Vector2i, "inside": the cell it is opened from}, or empty.
var errors := PackedStringArray() ## Why the file could not be read. Empty when it is fine.


## File path of a dungeon id.
static func path_for(dungeon_id: StringName) -> String:
	return "%s/%s.json" % [DUNGEON_DIR, dungeon_id]


## The look of a dungeon, or empty when `dungeon_id` is not one (a region, the castle).
static func look_of(dungeon_id: StringName) -> StringName:
	if dungeon_id == &"" or not FileAccess.file_exists(path_for(dungeon_id)):
		return &""
	return load_file(path_for(dungeon_id)).look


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


## True when the wall on this side of a cell holds a switch.
func has_switch_on(cell: Vector2i, side: Vector2i) -> bool:
	return switches.any(func(entry: Dictionary) -> bool: return entry["cell"] == cell and entry["side"] == side)


## True for the cell of a door, the shortcut or the chest: nothing else may stand there.
func is_filled(cell: Vector2i) -> bool:
	return chest.get("cell") == cell or _is_doorway(cell)


## True on the side of the shortcut's door that it opens from. The door stands in the middle of its cell.
func is_inside_shortcut(position: Vector3) -> bool:
	if shortcut.is_empty():
		return false
	var inward: Vector2i = shortcut["inside"] - shortcut["cell"]
	return (position - cell_to_world(shortcut["cell"])).dot(Vector3(inward.x, 0.0, inward.y)) > 0.0


## Floor cells reachable from the start by stepping north, south, east or west, without entering a cell in `closed`.
## The chest can be walked up to, not through.
func reachable_cells(closed: Array[Vector2i] = []) -> Dictionary[Vector2i, bool]:
	var seen: Dictionary[Vector2i, bool] = {start_cell: true}
	var queue: Array[Vector2i] = [start_cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if chest.get("cell") == cell:
			continue
		for step in STEPS:
			var next := cell + step
			if not is_wall(next) and not seen.has(next) and not closed.has(next):
				seen[next] = true
				queue.append(next)
	return seen


## The shortest way from cell to cell in steps north, south, east or west, both ends included. Empty when there is none
## without entering a cell in `blocked`.
func find_path(from: Vector2i, to: Vector2i, blocked: Array[Vector2i] = []) -> Array[Vector2i]:
	var came_from: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var at := 0
	while at < queue.size() and not came_from.has(to):
		for step in STEPS:
			var next := queue[at] + step
			if not is_wall(next) and not blocked.has(next) and not came_from.has(next):
				came_from[next] = queue[at]
				queue.append(next)
		at += 1
	var path: Array[Vector2i] = []
	if came_from.has(to):
		path.append(to)
		while path[-1] != from:
			path.append(came_from[path[-1]])
		path.reverse()
	return path


## True when no wall and no cell in `closed` lies on the straight line between two points on the floor. With a `width` the
## same must hold for the lines along both sides of it.
func is_line_clear(from: Vector3, to: Vector3, closed: Array[Vector2i] = [], width := 0.0) -> bool:
	var a := Vector2(from.x, from.z) / cell_size
	var b := Vector2(to.x, to.z) / cell_size
	if width <= 0.0:
		return _is_ray_clear(a, b, closed)
	var side := (b - a).normalized().orthogonal() * (width / 2.0 / cell_size)
	return _is_ray_clear(a + side, b + side, closed) and _is_ray_clear(a - side, b - side, closed)


## Goes through the cells on the way in order. Points are in cells.
func _is_ray_clear(a: Vector2, b: Vector2, closed: Array[Vector2i]) -> bool:
	var cell := Vector2i(a.floor())
	var last := Vector2i(b.floor())
	var way := b - a
	var step := Vector2i(1 if way.x > 0.0 else -1, 1 if way.y > 0.0 else -1)
	# Share of the way (0 to 1) at which the next column and the next row begin, and from one to the next.
	var next_x := INF if way.x == 0.0 else (cell.x + maxi(step.x, 0) - a.x) / way.x
	var next_y := INF if way.y == 0.0 else (cell.y + maxi(step.y, 0) - a.y) / way.y
	for i in absi(last.x - cell.x) + absi(last.y - cell.y) + 1:
		if is_wall(cell) or closed.has(cell):
			return false
		if next_x < next_y:
			cell.x += step.x
			next_x += absf(1.0 / way.x)
		else:
			cell.y += step.y
			next_y += absf(1.0 / way.y) if way.y != 0.0 else INF
	return true


## The encounter with this id, or an empty Dictionary.
func get_encounter(encounter_id: StringName) -> Dictionary:
	for encounter in encounters:
		if encounter["id"] == encounter_id:
			return encounter
	return {}


## The encounter that is the dungeon's boss fight, or an empty Dictionary.
func get_boss() -> Dictionary:
	for encounter in encounters:
		if encounter.has("boss"):
			return encounter
	return {}


## Where an encounter's enemies stand: the centre of its cell on the floor (Vector3.ZERO when unknown).
func encounter_position(encounter_id: StringName) -> Vector3:
	var encounter := get_encounter(encounter_id)
	return cell_to_world(encounter["cell"]) if not encounter.is_empty() else Vector3.ZERO


func _read(data: Dictionary) -> void:
	id = StringName(str(data.get("id", "")))
	if id == &"":
		errors.append("id must not be empty")
	display_name = str(data.get("display_name", ""))
	if display_name == "":
		errors.append("display_name must not be empty")
	text = str(data.get("text", ""))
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
	_read_look(data)
	if not errors.is_empty():
		return
	_read_puzzle(data)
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
	_read_encounters(data.get("encounters", []))
	if errors.is_empty() and not chest.is_empty():
		_check_solvable()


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


func _read_encounters(value: Variant) -> void:
	if typeof(value) != TYPE_ARRAY:
		errors.append("encounters must be a list")
		return
	var raw_list: Array = value
	for i in raw_list.size():
		var raw: Variant = raw_list[i]
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("encounters[%d] must be an object" % i)
			continue
		var encounter_id := StringName(str(raw.get("id", "")))
		if encounter_id == &"":
			errors.append("encounters[%d] needs an id" % i)
			continue
		if not get_encounter(encounter_id).is_empty():
			errors.append("encounter '%s' is listed twice" % encounter_id)
			continue
		var cell_value: Variant = raw.get("cell")
		if typeof(cell_value) != TYPE_ARRAY or (cell_value as Array).size() != 2 \
				or typeof(cell_value[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(cell_value[1]) not in [TYPE_INT, TYPE_FLOAT]:
			errors.append("encounter '%s' needs a cell [x, y]" % encounter_id)
			continue
		var cell := Vector2i(int(cell_value[0]), int(cell_value[1]))
		if is_wall(cell):
			errors.append("encounter '%s' cell %s must be floor" % [encounter_id, cell])
			continue
		if cell == start_cell or is_exit(cell):
			errors.append("encounter '%s' cell %s must not be the start or an exit" % [encounter_id, cell])
			continue
		if is_filled(cell):
			errors.append("encounter '%s' cell %s holds a door or the chest" % [encounter_id, cell])
			continue
		var enemies_value: Variant = raw.get("enemies")
		var enemy_ids: Array[StringName] = []
		if typeof(enemies_value) == TYPE_ARRAY:
			for enemy: Variant in enemies_value:
				if typeof(enemy) in [TYPE_STRING, TYPE_STRING_NAME] and str(enemy) != "":
					enemy_ids.append(StringName(enemy))
				else:
					enemy_ids.clear()
					break
		if enemy_ids.is_empty():
			errors.append("encounter '%s' needs a list of enemy ids" % encounter_id)
			continue
		var radius_value: Variant = raw.get("radius")
		if typeof(radius_value) not in [TYPE_INT, TYPE_FLOAT] or radius_value <= 0 \
				or radius_value >= cell_size * 1.5:
			errors.append("encounter '%s' radius must be above 0 and below %.2f" % [encounter_id, cell_size * 1.5])
			continue
		var radius := float(radius_value)
		if cell_to_world(cell).distance_to(start_position()) < radius + START_CLEARANCE:
			errors.append("encounter '%s' zone reaches the start" % encounter_id)
			continue
		var encounter := {"id": encounter_id, "cell": cell, "enemies": enemy_ids, "radius": radius}
		if raw.has(EnemyArmy.KEY):
			var problem := EnemyArmy.check(raw[EnemyArmy.KEY])
			if not problem.is_empty():
				errors.append("encounter '%s': %s" % [encounter_id, problem])
				continue
			encounter[EnemyArmy.KEY] = raw[EnemyArmy.KEY]
		if raw.has("boss"):
			_read_boss(raw["boss"], encounter)
		if raw.has("round"):
			_read_round(raw["round"], encounter)
		encounters.append(encounter)


## Checks an encounter's "round" and puts it into `encounter`; problems go to `errors`.
func _read_round(value: Variant, encounter: Dictionary) -> void:
	var where := "encounter '%s': 'round'" % encounter["id"]
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty() or encounter.has("boss"):
		errors.append("%s must be a list of cells [x, y], and a boss has none" % where)
		return
	var cells: Array[Vector2i] = []
	for raw: Variant in value:
		if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 2 \
				or (raw as Array).any(func(part: Variant) -> bool: return typeof(part) not in [TYPE_INT, TYPE_FLOAT]):
			errors.append("%s must be a list of cells [x, y]" % where)
			return
		cells.append(Vector2i(int(raw[0]), int(raw[1])))
	var from: Vector2i = encounter["cell"]
	for to: Vector2i in cells + [encounter["cell"]]:
		if to == from or (to.x != from.x and to.y != from.y):
			errors.append("%s must go along a row or a column from %s to %s" % [where, from, to])
			return
		while from != to:
			from += (to - from).sign()
			if is_wall(from) or is_exit(from) or is_filled(from) \
					or cell_to_world(from).distance_to(start_position()) < encounter["radius"] + START_CLEARANCE:
				errors.append("%s crosses %s, which is not free floor or too close to the start" % [where, from])
				return
	encounter["round"] = cells


## Checks an encounter's "boss" value and puts it into `encounter`; problems go to `errors`.
func _read_boss(value: Variant, encounter: Dictionary) -> void:
	if not get_boss().is_empty():
		errors.append("encounter '%s': '%s' is already the boss" % [encounter["id"], get_boss()["id"]])
		return
	if not chest.is_empty():
		if typeof(value) != TYPE_BOOL or not value:
			errors.append("encounter '%s': 'boss' must be true, the ability card is in the chest" % encounter["id"])
			return
		encounter["boss"] = {}
		return
	var card: Variant = (value as Dictionary).get("card") if typeof(value) == TYPE_DICTIONARY else null
	if typeof(card) != TYPE_STRING or card == "":
		errors.append("encounter '%s': 'boss' needs a 'card' id" % encounter["id"])
		return
	encounter["boss"] = {"card": StringName(card)}


func _read_look(data: Dictionary) -> void:
	look = StringName(str(data.get("look", look)))
	if not LOOKS.has(look):
		errors.append("look must be one of %s (got '%s')" % [LOOKS, look])
	size = StringName(str(data.get("size", size)))
	if not SIZES.has(size):
		errors.append("size must be one of %s (got '%s')" % [SIZES, size])


## Reads switches, doors, chest and shortcut.
func _read_puzzle(data: Dictionary) -> void:
	for raw in _read_entries(data, "switches"):
		var where := "switch '%s'" % raw["id"]
		var cell := _read_puzzle_cell(raw, where)
		var side: Vector2i = FACING_STEP.get(str(raw.get("side", "")), Vector2i.ZERO)
		if side == Vector2i.ZERO or (cell != NO_CELL and not is_wall(cell + side)):
			errors.append("%s needs a 'side' with a wall: one of %s" % [where, FACING_STEP.keys()])
		elif cell != NO_CELL and has_switch_on(cell, side):
			errors.append("%s hangs on another switch" % where)
		switches.append({"id": StringName(raw["id"]), "cell": cell, "side": side})
	for raw in _read_entries(data, "doors"):
		var where := "door '%s'" % raw["id"]
		var opened_by: Array[StringName] = []
		var ids: Variant = raw.get("switches")
		for switch_id: Variant in ids if typeof(ids) == TYPE_ARRAY else []:
			if not switches.any(func(entry: Dictionary) -> bool: return entry["id"] == StringName(str(switch_id))):
				errors.append("%s: unknown switch '%s'" % [where, switch_id])
			opened_by.append(StringName(str(switch_id)))
		if opened_by.is_empty():
			errors.append("%s needs a list of 'switches' that open it" % where)
		doors.append({"id": StringName(raw["id"]), "cell": _read_doorway(raw, where), "switches": opened_by})
	if data.has("shortcut"):
		if typeof(data["shortcut"]) == TYPE_DICTIONARY:
			shortcut = {"cell": _read_doorway(data["shortcut"], "the shortcut"), "inside": NO_CELL}
		else:
			errors.append("shortcut must be an object")
	if data.has("chest"):
		var raw_chest: Dictionary = data["chest"] if typeof(data["chest"]) == TYPE_DICTIONARY else {}
		var card: Variant = raw_chest.get("card")
		if typeof(card) != TYPE_STRING or card == "":
			errors.append("the chest needs a 'card' id")
		else:
			chest = {"cell": _read_puzzle_cell(raw_chest, "the chest"), "card": StringName(card)}
	elif not switches.is_empty() or not doors.is_empty() or not shortcut.is_empty():
		errors.append("switches, doors and a shortcut need a 'chest'")
	for entry in switches:
		if is_filled(entry["cell"]):
			errors.append("switch '%s' is in the cell of a door or the chest" % entry["id"])


## The objects of a list, each with an id of its own.
func _read_entries(data: Dictionary, key: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if typeof(data.get(key, [])) != TYPE_ARRAY:
		errors.append("%s must be a list" % key)
		return entries
	var ids := {}
	for raw: Variant in data.get(key, []):
		if typeof(raw) != TYPE_DICTIONARY or str(raw.get("id", "")) == "" or ids.has(raw["id"]):
			errors.append("every entry of %s must be an object with an id of its own" % key)
			continue
		ids[raw["id"]] = true
		entries.append(raw)
	return entries


## The "cell" of a part of the puzzle: free floor, not the start or an exit. NO_CELL (with an error) otherwise.
func _read_puzzle_cell(raw: Dictionary, where: String) -> Vector2i:
	var value: Variant = raw.get("cell")
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2 \
			or typeof(value[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(value[1]) not in [TYPE_INT, TYPE_FLOAT]:
		errors.append("%s needs a cell [x, y]" % where)
		return NO_CELL
	var cell := Vector2i(int(value[0]), int(value[1]))
	if is_wall(cell) or cell == start_cell or is_exit(cell) or is_filled(cell):
		errors.append("%s cell %s must be free floor, not the start or an exit" % [where, cell])
		return NO_CELL
	return cell


## A cell that a door closes: floor on two opposite sides, wall on the other two.
func _read_doorway(raw: Dictionary, where: String) -> Vector2i:
	var cell := _read_puzzle_cell(raw, where)
	if cell == NO_CELL:
		return cell
	var across := is_wall(cell + Vector2i.LEFT)
	if is_wall(cell + Vector2i.RIGHT) != across or is_wall(cell + Vector2i.UP) == across \
			or is_wall(cell + Vector2i.DOWN) == across:
		errors.append("%s cell %s must lie between two walls" % [where, cell])
		return NO_CELL
	return cell


func _is_doorway(cell: Vector2i) -> bool:
	return shortcut.get("cell") == cell or doors.any(func(door: Dictionary) -> bool: return door["cell"] == cell)


## Plays the puzzle: from the start with everything closed, uses every switch it can walk to, until nothing new opens.
## Also finds the inside of the shortcut.
func _check_solvable() -> void:
	var closed: Array[Vector2i] = []
	for door in doors:
		closed.append(door["cell"])
	if not shortcut.is_empty():
		closed.append(shortcut["cell"])
	var reached := reachable_cells(closed)
	if reached.has(chest["cell"]):
		errors.append("the chest must be behind a door")
	if not shortcut.is_empty():
		var beyond: Array[Vector2i] = []
		for step in STEPS:
			var next: Vector2i = shortcut["cell"] + step
			if not is_wall(next) and not reached.has(next):
				beyond.append(next)
		if beyond.size() != 1:
			errors.append("the shortcut must join the way in with a part that is closed at first")
			return
		shortcut["inside"] = beyond[0]
	var used: Dictionary[StringName, bool] = {}
	var changed := true
	while changed:
		changed = false
		for entry in switches:
			if reached.has(entry["cell"]):
				used[entry["id"]] = true
		for door in doors:
			if closed.has(door["cell"]) and (door["switches"] as Array).all(func(id: StringName) -> bool: return used.has(id)):
				closed.erase(door["cell"])
				changed = true
		reached = reachable_cells(closed)
	for entry in switches:
		if not used.has(entry["id"]):
			errors.append("switch '%s' can never be reached" % entry["id"])
		if not doors.any(func(door: Dictionary) -> bool: return entry["id"] in door["switches"]):
			errors.append("switch '%s' opens nothing" % entry["id"])
	if not reached.has(chest["cell"]):
		errors.append("the chest can never be reached")
	if not shortcut.is_empty() and not reached.has(shortcut["inside"]):
		errors.append("the shortcut can never be opened")
