class_name OverworldState
extends RefCounted
## The overworld: terrain map, map objects, party position, stamina, day and resources.
## Part of GameState (saved). The overworld scene reads it and sends moves; it never edits it.
##
## The map is made of hexes (OverworldNav). `party_pos` is the centre of the tile the party stands on, in world units, and
## every object stands on the centre of its tile (only enemy groups on their way are in between). `preview_path_to` and
## `move_party_to` walk from tile to tile by the cheapest way from `nav`: a step costs what the terrain does
## (RulesConfig.move_costs; terrain without a cost is impassable). The path goes around objects except the clicked one, stops
## next to an enemy group (its zone), and is cut at the last tile today's stamina pays for.
## End Day: the day number goes up and stamina is set to the daily amount (OverworldNav.daily_stamina; unused is
## lost). Waiting costs nothing (4c.5.3).
## Map format: OverworldMapData.

# Event types in ActionResult.events. Views must ignore types they don't know.
## The party stopped on a map object. {"type", "object_id": int, "object_type": StringName, "tile": Vector2i}
const EVENT_OBJECT_REACHED := &"object_reached"
## A new day began. {"type", "day": int, "stamina": int}
const EVENT_DAY_STARTED := &"day_started"
## The party walked a free path.
## {"type", "from": Vector2, "to": Vector2, "path": PackedVector2Array (walked, from first), "cost": float,
##  "stamina_left": float}
const EVENT_PARTY_MOVED := &"party_moved"
## The move stopped short for lack of stamina. {"type", "stopped_at": Vector2, "target": Vector2,
## "stamina_left": float}
const EVENT_MOVE_STOPPED := &"move_stopped"
## The battle with an enemy group starts. Always the last event of a walk.
## {"type", "object_id": int, "cause": one of the CAUSE_ ids, "is_target": bool (the player clicked this group)}
const EVENT_ENEMY_ZONE_ENTERED := &"enemy_zone_entered"
const CAUSE_ZONE := &"zone" ## The party walked into the zone of a group that was not chasing it.
const CAUSE_CHASE := &"chase" ## A chasing group reached it.
const CAUSE_SEEN := &"seen" ## The group's notice meter is full, wherever it stands.
## What the groups did while the party walked. "walked" says when: units the party had walked by then (0 on End Day).
## An enemy group walked. {"type", "object_id": int, "path": PackedVector2Array, "walked": PackedFloat32Array (one per point)}
const EVENT_GROUP_MOVED := &"group_moved"
## A group's notice meter changed. {"type", "object_id": int, "meters": PackedFloat32Array (from the old value on),
## "walked": PackedFloat32Array (one per value)}
const EVENT_GROUP_NOTICED := &"group_noticed"
## A group began to chase the party, or gave up. {"type", "object_id": int, "walked": float}
const EVENT_CHASE_STARTED := &"chase_started"
const EVENT_CHASE_ENDED := &"chase_ended"
## The party struck a group before the battle (GameState.move_party). {"type", "object_id": int, "killed": {unit id: count},
## "left": int (creatures still standing)}
const EVENT_GROUP_STRUCK := &"group_struck"
## Strikes killed a whole group: no battle, and the group is gone. {"type", "object_id": int, "loot": GameState.Loot}
const EVENT_GROUP_DESTROYED := &"group_destroyed"

## A settlement held by the enemy (4d.3): the encounter that frees it, and the look and text it takes then.
const FREED_KEYS: Array[String] = ["freed_by", "freed_look", "freed_text"]

