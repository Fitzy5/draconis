class_name PlaceMesh
extends RefCounted
## Collects simple solids (boxes, poles, roofs, bare triangles) into one mesh with one surface per material, so that the
## walls of a whole place cost a handful of draw calls. Used by PlaceShell. Faces are flat shaded, but for CAVE; their
## pictures are laid on by place in the world (PlaceMaterials.near), so there are no UVs.

## A material's look: a palette color, a wall picture ("" = plain), or full color whatever the light.
const GLOWS := "glows"
const BLOCKS := "blocks" ## Large cut stones.
const BRICKS := "bricks"
const ROCK := "rock"
const WOOD := "wood"
const PLASTER := "plaster"
const SHINGLES := "shingles"
const LEAVES := "leaves"
const CLOTH := "cloth"
const CAVE := "cave" ## Rock without edges: the faces that meet in a point share its light.
## The picture of a color that is given without one.
const OF_COLOR: Dictionary[StringName, String] = {
	&"leaf_fields": LEAVES, &"grass_tuft": LEAVES,
	&"wood": WOOD, &"bark": WOOD, &"straw": WOOD, &"stone": BLOCKS, &"stone_pale": BLOCKS, &"stone_dark": BLOCKS,
}
const WATER_ROUGHNESS := 0.06

static var _materials: Dictionary[String, StandardMaterial3D] = {}

var _tools: Dictionary[String, SurfaceTool] = {}
var _caves: Dictionary[String, PackedVector3Array] = {} ## Corners of the CAVE faces, kept until instance() knows all of them.


## A box of `size` around `at`, in the frame `where`.
func box(where: Transform3D, at: Vector3, size: Vector3, color: StringName, rough := "", turn := Vector3.ZERO) -> void:
	var frame := where * Transform3D(Basis.from_euler(turn), at)
	var half := size / 2.0
	for axis in 3:
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		u[(axis + 1) % 3] = half[(axis + 1) % 3]
		v[(axis + 2) % 3] = half[(axis + 2) % 3]
		for sign: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = sign * half[axis]
			quad(frame * (out - u - v), frame * (out + u - v), frame * (out + u + v), frame * (out - u + v),
				frame.basis * out, color, rough)


## A round pole standing on `foot`, `top` wide at its upper end (0 = a point), without its lower end.
func pole(where: Transform3D, foot: Vector3, radius: float, top: float, height: float, color: StringName, rough := "",
		sides := 7) -> void:
	var tip := foot + Vector3.UP * height
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides)
		var out := where.basis * (a + b)
		if top > 0.0:
			quad(where * (foot + a * radius), where * (foot + b * radius), where * (tip + b * top), where * (tip + a * top),
				out, color, rough)
			tri(where * tip, where * (tip + a * top), where * (tip + b * top), where.basis.y, color, rough)
		else:
			tri(where * (foot + a * radius), where * (foot + b * radius), where * tip, out, color, rough)


## A gabled roof whose eaves are `size` wide (x) and deep (z) at the height of `at`, its ridge along x.
func roof(where: Transform3D, at: Vector3, size: Vector3, color: StringName, gable: StringName, rough := "") -> void:
	var half := size / 2.0
	var ends: Array[Vector3] = [where * (at + Vector3(-half.x, size.y, 0.0)), where * (at + Vector3(half.x, size.y, 0.0))]
	for side: float in [-1.0, 1.0]:
		var left := where * (at + Vector3(-half.x, 0.0, side * half.z))
		var right := where * (at + Vector3(half.x, 0.0, side * half.z))
		quad(left, right, ends[1], ends[0], where.basis * Vector3(0.0, 0.5, side), color, rough)
		quad(left, right, where * (at + Vector3(half.x, 0.0, 0.0)), where * (at + Vector3(-half.x, 0.0, 0.0)),
			-where.basis.y, &"wood")
		var x := side * half.x
		tri(where * (at + Vector3(x, 0.0, -half.z)), where * (at + Vector3(x, 0.0, half.z)), ends[int(side > 0.0)],
			where.basis * Vector3(side, 0.0, 0.0), gable)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: StringName, rough := "") -> void:
	tri(a, b, c, out, color, rough)
	tri(a, c, d, out, color, rough)


## A triangle seen from the side that `out` points to.
func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: StringName, rough := "") -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	var corners: Array[Vector3] = [a, c, b] # front faces are clockwise in Godot
	if normal.dot(out) < 0.0:
		normal = -normal
		corners = [a, b, c]
	var picture: String = rough if rough != "" else OF_COLOR.get(color, "")
	var key := "%s/%s" % [color, picture]
	if not _tools.has(key):
		_tools[key] = SurfaceTool.new()
		_tools[key].begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key].set_material(_material(color, picture))
	if picture == CAVE:
		_caves.get_or_add(key, PackedVector3Array()).append_array(PackedVector3Array(corners))
		return
	for corner in corners:
		_tools[key].set_normal(normal)
		_tools[key].add_vertex(corner)


func instance(node_name: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for key in _caves:
		_add_smooth(_tools[key], _caves[key])
	for key in _tools:
		_tools[key].commit(mesh)
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	return node


static func _add_smooth(tool: SurfaceTool, corners: PackedVector3Array) -> void:
	var sums: Dictionary[Vector3i, Vector3] = {}
	for i in range(0, corners.size(), 3):
		var out := (corners[i + 2] - corners[i]).cross(corners[i + 1] - corners[i]) # as long as the face is large
		for j in 3:
			var point := Vector3i((corners[i + j] * 200.0).round())
			sums[point] = sums.get(point, Vector3.ZERO) + out
	for corner in corners:
		tool.set_normal(sums[Vector3i((corner * 200.0).round())].normalized())
		tool.add_vertex(corner)


static func _material(color: StringName, rough: String) -> StandardMaterial3D:
	var key := "%s/%s" % [color, rough]
	if not _materials.has(key):
		var material: StandardMaterial3D
		if rough == GLOWS:
			material = PrimitiveModels.glowing(Palette.color(color))
		elif rough != "":
			material = PlaceMaterials.near(ROCK if rough == CAVE else rough, Palette.color(color))
		else:
			material = PrimitiveModels.matte(Palette.color(color))
			if color == &"water":
				material.roughness = WATER_ROUGHNESS
		_materials[key] = material
	return _materials[key]
