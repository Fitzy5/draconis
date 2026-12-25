extends GutTest
# M16-T1, M28-T6, M28-T10: the big map, data/maps/overworld_03.json (ROADMAP 4c.4, 4j.3). Acceptance, in eight tests:
#   - the map reads, every tile is in one of the 5 regions, and bad region data is refused;
#   - a new game starts on it, it holds the story of act 1 (4d.3, 4d.4) and the 15 places of 4j.4, and all of it can be reached;
#   - no way leads past a living guard, and the castle is reachable once the guards are gone;
#   - both routes reach the second dungeon on their own, and the walk to the castle takes 10 to 12 days on each;
#   - at least 70% of the land can be walked on, no field is bare for long, and every region has 3 crossroads;
#   - a group stands on every crossroads but the one next to the base, and none can chase the party home;
#   - the guards of the last stretch, and then the castle, get stronger one by one.
#
# "No way" is checked on the ground itself, not on the paths the game suggests, because a player can walk anywhere in
# short clicks: a flood fill over points STEP apart that may not enter a guard's zone. Zones are taken SLACK smaller, so
# that a gap of any width between a zone and a wall still holds a point and is found.

const STEP := 0.25
const SLACK := 0.13
const ROAD_GUARDS: Array[String] = ["g1", "l1", "l2", "l3", "l4"] ## On the shared road: each one alone closes it.
const LAST_STRETCH: Array[String] = ["l1", "l2", "l3", "l4"]

var _content: Content
var _game: GameState
var _world: OverworldState
var _guards: Dictionary[String, Vector2] = {} ## Guard name -> position.


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	_world = _game.overworld
	_guards.clear()
	for object_id: int in _world.objects:
		if _world.objects[object_id].has("guard"):
			_guards[_world.objects[object_id]["guard"]] = _world.get_object_pos(object_id)


func _ids_of(object_type: StringName) -> Array[int]:
	var ids: Array[int] = []
	for object_id: int in _world.objects:
		if _world.objects[object_id]["type"] == object_type:
			ids.append(object_id)
	return ids


func _castle() -> Vector2:
	return _world.get_object_pos(_ids_of(Ids.OBJECT_RED_CASTLE)[0])


func _dungeon(dungeon_id: StringName) -> Vector2:
	for object_id in _ids_of(Ids.OBJECT_DUNGEON_ENTRANCE):
		if _game.get_dungeon_entrance(object_id) == dungeon_id:
			return _world.get_object_pos(object_id)
	return Vector2.INF


## Three or more road tiles beside a road tile.
func _is_crossroads(tile: Vector2i) -> bool:
	return _world.terrain[tile] == Ids.TERRAIN_ROAD and [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].filter(
		func(way: Vector2i) -> bool: return _world.terrain.get(tile + way, &"") == Ids.TERRAIN_ROAD).size() >= 3


func _is_on_crossroads(object_id: int) -> bool:
	return _world.terrain[_world.objects[object_id]["tile"]] == Ids.TERRAIN_ROAD


## Every point the party can walk to from its start without entering the zone of a guard in `alive` or a tile of
## `closed_region`: 2 for those, one byte per STEP x STEP cell of the map (see _holds).
func _reach(alive: Array[String], closed_region: StringName = &"") -> PackedByteArray:
	var size := Vector2i(roundi(_world.grid.width / STEP), roundi(_world.grid.height / STEP))
	var cells := PackedByteArray() # 0 not visited, 1 closed, 2 reached
	cells.resize(size.x * size.y)
	for tile: Vector2i in _world.terrain:
		if _world.is_passable(tile) and (closed_region == &"" or _world.region_at(tile) != closed_region):
			continue
		for y in range(roundi(tile.y / STEP), roundi((tile.y + 1) / STEP)):
			for x in range(roundi(tile.x / STEP), roundi((tile.x + 1) / STEP)):
				cells[y * size.x + x] = 1
	var radius := _content.rules.enemy_zone_radius - SLACK
	for guard in alive:
		var first := Vector2i(((_guards[guard] - Vector2.ONE * radius) / STEP).floor())
		var last := Vector2i(((_guards[guard] + Vector2.ONE * radius) / STEP).ceil())
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				if (Vector2(x + 0.5, y + 0.5) * STEP).distance_to(_guards[guard]) <= radius:
					cells[y * size.x + x] = 1
	var open: Array[Vector2i] = [Vector2i((_world.party_pos / STEP).floor())]
	while not open.is_empty():
		var point: Vector2i = open.pop_back()
		for y in range(maxi(point.y - 1, 0), mini(point.y + 2, size.y)):
			for x in range(maxi(point.x - 1, 0), mini(point.x + 2, size.x)):
				if cells[y * size.x + x] == 0:
					cells[y * size.x + x] = 2
					open.append(Vector2i(x, y))
	return cells


