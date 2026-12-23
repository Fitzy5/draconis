class_name OverworldState
extends RefCounted
## The overworld: terrain map, map objects, party position, stamina, day and resources.
## Part of GameState (saved). The overworld scene reads it and sends moves; it never edits it.
##
## Movement: the party steps between the 4 neighbouring tiles (square grid [PLACEHOLDER]). Entering a
## tile costs RulesConfig.terrain_costs[terrain]; terrain without a cost is impassable. Paths are the
## cheapest by total stamina. Tiles with a map object can only be the end of a path (paths go around
## them), so walking into an object always stops on it. A move the party cannot fully afford is cut
## at the last affordable tile. Walking onto a resource pile collects it.
## End Day: each living hero eats food (in party order while food lasts); a living hero who gets none
## loses starvation_hp_fraction of max HP [PLACEHOLDER: this can down a hero]. Then the day number goes
## up and stamina is set to stamina_per_day (unused stamina is lost).
## Paths come from Pathfinding.find_path on `grid` (built from terrain), with map object tiles passed
## as impassable unless the object is the target.
## Map format (data/maps/overworld_01.*) is defined in M5-T2.
##
## Free movement (v2, M13-T1, ROADMAP 4b.4.10): `party_pos` is a float point (world units, tile (x, y)
## covers x..x+1, y..y+1) and every object has a float "pos" inside its tile. `preview_path_to` and
## `move_party_to` walk a straight-line path from `nav` (OverworldNav): cost = length x terrain cost, around
## object circles except the clicked one, stopped where it enters an enemy group's zone, and cut at the last
## point today's stamina pays for. Stamina is a float from here on (a road costs 0.5 per unit).
## v1 and v2 stay in step until M14-T1 removes v1: place_party / move_party put party_pos on the tile
## centre, and place_party_at / move_party_to set party_tile to the tile under party_pos. v1 events keep
## reporting stamina as an int (v1 steps only spend whole numbers).

# Event types in ActionResult.events. Views must ignore types they don't know.
## One tile walked. {"type", "from": Vector2i, "to": Vector2i, "cost": int, "stamina_left": int}
const EVENT_PARTY_STEP := &"party_step"
## The move stopped short for lack of stamina.
## {"type", "stopped_at": Vector2i, "target": Vector2i, "next_step_cost": int, "stamina_left": int}
const EVENT_MOVE_CUT := &"move_cut"
## The party stopped on a map object. {"type", "object_id": int, "object_type": StringName, "tile": Vector2i}
const EVENT_OBJECT_REACHED := &"object_reached"
## A resource pile was collected and removed.
## {"type", "object_id": int, "resource": StringName, "amount": int, "total": int}
const EVENT_RESOURCE_COLLECTED := &"resource_collected"
## End Day food. {"type", "eaten": int, "food_left": int, "hungry_heroes": Array[int] (unit ids)}
const EVENT_FOOD_EATEN := &"food_eaten"
## A hero went without food. {"type", "unit_id": int, "hp_lost": int, "hp_left": int, "is_down": bool}
const EVENT_HERO_STARVED := &"hero_starved"
## A new day began. {"type", "day": int, "stamina": int}
const EVENT_DAY_STARTED := &"day_started"
## v2 (M13-T1): the party walked a free path.
## {"type", "from": Vector2, "to": Vector2, "path": PackedVector2Array (walked, from first), "cost": float,
##  "stamina_left": float}
const EVENT_PARTY_MOVED := &"party_moved"
## v2: the move stopped short for lack of stamina. {"type", "stopped_at": Vector2, "target": Vector2,
## "stamina_left": float}
const EVENT_MOVE_STOPPED := &"move_stopped"
## v2: the path entered an enemy group's zone and stopped there (the battle starts).
## {"type", "object_id": int, "point": Vector2}
const EVENT_ENEMY_ZONE_ENTERED := &"enemy_zone_entered"

const _EPSILON := 0.000001

