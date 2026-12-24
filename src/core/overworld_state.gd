class_name OverworldState
extends RefCounted
## The overworld: terrain map, map objects, party position, stamina, day and resources.
## Part of GameState (saved). The overworld scene reads it and sends moves; it never edits it.
##
## Free movement (ROADMAP 4b.4.10): `party_pos` is a float point (world units, tile (x, y) covers x..x+1,
## y..y+1) and every object has a float position inside its tile. `preview_path_to` and `move_party_to` walk a
## straight-line path from `nav` (OverworldNav): cost = length x terrain cost (RulesConfig.move_costs; terrain
## without a cost is impassable), around object circles except the clicked one, stopped where it enters an enemy
## group's zone, and cut at the last point today's stamina pays for. Walking onto a resource pile collects it.
## End Day: each creature stack of the army eats food_per_stack_per_day (in army order while food lasts). Stacks that
## get none go hungry, which costs nothing: running out of food never costs troops (4c.5.3) [PLACEHOLDER]. Then the
## day number goes up and stamina is set to the army's daily amount (OverworldNav.daily_stamina; unused is lost).
## Map format: OverworldMapData.

# Event types in ActionResult.events. Views must ignore types they don't know.
## The party stopped on a map object. {"type", "object_id": int, "object_type": StringName, "tile": Vector2i}
const EVENT_OBJECT_REACHED := &"object_reached"
## A resource pile was collected and removed.
## {"type", "object_id": int, "resource": StringName, "amount": int, "total": int}
const EVENT_RESOURCE_COLLECTED := &"resource_collected"
## End Day food. {"type", "eaten": int, "food_left": int, "hungry_stacks": Array[StringName] (unit type ids)}
const EVENT_FOOD_EATEN := &"food_eaten"
## A new day began. {"type", "day": int, "stamina": int}
const EVENT_DAY_STARTED := &"day_started"
## The party walked a free path.
## {"type", "from": Vector2, "to": Vector2, "path": PackedVector2Array (walked, from first), "cost": float,
##  "stamina_left": float}
const EVENT_PARTY_MOVED := &"party_moved"
## The move stopped short for lack of stamina. {"type", "stopped_at": Vector2, "target": Vector2,
## "stamina_left": float}
const EVENT_MOVE_STOPPED := &"move_stopped"
## The path entered an enemy group's zone and stopped there (the battle starts).
## {"type", "object_id": int, "point": Vector2}
const EVENT_ENEMY_ZONE_ENTERED := &"enemy_zone_entered"

const _EPSILON := 0.000001
const _VISIT_STEP := 0.25 ## World units between the points of a walk that are checked for a new region.

## Id of the map file the terrain came from (OverworldMapData.apply_to sets it). A save stores the map by
## this id and rebuilds terrain and grid from the file on load (M7-T1). Empty for a map built by hand.
var map_id: StringName = &""
var grid: Grid ## Size and impassable tiles, built from terrain. null until setup_map.
var nav: OverworldNav ## Cost field and paths, built from terrain by setup_map. null until then. Not saved.
var _nav_rules: RulesConfig ## The rules setup_map was given (enemy zone radius).
var terrain: Dictionary[Vector2i, StringName] = {} ## Tile -> one of Ids.TERRAINS.
## Tile -> region id (Ids.REGIONS), from the map file, set by OverworldMapData.apply_to. Empty when the map has none.
## Not saved, like the terrain.
var regions: Dictionary[Vector2i, StringName] = {}
## Regions the party has set foot in, in that order, also when it only walked through. For the story moments (4d.3).
var visited_regions: Array[StringName] = []
var region_names: Dictionary[StringName, String] = {} ## Region id -> name shown on entering it. Not saved.
## Map objects by object id (ids start at 1). Each: {"type": one of Ids.MAP_OBJECT_TYPES, "tile": Vector2i,
## ...type fields}. resource_pile: "resource", "amount". enemy_group: "enemies" (Array of unit type ids: the
## figures shown), optional "army" (its real size, EnemyArmy). dungeon_entrance: "dungeon_id".
## card_pickup: "card_id". town: none. gear_chest: "gear_id". red_castle: "enemies" and "army" as in enemy_group.
## An enemy_group that guards a pass (4c.4) also has "guard" (its name on the map, "g1") and, on the last stretch,
## "stretch" (1 for the first guard, going up).
## Add objects with add_object so they are checked.
var objects: Dictionary[int, Dictionary] = {}
## Float position of each object in `objects`, inside its tile (the tile centre unless given). Kept apart
## from the object entries; add_object / remove_object keep both in step.
var object_positions: Dictionary[int, Vector2] = {}
var party_pos := Vector2(0.5, 0.5) ## World units; get_party_tile() is the tile under it.
var stamina: float = 0.0
var day: int = 1
var resources: Dictionary[StringName, int] = {} ## Ids.RESOURCES -> amount. Every resource is listed.