const _EPSILON := 0.000001
const _WALK_STEP := 0.25 ## World units the party walks between two looks at the enemy groups.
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
## ...type fields}. enemy_group: "enemies" (Array of unit type ids: the figures shown), optional "army" (its real
## size, EnemyArmy) and "reward_tier". dungeon_entrance: "dungeon_id". town: none. encounter: "encounter_id".
## landmark: "landmark_id" (its look), "name", "text"; a settlement held by the enemy also has the FREED_KEYS. red_castle: "enemies" and "army" as in enemy_group.
## An enemy_group that guards a pass (4c.4) also has "guard" (its name on the map, "g1") and, on the last stretch,
## "stretch" (1 for the first guard, going up).
## Add objects with add_object so they are checked.
var objects: Dictionary[int, Dictionary] = {}
## World position of each object in `objects`: the centre of its tile. Kept apart
## from the object entries; add_object / remove_object keep both in step.
var object_positions: Dictionary[int, Vector2] = {}
## The notice meter, movement points, home and losses of each enemy_group in `objects`, by object id. While a group is away
## from home its position and tile above follow it, and it may share a tile with another object.
var marches: Dictionary[int, EnemyMarch] = {}
var is_sneaking := false ## The party sneaks: groups notice it less, and walking costs more stamina.
var party_pos := Vector2(0.5, 0.5) ## World units, the centre of get_party_tile().
var stamina: float = 0.0
var day: int = 1
var resources: Dictionary[StringName, int] = {} ## Ids.RESOURCES -> amount. Every resource is listed.


func _init() -> void:
	for resource: StringName in Ids.RESOURCES:
		resources[resource] = 0


## Builds the map from terrain. Every tile of width x height must have a known terrain and no tile may
## be outside it. The cost field (`nav`) comes from rules.move_costs and the movement numbers.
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


## Puts the party on the centre of the tile under a point (load). It must be on passable terrain of the map.
func place_party_at(point: Vector2) -> bool:
	if nav == null or nav.cost_at(point) < 0.0:
		push_error("OverworldState.place_party_at: %s is not on passable terrain of the map" % point)
		return false
	party_pos = tile_centre(tile_of(point))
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
	return OverworldNav.tile_centre(tile)


## The tile a point is on.
static func tile_of(point: Vector2) -> Vector2i:
	return OverworldNav.tile_of(point)


## Adds a map object on a passable tile with no other object. `fields` are the type fields listed at `objects`.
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
	if problem != "":
		push_error("OverworldState.add_object: %s %s" % [object_type, problem])
		return false
	var entry := fields.duplicate(true)
	entry["type"] = object_type
	entry["tile"] = tile
	objects[object_id] = entry
	object_positions[object_id] = tile_centre(tile)
	if object_type == Ids.OBJECT_ENEMY_GROUP:
		marches[object_id] = EnemyMarch.create(object_positions[object_id], fields.has("guard"))
	return true


## Removes every map object (a new map, or a save putting back its own objects).
func clear_objects() -> void:
	objects.clear()
	object_positions.clear()
	marches.clear()


## The position of an object, or Vector2.INF when there is no such object.
func get_object_pos(object_id: int) -> Vector2:
	return object_positions[object_id] if objects.has(object_id) else Vector2.INF


## The path to the tile under a point and what it costs, for the path preview (M13-T2):
## {"target": Vector2 (the centre of that tile, or the clicked object's pos), "object_id": the object clicked (the point
##  is within object_radius of its pos; the nearest one) or -1,
##  "path": PackedVector2Array (party_pos first, then every tile centre; stopped at the first enemy zone it enters; empty when
##  there is no path), "cost": float (the whole path),
##  "affordable": PackedVector2Array (the path cut at the last tile today's stamina pays for),
##  "affordable_cost": float, "zone_object_id": the enemy group whose zone stops the path, or -1,
##  "notice_points": PackedVector2Array (where the path enters the notice range of a group, as they stand now)}.
## Paths go around the tile of every object except the clicked one.
func preview_path_to(point: Vector2) -> Dictionary:
	var preview := {"target": point, "object_id": -1, "path": PackedVector2Array(), "cost": 0.0,
		"affordable": PackedVector2Array(), "affordable_cost": 0.0, "zone_object_id": -1,
		"notice_points": PackedVector2Array()}
	if nav == null:
		push_error("OverworldState.preview_path_to: no map")
		return preview
	var target_id := object_near(point, nav.object_radius)
	var target := tile_centre(tile_of(point))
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
	preview["cost"] = nav.path_cost(path) * _stamina_factor()
	preview["zone_object_id"] = zone_ids[stop["index"]] if stop["index"] != -1 else -1
	for object_id in marches:
		var entry := nav.entry_point(path, marches[object_id].pos, _nav_rules.notice_range[EnemyMarch.MAP])
		if entry != Vector2.INF and marches[object_id].mode != EnemyMarch.Mode.GOING_HOME: # those notice nothing
			preview["notice_points"].append(entry)
	var affordable := nav.whole_steps(path, stamina / _stamina_factor())
	preview["affordable"] = affordable
	preview["affordable_cost"] = nav.path_cost(affordable) * _stamina_factor()
	return preview