## Id of the map file the terrain came from (OverworldMapData.apply_to sets it). A save stores the map by
## this id and rebuilds terrain and grid from the file on load (M7-T1). Empty for a map built by hand.
var map_id: StringName = &""
var grid: Grid ## Size, impassable tiles and per-tile costs, built from terrain. null until setup_map.
var nav: OverworldNav ## v2 cost field and paths, built from terrain by setup_map. null until then. Not saved.
var _nav_rules: RulesConfig ## The rules setup_map was given (enemy zone radius for v2 paths).
var terrain: Dictionary[Vector2i, StringName] = {} ## Tile -> one of Ids.TERRAINS.
## Map objects by object id (ids start at 1). Each: {"type": one of Ids.MAP_OBJECT_TYPES, "tile": Vector2i,
## ...type fields}. resource_pile: "resource", "amount". enemy_group: "enemies" (Array of EnemyData ids), optional "army" (EnemyArmy).
## dungeon_entrance: "dungeon_id". card_pickup: "card_id". town: none.
## Add objects with add_object so they are checked.
var objects: Dictionary[int, Dictionary] = {}
## v2: float position of each object in `objects`, inside its tile (the tile centre unless given). Kept apart
## from the object entries so v1 entries keep their exact shape; add_object / remove_object keep both in step.
var object_positions: Dictionary[int, Vector2] = {}
var party_tile := Vector2i.ZERO
var party_pos := Vector2(0.5, 0.5) ## v2: float position; party_tile is the tile under it.
var stamina: float = 0.0 ## A float since free movement (M13-T1); v1 steps spend whole numbers.
var day: int = 1
var resources: Dictionary[StringName, int] = {} ## Ids.RESOURCES -> amount. Every resource is listed.


func _init() -> void:
	for resource: StringName in Ids.RESOURCES:
		resources[resource] = 0


## Builds the map from terrain. Every tile of width x height must have a known terrain and no tile may
## be outside it. Entering costs come from rules.terrain_costs; the v2 cost field (`nav`) from
## rules.move_costs and the free movement numbers. Clears the map objects (they belong to
## the old map). Party tile, stamina, day and resources are left as they are.
## Returns false (and changes nothing) when the map or rules are invalid.
func setup_map(map_width: int, map_height: int, tiles: Dictionary[Vector2i, StringName], rules: RulesConfig) -> bool:
	if rules == null:
		push_error("OverworldState.setup_map: needs a RulesConfig")
		return false
	if map_width < 1 or map_height < 1:
		push_error("OverworldState.setup_map: map must be at least 1x1 (got %dx%d)" % [map_width, map_height])
		return false
	for terrain_id: StringName in rules.terrain_costs:
		if rules.terrain_costs[terrain_id] < 1:
			push_error("OverworldState.setup_map: terrain %s must cost at least 1 (got %d)" % [
				terrain_id, rules.terrain_costs[terrain_id]])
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
	for tile: Vector2i in terrain:
		if rules.is_passable(terrain[tile]):
			grid.set_cost(tile, rules.terrain_costs[terrain[tile]])
		else:
			grid.set_blocked(tile, true)
	clear_objects()
	return true


## True for a tile inside the map whose terrain can be walked on.
func is_passable(tile: Vector2i) -> bool:
	return grid != null and not grid.is_blocked(tile)


## Stamina needed to enter the tile, or -1 when it is impassable or outside the map.
func get_tile_cost(tile: Vector2i) -> int:
	return grid.get_cost(tile) if is_passable(tile) else -1


## Puts the party on a tile (new game, load, return from a dungeon). The tile must be passable.
func place_party(tile: Vector2i) -> bool:
	if not is_passable(tile):
		push_error("OverworldState.place_party: tile %s is not passable" % tile)
		return false
	party_tile = tile
	party_pos = tile_centre(tile)
	return true


## v2: puts the party on a float point (new game, load). The point must be on passable terrain of the map.
func place_party_at(point: Vector2) -> bool:
	if nav == null or nav.cost_at(point) < 0.0:
		push_error("OverworldState.place_party_at: %s is not on passable terrain of the map" % point)
		return false
	party_pos = point
	party_tile = tile_of(point)
	return true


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


