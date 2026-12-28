class_name OverworldCamera
extends Node3D
## Tilted top-down camera for the overworld (like Heroes of Might and Magic).
## This node sits on the ground at the point being looked at. Its children are Pitch (tilt) and
## Camera3D (pulled back `distance`). Pan moves the node over the ground, rotate turns it around the
## vertical axis, zoom changes `distance`. Camera tuning numbers are placeholders set on the scene.
## Controls: WASD / arrows or the mouse at the window edge pan, Q/E or middle-mouse drag rotate,
## mouse wheel zooms. Panning by hand stops following; follow() starts it again.

@export var pan_speed := 0.9 ## Ground tiles per second per unit of distance.
@export var rotate_speed := 1.8 ## Radians per second (Q/E).
@export var drag_rotate_speed := 0.006 ## Radians per pixel of middle-mouse drag.
@export var pitch_degrees := 55.0 ## 90 would look straight down.
@export var min_distance := 6.0
@export var max_distance := 45.0
@export var zoom_factor := 1.12 ## Distance is divided by this for each wheel step in.
@export var follow_speed := 5.0 ## Higher catches up with the party faster.
@export var glide_seconds := 0.7 ## How long show_place() and leave_place() take.
@export var edge_margin := 12.0 ## Pixels from the window edge where edge scroll starts.
@export var edge_scroll_enabled := true
@export var bounds := Rect2(0.0, 0.0, 40.0, 40.0) ## Ground area (x, z in tiles) the focus point stays in.

var distance := 20.0
var yaw := 0.0 ## Radians around the vertical axis.
var follow_target: Node3D ## Node the camera chases, or null.
var _before_place := {} ## Where the camera was before show_place(). Empty when it shows none.
var _glide: Tween

@onready var _pitch: Node3D = $Pitch
@onready var camera: Camera3D = $Pitch/Camera3D


func _ready() -> void:
	distance = clampf(distance, min_distance, max_distance)
	_apply()


## Edge scroll direction (x right, y down, each -1..1) for a mouse position inside a viewport of
## the given size. (0, 0) when the mouse is not within `margin` of an edge, or is outside the window.
static func edge_direction(mouse: Vector2, viewport_size: Vector2, margin: float) -> Vector2:
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > viewport_size.x or mouse.y > viewport_size.y:
		return Vector2.ZERO
	var direction := Vector2.ZERO
	if mouse.x < margin:
		direction.x = -1.0
	elif mouse.x > viewport_size.x - margin:
		direction.x = 1.0
	if mouse.y < margin:
		direction.y = -1.0
	elif mouse.y > viewport_size.y - margin:
		direction.y = 1.0
	return direction


## Moves the focus point over the ground. `direction`: x right, y down the screen (as the camera
## sees it right now). Speed grows with distance so a zoomed-out camera crosses the map as fast.
## Stops following.
func pan(direction: Vector2, delta: float) -> void:
	if direction == Vector2.ZERO or is_showing_place():
		return
	_stop_glide()
	follow_target = null
	var step := Basis(Vector3.UP, yaw) * Vector3(direction.x, 0.0, direction.y)
	focus_on(position + step * pan_speed * distance * delta)


func rotate_view(radians: float) -> void:
	if is_showing_place():
		return
	yaw = wrapf(yaw + radians, -PI, PI)
	_apply()


## Zooms by wheel steps: positive zooms in. Distance stays between min_distance and max_distance.
func zoom(steps: float) -> void:
	if is_showing_place():
		return
	_stop_glide()
	distance = clampf(distance / pow(zoom_factor, steps), min_distance, max_distance)
	_apply()


## Puts the focus point on a ground position (y is ignored), kept inside `bounds`.
func focus_on(ground: Vector3) -> void:
	position = Vector3(
		clampf(ground.x, bounds.position.x, bounds.end.x), 0.0,
		clampf(ground.z, bounds.position.y, bounds.end.y))


## Looks at another place of the map by hand (the minimap): stops following, like pan().
func look_at_ground(point: Vector2) -> void:
	if is_showing_place():
		return
	_stop_glide()
	follow_target = null
	focus_on(Vector3(point.x, 0.0, point.y))


## Starts chasing a node: each frame the focus point moves toward it.
func follow(target: Node3D) -> void:
	follow_target = target


## Moves the focus point `delta` seconds closer to the follow target. Called every frame.
func update_follow(delta: float) -> void:
	if follow_target == null or not is_instance_valid(follow_target):
		follow_target = null
		return
	var goal := follow_target.global_position
	focus_on(position.lerp(Vector3(goal.x, 0.0, goal.z), 1.0 - exp(-follow_speed * delta)))


## Glides to a place and stays there, with no pan, turn or zoom, until leave_place(). `covered` is how many pixels at the
## left of the window a panel hides: the place goes to the middle of the rest.
func show_place(ground: Vector3, place_distance: float, covered := 0.0) -> void:
	if not is_showing_place():
		_before_place = {"position": position, "distance": distance, "follow": follow_target}
	follow_target = null
	var units_per_pixel := 2.0 * place_distance * tan(deg_to_rad(camera.fov) * 0.5) / get_viewport().get_visible_rect().size.y
	var aside := Basis(Vector3.UP, yaw) * Vector3.LEFT * covered * 0.5 * units_per_pixel
	_glide_to(Vector3(ground.x, 0.0, ground.z) + aside, place_distance)


## Glides back to where the camera was before show_place(). When a walk has begun it follows the party instead.
func leave_place() -> void:
	if not is_showing_place():
		return
	var before := _before_place
	_before_place = {}
	if follow_target == null and is_instance_valid(before["follow"]):
		follow_target = before["follow"]
	_glide_to(before["position"], before["distance"])


func is_showing_place() -> bool:
	return not _before_place.is_empty()


## While the camera follows something, only the distance glides: update_follow() moves it.
func _glide_to(target: Vector3, target_distance: float) -> void:
	_stop_glide()
	_glide = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if follow_target == null:
		_glide.tween_property(self, "position", target, glide_seconds)
	_glide.tween_method(func(value: float) -> void:
		distance = value
		_apply(), distance, target_distance, glide_seconds)


func _stop_glide() -> void:
	if _glide != null:
		_glide.kill()


func _process(delta: float) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit: # the keys are letters now
		update_follow(delta)
		return
	var direction := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		direction.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		direction.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		direction.x += 1.0
	if direction == Vector2.ZERO and edge_scroll_enabled and DisplayServer.get_name() != "headless" \
			and get_window().has_focus():
		var viewport := get_viewport()
		direction = edge_direction(viewport.get_mouse_position(), viewport.get_visible_rect().size, edge_margin)
	pan(direction.normalized() if direction != Vector2.ZERO else direction, delta)
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn += 1.0
	if turn != 0.0:
		rotate_view(turn * rotate_speed * delta)
	update_follow(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(-1.0)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
		rotate_view(-event.relative.x * drag_rotate_speed)


func _apply() -> void:
	rotation.y = yaw
	_pitch.rotation.x = -deg_to_rad(pitch_degrees)
	camera.position = Vector3(0.0, 0.0, distance)
