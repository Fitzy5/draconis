extends GutTest
## M12-T3 scene test: pressing End Day in the real overworld, opened through GameManager, restocks the base on
## day 8 and day 15. The numbers themselves are tested in tests/unit/test_recruiting.gd.

var _host: Node


func before_each() -> void:
	GameManager.end_game()
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.current = null


func after_each() -> void:
	SceneRouter.host = null
	SceneRouter.current = null
	GameManager.end_game()


func test_end_day_button_restocks_the_base_on_day_8_and_15() -> void:
	GameManager.new_game(4242)
	var view := SceneRouter.go_to_overworld()
	await get_tree().process_frame
	await get_tree().process_frame
	var game := GameManager.game
	var stock_by_day := {}
	for i in 14:
		view.hud.end_day_button.pressed.emit()
		stock_by_day[game.overworld.day] = game.recruiting.available[&"swordsman"]
	assert_eq(game.overworld.day, 15)
	assert_eq(stock_by_day[7], 12, "one week of swordsmen at the start")
	assert_eq(stock_by_day[8], 24)
	assert_eq(stock_by_day[14], 24)
	assert_eq(stock_by_day[15], 36)
	assert_eq(game.recruiting.last_growth_day, 15)