## v2: the float position of an object, or Vector2.INF when there is no such object.
func get_object_pos(object_id: int) -> Vector2:
	return object_positions[object_id] if objects.has(object_id) else Vector2.INF


## Path to a tile and what it costs, for the path preview:
## {"path": Array[Vector2i] (party tile first, empty when there is no path), "cost": int (whole path),
##  "affordable_steps": int (steps of the path the current stamina pays for)}.
## The path to the party's own tile is just that tile, with cost 0.
func preview_path(to: Vector2i) -> Dictionary:
	var path := _find_path(party_tile, to)
	var cost := 0
	var affordable := 0
	for i in range(1, path.size()):
		cost += get_tile_cost(path[i])
		if cost <= stamina:
			affordable = i
	return {"path": path, "cost": cost, "affordable_steps": affordable}


## Moves the party toward a tile, spending stamina, stopping at the last affordable tile or on the target.
## Paths go around map objects, so a target with an object is reached last (walking into an enemy group
## starts a battle; a resource pile is collected). Events list each step in order.
## Fails and changes nothing when the target is the party tile (ERR_INVALID_ACTION), has no path
## (ERR_TILE_UNREACHABLE), or the first step costs more than the stamina left (ERR_NOT_ENOUGH_STAMINA).
func move_party(to: Vector2i) -> ActionResult:
	if to == party_tile:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var path := _find_path(party_tile, to)
	if path.is_empty():
		return ActionResult.failure(ActionResult.ERR_TILE_UNREACHABLE)
	if get_tile_cost(path[1]) > stamina:
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_STAMINA)
	var events: Array[Dictionary] = []
	for i in range(1, path.size()):
		var step_cost := get_tile_cost(path[i])
		if step_cost > stamina:
			events.append({"type": EVENT_MOVE_CUT, "stopped_at": party_tile, "target": to,
				"next_step_cost": step_cost, "stamina_left": _v1_stamina()})
			break
		stamina -= step_cost
		events.append({"type": EVENT_PARTY_STEP, "from": party_tile, "to": path[i], "cost": step_cost,
			"stamina_left": _v1_stamina()})
		party_tile = path[i]
		party_pos = tile_centre(party_tile)
	var object_id := get_object_at(party_tile)
	if object_id != -1:
		var object_type: StringName = objects[object_id]["type"]
		events.append({"type": EVENT_OBJECT_REACHED, "object_id": object_id, "object_type": object_type,
			"tile": party_tile})
		if object_type == Ids.OBJECT_RESOURCE_PILE:
			events.append_array(pick_up(object_id).events)
	return ActionResult.success(events)


## v2: the free path to a point and what it costs, for the path preview (M13-T2):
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


## v2: walks the party toward a point along preview_path_to's path, spending stamina, and stops at the last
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
	party_tile = tile_of(party_pos)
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
			"tile": party_tile})
		if object_type == Ids.OBJECT_RESOURCE_PILE:
			events.append_array(pick_up(object_id).events)
	return ActionResult.success(events)


