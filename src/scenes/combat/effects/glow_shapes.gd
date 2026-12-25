class_name GlowShapes
extends RefCounted
## What spells, hits and status effects are made of in the dark look (M27-T5, ROADMAP 4i): large glowing squares that
## face the camera, and signs drawn with them. WorldFilter eats anything smaller than about 0.2 and smears the rest, so
## use few and big ones. What must be recognised at a glance goes through show_sharp(). They are unshaded, or the filter would turn them white, and shrink instead of fading, which
## keeps their color to the end. Display only.


const UNDER_LABELS := -8 ## Render priority of the lowest squares; names and HP must stay readable over them.


## Draws a shape twice while the filter is on: smeared with the world, and sharp on top of that. Trails stay in the
## world only.
static func show_sharp(shape: MeshInstance3D) -> void:
	shape.layers = WorldFilter.WORLD_LAYER | WorldFilter.TEXT_LAYER


## The bright middle of something that glows in `color`.
static func core(color: Color) -> Color:
	return color.lightened(0.6)


static func material(color: Color, billboard := false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.render_priority = UNDER_LABELS
	result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	if billboard:
		result.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		result.billboard_keep_scale = true
	return result


static func node(mesh: Mesh, color: Color, billboard := false) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.material_override = material(color, billboard)
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result


static func square(side: float, color: Color) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * side
	return node(mesh, color, true)


## A picture in the XY plane made of squares `side` wide, its middle at `at`. `rows` go from top to bottom, all of one
## length; every "#" is a square. With `outline`, the squares around the picture instead of the picture.
static func picture(rows: Array[String], side: float, at := Vector2.ZERO, outline := false) -> ArrayMesh:
	var points := PackedVector3Array()
	var width := rows[0].length()
	for y in range(-1, rows.size() + 1):
		for x in range(-1, width + 1):
			if _is_set(rows, x, y) == outline or (outline and not _touches(rows, x, y)):
				continue
			var corner := at + Vector2(x - width * 0.5, rows.size() * 0.5 - y - 1.0) * side
			var a := Vector3(corner.x, corner.y, 0.0)
			var b := a + Vector3(side, 0.0, 0.0)
			var c := a + Vector3(side, side, 0.0)
			var d := a + Vector3(0.0, side, 0.0)
			points.append_array([a, b, c, a, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _is_set(rows: Array[String], x: int, y: int) -> bool:
	return y >= 0 and y < rows.size() and x >= 0 and x < rows[y].length() and rows[y][x] == "#"


static func _touches(rows: Array[String], x: int, y: int) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if _is_set(rows, x + dx, y + dy):
				return true
	return false
