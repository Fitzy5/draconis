extends GutTest
## Scene test for M13-T2 (replaces the M5-T3 tile clicks): loads overworld.tscn on a small map, clicks
## points and checks the party position, stamina, path preview, HUD text and End Day in OverworldState.
##
## Map (8x5, grass except a water column), party starts at (0.5, 0.5):
##   g g g g g g f f
##   g g g g g g f f
##   g g g w g g g g
##   g g g w g g g g
##   g g g g g g g g
## Grass costs 1 per unit of distance, forest 2.

const ROWS := ["ggggggff", "ggggggff", "gggwgggg", "gggwgggg", "gggggggg"]
const START := Vector2(0.5, 0.5)

var _view: OverworldView
var _content: Content


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])
	assert_eq(_content.rules.move_costs[Ids.TERRAIN_GRASS], 1.0, "grass costs 1")
	assert_eq(_content.rules.move_costs[Ids.TERRAIN_FOREST], 2.0, "forest costs 2")
	var legend := {"g": Ids.TERRAIN_GRASS, "f": Ids.TERRAIN_FOREST, "w": Ids.TERRAIN_WATER}
	var tiles: Dictionary[Vector2i, StringName] = {}
	for y in ROWS.size():
		for x in ROWS[y].length():
			tiles[Vector2i(x, y)] = legend[ROWS[y][x]]
	var state := OverworldState.new()
	assert_true(state.setup_map(8, 5, tiles, _content.rules))
	assert_true(state.place_party(Vector2i(0, 0)))
	state.stamina = 6
	state.add_resource(Ids.RESOURCE_FOOD, 10)
	state.add_resource(Ids.RESOURCE_GOLD, 7)
	_view = (load("res://src/scenes/overworld/overworld.tscn") as PackedScene).instantiate()
	_view.state = state # skip the default world
	_view.rules = _content.rules
	for type_id: StringName in [&"swordsman", &"bowman"]:
		_view.army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 5, _content.rules)
	add_child_autofree(_view)
	_view.show_state(state)


## Clicks the same point twice: preview, then move.
func _go(point: Vector2) -> void:
	_view.mouse_input.click_point(point)
	_view.mouse_input.click_point(point)


func test_first_click_previews_without_moving() -> void:
	var target := Vector2(3.7, 1.9)
	_view.mouse_input.click_point(target)
	var preview := _view.mouse_input.preview
	assert_eq(preview["target"], target)
	assert_almost_eq(preview["cost"] as float, START.distance_to(target), 0.001, "a straight line on grass")
	assert_true(preview["reachable"])
	assert_eq(_view.state.party_pos, START, "party did not move")
	assert_eq(_view.state.stamina, 6.0, "stamina not spent")
	assert_not_null(_view.get_node_or_null("PathPreview/Reachable"), "green line")
	assert_null(_view.get_node_or_null("PathPreview/Beyond"), "nothing is out of reach")
	assert_eq((_view.get_node("PathPreview/CostLabel") as Label3D).text, "Cost 3.5")
	assert_string_contains(_view.hud.message_label.text, "Cost 3.5")


func test_second_click_moves_party_in_any_direction_and_spends_stamina() -> void:
	var target := Vector2(3.7, 1.9)
	_go(target)
	assert_eq(_view.state.party_pos, target)
	assert_eq(_view.state.get_party_tile(), Vector2i(3, 1))
	assert_almost_eq(_view.state.stamina, 6.0 - START.distance_to(target), 0.001)
	assert_true(_view.mouse_input.preview.is_empty(), "preview cleared after the move")
	assert_null(_view.get_node_or_null("PathPreview"))
	assert_eq(_view.hud.stamina_label.text, "Stamina 2.5 / 30")


func test_a_click_close_to_the_previewed_point_confirms_it() -> void:
	_view.mouse_input.click_point(Vector2(3.0, 0.5))
	_view.mouse_input.click_point(Vector2(3.2, 0.6))
	assert_eq(_view.state.party_pos, Vector2(3.0, 0.5), "walked to the previewed point")


func test_marker_walks_smoothly_and_the_camera_follows() -> void:
	_view.camera_rig.edge_scroll_enabled = false
	var marker := _view.get_node("Party") as Node3D
	var target := Vector2(4.5, 1.5)
	_go(target)
	assert_eq(_view.camera_rig.follow_target, marker)
	assert_almost_eq(marker.position.x, START.x, 0.01, "the walk starts where the party was")
	await wait_seconds(_view.STEP_SECONDS * START.distance_to(target) * 0.5)
	assert_between(marker.position.x, START.x + 0.5, target.x - 0.5, "half way there, between tiles")
	await wait_seconds(_view.STEP_SECONDS * START.distance_to(target) * 0.5 + 1.0)
	assert_almost_eq(marker.position.x, target.x, 0.01)
	assert_almost_eq(marker.position.z, target.y, 0.01)
	assert_almost_eq(_view.camera_rig.position.x, target.x, 0.2)


