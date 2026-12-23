extends GutTest
## M20-T1 scene test: FloatingPanel and PanelLayer (UI rules in ROADMAP 4c.8). The panels live in their own
## 1280x720 SubViewport, and mouse and keys are pushed into it as real input events. A spy node stands in for
## the game behind the UI: whatever reaches its _unhandled_input got through.

const PANEL := preload("res://src/scenes/ui/floating_panel.tscn")
const WINDOW := Vector2i(1280, 720)


class Spy extends Node:
	var clicks := 0
	var wheels := 0
	var escapes := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
				clicks += 1
			else:
				wheels += 1
		elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			escapes += 1


var _viewport: SubViewport
var _spy: Spy
var _layer: PanelLayer


func before_each() -> void:
	FloatingPanel.forget_places()
	_viewport = SubViewport.new()
	_viewport.size = WINDOW
	add_child_autofree(_viewport)
	_spy = Spy.new()
	_viewport.add_child(_spy)
	_layer = PanelLayer.new()
	_viewport.add_child(_layer)


func after_all() -> void:
	FloatingPanel.forget_places()


func _panel(title: String, modal := false, closable := true) -> FloatingPanel:
	var panel := PANEL.instantiate() as FloatingPanel
	panel.title = title
	panel.modal = modal
	panel.closable = closable
	panel.custom_minimum_size = Vector2(400, 300)
	_layer.add_child(panel)
	return panel


