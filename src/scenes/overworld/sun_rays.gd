class_name SunRays
extends MultiMeshInstance3D
## Visible shafts of light over the map, from the sun by day and the moon by night (DayCycle sets both). They stand in fixed
## places of the land, one in each square of a grid around what the camera looks at, so walking and panning move past them.
## All of them are one batch of flat strips, which costs next to nothing.

const SPACING := 6.0 ## World units between two shafts [PLACEHOLDER].
const AROUND := 7 ## Squares on each side of the middle one.
const WIDTHS := Vector2(0.7, 2.6)
const SHADER := preload("res://src/scenes/overworld/sun_rays.gdshader")

var camera_rig: OverworldCamera
var _material := ShaderMaterial.new()
var _land := Rect2()
var _middle := Vector2i.MAX ## The square the grid was last laid around.


func _init(rig: OverworldCamera) -> void:
	name = "SunRays"
	process_priority = 10 # after the camera has moved
	camera_rig = rig
	var strip := QuadMesh.new()
	strip.size = Vector2.ONE
	_material.shader = SHADER
	_material.render_priority = 20 # over the fog banks
	_material.set_shader_parameter(&"field", SPACING * AROUND)
	strip.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = strip
	multimesh.instance_count = (AROUND * 2 + 1) * (AROUND * 2 + 1)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0) # the shader puts them in place


## `to_light` points at the sun or the moon; `strength` 0 shows none.
func shine(to_light: Vector3, color: Color, strength: float) -> void:
	visible = strength > 0.001
	_material.set_shader_parameter(&"to_light", to_light)
	_material.set_shader_parameter(&"ray_color", color)
	_material.set_shader_parameter(&"strength", strength)


func _process(_delta: float) -> void:
	if not visible:
		return
	var focus := camera_rig.position
	_material.set_shader_parameter(&"middle", focus)
	if camera_rig.bounds != _land: # a map is shown
		_land = camera_rig.bounds
		_middle = Vector2i.MAX
	var square := Vector2i((Vector2(focus.x, focus.z) / SPACING).floor())
	if square != _middle:
		_middle = square
		_lay_out()


func _lay_out() -> void:
	var i := 0
	var dice := RandomNumberGenerator.new() # looks only, the same in the same square every time
	for y in range(_middle.y - AROUND, _middle.y + AROUND + 1):
		for x in range(_middle.x - AROUND, _middle.x + AROUND + 1):
			dice.seed = hash(Vector2i(x, y))
			var foot := (Vector2(x, y) + Vector2(dice.randf(), dice.randf())) * SPACING
			multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(foot.x, 0.0, foot.y)))
			multimesh.set_instance_custom_data(i, Color(dice.randf_range(WIDTHS.x, WIDTHS.y), dice.randf(),
				dice.randf_range(0.35, 1.0) if camera_rig.bounds.has_point(foot) else 0.0, dice.randf_range(0.6, 1.0)))
			i += 1
