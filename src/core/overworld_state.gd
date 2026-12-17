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
## Path search is done here rather than through Grid/Pathfinding: the overworld needs only terrain
## costs and object tiles, and M5-T1 depends on M1-T1 only.
## Map format (data/maps/overworld_01.*) is defined in M5-T2.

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

## Step order on the square grid. Fixed, so equal-cost paths are always chosen the same way.
const _DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var width: int = 0
var height: int = 0
var terrain: Dictionary[Vector2i, StringName] = {} ## Tile -> one of Ids.TERRAINS.
## Map objects by object id (ids start at 1). Each: {"type": one of Ids.MAP_OBJECT_TYPES, "tile": Vector2i,
## ...type fields}. resource_pile: "resource", "amount". enemy_group: "enemies" (Array of EnemyData ids).
## dungeon_entrance: "dungeon_id". card_pickup: "card_id". town: none.
## Add objects with add_object so they are checked.
var objects: Dictionary[int, Dictionary] = {}
var party_tile := Vector2i.ZERO
var stamina: int = 0
var day: int = 1
var resources: Dictionary[StringName, int] = {} ## Ids.RESOURCES -> amount. Every resource is listed.
var _costs: Dictionary[Vector2i, int] = {} ## Stamina to enter each passable tile, from terrain.


func _init() -> void:
	for resource: StringName in Ids.RESOURCES:
		resources[resource] = 0


## Builds the map from terrain. Every tile of width x height must have a known terrain and no tile may
## be outside it. Entering costs come from rules.terrain_costs. Clears the map objects (they belong to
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
	width = map_width
	height = map_height
	terrain = tiles.duplicate()
	_costs.clear()
	for tile: Vector2i in terrain:
		if rules.is_passable(terrain[tile]):
			_costs[tile] = rules.terrain_costs[terrain[tile]]
	objects.clear()
	return true


func in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < width and tile.y < height


func is_passable(tile: Vector2i) -> bool:
	return _costs.has(tile)


## Stamina needed to enter the tile, or -1 when it is impassable or outside the map.
func get_tile_cost(tile: Vector2i) -> int:
	return _costs.get(tile, -1)


## Puts the party on a tile (new game, load, return from a dungeon). The tile must be passable.
func place_party(tile: Vector2i) -> bool:
	if not is_passable(tile):
		push_error("OverworldState.place_party: tile %s is not passable" % tile)
		return false
	party_tile = tile
	return true


## Adds a map object on a passable tile with no other object. `fields` are the type fields listed at
## `objects`. Returns the new object id, or -1 (and adds nothing) when anything is invalid.
func add_object(object_type: StringName, tile: Vector2i, fields: Dictionary = {}) -> int:
	if not Ids.MAP_OBJECT_TYPES.has(object_type):
		push_error("OverworldState.add_object: unknown object type '%s'" % object_type)
		return -1
	if not is_passable(tile):
		push_error("OverworldState.add_object: tile %s is not passable" % tile)
		return -1
	if get_object_at(tile) != -1:
		push_error("OverworldState.add_object: tile %s already has object %d" % [tile, get_object_at(tile)])
		return -1
	var problem := _check_object_fields(object_type, fields)
	if problem != "":
		push_error("OverworldState.add_object: %s %s" % [object_type, problem])
		return -1
	var object_id := 1
	for existing_id: int in objects:
		object_id = maxi(object_id, existing_id + 1)
	var entry := fields.duplicate(true)
	entry["type"] = object_type
	entry["tile"] = tile
	objects[object_id] = entry
	return object_id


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
				"next_step_cost": step_cost, "stamina_left": stamina})
			break
		stamina -= step_cost
		events.append({"type": EVENT_PARTY_STEP, "from": party_tile, "to": path[i], "cost": step_cost,
			"stamina_left": stamina})
		party_tile = path[i]
	var object_id := get_object_at(party_tile)
	if object_id != -1:
		var object_type: StringName = objects[object_id]["type"]
		events.append({"type": EVENT_OBJECT_REACHED, "object_id": object_id, "object_type": object_type,
			"tile": party_tile})
		if object_type == Ids.OBJECT_RESOURCE_PILE:
			events.append_array(pick_up(object_id).events)
	return ActionResult.success(events)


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
	events.append({"type": EVENT_DAY_STARTED, "day": day, "stamina": stamina})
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
	objects.erase(object_id)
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