## Walks the party toward a point along preview_path_to's path, spending stamina, and stops at the last
## affordable tile, where a battle starts, or on the target. Clicking an object walks onto it: object_reached follows.
## With `party` (GameState.move_party gives it) the enemy groups notice, chase and go home meanwhile (EnemyMarch);
## without it they stand still.
## Events: party_moved, what the groups did (group_noticed, chase_started, chase_ended, group_moved), then move_stopped
## (cut for stamina), enemy_zone_entered (the battle starts), or object_reached.
## Fails and changes nothing when the point is where the party stands (ERR_INVALID_ACTION), has no path
## (ERR_TILE_UNREACHABLE), or the stamina left pays for no step (ERR_NOT_ENOUGH_STAMINA).
func move_party_to(point: Vector2, party: EnemyMarch.Party = null) -> ActionResult:
	if nav == null:
		push_error("OverworldState.move_party_to: no map")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var preview := preview_path_to(point)
	var path: PackedVector2Array = preview["path"]
	if path.is_empty():
		return ActionResult.failure(ActionResult.ERR_TILE_UNREACHABLE)
	if path.size() < 2:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if (preview["affordable"] as PackedVector2Array).size() < 2:
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_STAMINA)
	var target_id: int = preview["object_id"]
	var from := party_pos
	var group_events: Array[Dictionary] = []
	var battle := _walk(preview["affordable"], target_id, party, group_events)
	var walked: PackedVector2Array = battle["path"]
	var cost := nav.path_cost(walked) * _stamina_factor()
	stamina = _tidy(stamina - cost)
	_visit_regions_along(walked)
	var events: Array[Dictionary] = [{"type": EVENT_PARTY_MOVED, "from": from, "to": party_pos, "path": walked,
		"cost": cost, "stamina_left": stamina}]
	events.append_array(group_events)
	if battle["object_id"] != -1:
		events.append(_battle_event(battle["object_id"], battle["cause"], battle["object_id"] == target_id))
	elif party_pos.distance_to(path[-1]) > _EPSILON:
		events.append({"type": EVENT_MOVE_STOPPED, "stopped_at": party_pos, "target": preview["target"],
			"stamina_left": stamina})
	elif target_id != -1 and party_pos.distance_to(object_positions[target_id]) <= _EPSILON:
		events.append({"type": EVENT_OBJECT_REACHED, "object_id": target_id,
			"object_type": objects[target_id]["type"], "tile": get_party_tile()})
	return ActionResult.success(events)