func test_unaffordable_point_shows_red_and_moves_only_as_far_as_stamina_allows() -> void:
	var target := Vector2(7.5, 0.5) # 5.5 of grass, then 1.5 of forest at 2 = 8.5 against 6 stamina
	_view.mouse_input.click_point(target)
	var preview := _view.mouse_input.preview
	assert_almost_eq(preview["cost"] as float, 8.5, 0.001)
	assert_false(preview["reachable"], "not reachable today")
	assert_almost_eq((preview["affordable"] as PackedVector2Array)[-1].x, 6.25, 0.001, "green up to here")
	assert_not_null(_view.get_node_or_null("PathPreview/Reachable"), "green part")
	assert_not_null(_view.get_node_or_null("PathPreview/Beyond"), "red part")
	_view.mouse_input.click_point(target)
	assert_almost_eq(_view.state.party_pos.x, 6.25, 0.001, "stopped at the last affordable point")
	assert_eq(_view.state.stamina, 0.0)
	assert_string_contains(_view.hud.message_label.text, "Out of stamina")


func test_clicking_elsewhere_moves_the_preview_not_the_party() -> void:
	_view.mouse_input.click_point(Vector2(2.5, 0.5))
	_view.mouse_input.click_point(Vector2(2.5, 2.5))
	assert_eq(_view.mouse_input.preview["target"], Vector2(2.5, 2.5))
	assert_eq(_view.state.party_pos, START)


func test_unreachable_point_has_no_preview_and_cancel_clears_it() -> void:
	_view.mouse_input.click_point(Vector2(3.5, 2.5)) # water
	assert_true(_view.mouse_input.preview.is_empty(), "water has no path")
	assert_eq(_view.hud.message_label.text, "No path there")
	_view.mouse_input.click_point(START)
	assert_eq(_view.hud.message_label.text, "The party is already there")
	_view.mouse_input.click_point(Vector2(1.5, 0.5))
	assert_false(_view.mouse_input.preview.is_empty())
	_view.mouse_input.clear_preview()
	assert_true(_view.mouse_input.preview.is_empty())
	assert_null(_view.get_node_or_null("PathPreview"), "drawing removed")


func test_walking_into_an_enemy_zone_stops_there_and_locks_clicks_until_arrival() -> void:
	var group := _view.state.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(4, 0), {"enemies": [&"goblin"]})
	_view.refresh_objects()
	watch_signals(_view)
	_view.mouse_input.click_point(Vector2(4.5, 0.5))
	assert_eq(_view.mouse_input.preview["zone_object_id"], group)
	assert_string_contains(_view.hud.message_label.text, "starts a battle")
	_view.mouse_input.click_point(Vector2(4.5, 0.5))
	assert_almost_eq(_view.state.party_pos.x, 3.0, 0.001, "1.5 units short of the group")
	assert_true(_view.is_arriving())
	var stopped_at := _view.state.party_pos
	_go(Vector2(0.5, 0.5))
	assert_eq(_view.state.party_pos, stopped_at, "no walking away while the battle is coming")
	assert_signal_not_emitted(_view, "enemy_group_reached")
	await wait_for_signal(_view.enemy_group_reached, 3.0)
	assert_signal_emitted_with_parameters(_view, "enemy_group_reached", [group])
	assert_false(_view.is_arriving())


func test_screen_click_hits_the_point_and_the_object_under_the_cursor() -> void:
	var group := _view.state.add_object(Ids.OBJECT_ENEMY_GROUP, Vector2i(5, 3), {"enemies": [&"goblin"]})
	_view.refresh_objects()
	await wait_frames(2) # camera needs a frame to take its transform
	var camera := _view.camera_rig.camera
	var height: float = OverworldView.TERRAIN_LOOK[Ids.TERRAIN_GRASS]["height"]
	var target := Vector2(2.3, 1.7)
	var screen := camera.unproject_position(Vector3(target.x, height, target.y))
	assert_almost_eq(_view.point_at_screen(screen).distance_to(target), 0.0, 0.01)
	var box_top := camera.unproject_position(Vector3(5.5, height + 0.75, 3.5))
	assert_eq(_view.point_at_screen(box_top), _view.state.get_object_pos(group), "clicking a box picks it")


func test_hud_shows_day_stamina_and_resources() -> void:
	assert_eq(_view.hud.end_day_button.text, "Day 1: End Day")
	assert_eq(_view.hud.stamina_label.text, "Stamina 6 / 30")
	assert_eq(_view.hud.gold_label.text, "Gold 7")
	assert_eq(_view.hud.food_label.text, "Food 10")
	assert_eq(_view.hud.wood_label.text, "Wood 0")


func test_end_day_button_starts_next_day_refills_stamina_and_feeds_party() -> void:
	_go(Vector2(2.5, 0.5))
	_view.hud.end_day_button.pressed.emit()
	assert_eq(_view.state.day, 2)
	assert_eq(_view.state.stamina, 30.0)
	assert_eq(_view.state.get_resource(Ids.RESOURCE_FOOD), 8, "2 stacks ate 1 food each")
	assert_eq(_view.hud.end_day_button.text, "Day 2: End Day")
	assert_eq(_view.hud.food_label.text, "Food 8")
	assert_eq(_view.hud.stamina_label.text, "Stamina 30 / 30")
	assert_string_contains(_view.hud.message_label.text, "Day 2")


func test_collecting_a_pile_updates_the_hud() -> void:
	_view.state.add_object(Ids.OBJECT_RESOURCE_PILE, Vector2i(1, 0), {"resource": Ids.RESOURCE_WOOD, "amount": 5})
	_view.refresh_objects()
	_go(Vector2(1.7, 0.6)) # within the pile's circle
	assert_eq(_view.state.party_pos, Vector2(1.5, 0.5), "walked onto the pile")
	assert_eq(_view.state.get_resource(Ids.RESOURCE_WOOD), 5)
	assert_eq(_view.hud.wood_label.text, "Wood 5")