## v2: the object whose pos is within `radius` of a point (the nearest), or -1.
func object_near(point: Vector2, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for object_id: int in objects:
		var distance := point.distance_to(object_positions[object_id])
		if distance <= best_distance:
			best = object_id
			best_distance = distance
	return best


## Ends the day: each living hero eats rules.food_per_hero_per_day food in party order while food lasts;
## each living hero left without food loses starvation_hp_fraction of max HP (rounded, at least 1 when
## the fraction is above 0). Down heroes neither eat nor starve. Then the day number goes up and stamina
## is set to stamina_per_day. Events: food_eaten, hero_starved (one per hungry hero), day_started.
func end_day(party: Array[UnitState], rules: RulesConfig) -> ActionResult:
	if rules == null:
		push_error("OverworldState.end_day: needs a RulesConfig")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	for hero: UnitState in party:
		if hero == null:
			push_error("OverworldState.end_day: party has a missing hero")
			return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var events: Array[Dictionary] = []
	var eaten := 0
	var hungry: Array[UnitState] = []
	for hero: UnitState in party:
		if hero.is_down:
			continue
		if resources[Ids.RESOURCE_FOOD] >= rules.food_per_hero_per_day:
			resources[Ids.RESOURCE_FOOD] -= rules.food_per_hero_per_day
			eaten += rules.food_per_hero_per_day
		else:
			hungry.append(hero)
	var hungry_ids: Array[int] = []
	for hero: UnitState in hungry:
		hungry_ids.append(hero.unit_id)
	events.append({"type": EVENT_FOOD_EATEN, "eaten": eaten, "food_left": resources[Ids.RESOURCE_FOOD],
		"hungry_heroes": hungry_ids})
	for hero: UnitState in hungry:
		var lost := hero.take_damage(starvation_damage(hero, rules))
		events.append({"type": EVENT_HERO_STARVED, "unit_id": hero.unit_id, "hp_lost": lost,
			"hp_left": hero.current_hp, "is_down": hero.is_down})
	day += 1
	stamina = rules.stamina_per_day
	events.append({"type": EVENT_DAY_STARTED, "day": day, "stamina": _v1_stamina()})
	return ActionResult.success(events)


## HP a hero loses for a day without food: max HP times starvation_hp_fraction, rounded,
## at least 1 when the fraction is above 0.
static func starvation_damage(hero: UnitState, rules: RulesConfig) -> int:
	if rules.starvation_hp_fraction <= 0.0:
		return 0
	return maxi(1, roundi(hero.get_max_hp() * rules.starvation_hp_fraction))


## Collects a resource pile the party is standing on: adds its amount and removes it from the map.
## Fails and changes nothing for an unknown object or one that is not a pile (ERR_INVALID_TARGET)
## and when the party is not on its tile (ERR_OUT_OF_RANGE).
func pick_up(object_id: int) -> ActionResult:
	if not objects.has(object_id) or objects[object_id]["type"] != Ids.OBJECT_RESOURCE_PILE:
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	var pile: Dictionary = objects[object_id]
	if pile["tile"] != party_tile:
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


## Stamina as an int when it is whole (v1 events and saves keep their int numbers), else the float.
func _v1_stamina() -> Variant:
	return int(stamina) if stamina == floorf(stamina) else stamina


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


## Cheapest path from the party tile to `to` (both included), or empty when there is none.
## Tiles with an object can only be entered when they are the target.
func _find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_passable(from) or not is_passable(to):
		return [] as Array[Vector2i]
	var object_tiles: Dictionary[Vector2i, bool] = {}
	for object_id: int in objects:
		var tile: Vector2i = objects[object_id]["tile"]
		if tile != to and tile != from:
			object_tiles[tile] = true
	return Pathfinding.find_path(grid, from, to, object_tiles)


## Returns "" when the fields fit the object type, else what is wrong.
static func check_object_fields(object_type: StringName, fields: Dictionary) -> String:
	match object_type:
		Ids.OBJECT_RESOURCE_PILE:
			if not Ids.RESOURCES.has(fields.get("resource", &"")):
				return "needs a known 'resource' (got %s)" % [fields.get("resource")]
			if typeof(fields.get("amount")) != TYPE_INT or int(fields["amount"]) < 1:
				return "needs an int 'amount' of at least 1 (got %s)" % [fields.get("amount")]
		Ids.OBJECT_ENEMY_GROUP:
			if typeof(fields.get("enemies")) != TYPE_ARRAY or (fields["enemies"] as Array).is_empty():
				return "needs a non-empty 'enemies' array"
			if fields.has(EnemyArmy.KEY):
				return EnemyArmy.check(fields[EnemyArmy.KEY])
		Ids.OBJECT_DUNGEON_ENTRANCE:
			if String(fields.get("dungeon_id", "")) == "":
				return "needs a 'dungeon_id'"
		Ids.OBJECT_CARD_PICKUP:
			if String(fields.get("card_id", "")) == "":
				return "needs a 'card_id'"
	return ""