func _init() -> void:
	for resource: StringName in Ids.RESOURCES:
		resources[resource] = 0


## Builds the map from terrain. Every tile of width x height must have a known terrain and no tile may
## be outside it. The cost field (`nav`) comes from rules.move_costs and the free movement numbers.
## Clears the map objects (they belong to the old map). Party position, stamina, day and resources are
## left as they are.
## Returns false (and changes nothing) when the map or rules are invalid.
func setup_map(map_width: int, map_height: int, tiles: Dictionary[Vector2i, StringName], rules: RulesConfig) -> bool:
	if rules == null:
		push_error("OverworldState.setup_map: needs a RulesConfig")
		return false
	if map_width < 1 or map_height < 1:
		push_error("OverworldState.setup_map: map must be at least 1x1 (got %dx%d)" % [map_width, map_height])
		return false
	for tile: Vector2i in tiles:
		if tile.x < 0 or tile.y < 0 or tile.x >= map_width or tile.y >= map_height:
			push_error("OverworldState.setup_map: tile %s is outside the %dx%d map" % [tile, map_width, map_height])
			return false
		if not Ids.TERRAINS.has(tiles[tile]):
			push_error("OverworldState.setup_map: tile %s has unknown terrain '%s'" % [tile, tiles[tile]])
			return false
	for y in map_height:
		for x in map_width:
			if not tiles.has(Vector2i(x, y)):
				push_error("OverworldState.setup_map: tile %s has no terrain" % Vector2i(x, y))
				return false
	var new_nav := OverworldNav.new()
	if not new_nav.setup(Vector2i(map_width, map_height), tiles, rules):
		return false
	nav = new_nav
	_nav_rules = rules
	grid = Grid.new(map_width, map_height)
	terrain = tiles.duplicate()
	regions.clear()
	region_names.clear()
	visited_regions.clear()
	for tile: Vector2i in terrain:
		if not rules.is_passable(terrain[tile]):
			grid.set_blocked(tile, true)
	clear_objects()
	return true


## True for a tile inside the map whose terrain can be walked on.
func is_passable(tile: Vector2i) -> bool:
	return grid != null and not grid.is_blocked(tile)


## The region a tile belongs to, or &"" (off the map, or a map without regions).
func region_at(tile: Vector2i) -> StringName:
	return regions.get(tile, &"")


## Puts the party on the centre of a tile (return from a dungeon). The tile must be passable.
func place_party(tile: Vector2i) -> bool:
	if not is_passable(tile):
		push_error("OverworldState.place_party: tile %s is not passable" % tile)
		return false
	party_pos = tile_centre(tile)
	mark_region_visited(party_pos)
	return true


## Puts the party on a float point (new game, load). The point must be on passable terrain of the map.
func place_party_at(point: Vector2) -> bool:
	if nav == null or nav.cost_at(point) < 0.0:
		push_error("OverworldState.place_party_at: %s is not on passable terrain of the map" % point)
		return false
	party_pos = point
	mark_region_visited(party_pos)
	return true


## Records the region a point is in as visited, if it is in one.
func mark_region_visited(point: Vector2) -> void:
	var region := region_at(tile_of(point))
	if region != &"" and not visited_regions.has(region):
		visited_regions.append(region)


## The tile the party stands on.
func get_party_tile() -> Vector2i:
	return tile_of(party_pos)


## Centre of a tile in world units.
static func tile_centre(tile: Vector2i) -> Vector2:
	return Vector2(tile) + Vector2(0.5, 0.5)


## The tile a point is on.
static func tile_of(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x), floori(point.y))


