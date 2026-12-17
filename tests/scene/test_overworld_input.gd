extends GutTest
## Scene test for M5-T3: loads overworld.tscn on a small map, clicks tiles and checks the party tile,
## stamina, path preview, HUD text and End Day in OverworldState.
##
## Map (y rows, x columns), party starts at (0, 0) with 4 stamina per day:
##   g g g f f
##   g w g f g
## Grass costs 1, forest 2 (stamina costs come from default_rules.tres; asserted below).

const ROWS := ["gggff", "gwgfg"]

var _view: OverworldView
var _content: Content


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])
	assert_eq(_content.rules.terrain_costs[Ids.TERRAIN_GRASS], 1, "grass costs 1")
	assert_eq(_content.rules.terrain_costs[Ids.TERRAIN_FOREST], 2, "forest costs 2")
	var legend := {"g": Ids.TERRAIN_GRASS, "f": Ids.TERRAIN_FOREST, "w": Ids.TERRAIN_WATER}
	var tiles: Dictionary[Vector2i, StringName] = {}
	for y in ROWS.size():
		for x in ROWS[y].length():
			tiles[Vector2i(x, y)] = legend[ROWS[y][x]]
	var state := OverworldState.new()
	assert_true(state.setup_map(5, 2, tiles, _content.rules))
	assert_true(state.place_party(Vector2i(0, 0)))
	state.stamina = 4
	state.add_resource(Ids.RESOURCE_FOOD, 10)
	state.add_resource(Ids.RESOURCE_GOLD, 7)
	_view = (load("res://src/scenes/overworld/overworld.tscn") as PackedScene).instantiate()
	_view.state = state # skip the default world
	_view.rules = _content.rules
	for i in 2:
		_view.party.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(&"knight"), Ids.SIDE_HERO))
	add_child_autofree(_view)
	_view.show_state(state)


func test_first_click_previews_without_moving():
	_view.mouse_input.click_tile(Vector2i(2, 0))
	var preview := _view.mouse_input.preview
	assert_eq(preview["tile"], Vector2i(2, 0))
	assert_eq(preview["cost"], 2, "two grass tiles")
	assert_true(preview["reachable"])
	assert_eq(_view.state.party_tile, Vector2i(0, 0), "party did not move")
	assert_eq(_view.state.stamina, 4, "stamina not spent")
	assert_not_null(_view.get_node_or_null("PathPreview"), "preview is drawn")


func test_second_click_moves_party_and_spends_stamina():
	_view.mouse_input.click_tile(Vector2i(2, 0))
	_view.mouse_input.click_tile(Vector2i(2, 0))
	assert_eq(_view.state.party_tile, Vector2i(2, 0))
	assert_eq(_view.state.stamina, 2)
	assert_true(_view.mouse_input.preview.is_empty(), "preview cleared after the move")
	assert_eq(_view.hud.stamina_label.text, "Stamina 2 / 20")


func test_unaffordable_tile_shows_red_steps_and_moves_only_as_far_as_stamina_allows():
	# (3, 0) is forest: path cost 1 + 1 + 2 = 4 fits; (4, 0) costs 6 against 4 stamina.
	_view.mouse_input.click_tile(Vector2i(4, 0))
	var preview := _view.mouse_input.preview
	assert_eq(preview["cost"], 6)
	assert_false(preview["reachable"], "not reachable today")
	assert_eq(preview["affordable_steps"], 3, "first 3 steps are green, the rest red")
	_view.mouse_input.click_tile(Vector2i(4, 0))
	assert_eq(_view.state.party_tile, Vector2i(3, 0), "stopped at the last affordable tile")
	assert_eq(_view.state.stamina, 0)


func test_clicking_another_tile_moves_the_preview_not_the_party():
	_view.mouse_input.click_tile(Vector2i(2, 0))
	_view.mouse_input.click_tile(Vector2i(2, 1))
	assert_eq(_view.mouse_input.preview["tile"], Vector2i(2, 1))
	assert_eq(_view.state.party_tile, Vector2i(0, 0))


func test_unreachable_tile_has_no_preview_and_cancel_clears_it():
	_view.mouse_input.click_tile(Vector2i(1, 1)) # water
	assert_true(_view.mouse_input.preview.is_empty(), "water has no path")
	_view.mouse_input.click_tile(Vector2i(1, 0))
	assert_false(_view.mouse_input.preview.is_empty())
	_view.mouse_input.clear_preview()
	assert_true(_view.mouse_input.preview.is_empty())
	assert_null(_view.get_node_or_null("PathPreview"), "drawing removed")


func test_screen_click_hits_the_tile_under_the_cursor():
	await wait_frames(2) # camera needs a frame to take its transform
	var camera := _view.camera_rig.camera
	var target := Vector2i(2, 1)
	var screen := camera.unproject_position(OverworldView.tile_to_world(target))
	assert_eq(_view.tile_at_screen(screen), target)


func test_hud_shows_day_stamina_and_resources():
	assert_eq(_view.hud.day_label.text, "Day 1")
	assert_eq(_view.hud.stamina_label.text, "Stamina 4 / 20")
	assert_eq(_view.hud.gold_label.text, "Gold 7")
	assert_eq(_view.hud.food_label.text, "Food 10")
	assert_eq(_view.hud.wood_label.text, "Wood 0")


func test_end_day_button_starts_next_day_refills_stamina_and_feeds_party():
	_view.mouse_input.click_tile(Vector2i(2, 0))
	_view.mouse_input.click_tile(Vector2i(2, 0))
	_view.hud.end_day_button.pressed.emit()
	assert_eq(_view.state.day, 2)
	assert_eq(_view.state.stamina, _content.rules.stamina_per_day)
	assert_eq(_view.state.get_resource(Ids.RESOURCE_FOOD), 8, "2 heroes ate 1 food each")
	assert_eq(_view.hud.day_label.text, "Day 2")
	assert_eq(_view.hud.food_label.text, "Food 8")
	assert_eq(_view.hud.stamina_label.text, "Stamina 20 / 20")
	assert_string_contains(_view.hud.message_label.text, "Day 2")


func test_collecting_a_pile_updates_the_hud():
	_view.state.add_object(Ids.OBJECT_RESOURCE_PILE, Vector2i(1, 0), {"resource": Ids.RESOURCE_WOOD, "amount": 5})
	_view.refresh_objects()
	_view.mouse_input.click_tile(Vector2i(1, 0))
	_view.mouse_input.click_tile(Vector2i(1, 0))
	assert_eq(_view.state.get_resource(Ids.RESOURCE_WOOD), 5)
	assert_eq(_view.hud.wood_label.text, "Wood 5")
