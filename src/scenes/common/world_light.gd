class_name WorldLight
extends Node3D
## The one light setup of the overworld, battle and dungeon scenes (M15-T3, dark look M27-T2): the environment (sky and
## distance fog), the sun, and outdoors the land that carries on past the edge of the map, under banks of fog that hide it.
## Two looks: DAY (a low, cold sun under a heavy sky) and DUNGEON (dark, with bright pools around the torches). AUTO takes
## the dungeon look when the running game is in a dungeon, which is what the battle and deployment scenes need.
## Every color comes from the Palette; the strengths are here and in environment_*.tres. It only displays.

enum Look { AUTO, DAY, DUNGEON }

const DAY_ENVIRONMENT := preload("res://src/scenes/common/environment_day.tres")
const DUNGEON_ENVIRONMENT := preload("res://src/scenes/common/environment_dungeon.tres")
const NEAR_AMBIENT := 0.75 ## Of the ambient light is left under an open sky in first person, so that the sun and fires stand out.
const FOG_SHADER := preload("res://src/scenes/common/fog_bank.gdshader")
const DAY_SUN_ENERGY := 2.1 ## Strong, because a sun this low only grazes the ground.
const DUNGEON_SUN_ENERGY := 1.3
const SHADOW_REACH := 2.4 ## With shadows_follow_zoom: how far shadows are cast, times the distance of the camera.
const SHADOW_MOST := 90.0 ## And never further than this.
const LAND_SIZE := 800.0
const LAND_DEPTH := 0.3 ## Below the bottom of every tile (they sit on or just under y = 0).
const FOG_SHEETS: Array[float] = [0.15, 0.6, 1.1, 1.7, 2.4] ## Heights. Trees and peaks stick out of the fog.

@export var look := Look.AUTO
## Off in the first-person dungeon: its walls close it in, and it places its own torches.
@export var outdoors := true
@export var fog_from := 3.0 ## This far past the edge of the map or arena the fog banks begin.
@export var fog_to := 18.0 ## From here on they hide the ground.

## On the map: the sun casts shadows only as far as the camera sees well. Further out, with everything the map has on it,
## they are most of the work of a frame.
@export var shadows_follow_zoom := false

var _zoom_rig: OverworldCamera ## With shadows_follow_zoom.
var _land_material: StandardMaterial3D
var _fog_materials: Array[ShaderMaterial] = []
var _own_environment: Environment ## Of show_moment().
var _moment_fog := Palette.shared().fog

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	# Room for the shadows of every lamp of a dungeon. With the 4 large places of the engine's own setting they pushed each
	# other out and were drawn again every frame. Here and not in project.godot, which differs on the branch second-pc-test.
	get_viewport().positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
	get_viewport().positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
	var dungeon := is_dungeon()
	world_environment.environment = _dungeon_environment() if dungeon else _day_environment()
	sun.visible = outdoors
	sun.light_color = Palette.shared().sun
	sun.light_energy = DUNGEON_SUN_ENERGY if dungeon else DAY_SUN_ENERGY
	if not outdoors:
		return
	_add_land(Palette.shared().fog_dungeon if dungeon else Palette.shared().fog)
	_dress_edges.call_deferred(dungeon) # after the scene has given its camera the size of the map or arena
	if shadows_follow_zoom:
		# Two parts instead of four: nothing on the map is nearer to the camera than the first half of the reach.
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.5
		for rig in get_parent().get_children():
			if rig is OverworldCamera:
				_zoom_rig = rig


func _process(_delta: float) -> void:
	if _zoom_rig != null:
		sun.directional_shadow_max_distance = minf(_zoom_rig.distance * SHADOW_REACH, SHADOW_MOST)


func _day_environment() -> Environment:
	var colors := Palette.shared()
	var environment := DAY_ENVIRONMENT
	environment.ambient_light_color = colors.ambient
	environment.fog_light_color = colors.fog
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = colors.sky_top
	sky.sky_horizon_color = colors.sky_horizon
	sky.sky_cover_modulate = Color(colors.sky_horizon, sky.sky_cover_modulate.a)
	sky.ground_horizon_color = colors.fog # past the last fog bank the sky's own ground goes on in its color
	sky.ground_bottom_color = colors.fog
	return environment


func _dungeon_environment() -> Environment:
	var environment := DUNGEON_ENVIRONMENT
	if not outdoors:
		environment = environment.duplicate() as Environment # battles keep theirs
		_deepen(environment)
		environment.ambient_light_energy = 0.95
		environment.volumetric_fog_enabled = true # the torches light up the dusty air around them
		environment.volumetric_fog_density = 0.025
		environment.volumetric_fog_length = 28.0
		environment.volumetric_fog_albedo = Palette.shared().ambient
	environment.background_color = Palette.shared().fog_dungeon
	environment.ambient_light_color = Palette.shared().ambient
	environment.fog_light_color = Palette.shared().fog_dungeon
	return environment


## What is seen from close by, in first person (M32-T4): dark corners and joints, and a glow around flames.
func _deepen(environment: Environment) -> void:
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 4.0
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 2.5
	environment.ssao_light_affect = 0.35
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.1