## Adds a map object on a passable tile with no other object. `fields` are the type fields listed at
## `objects`, plus an optional "pos" (Vector2 inside the tile; the tile centre when missing).
## Returns the new object id, or -1 (and adds nothing) when anything is invalid.
func add_object(object_type: StringName, tile: Vector2i, fields: Dictionary = {}) -> int:
	var object_id := 1
	for existing_id: int in objects:
		object_id = maxi(object_id, existing_id + 1)
	return object_id if restore_object(object_id, object_type, tile, fields) else -1


## Puts back a map object under a known id (loading a save, M7-T1), with the same checks as add_object.
## Returns false (and adds nothing) when the id is below 1 or taken, or anything else is invalid.
func restore_object(object_id: int, object_type: StringName, tile: Vector2i, fields: Dictionary = {}) -> bool:
	if object_id < 1 or objects.has(object_id):
		push_error("OverworldState.restore_object: object id %d is below 1 or taken" % object_id)
		return false
	if not Ids.MAP_OBJECT_TYPES.has(object_type):
		push_error("OverworldState.add_object: unknown object type '%s'" % object_type)
		return false
	if not is_passable(tile):
		push_error("OverworldState.add_object: tile %s is not passable" % tile)
		return false
	if get_object_at(tile) != -1:
		push_error("OverworldState.add_object: tile %s already has object %d" % [tile, get_object_at(tile)])
		return false
	var problem := check_object_fields(object_type, fields)
	if problem == "" and fields.has("pos"):
		if typeof(fields["pos"]) != TYPE_VECTOR2 or tile_of(fields["pos"]) != tile:
			problem = "'pos' must be a Vector2 inside tile %s (got %s)" % [tile, fields["pos"]]
	if problem != "":
		push_error("OverworldState.add_object: %s %s" % [object_type, problem])
		return false
	var entry := fields.duplicate(true)
	entry["type"] = object_type
	entry["tile"] = tile
	entry.erase("pos")
	objects[object_id] = entry
	object_positions[object_id] = fields.get("pos", tile_centre(tile))
	return true


## Removes every map object (a new map, or a save putting back its own objects).
func clear_objects() -> void:
	objects.clear()
	object_positions.clear()


## The float position of an object, or Vector2.INF when there is no such object.
func get_object_pos(object_id: int) -> Vector2:
	return object_positions[object_id] if objects.has(object_id) else Vector2.INF


## The free path to a point and what it costs, for the path preview (M13-T2):
## {"target": Vector2 (the point, or the clicked object's pos), "object_id": the object clicked (the point
##  is within object_radius of its pos; the nearest one) or -1,
##  "path": PackedVector2Array (party_pos first; stopped at the first enemy zone it enters; empty when
##  there is no path), "cost": float (the whole path),
##  "affordable": PackedVector2Array (the path cut at the last point today's stamina pays for),
##  "affordable_cost": float, "zone_object_id": the enemy group whose zone stops the path, or -1}.
## Paths go around every object circle except the clicked object's.
func preview_path_to(point: Vector2) -> Dictionary:
	var preview := {"target": point, "object_id": -1, "path": PackedVector2Array(), "cost": 0.0,
		"affordable": PackedVector2Array(), "affordable_cost": 0.0, "zone_object_id": -1}
	if nav == null:
		push_error("OverworldState.preview_path_to: no map")
		return preview
	var target_id := object_near(point, nav.object_radius)
	var target := point
	if target_id != -1:
		target = object_positions[target_id]
	preview["target"] = target
	preview["object_id"] = target_id
	var obstacles := PackedVector2Array()
	var zone_ids: Array[int] = []
	var zones := PackedVector2Array()
	for object_id: int in objects:
		var pos: Vector2 = object_positions[object_id]
		if object_id != target_id:
			obstacles.append(pos)
		if objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			zone_ids.append(object_id)
			zones.append(pos)
	var path := nav.find_path(party_pos, target, obstacles)
	if path.is_empty():
		return preview
	var stop := nav.stop_at_zone(path, zones, _nav_rules)
	path = stop["path"]
	preview["path"] = path
	preview["cost"] = nav.path_cost(path)
	preview["zone_object_id"] = zone_ids[stop["index"]] if stop["index"] != -1 else -1
	var affordable := nav.cut_path(path, stamina)
	preview["affordable"] = affordable
	preview["affordable_cost"] = nav.path_cost(affordable)
	return preview


