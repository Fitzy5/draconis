class_name HealthBar
extends Node3D
## The solid bar over a unit in battle: how much is left of the HP it came with, of a whole stack for creatures (their count is on
## the badge, the number of HP on the unit panel). It stands at a fixed height in the world and only turns on its foot with
## the camera, so it is seen from the front, and from above when the camera looks down.

const SIZE := Vector3(1.2, 0.25, 0.25) ## World units.
const EDGE := 0.05 ## The dark case around the filled part.
const LOW := 0.35 ## Below this share it changes its color.

var share := 1.0 ## From 0 to 1.
var _full_color: Color
var _filled := -1.0 ## Share drawn in the mesh.
var _bar := SolidMarker.node("Bar")


static func create(full_color: Color) -> HealthBar:
	var bar := HealthBar.new()
	bar.name = "HP"
	bar._full_color = full_color
	return bar


func _init() -> void:
	add_child(_bar)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		global_rotation = Vector3(0.0, camera.global_rotation.y, 0.0)


func show_hp(hp: int, most: int) -> void:
	share = clampf(float(hp) / maxi(most, 1), 0.0, 1.0)
	if share == _filled:
		return
	_filled = share
	var tool := SolidMarker.begin()
	SolidMarker.add_box(tool, AABB(-SIZE * 0.5, SIZE), Palette.shared().menu_back)
	if share > 0.0:
		# On the two sides of the case the camera can see: the front and the top.
		var side := SIZE * 0.5
		var left := EDGE - side.x
		var right := left + maxf((SIZE.x - 2.0 * EDGE) * share, EDGE)
		var color := Palette.shared().straw if share < LOW else _full_color
		SolidMarker.add_quad(tool, Vector3(left, side.y - EDGE, side.z), Vector3(right, side.y - EDGE, side.z),
			Vector3(right, EDGE - side.y, side.z), Vector3(left, EDGE - side.y, side.z), color)
		SolidMarker.add_quad(tool, Vector3(left, side.y, EDGE - side.z), Vector3(right, side.y, EDGE - side.z),
			Vector3(right, side.y, side.z - EDGE), Vector3(left, side.y, side.z - EDGE), color.lightened(SolidMarker.TOP_SHADE))
	_bar.mesh = tool.commit()


## Which of two bars that cover each other is in front.
func set_priority(priority: int) -> void:
	_bar.material_override.render_priority = priority