func _holds(reach: PackedByteArray, point: Vector2) -> bool:
	return reach[floori(point.y / STEP) * roundi(_world.grid.width / STEP) + floori(point.x / STEP)] == 2


func _can_walk(goal: Vector2, alive: Array[String], closed_region: StringName = &"") -> bool:
	return _holds(_reach(alive, closed_region), goal)


func test_every_tile_belongs_to_a_region_and_bad_regions_are_refused() -> void:
	assert_eq(_world.map_id, &"overworld_03", "a new game starts on the big map")
	assert_eq(Vector2i(_world.grid.width, _world.grid.height), Vector2i(168, 56))
	var tiles: Dictionary[StringName, int] = {}
	for tile: Vector2i in _world.terrain:
		tiles[_world.region_at(tile)] = tiles.get(_world.region_at(tile), 0) + 1
	assert_eq(tiles.size(), Ids.REGIONS.size())
	for region_id in Ids.REGIONS:
		assert_gt(tiles.get(region_id, 0), 0, "%s has tiles" % region_id)
		assert_ne(_world.region_names.get(region_id, ""), "", "%s has a name" % region_id)
	assert_eq(_world.region_at(_world.get_party_tile()), Ids.REGION_GREEN_FIELDS)
	assert_eq(_world.region_at(OverworldState.tile_of(_castle())), Ids.REGION_RED_LANDS)

	var head := '{"id": "t", "width": 2, "height": 1, "legend": {"g": "grass"}, "rows": ["gg"], "party_start": [0, 0], '
	var fields := '{"letter": "1", "id": "green_fields", "name": "Green Fields"}'
	assert_true(OverworldMapData.parse(head + '"regions": [%s], "region_rows": ["11"]}' % fields).is_valid())
	for bad: String in ['"region_rows": ["11"]}', '"regions": [%s]}' % fields,
			'"regions": [%s], "region_rows": ["12"]}' % fields, '"regions": [%s], "region_rows": ["1"]}' % fields,
			'"regions": [%s], "region_rows": []}' % fields, '"regions": [%s, %s], "region_rows": ["11"]}' % [fields, fields],
			'"regions": [{"letter": "1", "id": "moon", "name": "Moon"}], "region_rows": ["11"]}']:
		assert_false(OverworldMapData.parse(head + bad).is_valid(), bad)


func test_every_object_is_real_and_can_be_reached() -> void:
	for object_type in Ids.MAP_OBJECT_TYPES:
		assert_gt(_ids_of(object_type).size(), 0, "the map has a %s" % object_type)
	var reach := _reach([])
	for object_id: int in _world.objects:
		var entry := _world.objects[object_id]
		var pos := _world.get_object_pos(object_id)
		assert_true(_holds(reach, pos), "%s at %s can be walked to" % [entry["type"], pos])
		assert_false((_world.preview_path_to(pos)["path"] as PackedVector2Array).is_empty(),
			"a click on the %s at %s finds a path, guards or not" % [entry["type"], pos])
		if entry.has("enemies"):
			for unit_id: StringName in entry["enemies"] + EnemyArmy.ids_from(entry):
				if not _content.units.has_id(unit_id):
					fail_test("unknown unit %s" % unit_id)
	assert_ne(_dungeon(&"dungeon_01"), Vector2.INF)
	assert_ne(_dungeon(&"dungeon_02"), Vector2.INF)


