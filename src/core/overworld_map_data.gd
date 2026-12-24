class_name OverworldMapData
extends RefCounted
## Reads an overworld map file (data/maps/*.json) and fills an OverworldState from it.
## Format (JSON): {"id", "width", "height", "legend": {letter: terrain id}, "party_start": [x, y],
## optional "start_resources": {resource id: amount >= 0} (what a new game starts with),
## "rows": [height strings of width letters; row y, column x = tile (x, y)],
## "objects": [{"type": object type, "tile": [x, y], ...the fields OverworldState.add_object wants}]}.
## Free movement (M13-T1): each object may add "pos": [x, y] (floats in world units, inside its tile: tile (x, y) covers x..x+1, y..y+1)
## and the map may add "party_start_pos": [x, y] (inside the party_start tile). A missing "pos" is the
## centre of the tile.
## Regions (4c.4, M16-T1): "regions": [{"letter", "id": one of Ids.REGIONS, "name"}] and "region_rows": height strings
## of width region letters. Both or neither; with them, every tile has a region.
## A save (M7-T1) stores the map by its id and reloads it from path_for(id), so the file name must be
## "<id>.json" in data/maps. Saved map objects use the same object format (read_object()).
## Nothing in here touches a Node, so it is tested headless.

const MAP_DIR := "res://data/maps"

var id: StringName = &""
var width: int = 0
var height: int = 0
var terrain: Dictionary[Vector2i, StringName] = {}
var party_start := Vector2i.ZERO
var party_start_pos := Vector2.ZERO ## Float start point; the centre of party_start when the file has none.
var start_resources: Dictionary[StringName, int] = {} ## Optional: resources the party starts with.
var objects: Array[Dictionary] = [] ## Each: {"type": StringName, "tile": Vector2i, ...fields}
var regions: Dictionary[Vector2i, StringName] = {} ## Tile -> region id. Empty when the file has no regions.
var region_names: Dictionary[StringName, String] = {} ## Region id -> the name shown on entering it.
var errors := PackedStringArray() ## Why the file could not be read. Empty when it is fine.


## File path of a map id.
static func path_for(map_id: StringName) -> String:
	return "%s/%s.json" % [MAP_DIR, map_id]


## Reads a map file. Check is_valid() afterwards: a bad file never crashes, it fills `errors`.
static func load_file(path: String) -> OverworldMapData:
	if not FileAccess.file_exists(path):
		var missing := OverworldMapData.new()
		missing.errors.append("%s: file not found" % path)
		return missing
	var map_data := parse(FileAccess.get_file_as_string(path))
	for i in map_data.errors.size():
		map_data.errors[i] = "%s: %s" % [path, map_data.errors[i]]
	return map_data


static func parse(json_text: String) -> OverworldMapData:
	var map_data := OverworldMapData.new()
	var json := JSON.new()
	if json.parse(json_text) != OK:
		map_data.errors.append("invalid JSON (line %d): %s" % [json.get_error_line(), json.get_error_message()])
		return map_data
	if typeof(json.data) != TYPE_DICTIONARY:
		map_data.errors.append("top level must be an object")
		return map_data
	map_data._read(json.data)
	return map_data


func is_valid() -> bool:
	return errors.is_empty()


## Builds the map and objects in `state`, records the map id in it and puts the party on party_start_pos.
## Returns false (and changes nothing it can avoid) when the file was invalid or the state refuses it.
func apply_to(state: OverworldState, rules: RulesConfig) -> bool:
	if not is_valid():
		push_error("OverworldMapData.apply_to: map has errors: %s" % "; ".join(errors))
		return false
	if not state.setup_map(width, height, terrain, rules):
		return false
	state.map_id = id
	state.regions = regions.duplicate()
	state.region_names = region_names.duplicate()
	if not state.place_party_at(party_start_pos):
		return false
	for entry in objects:
		var fields := entry.duplicate()
		var object_type: StringName = fields["type"]
		var tile: Vector2i = fields["tile"]
		fields.erase("type")
		fields.erase("tile")
		if state.add_object(object_type, tile, fields) == -1:
			return false
	return true


