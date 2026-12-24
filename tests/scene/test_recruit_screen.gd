extends GutTest
## M12-T4 scene test: walking onto the base in the real overworld opens Recruit, buying adds to the army
## shown in the panel, and leaving the base closes it.

var _host: Node
var _view: OverworldView
var _game: GameState
var _base_id: int


func before_each() -> void:
	GameManager.end_game()
	FloatingPanel.forget_places()
	get_tree().root.size = Vector2i(1280, 720)
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.current = null
	GameManager.new_game(4242)
	_game = GameManager.game
	_view = SceneRouter.go_to_overworld()
	await wait_process_frames(2)
	for object_id: int in _game.overworld.objects:
		if _game.overworld.objects[object_id]["type"] == Ids.OBJECT_TOWN:
			_base_id = object_id


func after_each() -> void:
	SceneRouter.host = null
	SceneRouter.current = null
	GameManager.end_game()


func _screen() -> RecruitScreen:
	return _view.hud.recruit_screen


func _click_base() -> void:
	_view.mouse_input.click_point(_game.overworld.get_object_pos(_base_id))


## Two clicks, as a player: preview, then walk; waits for the walk to end.
func _walk_to_base() -> void:
	_click_base()
	_click_base()
	await wait_until(func() -> bool: return _screen().visible, 5.0)


func _row_button(type_id: StringName, button_name: String) -> Button:
	return _screen().rows[type_id].find_child(button_name, true, false) as Button


func _chip_text(type_id: StringName) -> String:
	var chip := _screen().army_grid.get_node("Stack_%s" % type_id)
	return (chip.find_child("Count", true, false) as Label).text


func test_walking_to_the_base_opens_recruit_and_heals() -> void:
	_game.commander.current_hp = 1
	_game.army.champions[0].top_hp = 1
	assert_false(_screen().visible)
	await _walk_to_base()
	assert_true(_screen().visible)
	assert_eq(_game.commander.current_hp, _game.commander.get_max_hp(GameManager.get_content().rules))
	assert_eq(_game.army.champions[0].top_hp, _game.army.champions[0].type.hp)
	assert_string_contains(_view.hud.commander_hp_label.text, "HP %d / " % _game.commander.current_hp)
	assert_eq(_screen().rows.size(), 10, "every creature with weekly growth")


## The task's "Archers" are the Bowman stacks (4b.5: Bowman comes from the Archer; Archer is a champion).
func test_buying_5_bowmen_updates_gold_stock_and_army() -> void:
	_game.overworld.add_resource(Ids.RESOURCE_GOLD, 300)
	await _walk_to_base()
	for i in 4:
		_row_button(&"bowman", "More").pressed.emit()
	assert_eq(_screen().get_amount(&"bowman"), 5)
	_row_button(&"bowman", "Buy").pressed.emit()
	assert_eq(_game.army.find_stack(&"bowman").count, 25)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), 50)
	assert_eq(_game.recruiting.available[&"bowman"], 5)
	assert_eq(_chip_text(&"bowman"), "× 25")
	assert_eq(_screen().summary_label.text, "Gold 50")
	assert_eq(_view.hud.gold_label.text, "Gold 50")


func test_a_new_type_adds_a_stack_and_max_is_limited_by_gold_and_stock() -> void:
	_game.overworld.add_resource(Ids.RESOURCE_GOLD, 1000)
	await _walk_to_base()
	assert_eq(_screen().army_grid.get_child_count(), 3)
	_row_button(&"skirmisher", "Max").pressed.emit()
	assert_eq(_screen().get_amount(&"skirmisher"), 10, "all 10 in stock")
	_row_button(&"cave_bear", "Max").pressed.emit()
	assert_eq(_screen().get_amount(&"cave_bear"), 3)
	_row_button(&"skirmisher", "Buy").pressed.emit()
	assert_eq(_screen().army_grid.get_child_count(), 4)
	assert_eq(_chip_text(&"skirmisher"), "× 10")
	assert_true(_row_button(&"skirmisher", "Buy").disabled, "sold out")
	_row_button(&"cave_bear", "Max").pressed.emit()
	assert_eq(_screen().get_amount(&"cave_bear"), 2, "550 gold buys two bears")
	assert_true(_row_button(&"dragon", "Buy").disabled, "not enough gold")


func test_leaving_closes_it_and_clicking_the_base_reopens_it() -> void:
	await _walk_to_base()
	_screen().close()
	_click_base()
	assert_true(_screen().visible, "a click on the base the party stands on opens it again")
	_view.mouse_input.click_point(Vector2(5.5, 34.5))
	_view.mouse_input.click_point(Vector2(5.5, 34.5))
	assert_eq(_game.get_base_at_party(), -1)
	assert_false(_screen().visible)


func test_end_day_at_the_base_restocks_the_open_panel() -> void:
	await _walk_to_base()
	for i in 7:
		_view.hud.end_day_button.pressed.emit()
	var status := _screen().rows[&"swordsman"].find_child("Status", true, false) as Label
	assert_string_contains(status.text, "24 available")


func test_the_panel_fits_a_720p_window() -> void:
	await _walk_to_base()
	await wait_process_frames(2)
	var window := Rect2(Vector2.ZERO, Vector2(1280, 720))
	assert_true(window.encloses(_screen().get_global_rect()), str(_screen().get_global_rect()))
