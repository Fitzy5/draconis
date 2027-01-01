class_name DarkCloud
extends Node3D
## What a creature looks like in first person (M32-T4): a little dark cloud that floats over the ground, looking along +z
## with two glowing eyes, so that the player still sees which way it looks. Enemies have red eyes, the player's own people
## blue ones. All its movement is in dark_cloud.gdshader.

const SHADER := preload("res://src/scenes/dungeon/dark_cloud.gdshader")
const HEIGHT := 1.1 ## Of its middle over the ground, in metres.
const LARGE := 1.45 ## Scale of a creature of size 2.
const FADE_SECONDS := 1.1
const FLINCH_SECONDS := 0.5

static var _material: ShaderMaterial

var _mist := MeshInstance3D.new()


static func create(is_enemy: bool, large := false) -> DarkCloud:
	var cloud := DarkCloud.new()
	cloud.scale = Vector3.ONE * (LARGE if large else 1.0)
	var colors := Palette.shared()
	cloud._mist.set_instance_shader_parameter(&"eyes", colors.enemy if is_enemy else colors.player_light)
	cloud._mist.set_instance_shader_parameter(&"phase", randf())
	return cloud


func _init() -> void:
	_mist.name = "Mist"
	_mist.mesh = BoxMesh.new()
	(_mist.mesh as BoxMesh).size = Vector3.ONE * 1.8
	_mist.material_override = _shared_material()
	_mist.position.y = HEIGHT
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mist)
	var ball := SphereMesh.new()
	ball.radius = 0.3
	ball.height = 0.6
	ball.radial_segments = 12
	ball.rings = 6
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = ball
	shadow.position.y = HEIGHT
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow)


func flinch() -> void:
	_mist.set_instance_shader_parameter(&"startled", 1.0)
	create_tween().tween_method(_set_mist.bind(&"startled"), 1.0, 0.0, FLINCH_SECONDS)


## Blows away and is gone.
func vanish() -> void:
	$Shadow.hide()
	var tween := create_tween()
	tween.tween_method(_set_mist.bind(&"gone"), 0.0, 1.0, FADE_SECONDS)
	tween.tween_callback(queue_free)


func _set_mist(value: float, parameter: StringName) -> void:
	_mist.set_instance_shader_parameter(parameter, value)


## One material for all clouds, with the noise they are torn by.
static func _shared_material() -> ShaderMaterial:
	if _material == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.06
		noise.fractal_octaves = 3
		var puffs := NoiseTexture3D.new()
		puffs.width = 48
		puffs.height = 48
		puffs.depth = 48
		puffs.seamless = true
		puffs.noise = noise
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter(&"puffs", puffs)
	return _material
