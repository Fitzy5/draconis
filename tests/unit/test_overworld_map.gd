extends GutTest
# M5-T2: the overworld map file and the camera/view math (all headless).
#   - data/maps/overworld_01.json is a valid 40x40 map, every object reachable from the party start;
#   - OverworldMapData rejects bad files without crashing and fills an OverworldState;
#   - OverworldCamera pan, rotate, zoom, bounds, edge scroll and follow behave as specified;
#   - the overworld scene loads and draws one tile per map tile and one box per object.

const MAP_PATH := "res://data/maps/overworld_01.json"
const SCENE_PATH := "res://src/scenes/overworld/overworld.tscn"

var _content: Content


func before_all():
	_content = Content.load_default()


func _state_from_file() -> OverworldState:
	var map_data := OverworldMapData.load_file(MAP_PATH)
	assert_true(map_data.is_valid(), "map file should be valid: %s" % [map_data.errors])
	var state := OverworldState.new()
	assert_true(map_data.apply_to(state, _content.rules))
	return state


func _scene() -> OverworldView:
	var view: OverworldView = (load(SCENE_PATH) as PackedScene).instantiate()
	add_child_autofree(view)
	return view


# --- map data ---

func test_map_file_is_40_by_40() -> void:
	var map_data := OverworldMapData.load_file(MAP_PATH)
	assert_eq(map_data.width, 40)
	assert_eq(map_data.height, 40)
	assert_eq(map_data.terrain.size(), 1600)


func test_map_uses_every_terrain_and_object_type() -> void:
	var state := _state_from_file()
	var kinds: Dictionary = {}
	for tile in state.terrain:
		kinds[state.terrain[tile]] = true
	for terrain_id in Ids.TERRAINS:
		assert_true(kinds.has(terrain_id), "terrain %s should appear" % terrain_id)
	var types: Dictionary = {}
	for object_id in state.objects:
		types[state.objects[object_id]["type"]] = true
	for object_type in Ids.MAP_OBJECT_TYPES:
		assert_true(types.has(object_type), "object type %s should appear" % object_type)


func test_every_object_can_be_reached_from_party_start() -> void:
	var state := _state_from_file()
	for object_id in state.objects:
		var tile: Vector2i = state.objects[object_id]["tile"]
		assert_false((state.preview_path_to(state.get_object_pos(object_id))["path"] as PackedVector2Array).is_empty(),
			"object %d at %s unreachable" % [object_id, tile])


func test_map_objects_name_real_enemies_and_cards() -> void:
	var state := _state_from_file()
	for object_id in state.objects:
		var entry: Dictionary = state.objects[object_id]
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP:
			for enemy_id in entry["enemies"]:
				assert_true(_content.units.has_id(enemy_id), "unknown enemy %s" % enemy_id)
			for enemy_id in EnemyArmy.ids_from(entry):
				assert_true(_content.units.has_id(enemy_id), "unknown enemy %s in the army" % enemy_id)
		elif entry["type"] == Ids.OBJECT_CARD_PICKUP:
			assert_true(_content.cards.has_id(StringName(entry["card_id"])), "unknown card %s" % entry["card_id"])


func test_party_starts_on_passable_tile_with_known_position() -> void:
	var state := _state_from_file()
	assert_eq(state.get_party_tile(), Vector2i(5, 34))
	assert_true(state.is_passable(state.get_party_tile()))


func test_parse_rejects_bad_files_without_crashing() -> void:
	var bad := [
		"not json",
		"[1, 2]",
		'{"width": 0, "height": 2}',
		'{"width": 2, "height": 2, "legend": {"g": "grass"}, "rows": ["gg"], "party_start": [0, 0]}',
		'{"width": 2, "height": 1, "legend": {"g": "grass"}, "rows": ["gx"], "party_start": [0, 0]}',
		'{"width": 2, "height": 1, "legend": {"g": "lava"}, "rows": ["gg"], "party_start": [0, 0]}',
		'{"width": 2, "height": 1, "legend": {"g": "grass"}, "rows": ["gg"]}',
		'{"width": 2, "height": 1, "legend": {"g": "grass"}, "rows": ["g"], "party_start": [0, 0]}',
	]
	for text: String in bad:
		var map_data := OverworldMapData.parse(text)
		assert_false(map_data.is_valid(), "should be invalid: %s" % text)
		assert_false(map_data.apply_to(OverworldState.new(), _content.rules))
		assert_push_error("map has errors")
	assert_false(OverworldMapData.load_file("res://data/maps/nope.json").is_valid())