## Object id on a tile, or -1.
func get_object_at(tile: Vector2i) -> int:
	for object_id: int in objects:
		if objects[object_id]["tile"] == tile:
			return object_id
	return -1


## Removes an object (defeated enemy group, collected pile). Returns false if it was not there.
func remove_object(object_id: int) -> bool:
	return objects.erase(object_id)


## Cheapest path from `from` to `to` (both included), or empty when there is none. Uses Dijkstra over
## terrain costs; ties keep the first path found, with neighbours visited in _DIRECTIONS order.
## Tiles with an object are entered only when they are the target.
func _find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not in_bounds(from) or not is_passable(to):
		return path
	if from == to:
		path.append(from)
		return path
	var object_tiles: Dictionary[Vector2i, bool] = {}
	for object_id: int in objects:
		object_tiles[objects[object_id]["tile"]] = true
	var best: Dictionary[Vector2i, int] = {from: 0}
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var done: Dictionary[Vector2i, bool] = {}
	var heap := _MinHeap.new()
	heap.push(0, from)
	while not heap.is_empty():
		var tile: Vector2i = heap.pop()
		if done.has(tile):
			continue
		done[tile] = true
		if tile == to:
			break
		for direction: Vector2i in _DIRECTIONS:
			var next := tile + direction
			if not is_passable(next) or done.has(next):
				continue
			if object_tiles.has(next) and next != to:
				continue
			var cost := best[tile] + _costs[next]
			if not best.has(next) or cost < best[next]:
				best[next] = cost
				came_from[next] = tile
				heap.push(cost, next)
	if not done.has(to):
		return path
	var tile := to
	path.append(tile)
	while tile != from:
		tile = came_from[tile]
		path.append(tile)
	path.reverse()
	return path


## Returns "" when the fields fit the object type, else what is wrong.
static func _check_object_fields(object_type: StringName, fields: Dictionary) -> String:
	match object_type:
		Ids.OBJECT_RESOURCE_PILE:
			if not Ids.RESOURCES.has(fields.get("resource", &"")):
				return "needs a known 'resource' (got %s)" % [fields.get("resource")]
			if typeof(fields.get("amount")) != TYPE_INT or int(fields["amount"]) < 1:
				return "needs an int 'amount' of at least 1 (got %s)" % [fields.get("amount")]
		Ids.OBJECT_ENEMY_GROUP:
			if typeof(fields.get("enemies")) != TYPE_ARRAY or (fields["enemies"] as Array).is_empty():
				return "needs a non-empty 'enemies' array"
		Ids.OBJECT_DUNGEON_ENTRANCE:
			if String(fields.get("dungeon_id", "")) == "":
				return "needs a 'dungeon_id'"
		Ids.OBJECT_CARD_PICKUP:
			if String(fields.get("card_id", "")) == "":
				return "needs a 'card_id'"
	return ""


## Binary min-heap of tiles by cost. Equal costs come out in the order they went in, so searches are
## deterministic.
class _MinHeap:
	extends RefCounted

	var _items: Array[Array] = [] ## [cost, insertion order, tile]
	var _count: int = 0

	func is_empty() -> bool:
		return _items.is_empty()

	func push(cost: int, tile: Vector2i) -> void:
		_items.append([cost, _count, tile])
		_count += 1
		var i := _items.size() - 1
		while i > 0:
			var parent := (i - 1) >> 1
			if not _less(_items[i], _items[parent]):
				break
			_swap(i, parent)
			i = parent

	func pop() -> Vector2i:
		var top: Vector2i = _items[0][2]
		var last: Array = _items.pop_back()
		if not _items.is_empty():
			_items[0] = last
			var i := 0
			while true:
				var smallest := i
				for child in [2 * i + 1, 2 * i + 2]:
					if child < _items.size() and _less(_items[child], _items[smallest]):
						smallest = child
				if smallest == i:
					break
				_swap(i, smallest)
				i = smallest
		return top

	func _less(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])

	func _swap(a: int, b: int) -> void:
		var held: Array = _items[a]
		_items[a] = _items[b]
		_items[b] = held