func test_the_map_holds_act_1_and_all_15_places() -> void:
	var counts: Dictionary[StringName, int] = {}
	for object_id: int in _world.objects:
		counts[_world.objects[object_id]["type"]] = counts.get(_world.objects[object_id]["type"], 0) + 1
	assert_gte(counts[Ids.OBJECT_LANDMARK], 40, "landmarks")
	counts.erase(Ids.OBJECT_LANDMARK)
	assert_eq(counts, {Ids.OBJECT_TOWN: 1, Ids.OBJECT_DUNGEON_ENTRANCE: 15, Ids.OBJECT_ENEMY_GROUP: 41,
		Ids.OBJECT_RED_CASTLE: 1, Ids.OBJECT_ENCOUNTER: 15} as Dictionary[StringName, int])
	var met: Array = _ids_of(Ids.OBJECT_ENCOUNTER).map(func(id: int) -> StringName:
		return StringName(_world.objects[id]["encounter_id"]))
	for encounter_id in _content.encounters.get_ids():
		assert_eq(met.count(encounter_id), 1, "%s stands on the map once" % encounter_id)
	var places: Dictionary[StringName, bool] = {}
	for object_id in _ids_of(Ids.OBJECT_DUNGEON_ENTRANCE):
		places[_game.get_dungeon_entrance(object_id)] = true
		assert_not_null(DungeonData.load_file(DungeonData.path_for(_game.get_dungeon_entrance(object_id))))
	assert_eq(places.size(), 15, "every place has one entrance")
	for object_id in _ids_of(Ids.OBJECT_LANDMARK):
		assert_true(Visuals.shared().landmarks.has_id(StringName(_world.objects[object_id]["landmark_id"])),
			"%s has a look" % _world.objects[object_id]["name"])
	for object_id in _ids_of(Ids.OBJECT_ENEMY_GROUP):
		var guard: String = _world.objects[object_id].get("guard", "g1") # groups that guard nothing give what g1 gives
		assert_eq(_world.objects[object_id].get("reward_tier", EncounterRewards.DEFAULT_TIER), 1 if guard == "g1" else 2, guard)


func test_no_way_leads_past_a_living_guard() -> void:
	assert_eq(_guards.size(), 7)
	assert_true(_can_walk(_castle(), []), "the castle can be reached once the guards are gone")
	for guard in ROAD_GUARDS:
		assert_false(_can_walk(_castle(), [guard]), "%s alone closes the road" % guard)
	assert_false(_can_walk(_dungeon(&"dungeon_01"), ["g1"]), "g1 stands before the first dungeon")
	for i in LAST_STRETCH.size() - 1:
		assert_false(_can_walk(_guards[LAST_STRETCH[i + 1]], [LAST_STRETCH[i]]), "the last stretch is fought in order")
	# Each route has its own guard: beating one opens that route only.
	assert_false(_can_walk(_castle(), ["g2", "g3"]))
	assert_false(_can_walk(_castle(), ["g2"], Ids.REGION_RIVER_MARSH), "no way through the forest past g2")
	assert_false(_can_walk(_castle(), ["g3"], Ids.REGION_OLD_FOREST), "no way through the marsh past g3")
	# A zone that holds the party does not stop it, so no other group may stand close enough to hold it at a guard.
	for guard in _guards:
		for object_id in _ids_of(Ids.OBJECT_ENEMY_GROUP):
			var pos := _world.get_object_pos(object_id)
			assert_true(pos == _guards[guard] or pos.distance_to(_guards[guard]) > 2.0 * _content.rules.enemy_zone_radius,
				"no zone overlaps the one of %s" % guard)


func test_both_routes_lead_on_and_take_ten_to_twelve_days() -> void:
	assert_true(_can_walk(_dungeon(&"dungeon_02"), [], Ids.REGION_RIVER_MARSH), "by the forest alone")
	assert_true(_can_walk(_dungeon(&"dungeon_02"), [], Ids.REGION_OLD_FOREST), "by the marsh alone")
	var day := OverworldNav.daily_stamina(_game.army, _content.rules)
	var circles := PackedVector2Array()
	var zones := PackedVector2Array()
	for object_id: int in _world.objects:
		var entry := _world.objects[object_id]
		if entry.has("guard") or entry["type"] == Ids.OBJECT_RED_CASTLE:
			continue
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP and _is_on_crossroads(object_id):
			continue # beaten on the way, like a guard
		circles.append(_world.get_object_pos(object_id))
		if _world.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			zones.append(_world.get_object_pos(object_id))
	for route: Array in [["forest", "g2", Ids.REGION_RIVER_MARSH], ["marsh", "g3", Ids.REGION_OLD_FOREST]]:
		# The same map with the other route's region turned into mountains.
		var terrain := _world.terrain.duplicate()
		for tile: Vector2i in terrain:
			if _world.region_at(tile) == route[2]:
				terrain[tile] = Ids.TERRAIN_MOUNTAIN
		var nav := OverworldNav.new()
		assert_true(nav.setup(Vector2i(_world.grid.width, _world.grid.height), terrain, _content.rules))
		var path := nav.find_path(_world.party_pos, _castle(), circles)
		var cost := nav.path_cost(path)
		gut.p("walk by the %s: %.1f stamina, %.2f days" % [route[0], cost, cost / day])
		assert_between(cost / day, 10.0, 12.0, "days by the %s" % route[0])
		assert_eq(nav.stop_at_zone(path, zones, _content.rules)["index"], -1, "the fights between the crossroads are beside the road")