func test_apply_fails_on_object_with_missing_fields() -> void:
	var text := '{"id": "t", "width": 2, "height": 1, "legend": {"g": "grass"}, "rows": ["gg"], "party_start": [0, 0], "objects": [{"type": "resource_pile", "tile": [1, 0]}]}'
	var map_data := OverworldMapData.parse(text)
	assert_true(map_data.is_valid())
	assert_false(map_data.apply_to(OverworldState.new(), _content.rules))
	assert_push_error("needs a known 'resource'")


func test_small_map_round_trip() -> void:
	var text := '{"id": "t", "width": 3, "height": 1, "legend": {"g": "grass", "f": "forest"}, "rows": ["gfg"], "party_start": [0, 0], "objects": [{"type": "resource_pile", "tile": [2, 0], "resource": "gold", "amount": 50}]}'
	var state := OverworldState.new()
	assert_true(OverworldMapData.parse(text).apply_to(state, _content.rules))
	assert_eq(state.terrain[Vector2i(1, 0)], Ids.TERRAIN_FOREST)
	state.stamina = 20
	assert_true(state.move_party_to(Vector2(2.5, 0.5)).ok)
	assert_eq(state.get_resource(Ids.RESOURCE_GOLD), 50)


# --- camera ---

func test_edge_direction() -> void:
	var size := Vector2(1000, 600)
	assert_eq(OverworldCamera.edge_direction(Vector2(500, 300), size, 10.0), Vector2.ZERO)
	assert_eq(OverworldCamera.edge_direction(Vector2(3, 300), size, 10.0), Vector2(-1, 0))
	assert_eq(OverworldCamera.edge_direction(Vector2(998, 300), size, 10.0), Vector2(1, 0))
	assert_eq(OverworldCamera.edge_direction(Vector2(500, 2), size, 10.0), Vector2(0, -1))
	assert_eq(OverworldCamera.edge_direction(Vector2(998, 598), size, 10.0), Vector2(1, 1))
	assert_eq(OverworldCamera.edge_direction(Vector2(-5, 300), size, 10.0), Vector2.ZERO, "outside the window")


func test_pan_moves_along_screen_axes_and_stays_in_bounds() -> void:
	var rig := _scene().camera_rig
	rig.edge_scroll_enabled = false
	rig.focus_on(Vector3(20, 0, 20))
	rig.pan(Vector2(1, 0), 0.1) # right
	assert_gt(rig.position.x, 20.0)
	assert_almost_eq(rig.position.z, 20.0, 0.001)
	rig.focus_on(Vector3(20, 0, 20))
	rig.pan(Vector2(0, -1), 0.1) # up the screen = north = -z at yaw 0
	assert_lt(rig.position.z, 20.0)
	rig.focus_on(Vector3(20, 0, 20))
	rig.rotate_view(PI / 2.0)
	rig.pan(Vector2(0, -1), 0.1) # after a quarter turn "up" is another world axis
	assert_almost_eq(rig.position.z, 20.0, 0.001)
	assert_gt(absf(rig.position.x - 20.0), 0.01)
	rig.pan(Vector2(1, 0), 1000.0)
	assert_true(rig.bounds.has_point(Vector2(rig.position.x, rig.position.z)) or rig.position.x == rig.bounds.end.x
		or rig.position.z == rig.bounds.end.y or rig.position.x == 0.0 or rig.position.z == 0.0, "clamped")
	assert_between(rig.position.x, 0.0, 40.0)
	assert_between(rig.position.z, 0.0, 40.0)


func test_zoom_is_clamped_and_changes_camera_distance() -> void:
	var rig := _scene().camera_rig
	var before := rig.distance
	rig.zoom(1.0)
	assert_lt(rig.distance, before)
	assert_almost_eq(rig.camera.position.z, rig.distance, 0.0001)
	rig.zoom(1000.0)
	assert_eq(rig.distance, rig.min_distance)
	rig.zoom(-1000.0)
	assert_eq(rig.distance, rig.max_distance)


