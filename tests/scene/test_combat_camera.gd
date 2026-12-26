extends GutTest
## Scene test for M4-T2: the free combat camera, in battle.tscn since M14-T1 (opened alone, so it shows the demo
## battle on the 16 x 13 overworld arena, 32 x 26 world units). Input is sent as real InputEvents to the camera's
## _unhandled_input where the camera reads events. Held keys (WASD, Q/E) are polled by _process, which is
## switched off in most tests so they control every move; the last test turns it on and holds real keys.

var _view: BattleView
var _cam: CombatCamera


func before_each() -> void:
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	add_child_autofree(_view)
	_cam = _view.camera_rig
	_cam.set_process(false) # held keys are polled every frame; keep the test in control of movement


func _right_drag(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	event.relative = relative
	_cam._unhandled_input(event)


func _wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	_cam._unhandled_input(event)


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	_cam._unhandled_input(event)


func test_pan_moves_the_focus_and_stays_in_bounds():
	var start := _cam.position
	_cam.pan(Vector2(0.0, -1.0), 0.1) # W
	assert_lt(_cam.position.z, start.z, "W moves the view north")
	assert_eq(_cam.position.x, start.x)
	_cam.pan(Vector2(1.0, 0.0), 0.1) # D
	assert_gt(_cam.position.x, start.x, "D moves the view east")
	for i in 100:
		_cam.pan(Vector2(1.0, 1.0).normalized(), 0.1)
	assert_eq(_cam.position, Vector3(33.0, 0.0, 24.0), "focus stops at the grid edge")


func test_right_drag_rotates_and_tilts():
	var yaw := _cam.yaw
	var pitch := _cam.pitch_degrees
	_right_drag(Vector2(100.0, 0.0))
	assert_ne(_cam.yaw, yaw, "horizontal right-drag turns the view")
	assert_eq(_cam.pitch_degrees, pitch, "horizontal drag does not tilt")
	_right_drag(Vector2(0.0, -40.0))
	assert_almost_eq(_cam.pitch_degrees, pitch - 40.0 * _cam.drag_pitch_speed, 0.0001, "vertical drag tilts")
	assert_almost_eq(_cam._pitch.rotation.x, -deg_to_rad(_cam.pitch_degrees), 0.0001, "tilt is applied to the rig")


func test_wheel_zoom_has_limits():
	var start := _cam.distance
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	assert_lt(_cam.distance, start, "wheel up zooms in")
	for i in 50:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_cam.distance, _cam.min_distance, "zoom in stops at min_distance")
	for i in 50:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_cam.distance, _cam.max_distance, "zoom out stops at max_distance")


func test_tilt_limits():
	_right_drag(Vector2(0.0, 10000.0))
	assert_eq(_cam.pitch_degrees, _cam.max_pitch_degrees, "tilt stops at max_pitch_degrees")
	_right_drag(Vector2(0.0, -10000.0))
	assert_eq(_cam.pitch_degrees, _cam.lowest_pitch_degrees(), "tilt stops at the lowest allowed pitch")
	assert_gte(_cam.pitch_degrees, _cam.min_pitch_degrees)


func test_camera_never_goes_below_the_floor():
	# Every combination of zoom and a hard downward drag, at every rotation: the camera stays above y = 0.
	for zoom_steps in [-20.0, -3.0, 0.0, 3.0, 20.0]:
		_cam.reset_view()
		_cam.zoom(zoom_steps)
		for turn in 8:
			_right_drag(Vector2(80.0, -10000.0))
			assert_gte(_cam.camera_height(), _cam.min_height - 0.0001, "height at zoom %s turn %d" % [zoom_steps, turn])
			assert_gt(_cam.camera.global_position.y, 0.0, "camera above the floor at zoom %s turn %d" % [zoom_steps, turn])


func test_reset_key_puts_back_the_home_view():
	var home_transform := _cam.camera.global_transform
	_cam.pan(Vector2(1.0, 0.0), 0.5)
	_right_drag(Vector2(150.0, 60.0))
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_cam.rotate_view(0.7)
	assert_false(_cam.camera.global_transform.is_equal_approx(home_transform), "view was moved")
	_key(KEY_R)
	assert_true(_cam.camera.global_transform.is_equal_approx(home_transform), "R restores the home view")
	_right_drag(Vector2(-90.0, 30.0))
	_key(KEY_HOME)
	assert_true(_cam.camera.global_transform.is_equal_approx(home_transform), "Home restores it too")


func _hold(keycode: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = keycode
	key.keycode = keycode
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func test_held_keys_pan_and_rotate_in_the_running_scene():
	_cam.set_process(true)
	var start := _cam.position
	_hold(KEY_W, true)
	await wait_process_frames(3)
	_hold(KEY_W, false)
	assert_lt(_cam.position.z, start.z, "holding W pans north")
	_hold(KEY_E, true)
	await wait_process_frames(3)
	_hold(KEY_E, false)
	_cam.set_process(false)
	assert_gt(_cam.yaw, 0.0, "holding E rotates")