## Moves the party along an affordable path in short moves, and the groups with it. Whether a battle starts is looked at on
## every tile centre, so the party never ends between two tiles.
## Returns {"path": the part walked, "object_id": the group the battle is with or -1, "cause": a CAUSE_ id}.
func _walk(path: PackedVector2Array, target_id: int, party: EnemyMarch.Party, events: Array[Dictionary]) -> Dictionary:
	var watch := _GroupWatch.new(self, party)
	# A group whose zone already holds the party does not stop it, so that it can walk out.
	var inside: Array[int] = []
	for object_id in marches:
		if marches[object_id].is_touching(party_pos, _nav_rules):
			inside.append(object_id)
	var walked := PackedVector2Array([path[0]])
	var distance := 0.0
	for i in range(1, path.size()):
		var start := path[i - 1]
		var length := start.distance_to(path[i])
		var steps := maxi(1, ceili(length / _WALK_STEP))
		for step in range(1, steps + 1):
			var before := party_pos
			party_pos = path[i] if step == steps else start.lerp(path[i], float(step) / steps)
			distance += length / steps
			watch.advance(length / steps, maxf(0.0, nav.segment_cost(before, party_pos)) * _stamina_factor(), distance)
		walked.append(path[i])
		var battle := _find_battle(target_id, inside)
		if battle["object_id"] != -1:
			events.append_array(watch.get_events())
			battle["path"] = walked
			return battle
	events.append_array(watch.get_events())
	return {"path": walked, "object_id": -1, "cause": &""}


## The group a battle starts with where everybody stands now: one that has seen the party (full meter) or whose zone the
## party is in. A guard whose pass the party walks into comes first, so that a chase does not carry it past the guard, then
## the clicked one, then the nearest. `inside`: groups whose zone the party has been in since the walk began; they count only
## once they chase it. Groups it has left are taken out.
func _find_battle(target_id: int, inside: Array[int] = []) -> Dictionary:
	var best := {"object_id": -1, "cause": &""}
	var best_distance := INF
	for object_id in marches:
		var march := marches[object_id]
		var is_chasing := march.mode == EnemyMarch.Mode.CHASING
		var is_touching := march.is_touching(party_pos, _nav_rules)
		if not is_touching:
			inside.erase(object_id)
		var cause := &""
		if is_touching and (is_chasing or not inside.has(object_id)):
			cause = CAUSE_CHASE if is_chasing else CAUSE_ZONE
		elif march.meter.is_full():
			cause = CAUSE_SEEN
		var distance := -1.0 if object_id == target_id else march.pos.distance_to(party_pos)
		if march.is_guard and cause == CAUSE_ZONE:
			distance = -2.0
		if cause != &"" and distance < best_distance:
			best = {"object_id": object_id, "cause": cause}
			best_distance = distance
	return best


static func _battle_event(object_id: int, cause: StringName, is_target: bool) -> Dictionary:
	return {"type": EVENT_ENEMY_ZONE_ENTERED, "object_id": object_id, "cause": cause, "is_target": is_target}


## Stamina per unit of terrain cost: more while sneaking.
func _stamina_factor() -> float:
	return _nav_rules.sneak_stamina_factor if is_sneaking else 1.0