func test_the_land_is_open_and_full_of_crossroads() -> void:
	var walkable := 0
	var crossroads: Dictionary[StringName, Array] = {}
	var bare: Dictionary[Vector2i, int] = {} # tile -> side of the largest all-grass square that ends there
	var widest := 0
	for y in _world.grid.height:
		for x in _world.grid.width:
			var tile := Vector2i(x, y)
			walkable += int(_world.is_passable(tile))
			bare[tile] = 0
			if _world.terrain[tile] == Ids.TERRAIN_GRASS:
				bare[tile] = 1 + mini(bare.get(tile - Vector2i(1, 0), 0),
					mini(bare.get(tile - Vector2i(0, 1), 0), bare.get(tile - Vector2i(1, 1), 0)))
				widest = maxi(widest, bare[tile])
			elif _world.terrain[tile] == Ids.TERRAIN_ROAD:
				var here: Array = crossroads.get_or_add(_world.region_at(tile), [])
				if _is_crossroads(tile) and here.all(func(other: Vector2i) -> bool: return tile.distance_to(other) > 3.0):
					here.append(tile)
	assert_gt(float(walkable) / _world.terrain.size(), 0.7, "share that can be walked on")
	assert_lte(widest, 8, "no bare grass wider than 8 tiles")
	for region_id in Ids.REGIONS:
		assert_gte(crossroads[region_id].size(), 3, "crossroads in %s" % region_id)


func test_a_group_waits_at_every_crossroads_and_none_follows_the_party_home() -> void:
	var base := _world.get_object_pos(_ids_of(Ids.OBJECT_TOWN)[0])
	var rules := _content.rules
	var groups := _ids_of(Ids.OBJECT_ENEMY_GROUP)
	for tile: Vector2i in _world.terrain:
		var point := OverworldState.tile_centre(tile)
		if _is_crossroads(tile) and point.distance_to(base) > rules.march_home_distance:
			assert_true(groups.any(func(id: int) -> bool: return _world.get_object_pos(id).distance_to(point) < 3.0),
				"a group at the crossroads %s" % tile)
	for object_id in groups:
		if _world.objects[object_id].has("guard"):
			continue
		# As far as a day's points last on a straight road, and no further than it leaves its home.
		var mov := EnemyMarch.slowest_mov(EnemyArmy.ids_from(_world.objects[object_id]), _content.units)
		var reach := minf(EnemyMarch.full_points(mov, rules) / rules.move_costs[Ids.TERRAIN_ROAD], rules.march_home_distance)
		var pos := _world.get_object_pos(object_id)
		assert_gt(pos.distance_to(base), reach + rules.enemy_zone_radius, "the group at %s stays away from the base" % pos)
		if not _is_on_crossroads(object_id):
			for guard in _guards:
				assert_gt(pos.distance_to(_guards[guard]), reach + rules.enemy_zone_radius, "the group at %s and %s" % [pos, guard])


func test_the_last_stretch_gets_harder_up_to_the_castle() -> void:
	var by_stretch: Dictionary[int, int] = {}
	for object_id in _ids_of(Ids.OBJECT_ENEMY_GROUP):
		if _world.objects[object_id].has("stretch"):
			by_stretch[_world.objects[object_id]["stretch"]] = object_id
	assert_eq(by_stretch.size(), LAST_STRETCH.size())
	var armies: Array[int] = []
	for i in LAST_STRETCH.size():
		assert_eq(_world.objects[by_stretch[i + 1]]["guard"], LAST_STRETCH[i])
		armies.append(by_stretch[i + 1])
	armies.append(_ids_of(Ids.OBJECT_RED_CASTLE)[0])
	var before := 0.0
	for object_id in armies:
		var stacks := GameState.make_enemy_stacks(EnemyArmy.ids_from(_world.objects[object_id]), _content)
		var power := 0.0
		for stack in stacks:
			power += PowerRating.stack_power(stack, _content.rules)
		assert_gt(power, before, "%s is stronger than the one before" % _world.objects[object_id].get("guard", "the castle"))
		before = power
