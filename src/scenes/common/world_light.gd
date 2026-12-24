class_name WorldLight
extends Node3D
## The one light setup of the overworld, battle and dungeon scenes (M15-T3): the environment (sky and fog),
## the sun, and by day the land that carries on past the edge of the map so no empty background shows.
## Two looks: DAY, and DUNGEON (dark, warm torches). AUTO takes the dungeon look when the running game is
## in a dungeon, which is what the battle and deployment scenes need. It only displays.

enum Look { AUTO, DAY, DUNGEON }

const DAY_ENVIRONMENT := preload("res://src/scenes/common/environment_day.tres")
const DUNGEON_ENVIRONMENT := preload("res://src/scenes/common/environment_dungeon.tres")
const LAND_COLOR := Color(0.34, 0.5, 0.27)
const CAVE_COLOR := Color(0.13, 0.11, 0.11)
const LAND_SIZE := 800.0
const LAND_DEPTH := 0.3 ## Below the bottom of every tile (they sit on or just under y = 0).
const TORCH_COLOR := Color(1.0, 0.6, 0.25)

@export var look := Look.AUTO
## Off in the first-person dungeon: its walls close it in, and it places its own torches.
@export var outdoors := true

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	var dungeon := is_dungeon()
	world_environment.environment = DUNGEON_ENVIRONMENT if dungeon else DAY_ENVIRONMENT
	sun.visible = outdoors
	sun.light_color = Color(1.0, 0.72, 0.48) if dungeon else Color(1.0, 0.93, 0.8)
	sun.light_energy = 0.45 if dungeon else 1.1
	if not outdoors:
		return
	_add_land(CAVE_COLOR if dungeon else LAND_COLOR)
	if dungeon:
		_add_torches.call_deferred() # after the battle scene has framed its arena


func is_dungeon() -> bool:
	if look != Look.AUTO:
		return look == Look.DUNGEON
	return GameManager.game != null and GameManager.game.location == GameState.Location.DUNGEON


## A warm torch just outside each corner of the battle arena (the camera's bounds).
func _add_torches() -> void:
	var rig := get_parent().get_node_or_null("CombatCamera") as CombatCamera
	if rig == null:
		return
	var area := rig.bounds.grow(0.6)
	for corner: Vector2 in [area.position, Vector2(area.end.x, area.position.y),
			Vector2(area.position.x, area.end.y), area.end]:
		var torch := make_torch(7.0)
		torch.position = Vector3(corner.x, 1.4, corner.y)
		add_child(torch)


## A torch: a stick, a glowing flame and its warm light. The origin is at the flame.
static func make_torch(light_range: float) -> Node3D:
	var torch := Node3D.new()
	torch.name = "Torch"
	var stick := BoxMesh.new()
	stick.size = Vector3(0.1, 0.55, 0.1)
	stick.material = _material(Color(0.3, 0.19, 0.1))
	var handle := MeshInstance3D.new()
	handle.mesh = stick
	handle.position.y = -0.37
	torch.add_child(handle)
	var fire := SphereMesh.new()
	fire.radius = 0.11
	fire.height = 0.3
	fire.radial_segments = 6
	fire.rings = 3
	var glow := _material(TORCH_COLOR)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.material = glow
	var flame := MeshInstance3D.new()
	flame.mesh = fire
	torch.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = TORCH_COLOR
	light.light_energy = 2.0
	light.omni_range = light_range
	light.position.y = 0.2
	torch.add_child(light)
	return torch


func _add_land(color: Color) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * LAND_SIZE
	plane.material = _material(color)
	var land := MeshInstance3D.new()
	land.name = "Land"
	land.mesh = plane
	land.position.y = -LAND_DEPTH
	add_child(land)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