## Moves the groups on step by step and turns what they did into events.
class _GroupWatch:
	extends RefCounted
	var _world: OverworldState
	var _party: EnemyMarch.Party
	var _movs: Dictionary[int, int] = {} ## Slowest Speed of each group.
	var _obstacles := PackedVector2Array()
	var _events: Array[Dictionary] = [] ## Chases, in the order they started and ended.
	var _moved: Dictionary[int, Dictionary] = {} ## Object id -> its group_moved event so far.
	var _noticed: Dictionary[int, Dictionary] = {} ## Object id -> its group_noticed event so far.


	## Without a party every method does nothing.
	func _init(world: OverworldState, party: EnemyMarch.Party) -> void:
		_world = world
		_party = party
		if party == null:
			return
		for object_id in world.objects:
			if world.marches.has(object_id):
				_movs[object_id] = EnemyMarch.slowest_mov(EnemyArmy.ids_from(world.objects[object_id]), party.units)
			else:
				_obstacles.append(world.object_positions[object_id])


	## The party has walked `length` more units, for `spent` stamina; `distance` is the whole walk so far.
	func advance(length: float, spent: float, distance: float) -> void:
		_each_group(distance, func(march: EnemyMarch, mov: int) -> void:
			march.advance(length, spent, _world.party_pos, _world.is_sneaking, mov, _party, _world.nav, _obstacles))


	func chase_at_night() -> void:
		_each_group(0.0, func(march: EnemyMarch, mov: int) -> void:
			march.chase_at_night(_world.party_pos, mov, _party, _world.nav, _obstacles))


	func start_day() -> void:
		_each_group(0.0, func(march: EnemyMarch, _mov: int) -> void: march.start_day())


	func get_events() -> Array[Dictionary]:
		var all: Array[Dictionary] = []
		all.append_array(_noticed.values())
		all.append_array(_events)
		all.append_array(_moved.values())
		return all


	func _each_group(distance: float, act: Callable) -> void:
		for object_id in _movs:
			var march := _world.marches[object_id]
			var pos := march.pos
			var meter := march.meter.value
			var was_chasing := march.mode == EnemyMarch.Mode.CHASING
			act.call(march, _movs[object_id])
			var is_chasing := march.mode == EnemyMarch.Mode.CHASING
			if is_chasing != was_chasing:
				_events.append({"type": EVENT_CHASE_STARTED if is_chasing else EVENT_CHASE_ENDED, "object_id": object_id,
					"walked": distance})
			if march.meter.value != meter:
				if not _noticed.has(object_id):
					_noticed[object_id] = {"type": EVENT_GROUP_NOTICED, "object_id": object_id,
						"meters": PackedFloat32Array([meter]), "walked": PackedFloat32Array([distance])}
				_noticed[object_id]["meters"].append(march.meter.value)
				_noticed[object_id]["walked"].append(distance)
			if march.pos != pos:
				if not _moved.has(object_id):
					_moved[object_id] = {"type": EVENT_GROUP_MOVED, "object_id": object_id,
						"path": PackedVector2Array([pos]), "walked": PackedFloat32Array([distance])}
				_moved[object_id]["path"].append(march.pos)
				_moved[object_id]["walked"].append(distance)
				_world._sync_group(object_id)


## Puts an enemy group somewhere on its way (loading a save).
func put_group(object_id: int, pos: Vector2, mode: EnemyMarch.Mode) -> void:
	marches[object_id].pos = pos
	marches[object_id].mode = mode
	_sync_group(object_id)


## Object entries and positions follow the group's march.
func _sync_group(object_id: int) -> void:
	object_positions[object_id] = marches[object_id].pos
	objects[object_id]["tile"] = tile_of(marches[object_id].pos)


## True when a battle with this enemy group can start where everybody stands: the party is in its zone, or it has seen it.
func is_caught_by(object_id: int) -> bool:
	return marches.has(object_id) and (marches[object_id].meter.is_full()
		or marches[object_id].is_touching(party_pos, _nav_rules))


## Takes the creatures a strike killed off a group. Figures on the map of a kind that is gone go too.
func apply_strike(object_id: int, strike: FirstStrike.Outcome) -> void:
	var army: Dictionary = {}
	for unit_id in strike.left:
		army[String(unit_id)] = int(army.get(String(unit_id), 0)) + 1
	var entry := objects[object_id]
	var figures: Array = (entry["enemies"] as Array).filter(func(unit_id: Variant) -> bool: return army.has(str(unit_id)))
	entry["enemies"] = figures if not figures.is_empty() else army.keys().map(func(unit_id: String) -> StringName: return StringName(unit_id))
	entry[EnemyArmy.KEY] = army
	var killed := marches[object_id].killed
	for unit_id in strike.killed:
		killed[unit_id] = killed.get(unit_id, 0) + 1


func _visit_regions_along(path: PackedVector2Array) -> void:
	for i in range(1, path.size()):
		var steps := ceili(path[i - 1].distance_to(path[i]) / _VISIT_STEP)
		for step in range(1, steps + 1):
			mark_region_visited(path[i - 1].lerp(path[i], float(step) / steps))


## The object whose pos is within `radius` of a point or on the same tile (the nearest), or -1.
func object_near(point: Vector2, radius: float) -> int:
	var best := -1
	var best_distance := INF
	for object_id: int in objects:
		var distance := point.distance_to(object_positions[object_id])
		if distance < best_distance and (distance <= radius or tile_of(object_positions[object_id]) == tile_of(point)):
			best = object_id
			best_distance = distance
	return best