func test_camera_is_tilted_and_looks_at_focus_point() -> void:
	var rig := _scene().camera_rig
	rig.focus_on(Vector3(10, 0, 10))
	var forward := -rig.camera.global_transform.basis.z
	assert_lt(forward.y, -0.5, "looks down")
	assert_gt(forward.y, -0.99, "but not straight down")
	# the view ray through the focus point hits the ground at the focus point
	var origin := rig.camera.global_position
	var hit := origin + forward * (-origin.y / forward.y)
	assert_almost_eq(hit.x, 10.0, 0.01)
	assert_almost_eq(hit.z, 10.0, 0.01)


func test_rotate_wraps_and_turns_camera() -> void:
	var rig := _scene().camera_rig
	rig.rotate_view(PI * 1.5)
	assert_between(rig.yaw, -PI, PI)
	assert_almost_eq(rig.rotation.y, rig.yaw, 0.0001)


func test_manual_pan_stops_following() -> void:
	var rig := _scene().camera_rig
	var target := Node3D.new()
	add_child_autofree(target)
	rig.follow(target)
	rig.pan(Vector2(1, 0), 0.1)
	assert_null(rig.follow_target)


# --- scene ---

func test_scene_draws_one_tile_per_map_tile_and_one_box_per_object() -> void:
	var view := _scene()
	assert_not_null(view.state, "default world loaded")
	var tiles := 0
	for holder in view.get_node("Terrain").get_children():
		tiles += (holder as MultiMeshInstance3D).multimesh.instance_count
	assert_eq(tiles, 1600)
	assert_eq(view.get_node("Objects").get_child_count(), view.state.objects.size())
	assert_eq(view.state.stamina, float(OverworldNav.daily_stamina(GameManager.game.army, _content.rules)))


func test_camera_starts_on_the_party() -> void:
	var view := _scene()
	var party := OverworldView.tile_to_world(view.state.get_party_tile())
	assert_almost_eq(view.camera_rig.position.x, party.x, 0.01)
	assert_almost_eq(view.camera_rig.position.z, party.z, 0.01)


func test_camera_follows_party_when_it_moves() -> void:
	var view := _scene()
	view.camera_rig.edge_scroll_enabled = false
	var start := view.state.get_party_tile()
	var target := start + Vector2i(6, 0)
	assert_true(view.state.is_passable(target) and view.state.get_object_at(target) == -1)
	view.mouse_input.click_tile(target) # first click previews
	view.mouse_input.click_tile(target) # second click moves
	assert_eq(view.camera_rig.follow_target, view.get_node("Party"))
	var moved_to := view.state.get_party_tile()
	assert_ne(moved_to, start, "party moved in state")
	await wait_seconds(view.STEP_SECONDS * (moved_to.x - start.x) + 1.5)
	var goal := OverworldView.tile_to_world(moved_to)
	assert_almost_eq(view.get_node("Party").position.x, goal.x, 0.01)
	assert_almost_eq(view.camera_rig.position.x, goal.x, 0.2)
	assert_almost_eq(view.camera_rig.position.z, goal.z, 0.2)


func test_tile_at_screen_matches_projection() -> void:
	var view := _scene()
	var tile := view.state.get_party_tile() + Vector2i(2, -1)
	var screen := view.camera_rig.camera.unproject_position(OverworldView.tile_to_world(tile))
	assert_eq(view.tile_at_screen(screen), tile)


func test_start_resources_are_read_and_checked() -> void:
	var map_data := OverworldMapData.load_file(MAP_PATH)
	assert_eq(map_data.start_resources[Ids.RESOURCE_FOOD], 18, "the try-out map starts with food")
	var head := '{"width": 1, "height": 1, "legend": {"g": "grass"}, "rows": ["g"], "party_start": [0, 0], "start_resources": '
	assert_eq(OverworldMapData.parse(head + '{"gold": 5}}').start_resources[Ids.RESOURCE_GOLD], 5)
	assert_false(OverworldMapData.parse(head + '{"mana": 5}}').is_valid(), "unknown resource")
	assert_false(OverworldMapData.parse(head + '{"gold": -1}}').is_valid(), "negative amount")
	assert_false(OverworldMapData.parse(head + '{"gold": 1.5}}').is_valid(), "fraction")
	assert_false(OverworldMapData.parse(head + '[1]}').is_valid(), "not an object")