## Walks the party toward a point along preview_path_to's path, spending stamina, and stops at the last
## affordable point, where the path enters an enemy zone, or on the target. Clicking an object walks onto it:
## object_reached follows (a resource pile is then collected). Events: party_moved, then move_stopped (cut
## for stamina), enemy_zone_entered (the battle starts), or object_reached (+ resource_collected).
## Fails and changes nothing when the point is where the party stands (ERR_INVALID_ACTION), has no path
## (ERR_TILE_UNREACHABLE), or the stamina left pays for no distance (ERR_NOT_ENOUGH_STAMINA).
func move_party_to(point: Vector2) -> ActionResult:
	if nav == null:
		push_error("OverworldState.move_party_to: no map")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var preview := preview_path_to(point)
	var path: PackedVector2Array = preview["path"]
	if path.is_empty():
		return ActionResult.failure(ActionResult.ERR_TILE_UNREACHABLE)
	if path.size() < 2:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var walked: PackedVector2Array = preview["affordable"]
	if walked.size() < 2:
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_STAMINA)
	var cost: float = preview["affordable_cost"]
	var from := party_pos
	stamina = _tidy(stamina - cost)
	party_pos = walked[walked.size() - 1]
	_visit_regions_along(walked)
	var events: Array[Dictionary] = [{"type": EVENT_PARTY_MOVED, "from": from, "to": party_pos, "path": walked,
		"cost": cost, "stamina_left": stamina}]
	if walked.size() < path.size() or walked[walked.size() - 1].distance_to(path[path.size() - 1]) > _EPSILON:
		events.append({"type": EVENT_MOVE_STOPPED, "stopped_at": party_pos, "target": preview["target"],
			"stamina_left": stamina})
	elif preview["zone_object_id"] != -1:
		events.append({"type": EVENT_ENEMY_ZONE_ENTERED, "object_id": preview["zone_object_id"],
			"point": party_pos})
	elif preview["object_id"] != -1:
		var object_id: int = preview["object_id"]
		var object_type: StringName = objects[object_id]["type"]
		events.append({"type": EVENT_OBJECT_REACHED, "object_id": object_id, "object_type": object_type,
			"tile": get_party_tile()})
		if object_type == Ids.OBJECT_RESOURCE_PILE:
			events.append_array(pick_up(object_id).events)
	return ActionResult.success(events)


func _visit_regions_along(path: PackedVector2Array) -> void:
	for i in range(1, path.size()):
		var steps := ceili(path[i - 1].distance_to(path[i]) / _VISIT_STEP)
		for step in range(1, steps + 1):
			mark_region_visited(path[i - 1].lerp(path[i], float(step) / steps))