func _mouse(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else 0
	event.position = point
	event.global_position = point
	_viewport.push_input(event)


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse(point, button, true)
	_mouse(point, button, false)


func _drag(from: Vector2, to: Vector2) -> void:
	_mouse(from, MOUSE_BUTTON_LEFT, true)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = to - from
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_viewport.push_input(motion)
	_mouse(to, MOUSE_BUTTON_LEFT, false)


func _esc() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	_viewport.push_input(event)


func _title_point(panel: FloatingPanel) -> Vector2:
	return panel.title_bar.get_global_rect().position + Vector2(40, 10)


func _open(panel: FloatingPanel) -> void:
	panel.open_panel()
	await get_tree().process_frame


func _inside(panel: FloatingPanel) -> bool:
	return Rect2(Vector2.ZERO, Vector2(WINDOW)).encloses(panel.get_rect())


func test_panel_has_a_title_an_x_and_content() -> void:
	var panel := _panel("Army")
	assert_false(panel.visible, "starts closed")
	await _open(panel)
	assert_true(panel.visible)
	assert_eq(panel.title_label.text, "Army")
	assert_true(panel.close_button.visible)
	assert_not_null(panel.body)
	assert_true(_inside(panel))


func test_theme_is_shared_with_readable_text_and_a_gold_border() -> void:
	var panel := _panel("Army")
	await _open(panel)
	assert_eq(panel.theme.resource_path, "res://art/ui/theme.tres")
	assert_gte(panel.theme.default_font_size, 16)
	assert_eq(panel.theme.default_font.resource_path, "res://art/fonts/aileron-regular.woff")
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_lt(box.bg_color.a, 1.0, "see-through")
	assert_gt(box.corner_radius_top_left, 0, "rounded")
	assert_eq(box.border_width_left, 1, "thin")
	assert_gt(box.border_color.r, box.border_color.b, "gold")


func test_drag_by_the_title() -> void:
	var panel := _panel("Army")
	await _open(panel)
	var start := panel.position
	var from := _title_point(panel)
	_drag(from, from + Vector2(-300, 120))
	assert_eq(panel.position, start + Vector2(-300, 120))
	var moved := panel.position
	_drag(panel.get_global_rect().get_center(), Vector2(100, 100))
	assert_eq(panel.position, moved, "dragging the content does not move it")


func test_drag_stays_inside_the_window() -> void:
	var panel := _panel("Army")
	await _open(panel)
	for target in [Vector2(-500, -500), Vector2(3000, -500), Vector2(3000, 3000), Vector2(-500, 3000)]:
		_drag(_title_point(panel), target)
		assert_true(_inside(panel), "after dragging to %s: %s" % [target, panel.get_rect()])
	assert_eq(panel.position, Vector2(0, WINDOW.y - panel.size.y), "pushed into the bottom left corner")


func test_it_stays_inside_when_the_window_shrinks() -> void:
	var panel := _panel("Army")
	await _open(panel)
	_viewport.size = Vector2i(640, 480)
	await get_tree().process_frame
	assert_true(Rect2(0, 0, 640, 480).encloses(panel.get_rect()), str(panel.get_rect()))


func test_it_remembers_where_it_was_dragged() -> void:
	var panel := _panel("Army")
	await _open(panel)
	var from := _title_point(panel)
	_drag(from, from + Vector2(-500, 200))
	var place := panel.position
	panel.close()
	await _open(panel)
	assert_eq(panel.position, place)
	panel.free()
	var again := _panel("Army") # e.g. the overworld after a battle: a new node, the same place
	await _open(again)
	assert_eq(again.position, place)


func test_x_closes_the_panel() -> void:
	var panel := _panel("Army")
	await _open(panel)
	watch_signals(panel)
	_click(panel.close_button.get_global_rect().get_center())
	assert_false(panel.visible)
	assert_signal_emit_count(panel, "closed", 1)


func test_esc_closes_only_the_top_panel() -> void:
	var first := _panel("Army")
	var second := _panel("Cards")
	await _open(first)
	await _open(second)
	_esc()
	assert_false(second.visible, "the top one closes")
	assert_true(first.visible, "the one under it stays")
	assert_eq(_spy.escapes, 0, "Esc was used up")
	_esc()
	assert_false(first.visible)
	assert_eq(_spy.escapes, 0)
	_esc()
	assert_eq(_spy.escapes, 1, "with no panel open, Esc goes on to the game (pause menu)")


func test_click_brings_a_panel_to_the_front() -> void:
	var first := _panel("Army")
	var second := _panel("Cards")
	await _open(first)
	await _open(second)
	assert_false(first.get_rect().intersects(second.get_rect()), "they open side by side")
	var from := _title_point(second)
	_drag(from, _title_point(first) + Vector2(80, 80)) # overlap them
	assert_true(first.get_rect().intersects(second.get_rect()))
	assert_eq(_layer.get_top_panel(), second)
	var uncovered := first.get_global_rect().position + Vector2(5, 100)
	assert_false(second.get_global_rect().has_point(uncovered))
	_click(uncovered)
	assert_eq(_layer.get_top_panel(), first)
	_esc()
	assert_false(first.visible, "Esc closes the one now in front")
	assert_true(second.visible)


func test_a_third_panel_closes_the_oldest() -> void:
	var first := _panel("Army")
	var second := _panel("Cards")
	var third := _panel("Gear")
	await _open(first)
	await _open(second)
	_click(_title_point(first)) # in front, but still the oldest
	await _open(third)
	assert_false(first.visible)
	assert_true(second.visible)
	assert_true(third.visible)


func test_clicks_and_wheel_on_a_panel_never_reach_the_game() -> void:
	var panel := _panel("Army")
	await _open(panel)
	var rect := panel.get_global_rect()
	for point in [rect.get_center(), _title_point(panel), rect.position + Vector2(3, 3),
			rect.end - Vector2(3, 3)]:
		_click(point)
		_click(point, MOUSE_BUTTON_RIGHT)
		_click(point, MOUSE_BUTTON_WHEEL_UP)
		_click(point, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_spy.clicks, 0)
	assert_eq(_spy.wheels, 0)
	_click(Vector2(50, 600))
	_click(Vector2(50, 600), MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_spy.clicks, 1, "beside the panel the game still gets the click")
	assert_eq(_spy.wheels, 1)


func test_a_choice_is_centred_over_a_dimmed_world() -> void:
	var side := _panel("Army")
	var choice := _panel("Level up", true, false)
	await _open(side)
	await _open(choice)
	assert_true(_layer.dim.visible)
	assert_lt(_layer.dim.get_index(), choice.get_index())
	assert_gt(_layer.dim.get_index(), side.get_index(), "ordinary panels are dimmed too")
	assert_almost_eq(choice.get_rect().get_center(), Vector2(WINDOW) / 2.0, Vector2.ONE)
	assert_false(choice.close_button.visible)
	var place := choice.position
	var from := _title_point(choice)
	_drag(from, from + Vector2(100, 100))
	assert_eq(choice.position, place, "cannot be dragged")
	_click(Vector2(50, 600))
	_click(side.get_global_rect().position + Vector2(5, 5))
	assert_eq(_spy.clicks, 0, "the dim takes clicks")
	assert_eq(_layer.get_top_panel(), choice, "nothing comes in front of it")
	_esc()
	assert_true(choice.visible, "Esc cannot skip it")
	assert_true(side.visible, "nor close what is under it")
	assert_eq(_spy.escapes, 1, "so Esc goes on to the pause menu")
	choice.close()
	assert_false(_layer.dim.visible)


func test_an_ordinary_panel_opens_under_a_choice() -> void:
	var choice := _panel("Result", true)
	var side := _panel("Army")
	await _open(choice)
	await _open(side)
	assert_eq(_layer.get_top_panel(), choice)
	assert_gt(_layer.dim.get_index(), side.get_index())
	_esc()
	assert_false(choice.visible, "a closable choice (like pause) closes with Esc")
	assert_false(_layer.dim.visible)
	assert_true(side.visible)
