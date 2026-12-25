class_name CombatCamera
extends OverworldCamera
## Free camera for the battle arena. Same rig as the overworld camera (this node on the ground at the
## point looked at, Pitch child for the tilt, Camera3D pulled back `distance`), so WASD / arrows pan,
## Q/E rotate and the mouse wheel zooms between min_distance and max_distance exactly as there.
## On top of that: right-mouse drag rotates (left/right turns, up/down tilts), the tilt stays between
## min_pitch_degrees and max_pitch_degrees and never lets the camera sink below min_height above the
## floor (y = 0), and R / Home puts back the view the arena was framed with.
## Edge scroll is off by default here (set on the scene) so clicks near the window edge in combat do not
## drag the view. Camera tuning numbers are [PLACEHOLDER]s set on the scene.

@export var min_pitch_degrees := 15.0 ## Lowest tilt: nearly level with the floor.
@export var max_pitch_degrees := 85.0 ## Highest tilt: nearly straight down.
@export var drag_pitch_speed := 0.25 ## Degrees of tilt per pixel of vertical right-mouse drag.
@export var min_height := 1.0 ## The camera never goes lower than this above the floor.
@export var frame_margin := 0.85 ## Home view distance per tile of the grid's larger side.
@export var home_pitch_degrees := 55.0 ## Tilt of the home view.

var _home_focus := Vector3.ZERO
var _home_distance := 20.0


func _ready() -> void:
	super()
	_clamp_pitch()
	_apply()


## The camera keeps its own pace when the battle is shown faster (BattleView.set_fast).
func _process(delta: float) -> void:
	super(delta / Engine.time_scale)


## Frames a grid of the given size in tiles: bounds become the grid, and the home view looks at its
## centre from the south (yaw 0), tilted home_pitch_degrees, far enough back to see all of it.
## Moves the camera to the home view.
func frame_grid(width: int, height: int) -> void:
	bounds = Rect2(0.0, 0.0, width, height)
	_home_focus = Vector3(width * 0.5, 0.0, height * 0.5)
	_home_distance = clampf(maxf(width, height) * frame_margin, min_distance, max_distance)
	reset_view()


## Changes how far back the home view is (BattleView fits the grid between its HUD), and goes there.
func set_home_distance(home_distance: float) -> void:
	_home_distance = clampf(home_distance, min_distance, max_distance)
	reset_view()


## Puts back the home view set by frame_grid (centre, yaw 0, home tilt and distance).
func reset_view() -> void:
	follow_target = null
	yaw = 0.0
	distance = _home_distance
	pitch_degrees = home_pitch_degrees
	focus_on(_home_focus)
	_clamp_pitch()
	_apply()


## Tilts the camera by `degrees` (positive looks more straight down), kept within the pitch limits.
func tilt(degrees: float) -> void:
	pitch_degrees += degrees
	_clamp_pitch()
	_apply()


func zoom(steps: float) -> void:
	super(steps)
	_clamp_pitch()
	_apply()


## Lowest allowed tilt right now: min_pitch_degrees, raised if needed so the camera stays at least
## min_height above the floor at the current distance.
func lowest_pitch_degrees() -> float:
	var floor_pitch := rad_to_deg(asin(clampf(min_height / distance, 0.0, 1.0)))
	return minf(maxf(min_pitch_degrees, floor_pitch), max_pitch_degrees)


## Height of the camera above the floor (the focus point is always on the floor at y = 0).
func camera_height() -> float:
	return distance * sin(deg_to_rad(pitch_degrees))


func _clamp_pitch() -> void:
	pitch_degrees = clampf(pitch_degrees, lowest_pitch_degrees(), max_pitch_degrees)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		rotate_view(-event.relative.x * drag_rotate_speed)
		tilt(event.relative.y * drag_pitch_speed)
	elif event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_R or event.physical_keycode == KEY_HOME):
		reset_view()