## Daylight over a place entered in first person (M28-T7), in the colors of its look: `top`, `horizon`, `fog` and `sun` are
## names in the Palette, `energy` is the strength of the sun.
func open_sky(colors: Dictionary) -> void:
	var environment := _day_environment().duplicate(true) as Environment # the map keeps its own sky
	var fog := Palette.color(colors["fog"])
	var horizon := Palette.color(colors["horizon"])
	environment.fog_light_color = fog
	var sky := environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = Palette.color(colors["top"])
	sky.sky_horizon_color = horizon
	sky.sky_cover_modulate = Color(horizon, sky.sky_cover_modulate.a)
	sky.ground_horizon_color = fog
	sky.ground_bottom_color = fog
	environment.ambient_light_energy *= NEAR_AMBIENT
	_deepen(environment)
	world_environment.environment = environment
	sun.light_color = Palette.color(colors["sun"])
	sun.light_energy = colors["energy"]
	sun.show()


## The light at a moment of the day on the map (DayCycle): `from` points at the sun or the moon. The sky keeps its colors,
## because the map's camera never sees it.
func show_moment(from: Vector3, color: Color, energy: float, ambient: Color, ambient_energy: float, fog: Color) -> void:
	if _own_environment == null: # battles keep the day's
		_own_environment = world_environment.environment.duplicate() as Environment
		# The sky is made again at every change of the fog's color. As small as this it costs nothing, and only water mirrors it.
		_own_environment.sky = _own_environment.sky.duplicate() as Sky
		_own_environment.sky.radiance_size = Sky.RADIANCE_SIZE_32
		world_environment.environment = _own_environment
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY # or the sky is made again whenever the sun has turned
	sun.basis = Basis.looking_at(-from)
	sun.light_color = color
	sun.light_energy = energy
	_own_environment.ambient_light_color = ambient
	_own_environment.ambient_light_energy = ambient_energy
	_own_environment.fog_light_color = fog
	_moment_fog = fog
	_land_material.albedo_color = fog
	for material in _fog_materials:
		material.set_shader_parameter(&"fog_color", fog)


func is_dungeon() -> bool:
	if look != Look.AUTO:
		return look == Look.DUNGEON
	return GameManager.game != null and GameManager.game.location == GameState.Location.DUNGEON


## Fog banks around the map or arena, whose size is the camera's bounds; underground torches at its corners instead.
func _dress_edges(dungeon: bool) -> void:
	for rig in get_parent().get_children():
		if rig is OverworldCamera:
			if dungeon:
				_add_torches(rig.bounds.grow(0.6))
			else:
				_add_fog(rig.bounds)


func _add_torches(area: Rect2) -> void:
	for corner: Vector2 in [area.position, Vector2(area.end.x, area.position.y),
			Vector2(area.position.x, area.end.y), area.end]:
		var torch := make_torch(12.0)
		torch.position = Vector3(corner.x, 1.4, corner.y)
		add_child(torch)


func _add_fog(area: Rect2) -> void:
	for i in FOG_SHEETS.size():
		var material := ShaderMaterial.new()
		material.shader = FOG_SHADER
		material.render_priority = i + 1 # from the lowest up, and over the water
		material.set_shader_parameter(&"fog_color", _moment_fog)
		material.set_shader_parameter(&"land", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
		material.set_shader_parameter(&"fog_from", fog_from)
		material.set_shader_parameter(&"fog_to", fog_to)
		_fog_materials.append(material)
		var sheet := _add_plane("Fog%d" % i, material)
		sheet.position = Vector3(area.get_center().x, FOG_SHEETS[i], area.get_center().y)


## A torch: a stick, a glowing flame and its warm light. The origin is at the flame.
static func make_torch(light_range: float) -> Node3D:
	var torch := Node3D.new()
	torch.name = "Torch"
	var stick := BoxMesh.new()
	stick.size = Vector3(0.1, 0.55, 0.1)
	stick.material = _material(Palette.shared().wood)
	var handle := MeshInstance3D.new()
	handle.mesh = stick
	handle.position.y = -0.37
	torch.add_child(handle)
	var fire := SphereMesh.new()
	fire.radius = 0.11
	fire.height = 0.3
	fire.radial_segments = 6
	fire.rings = 3
	var glow := _material(Palette.shared().fire)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.material = glow
	var flame := MeshInstance3D.new()
	flame.mesh = fire
	torch.add_child(flame)
	var light := FireLight.new()
	light.light_energy = 7.0
	light.omni_range = light_range
	light.position.y = 0.7
	torch.add_child(light)
	return torch


func _add_land(color: Color) -> void:
	var material := _material(color)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED # the fog's own color, whatever the light
	_land_material = material
	_add_plane("Land", material).position.y = -LAND_DEPTH


func _add_plane(plane_name: String, material: Material) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * LAND_SIZE
	plane.material = material
	var node := MeshInstance3D.new()
	node.name = plane_name
	node.mesh = plane
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