## Ends the day: the day number goes up and stamina is set to the daily amount (the commander's Speed and passives).
## With `party` (as in move_party_to) the groups that are chasing first use up the points they have left; then all of them
## get their full points and those on their way home are there. Events: what the groups did, day_started, and
## enemy_zone_entered when a group has reached the party: that battle is fought on the new day.
func end_day(rules: RulesConfig, commander: CommanderState = null, party: EnemyMarch.Party = null) -> ActionResult:
	if rules == null:
		push_error("OverworldState.end_day: needs a RulesConfig")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var watch := _GroupWatch.new(self, party)
	watch.chase_at_night()
	watch.start_day()
	day += 1
	var daily := OverworldNav.daily_stamina(rules, commander)
	stamina = daily
	var events := watch.get_events()
	events.append({"type": EVENT_DAY_STARTED, "day": day, "stamina": daily})
	if party != null:
		var in_zones: Array[int] = []
		in_zones.assign(marches.keys())
		var battle := _find_battle(-1, in_zones) # only a group that came here, not one the party camps next to
		if battle["cause"] == CAUSE_CHASE:
			events.append(_battle_event(battle["object_id"], battle["cause"], false))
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


## Object id on a tile, or -1. An enemy group away from its home is only passing and does not count.
func get_object_at(tile: Vector2i) -> int:
	for object_id: int in objects:
		if objects[object_id]["tile"] == tile and not (marches.has(object_id) and marches[object_id].pos != marches[object_id].home):
			return object_id
	return -1


## Removes an object (a beaten enemy group or encounter). Returns false if it was not there.
func remove_object(object_id: int) -> bool:
	object_positions.erase(object_id)
	marches.erase(object_id)
	return objects.erase(object_id)


## Frees the settlements that waited for this encounter to be won: they take their free look and text, and are plain
## landmarks from then on.
func free_settlements(encounter_id: StringName) -> void:
	for entry: Dictionary in objects.values():
		if entry["type"] == Ids.OBJECT_LANDMARK and StringName(str(entry.get("freed_by", ""))) == encounter_id:
			entry["landmark_id"] = entry["freed_look"]
			entry["text"] = entry["freed_text"]
			for key in FREED_KEYS:
				entry.erase(key)


## The settlement whose mage tower teaches this element (RulesConfig.settlement_elements), free or not: its map object. {}
## when the map has none.
func find_teacher(element: StringName, rules: RulesConfig) -> Dictionary:
	for entry: Dictionary in objects.values():
		if entry["type"] == Ids.OBJECT_LANDMARK:
			var free_look := StringName(str(entry.get("freed_look", entry.get("landmark_id", ""))))
			if rules.settlement_elements.get(free_look, &"") == element:
				return entry
	return {}


## True once the settlement that teaches this element is free.
func is_element_taught(element: StringName, rules: RulesConfig) -> bool:
	var teacher := find_teacher(element, rules)
	return not teacher.is_empty() and not teacher.has("freed_by")


## How many settlements on the map the enemy still holds.
func count_held_settlements() -> int:
	return objects.values().filter(func(entry: Dictionary) -> bool: return entry.has("freed_by")).size()


## Returns "" when the fields fit the object type, else what is wrong.
static func check_object_fields(object_type: StringName, fields: Dictionary) -> String:
	match object_type:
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
		Ids.OBJECT_DUNGEON_ENTRANCE:
			if String(fields.get("dungeon_id", "")) == "":
				return "needs a 'dungeon_id'"
		Ids.OBJECT_ENCOUNTER:
			return _check_texts(fields, ["encounter_id"])
		Ids.OBJECT_LANDMARK:
			var keys: Array[String] = ["landmark_id", "name", "text"]
			if FREED_KEYS.any(func(key: String) -> bool: return fields.has(key)):
				keys.append_array(FREED_KEYS)
			return _check_texts(fields, keys)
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
