extends GutTest
## M20-T2 scene test: the main menu, pause menu, save slots and game over are floating panels over a 3D view.

const SEED := 2020

var _host: Node


func before_each() -> void:
	GameManager.end_game()
	GameManager.save_dir = "user://test_saves_m20_t2"
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.current = null
	PauseMenu.pause_tree = false
	PauseMenu.close()


func after_each() -> void:
	PauseMenu.close()
	PauseMenu.pause_tree = true
	SceneRouter.host = null
	SceneRouter.current = null
	GameManager.end_game()
	GameManager.save_dir = SaveSystem.SAVE_DIR


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)
	await wait_process_frames(2)


func _assert_small_panel(panel: FloatingPanel) -> void:
	assert_true(panel.visible, "%s shown" % panel.name)
	assert_not_null(panel.theme, "shared theme")
	assert_true(panel.anchor_right == 0.0 and panel.anchor_bottom == 0.0, "not stretched over the window")
	assert_lt(panel.size.x, 609.0, "small panel")


func test_game_over_is_a_centred_choice_over_the_map() -> void:
	GameManager.new_game(SEED)
	var screen := SceneRouter.go_to_game_over()
	await wait_process_frames(2)
	var panel := screen.get_node("%OverPanel") as FloatingPanel
	_assert_small_panel(panel)
	assert_true(panel.modal)
	assert_false(panel.closable)
	assert_true(screen.get_node("Backdrop") is MapBackdrop)
	await _press_escape()
	assert_true(panel.visible, "the choice cannot be skipped")


func test_pause_and_save_panels_close_with_x() -> void:
	GameManager.new_game(SEED)
	SceneRouter.go_to_overworld()
	await wait_process_frames(2)
	await _press_escape()
	_assert_small_panel(PauseMenu.buttons_panel)
	PauseMenu.save_button.pressed.emit()
	_assert_small_panel(PauseMenu.slots)
	assert_false(PauseMenu.buttons_panel.visible, "one panel at a time")
	PauseMenu.slots.close_button.pressed.emit()
	assert_false(PauseMenu.slots.visible)
	assert_true(PauseMenu.buttons_panel.visible, "X on the slots goes back")
	PauseMenu.buttons_panel.close_button.pressed.emit()
	assert_false(PauseMenu.is_open(), "X on the pause panel resumes")
