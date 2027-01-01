class_name SolidMarker
extends RefCounted
## Solid shapes for the markers over the units in battle (HealthBar, the arrow of TurnMarker). Their sides have different
## shades, so that they look solid without light. They are drawn over the units and sorted by their render priority
## (BattleGridView.sort_markers), so a shape must be convex; what lies on its surface is added after it. Display only.

const TOP_SHADE := 0.25 ## How much lighter the top is.
const SIDE_SHADE := 0.3 ## How much darker the left and right sides are.
const BOTTOM_SHADE := 0.5


static func node(node_name: String) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.no_depth_test = true
	var result := MeshInstance3D.new()
	result.name = node_name
	result.material_override = material
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	result.layers = WorldFilter.TEXT_LAYER
	return result


static func begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func add_box(tool: SurfaceTool, box: AABB, color: Color) -> void:
	var a := box.position
	var b := box.end
	add_quad(tool, Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), color)
	add_quad(tool, Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), color)
	add_quad(tool, Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z),
		color.lightened(TOP_SHADE))
	add_quad(tool, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z),
		color.darkened(BOTTOM_SHADE))
	add_quad(tool, Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z),
		color.darkened(SIDE_SHADE))
	add_quad(tool, Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z),
		color.darkened(SIDE_SHADE))


## A pyramid standing on its point at the origin.
static func add_arrow(tool: SurfaceTool, width: float, height: float, color: Color) -> void:
	var half := width * 0.5
	var corners: Array[Vector3] = [Vector3(-half, height, -half), Vector3(half, height, -half), Vector3(half, height, half),
		Vector3(-half, height, half)]
	add_quad(tool, corners[0], corners[1], corners[2], corners[3], color.lightened(TOP_SHADE))
	for i in 4:
		tool.set_color(color if i % 2 == 0 else color.darkened(SIDE_SHADE))
		for point: Vector3 in [corners[(i + 1) % 4], corners[i], Vector3.ZERO]:
			tool.add_vertex(point)


## Four corners, clockwise as seen from outside.
static func add_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tool.set_color(color)
	for point: Vector3 in [a, b, c, a, c, d]:
		tool.add_vertex(point)
