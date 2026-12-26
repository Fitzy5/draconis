class_name PlantShapes
extends RefCounted
## The small things on the ground of the map and of battlefields: tufts of thin blades, reeds, flowers and pebbles. Each is
## one little mesh with its foot at the origin, drawn many times through a MultiMesh. Vertex colors make a blade dark at
## its root. Always the same shapes. [PLACEHOLDER]

const TUFT := "tuft"
const REED := "reed"
const FLOWER := "flower"
const PEBBLE := "pebble"
const ALL: Array[String] = [TUFT, REED, FLOWER, PEBBLE]

const TURN := 2.4 ## Radians from one blade to the next, so that they never line up.
const ROOT_SHADE := 0.45


## `grows` is the color of blades and stalks, `blooms` of petals and `stone` of pebbles.
static func make(shape: String, grows: Color, blooms: Color, stone: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match shape:
		TUFT:
			for i in 9:
				_blade(tool, i, 0.05, 0.012, 0.13 + 0.03 * (i % 4), 0.07 + 0.015 * (i % 3), grows)
		REED:
			for i in 6:
				_blade(tool, i, 0.05, 0.011, 0.3 + 0.06 * (i % 4), 0.05, grows.darkened(0.2))
			_stone(tool, Vector3(0.02, 0.36, 0.01), Vector3(0.018, 0.06, 0.018), stone.darkened(0.4))
		FLOWER:
			for i in 4:
				_blade(tool, i, 0.02, 0.01, 0.07 + 0.02 * (i % 2), 0.05, grows)
			for i in 3:
				var foot := Vector3(cos(i * TURN), 0.0, sin(i * TURN)) * 0.045
				_stone(tool, foot + Vector3.UP * (0.12 + 0.025 * i), Vector3(0.024, 0.016, 0.024), blooms)
		PEBBLE:
			_stone(tool, Vector3(0.0, 0.025, 0.0), Vector3(0.085, 0.05, 0.065), stone)
			_stone(tool, Vector3(0.11, 0.012, 0.05), Vector3(0.035, 0.025, 0.04), stone.darkened(0.15))
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()


## A bent blade of three triangles. It is lit like the ground, whichever way it faces.
static func _blade(tool: SurfaceTool, index: int, spread: float, half_width: float, height: float, lean: float, color: Color) -> void:
	var out := Vector3(cos(index * TURN), 0.0, sin(index * TURN))
	var side := Vector3(-out.z, 0.0, out.x) * half_width
	var foot := out * spread * (0.4 + 0.2 * (index % 4))
	var bend := foot + out * lean * 0.35 + Vector3.UP * height * 0.6
	var tip := foot + out * lean + Vector3.UP * height
	var root := Color(color.darkened(1.0 - ROOT_SHADE))
	for corner: Array in [[foot - side, root], [bend - side * 0.7, color], [foot + side, root],
			[foot + side, root], [bend - side * 0.7, color], [bend + side * 0.7, color],
			[bend - side * 0.7, color], [tip, color.lightened(0.12)], [bend + side * 0.7, color]]:
		tool.set_color(corner[1])
		tool.set_normal(Vector3.UP)
		tool.add_vertex(corner[0])


## An uneven little block with eight sides.
static func _stone(tool: SurfaceTool, middle: Vector3, half: Vector3, color: Color) -> void:
	var rim: Array[Vector3] = []
	for i in 5:
		var reach := 1.0 if i % 2 == 0 else 0.82
		rim.append(Vector3(cos(i * TAU / 5.0) * reach, -0.1, sin(i * TAU / 5.0) * reach))
	for i in 5:
		var next := rim[(i + 1) % 5]
		for corners: Array in [[Vector3(0.12, 1.0, -0.08), rim[i], next], [Vector3(0.0, -1.0, 0.0), next, rim[i]]]:
			var points: Array[Vector3] = []
			for corner: Vector3 in corners:
				points.append(corner * half)
			var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
			if normal.dot(points[0] + points[1] + points[2]) < 0.0:
				normal = -normal
			for point in points:
				tool.set_color(color)
				tool.set_normal(normal)
				tool.add_vertex(middle + point)
