class_name CombatView
extends Node3D
## The 3D battle arena. Shows a CombatState through GridView (tiles, obstacles, unit capsules with
## name labels) and frames it with a fixed tilted camera (M4-T2 replaces it with a free camera).
## It only displays state: rules stay in CombatState. When the state logs an event that moves a unit
## or takes it down, the unit nodes are re-synced.
## Set `state` before adding the scene to the tree (or call show_state later). Opened on its own (F6),
## the scene sets up a [PLACEHOLDER] demo battle from the default content so there is something to look at.

const DEMO_SEED := 1
const DEMO_ENEMIES: Array[StringName] = [&"goblin", &"wolf", &"skeleton", &"cultist"]
const DEMO_PARTY_SIZE := 4
const DEMO_BLOCKED: Array[Vector2i] = [Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 5), Vector2i(6, 4)]
const CAMERA_PITCH_DEGREES := 55.0
const CAMERA_MARGIN := 0.85 ## Camera distance per tile of the grid's larger side.

var state: CombatState

@onready var grid_view: GridView = $GridView
@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	if state == null:
		state = _make_demo_state()
	if state != null:
		show_state(state)


## Draws a state (rebuilds every node) and frames the camera on its grid.
func show_state(new_state: CombatState) -> void:
	if state != null and state.event_added.is_connected(_on_event_added):
		state.event_added.disconnect(_on_event_added)
	state = new_state
	state.event_added.connect(_on_event_added)
	grid_view.build(state)
	_frame_camera()


func _on_event_added(event: Dictionary) -> void:
	match event["type"]:
		CombatState.EVENT_MOVED, CombatState.EVENT_WENT_DOWN:
			grid_view.sync_units()


## Looks at the grid's centre from the south (hero side on the left), tilted down.
func _frame_camera() -> void:
	var center := Vector3(state.grid.width * 0.5, 0.0, state.grid.height * 0.5)
	var distance := maxf(state.grid.width, state.grid.height) * CAMERA_MARGIN
	var pitch := deg_to_rad(CAMERA_PITCH_DEGREES)
	camera.position = center + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	camera.look_at(center, Vector3.UP)


func _make_demo_state() -> CombatState:
	var content := Content.load_default()
	if not content.is_valid():
		push_error("CombatView: could not load content: %s" % [content.errors])
		return null
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	var hero_ids := content.heroes.get_ids()
	for i in mini(DEMO_PARTY_SIZE, hero_ids.size()):
		config.heroes.append(UnitState.from_data(i + 1, content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	for enemy_id in DEMO_ENEMIES:
		config.enemies.append(content.enemies.get_by_id(enemy_id) as EnemyData)
	config.blocked_tiles = DEMO_BLOCKED
	config.rng = Rng.new()
	config.rng.set_seed(DEMO_SEED)
	config.rules = content.rules
	var new_state := CombatState.new()
	if not new_state.setup(config):
		return null
	return new_state
