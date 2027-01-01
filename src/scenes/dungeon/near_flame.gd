class_name NearFlame
extends MeshInstance3D
## A flame seen from close by, with its light, which flickers (M32-T4). The origin is at its foot.

const SHADER := preload("res://src/scenes/dungeon/near_flame.gdshader")
const FLICKER := 0.16 ## Share of the light that comes and goes.
const SHADOWS_TO := 16.0 ## Metres from the camera to where the light still casts shadows.

static var _materials: Dictionary[Color, ShaderMaterial] = {}
static var _noise := FastNoiseLite.new()

var light := OmniLight3D.new()
var _energy := 1.0
var _phase := randf()


## `height` of the flame in metres; the light hangs at `light_at` from its foot.
static func create(color: Color, height: float, energy: float, reach: float, light_at: Vector3, shadows: bool) -> NearFlame:
	var flame := NearFlame.new()
	flame.name = "Flame"
	var quad := QuadMesh.new()
	quad.size = Vector2(height * 0.9, height)
	quad.center_offset.y = height / 2.0
	flame.mesh = quad
	flame.material_override = _material(color)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.set_instance_shader_parameter(&"phase", flame._phase)
	flame._energy = energy
	flame.light.light_color = color
	flame.light.light_energy = energy
	flame.light.omni_range = reach
	flame.light.position = light_at
	flame.light.shadow_enabled = shadows
	flame.light.shadow_bias = 0.06
	flame.light.distance_fade_enabled = shadows
	flame.light.distance_fade_begin = 45.0
	flame.light.distance_fade_shadow = SHADOWS_TO
	flame.add_child(flame.light)
	return flame


func _process(_delta: float) -> void:
	var time := Time.get_ticks_msec() / 1000.0
	light.light_energy = _energy * (1.0 + FLICKER * 2.0 * _noise.get_noise_2d(time * 420.0, _phase * 9000.0))


static func _material(color: Color) -> ShaderMaterial:
	if not _materials.has(color):
		var licks := NoiseTexture2D.new()
		licks.width = 128
		licks.height = 128
		licks.seamless = true
		licks.noise = FastNoiseLite.new()
		(licks.noise as FastNoiseLite).frequency = 0.03
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"glow", color)
		material.set_shader_parameter(&"core", Palette.shared().fire_core)
		material.set_shader_parameter(&"licks", licks)
		_materials[color] = material
	return _materials[color]