## The object whose pos is within `radius` of a point (the nearest), or -1.
func object_near(point: Vector2, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for object_id: int in objects:
		var distance := point.distance_to(object_positions[object_id])
		if distance <= best_distance:
			best = object_id
			best_distance = distance
	return best


## Ends the day: each creature stack of the army eats rules.food_per_stack_per_day, in army order while food lasts
## (champions and the commander do not eat). Then the day number goes up and stamina is set to the army's daily
## amount, with the commander's passives. Events: food_eaten, day_started.
func end_day(army: Army, rules: RulesConfig, commander: CommanderState = null) -> ActionResult:
	if army == null or rules == null:
		push_error("OverworldState.end_day: needs an army and a RulesConfig")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var eaten := 0
	var hungry: Array[StringName] = []
	for stack: StackState in army.stacks:
		if resources[Ids.RESOURCE_FOOD] >= rules.food_per_stack_per_day:
			resources[Ids.RESOURCE_FOOD] -= rules.food_per_stack_per_day
			eaten += rules.food_per_stack_per_day
		else:
			hungry.append(stack.type.id)
	day += 1
	var daily := OverworldNav.daily_stamina(army, rules, commander)
	stamina = daily
	return ActionResult.success([
		{"type": EVENT_FOOD_EATEN, "eaten": eaten, "food_left": resources[Ids.RESOURCE_FOOD], "hungry_stacks": hungry},
		{"type": EVENT_DAY_STARTED, "day": day, "stamina": daily}])


## Collects a resource pile the party is standing on: adds its amount and removes it from the map.
## Fails and changes nothing for an unknown object or one that is not a pile (ERR_INVALID_TARGET)
## and when the party is not on its tile (ERR_OUT_OF_RANGE).
func pick_up(object_id: int) -> ActionResult:
	if not objects.has(object_id) or objects[object_id]["type"] != Ids.OBJECT_RESOURCE_PILE:
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	var pile: Dictionary = objects[object_id]
	if pile["tile"] != get_party_tile():
		return ActionResult.failure(ActionResult.ERR_OUT_OF_RANGE)
	var resource: StringName = pile["resource"]
	var amount: int = pile["amount"]
	resources[resource] += amount
	remove_object(object_id)
	var events: Array[Dictionary] = [{"type": EVENT_RESOURCE_COLLECTED, "object_id": object_id,
		"resource": resource, "amount": amount, "total": resources[resource]}]
	return ActionResult.success(events)


func get_resource(resource: StringName) -> int:
	return resources.get(resource, 0)


## Changes a resource by `amount` (negative spends). Returns false and changes nothing for an
## unknown resource or when the result would be below 0.
func add_resource(resource: StringName, amount: int) -> bool:
	if not Ids.RESOURCES.has(resource):
		push_error("OverworldState.add_resource: unknown resource '%s'" % resource)
		return false
	if get_resource(resource) + amount < 0:
		return false
	resources[resource] = get_resource(resource) + amount
	return true


## Spent stamina: never below 0, and float noise next to a whole number removed.
static func _tidy(value: float) -> float:
	if absf(value - roundf(value)) < _EPSILON:
		value = roundf(value)
	return maxf(value, 0.0)


## Object id on a tile, or -1.
func get_object_at(tile: Vector2i) -> int:
	for object_id: int in objects:
		if objects[object_id]["tile"] == tile:
			return object_id
	return -1


## Removes an object (defeated enemy group, collected pile). Returns false if it was not there.
func remove_object(object_id: int) -> bool:
	object_positions.erase(object_id)
	return objects.erase(object_id)


## Returns "" when the fields fit the object type, else what is wrong.
static func check_object_fields(object_type: StringName, fields: Dictionary) -> String:
	match object_type:
		Ids.OBJECT_RESOURCE_PILE:
			if not Ids.RESOURCES.has(fields.get("resource", &"")):
				return "needs a known 'resource' (got %s)" % [fields.get("resource")]
			if typeof(fields.get("amount")) != TYPE_INT or int(fields["amount"]) < 1:
				return "needs an int 'amount' of at least 1 (got %s)" % [fields.get("amount")]
		Ids.OBJECT_ENEMY_GROUP:
			if fields.has("guard") and (typeof(fields["guard"]) != TYPE_STRING or fields["guard"] == ""):
				return "'guard' must be a name (got %s)" % [fields["guard"]]
			if fields.has("stretch") and (typeof(fields["stretch"]) != TYPE_INT or fields["stretch"] < 1):
				return "'stretch' must be an int of at least 1 (got %s)" % [fields["stretch"]]
			if fields.has("reward_tier"):
				var problem := EncounterRewards.check_tier(fields["reward_tier"])
				if not problem.is_empty():
					return problem
			return _check_enemies(fields)
		Ids.OBJECT_RED_CASTLE:
			return _check_enemies(fields)
		Ids.OBJECT_GEAR_CHEST:
			if String(fields.get("gear_id", "")) == "":
				return "needs a 'gear_id'"
		Ids.OBJECT_DUNGEON_ENTRANCE:
			if String(fields.get("dungeon_id", "")) == "":
				return "needs a 'dungeon_id'"
		Ids.OBJECT_CARD_PICKUP:
			if String(fields.get("card_id", "")) == "":
				return "needs a 'card_id'"
		Ids.OBJECT_ENCOUNTER:
			return _check_texts(fields, ["encounter_id"])
		Ids.OBJECT_LANDMARK:
			return _check_texts(fields, ["landmark_id", "name", "text"])
	return ""


static func _check_texts(fields: Dictionary, keys: Array[String]) -> String:
	for key in keys:
		if typeof(fields.get(key)) not in [TYPE_STRING, TYPE_STRING_NAME] or String(fields[key]).strip_edges() == "":
			return "needs a '%s'" % key
	return ""


static func _check_enemies(fields: Dictionary) -> String:
	if typeof(fields.get("enemies")) != TYPE_ARRAY or (fields["enemies"] as Array).is_empty():
		return "needs a non-empty 'enemies' array"
	return EnemyArmy.check(fields[EnemyArmy.KEY]) if fields.has(EnemyArmy.KEY) else ""
