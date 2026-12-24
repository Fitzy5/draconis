extends GutTest
## Scene test for M20-T3: the corner HUD of 4c.8, the buttons and their keys, and the hover tooltip, on a
## new game's overworld at 1280x720.

const SEED := 4242
const WINDOW := Vector2i(1280, 720)

var _view: OverworldView
var _hud: OverworldHud
var _window_before: Vector2i


func before_each() -> void:
	_window_before = get_tree().root.size
	get_tree().root.size = WINDOW
	PauseMenu.pause_tree = false
	SceneRouter.host = self
	GameManager.new_game(SEED)
	_view = SceneRouter.go_to_overworld()
	_hud = _view.hud
	await _settle()


func after_each() -> void:
	PauseMenu.close()
	PauseMenu.pause_tree = true
	FloatingPanel.forget_places()
	if SceneRouter.current != null and is_instance_valid(SceneRouter.current):
		SceneRouter.current.free()
	SceneRouter.current = null
	SceneRouter.host = null
	GameManager.end_game()
	get_tree().root.size = _window_before


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_viewport().push_input(event)
	await _settle()


func _click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
	await _settle()


func _move_mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	get_viewport().push_input(event)
	await _settle()


## Puts the camera on an object and the mouse on its model.
func _hover_object(object_id: int) -> void:
	var at := _view.state.get_object_pos(object_id)
	var node_position := Vector3(at.x, 0.3, at.y)
	_view.camera_rig.follow_target = null
	_view.camera_rig.focus_on(node_position)
	await _settle()
	await _move_mouse(_view.camera_rig.camera.unproject_position(node_position))


func _first(type: StringName) -> int:
	var ids := _view.state.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if _view.state.objects[object_id]["type"] == type:
			return object_id
	return -1


# --- layout -----------------------------------------------------------------------------------------------

func test_top_bar_and_hero_list_are_gone() -> void:
	for name in ["TopBar", "PartyLabel", "HelpLabel"]:
		assert_null(_hud.find_child(name, true, false), "%s is gone" % name)


func test_small_pieces_sit_in_the_corners_without_overlapping() -> void:
	_hud.show_message("Cost 12.5, not all of it is affordable today. Click again to go as far as the green line.")
	await _settle()
	var window := Rect2(Vector2.ZERO, Vector2(WINDOW))
	var middle := Vector2(WINDOW) / 2.0
	var corners: Dictionary[String, Vector2] = {"CommanderPanel": Vector2(-1, -1), "Resources": Vector2(1, -1),
		"Buttons": Vector2(-1, 1), "EndDayButton": Vector2(1, 1)}
	var rects: Array[Rect2] = []
	for name: String in corners:
		var rect := (_hud.get_node("%" + name) as Control).get_global_rect()
		assert_true(window.encloses(rect), "%s is inside the window: %s" % [name, rect])
		assert_eq((rect.get_center() - middle).sign(), corners[name], "%s is in its corner" % name)
		rects.append(rect)
	var message := _hud.message_box.get_global_rect()
	assert_true(window.encloses(message), "message inside the window: %s" % message)
	assert_almost_eq(message.get_center().x, middle.x, 1.0, "message is centred")
	rects.append(message)
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]), "%s and %s do not overlap" % [rects[i], rects[j]])


func test_the_day_is_on_the_end_day_button() -> void:
	assert_eq(_hud.end_day_button.text, "Day 1: End Day")
	await _click(_hud.end_day_button)
	assert_eq(_hud.end_day_button.text, "Day 2: End Day")


func test_an_empty_message_is_hidden() -> void:
	_hud.show_message("Hello")
	assert_true(_hud.message_box.visible)
	_hud.show_message("")
	assert_false(_hud.message_box.visible)


# --- buttons ----------------------------------------------------------------------------------------------

func test_cards_button_and_c_open_and_close_the_cards_panel() -> void:
	await _click(_hud.cards_button)
	assert_true(_hud.cards_screen.visible, "the button opens it")
	await _click(_hud.cards_button)
	assert_false(_hud.cards_screen.visible, "the button closes it")
	await _key(KEY_C)
	assert_true(_hud.cards_screen.visible, "C opens it")
	await _key(KEY_C)
	assert_false(_hud.cards_screen.visible, "C closes it")


func test_menu_button_and_esc_open_and_close_the_menu() -> void:
	await _click(_hud.menu_button)
	assert_true(PauseMenu.is_open(), "the button opens it")
	await _key(KEY_ESCAPE)
	assert_false(PauseMenu.is_open(), "Esc closes it")
	await _key(KEY_ESCAPE)
	assert_true(PauseMenu.is_open(), "Esc opens it")
	PauseMenu.buttons_panel.close_button.pressed.emit()
	assert_false(PauseMenu.is_open(), "X closes it")


# --- tooltip ----------------------------------------------------------------------------------------------

func test_hovering_each_kind_of_object_shows_its_tooltip() -> void:
	var expected: Dictionary[StringName, Array] = {
		Ids.OBJECT_RESOURCE_PILE: ["pile", "Gives "],
		Ids.OBJECT_ENEMY_GROUP: ["", "Victory gives"],
		Ids.OBJECT_DUNGEON_ENTRANCE: ["Old Crypt", "dungeon"],
		Ids.OBJECT_CARD_PICKUP: ["Card pedestal", "Holds the card "],
		Ids.OBJECT_TOWN: ["Your base", "Recruit"],
	}
	for type: StringName in expected:
		await _hover_object(_first(type))
		assert_true(_hud.tooltip.visible, "%s has a tooltip" % type)
		assert_ne(_hud.tooltip_name.text, "", "%s has a name" % type)
		if expected[type][0] != "": # an enemy group is named after its units
			assert_string_contains(_hud.tooltip_name.text, expected[type][0])
		assert_string_contains(_hud.tooltip_gives.text, expected[type][1])
		assert_eq(_hud.tooltip_threat.visible, type == Ids.OBJECT_ENEMY_GROUP, "%s threat line" % type)
		assert_true(Rect2(Vector2.ZERO, Vector2(WINDOW)).encloses(_hud.tooltip.get_global_rect()), "inside")


func test_the_tooltip_threat_is_the_flag_threat() -> void:
	var group := _first(Ids.OBJECT_ENEMY_GROUP)
	var threat := OverworldView.threat_of(EnemyArmy.ids_from(_view.state.objects[group]),
		GameManager.get_content(), GameManager.game)
	await _hover_object(group)
	assert_eq(_hud.tooltip_threat.text, "Threat: %s" % OverworldHud.THREAT_NAMES[threat])


func test_tooltip_goes_away_off_the_object_and_over_the_hud() -> void:
	var town := _first(Ids.OBJECT_TOWN)
	await _hover_object(town)
	assert_true(_hud.tooltip.visible)
	await _move_mouse(_hud.end_day_button.get_global_rect().get_center())
	assert_false(_hud.tooltip.visible, "not over a HUD button")
	await _hover_object(town)
	assert_true(_hud.tooltip.visible)
	_view.camera_rig.focus_on(Vector3(30.0, 0.0, 10.0))
	await _settle()
	assert_false(_hud.tooltip.visible, "the camera moved the object away from under the mouse")
