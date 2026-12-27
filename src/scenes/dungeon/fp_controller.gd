class_name FpController
extends CharacterBody3D
## First-person player for dungeons and the town (player.tscn): WASD / arrows walk, the mouse looks around, walls stop the body
## (CharacterBody3D.move_and_slide against the dungeon's StaticBody3D walls). Gravity keeps it on the floor.
## The body turns left/right (yaw = rotation.y); the Head child tilts up/down (pitch), with the Camera3D on it.
## The mouse is captured while in the dungeon: Esc frees it, a left click captures it again. Mouse look only
## works while the mouse is captured (tests turn `look_needs_capture` off).
## Holding Ctrl sneaks: slower, and the head is lower. With the mouse captured a left click swings the sword
## (`strike_pressed`; what it hits is up to DungeonView).
## Tuning numbers are placeholders set on the scene, like the overworld camera's.

signal strike_pressed

const HEAD_HEIGHT := 1.6
const SNEAK_HEAD_HEIGHT := 1.15
const CROUCH_SPEED := 3.0 ## Metres per second the head moves down and up.

@export var move_speed := 5.0 ## Metres per second.
@export var mouse_sensitivity := 0.0025 ## Radians per pixel of mouse movement.
@export var max_pitch_degrees := 80.0
@export var gravity := 20.0 ## Metres per second squared.
@export var capture_mouse := true ## Capture the mouse on entering (off in tests).

var look_needs_capture := true
## While true the player neither walks nor looks (M6-T2: set while the battle transition plays).
var frozen := false
## Used instead of the keys when not zero (tests): x right, y forward, each -1..1.
var scripted_move := Vector2.ZERO
var scripted_sneak := false ## Used instead of holding Ctrl (tests).
var sneak_speed_factor := 1.0 ## Factor on move_speed while sneaking; DungeonView sets it from the rules.

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D


func _ready() -> void:
	if capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if capture_mouse and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Facing, in radians (0 looks north, along -z).
func get_yaw() -> float:
	return rotation.y


func get_pitch() -> float:
	return head.rotation.x


## Puts the player somewhere, looking level in the given direction.
func place(at: Vector3, yaw: float) -> void:
	position = at
	rotation = Vector3(0.0, yaw, 0.0)
	velocity = Vector3.ZERO
	if head != null:
		head.rotation = Vector3.ZERO


## Turns by a mouse movement in pixels (x right, y down).
func look(relative: Vector2) -> void:
	rotation.y = wrapf(rotation.y - relative.x * mouse_sensitivity, -PI, PI)
	var limit := deg_to_rad(max_pitch_degrees)
	head.rotation.x = clampf(head.rotation.x - relative.y * mouse_sensitivity, -limit, limit)


## What the player looks at from at most `reach` metres away and could use, or null. Call it in _physics_process.
func find_usable(reach: float) -> DungeonUsable:
	var eyes := camera.global_transform
	var ray := PhysicsRayQueryParameters3D.create(eyes.origin, eyes.origin - eyes.basis.z * reach)
	ray.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") as DungeonUsable


func is_sneaking() -> bool:
	return not frozen and (scripted_sneak or Input.is_physical_key_pressed(KEY_CTRL))


## Walking direction from the keys (or scripted_move): x right, y forward, length at most 1.
func get_move_input() -> Vector2:
	if frozen:
		return Vector2.ZERO
	if scripted_move != Vector2.ZERO:
		return scripted_move.limit_length(1.0)
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input.x += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input.x -= 1.0
	return input.limit_length(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if frozen:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and (captured or not look_needs_capture):
		look((event as InputEventMouseMotion).screen_relative) # the same turn at every resolution
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if captured or not look_needs_capture:
			strike_pressed.emit()
		elif capture_mouse:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var input := get_move_input()
	# Forward is -z of the body; right is +x.
	var direction := transform.basis * Vector3(input.x, 0.0, -input.y)
	var speed := move_speed * (sneak_speed_factor if is_sneaking() else 1.0)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	head.position.y = move_toward(head.position.y, SNEAK_HEAD_HEIGHT if is_sneaking() else HEAD_HEIGHT, CROUCH_SPEED * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()