func _read(data: Dictionary) -> void:
	id = StringName(str(data.get("id", "")))
	width = int(data.get("width", 0)) if typeof(data.get("width")) in [TYPE_INT, TYPE_FLOAT] else 0
	height = int(data.get("height", 0)) if typeof(data.get("height")) in [TYPE_INT, TYPE_FLOAT] else 0
	if width < 1 or height < 1:
		errors.append("width and height must be at least 1")
		return
	var legend: Dictionary = data.get("legend", {}) if typeof(data.get("legend")) == TYPE_DICTIONARY else {}
	for letter: String in legend:
		if letter.length() != 1:
			errors.append("legend key '%s' must be one letter" % letter)
		elif not Ids.TERRAINS.has(StringName(str(legend[letter]))):
			errors.append("legend '%s' names unknown terrain '%s'" % [letter, legend[letter]])
	var rows: Array = data.get("rows", []) if typeof(data.get("rows")) == TYPE_ARRAY else []
	if rows.size() != height:
		errors.append("rows has %d entries, height is %d" % [rows.size(), height])
		return
	for y in height:
		var row := str(rows[y])
		if row.length() != width:
			errors.append("row %d has %d letters, width is %d" % [y, row.length(), width])
			continue
		for x in width:
			var letter := row[x]
			if not legend.has(letter):
				errors.append("row %d column %d: letter '%s' is not in the legend" % [y, x, letter])
			else:
				terrain[Vector2i(x, y)] = StringName(str(legend[letter]))
	var start: Variant = _read_tile(data.get("party_start"))
	if start == null:
		errors.append("party_start must be [x, y]")
	else:
		party_start = start
		party_start_pos = OverworldState.tile_centre(start)
		if data.has("party_start_pos"):
			var start_pos: Variant = read_point(data["party_start_pos"])
			if start_pos == null or OverworldState.tile_of(start_pos) != start:
				errors.append("party_start_pos must be [x, y] inside the party_start tile %s" % start)
			else:
				party_start_pos = start_pos
	var raw_start: Variant = data.get("start_resources", {})
	if typeof(raw_start) != TYPE_DICTIONARY:
		errors.append("start_resources must be an object")
	else:
		for key: String in raw_start:
			var amount: Variant = raw_start[key]
			if not Ids.RESOURCES.has(StringName(key)):
				errors.append("start_resources has unknown resource '%s'" % key)
			elif typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or amount < 0 or amount != floorf(amount):
				errors.append("start_resources '%s' must be a whole number of at least 0" % key)
			else:
				start_resources[StringName(key)] = int(amount)
	if data.has("regions") or data.has("region_rows"):
		_read_regions(data)
	var raw_objects: Array = data.get("objects", []) if typeof(data.get("objects")) == TYPE_ARRAY else []
	for i in raw_objects.size():
		if typeof(raw_objects[i]) != TYPE_DICTIONARY:
			errors.append("objects[%d] must be an object" % i)
			continue
		var entry: Variant = read_object(raw_objects[i])
		if entry == null:
			errors.append("objects[%d] needs a tile [x, y]" % i)
			continue
		objects.append(entry)


## Fills `regions` and `region_names` from "regions" and "region_rows"; problems go to `errors`.
func _read_regions(data: Dictionary) -> void:
	var raw_regions: Variant = data.get("regions")
	var rows: Variant = data.get("region_rows")
	if typeof(raw_regions) != TYPE_ARRAY or typeof(rows) != TYPE_ARRAY:
		errors.append("regions and region_rows must both be lists")
		return
	var ids_by_letter: Dictionary[String, StringName] = {}
	for i in (raw_regions as Array).size():
		if typeof(raw_regions[i]) != TYPE_DICTIONARY:
			errors.append("regions[%d] must be an object" % i)
			continue
		var raw: Dictionary = raw_regions[i]
		var letter := str(raw.get("letter", ""))
		var region_id := StringName(str(raw.get("id", "")))
		var region_name := str(raw.get("name", ""))
		if letter.length() != 1 or ids_by_letter.has(letter):
			errors.append("regions[%d]: letter '%s' must be one letter no other region has" % [i, letter])
		elif not Ids.REGIONS.has(region_id) or region_names.has(region_id):
			errors.append("regions[%d]: '%s' is unknown or listed twice" % [i, region_id])
		elif region_name.is_empty():
			errors.append("regions[%d]: '%s' needs a name" % [i, region_id])
		else:
			ids_by_letter[letter] = region_id
			region_names[region_id] = region_name
	if (rows as Array).size() != height:
		errors.append("region_rows has %d entries, height is %d" % [rows.size(), height])
		return
	for y in height:
		var row := str(rows[y])
		if row.length() != width:
			errors.append("region row %d has %d letters, width is %d" % [y, row.length(), width])
			continue
		for x in width:
			if not ids_by_letter.has(row[x]):
				errors.append("region row %d column %d: letter '%s' is not a region" % [y, x, row[x]])
			else:
				regions[Vector2i(x, y)] = ids_by_letter[row[x]]


## One map object as written in a map file (or a save) -> the entry OverworldState keeps:
## "type" and "resource" become StringName, "tile" a Vector2i, "pos" a Vector2, whole numbers ints (JSON numbers are floats)
## and "enemies" an Array of StringName; other fields are copied. Returns null when there is no tile [x, y].
## The fields are checked later, by OverworldState.add_object / restore_object.
static func read_object(raw: Dictionary) -> Variant:
	var tile: Variant = _read_tile(raw.get("tile"))
	if tile == null:
		return null
	var entry: Dictionary = {}
	for key: String in raw:
		var value: Variant = raw[key]
		if typeof(value) == TYPE_FLOAT and value == floorf(value):
			value = int(value) # JSON numbers are floats; amounts are ints
		entry[key] = value
	entry["type"] = StringName(str(raw.get("type", "")))
	entry["tile"] = tile
	if typeof(entry.get("resource")) == TYPE_STRING:
		entry["resource"] = StringName(entry["resource"])
	if raw.has("pos"):
		var pos: Variant = read_point(raw["pos"])
		if pos != null:
			entry["pos"] = pos # else left as written: OverworldState.add_object refuses it
	if typeof(entry.get("enemies")) == TYPE_ARRAY:
		var enemy_ids: Array = []
		for enemy_id in entry["enemies"]:
			enemy_ids.append(StringName(str(enemy_id)))
		entry["enemies"] = enemy_ids
	return entry


## [x, y] -> Vector2 (floats kept), or null when it is not two finite numbers.
static func read_point(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		return null
	for part: Variant in value:
		if typeof(part) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(part)):
			return null
	return Vector2(float(value[0]), float(value[1]))


## [x, y] -> Vector2i, or null when it is not two numbers.
static func _read_tile(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		return null
	for part: Variant in value:
		if typeof(part) not in [TYPE_INT, TYPE_FLOAT]:
			return null
	return Vector2i(int(value[0]), int(value[1]))
