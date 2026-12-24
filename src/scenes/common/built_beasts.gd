class_name BuiltBeasts
extends RefCounted
## The bear, griffin and hydra, which have no CC0 model (4c.3): built from rounded parts in flat colours to sit next
## to the low-poly packs. Each stands on y = 0, faces +z and fits about a 1x1 tile. [PLACEHOLDER looks]

const FUR := Color(0.42, 0.27, 0.17)
const LION := Color(0.83, 0.6, 0.27)
const FEATHER := Color(0.94, 0.91, 0.82)
const HIDE := Color(0.24, 0.56, 0.4)
const BELLY := Color(0.82, 0.78, 0.5)
const BEAK := Color(0.96, 0.72, 0.18)
const CLAW := Color(0.92, 0.89, 0.8)
const DARK := Color(0.1, 0.08, 0.08)


static func bear() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.42, -0.08), Vector3(0.56, 0.48, 0.7), FUR)
	_ball(model, Vector3(0.0, 0.53, 0.16), Vector3(0.52, 0.48, 0.42), FUR.lightened(0.05)) # shoulders
	for x: float in [-0.19, 0.19]:
		for z: float in [-0.3, 0.22]:
			_limb(model, Vector3(x, 0.3, z), Vector3(x * 1.1, 0.04, z + 0.02), 0.1, FUR.darkened(0.2))
			for toe: float in [-0.045, 0.0, 0.045]:
				_cone(model, Vector3(x * 1.1 + toe, 0.03, z + 0.1), Vector3(0.0, 0.0, 1.0), 0.018, 0.07, CLAW)
	_ball(model, Vector3(0.0, 0.66, 0.42), Vector3(0.36, 0.32, 0.3), FUR.lightened(0.1))
	_ball(model, Vector3(0.0, 0.61, 0.57), Vector3(0.17, 0.14, 0.16), FUR.lightened(0.35))
	_ball(model, Vector3(0.0, 0.65, 0.65), Vector3(0.07, 0.05, 0.05), DARK)
	for x: float in [-1.0, 1.0]:
		_ball(model, Vector3(x * 0.14, 0.83, 0.38), Vector3(0.12, 0.12, 0.07), FUR)
		_ball(model, Vector3(x * 0.08, 0.72, 0.555), Vector3.ONE * 0.042, DARK)
	_ball(model, Vector3(0.0, 0.5, -0.43), Vector3.ONE * 0.13, FUR)
	return model


static func griffin() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.46, -0.08), Vector3(0.34, 0.32, 0.6), LION)
	_ball(model, Vector3(0.0, 0.55, 0.18), Vector3(0.36, 0.4, 0.34), FEATHER) # chest
	for x: float in [-0.13, 0.13]:
		_limb(model, Vector3(x, 0.42, -0.26), Vector3(x * 1.2, 0.04, -0.28), 0.065, LION.darkened(0.15))
		_limb(model, Vector3(x, 0.45, 0.22), Vector3(x * 1.2, 0.05, 0.27), 0.05, BEAK)
		for toe: float in [-0.04, 0.0, 0.04]:
			_cone(model, Vector3(x * 1.2 + toe, 0.025, 0.34), Vector3(0.0, 0.0, 1.0), 0.016, 0.1, DARK)
	_limb(model, Vector3(0.0, 0.62, 0.24), Vector3(0.0, 0.8, 0.34), 0.09, FEATHER) # neck
	_ball(model, Vector3(0.0, 0.86, 0.38), Vector3(0.25, 0.24, 0.26), FEATHER)
	_cone(model, Vector3(0.0, 0.83, 0.55), Vector3(0.0, -0.25, 1.0), 0.07, 0.18, BEAK)
	for x: float in [-1.0, 1.0]:
		_ball(model, Vector3(x * 0.095, 0.9, 0.46), Vector3.ONE * 0.045, DARK)
		_cone(model, Vector3(x * 0.09, 1.0, 0.31), Vector3(x * 0.3, 1.0, -0.5), 0.035, 0.14, FEATHER.darkened(0.2))
		for i in 4: # layered flight feathers, longest at the front
			var length := 0.62 - i * 0.1
			var from := Vector3(x * 0.13, 0.64, 0.08 - i * 0.09)
			var tip := from + Vector3(x * length * 0.75, length * 0.55 - i * 0.04, -0.12 - i * 0.05)
			_blade(model, from, tip, 0.13, LION.lightened(0.15) if i % 2 == 0 else FEATHER)
	_limb(model, Vector3(0.0, 0.48, -0.34), Vector3(0.0, 0.66, -0.58), 0.035, LION)
	_ball(model, Vector3(0.0, 0.7, -0.62), Vector3(0.12, 0.14, 0.12), LION.darkened(0.35))
	return model


static func hydra() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.27, -0.1), Vector3(0.66, 0.46, 0.6), HIDE)
	_ball(model, Vector3(0.0, 0.22, 0.04), Vector3(0.5, 0.36, 0.44), BELLY)
	for x: float in [-0.27, 0.27]:
		for z: float in [-0.28, 0.1]:
			_limb(model, Vector3(x, 0.22, z), Vector3(x * 1.2, 0.04, z + 0.05), 0.085, HIDE.darkened(0.2))
	for i: int in [-1, 0, 1]:
		var base := Vector3(i * 0.14, 0.38, 0.06)
		var bend := Vector3(i * 0.33, 0.66 + (0.1 if i == 0 else 0.0), 0.04)
		var head := Vector3(i * 0.36, 0.88 + (0.18 if i == 0 else 0.0), 0.24)
		_limb(model, base, bend, 0.085, HIDE)
		_limb(model, bend, head, 0.07, HIDE)
		_ball(model, head, Vector3(0.21, 0.17, 0.25), HIDE.lightened(0.12))
		_ball(model, head + Vector3(0.0, -0.035, 0.14), Vector3(0.14, 0.09, 0.17), HIDE.lightened(0.2))
		for x: float in [-1.0, 1.0]:
			_ball(model, head + Vector3(x * 0.075, 0.045, 0.1), Vector3.ONE * 0.045, BEAK)
			_cone(model, head + Vector3(x * 0.07, 0.11, -0.05), Vector3(x * 0.4, 1.0, -0.6), 0.03, 0.13, CLAW)
			_cone(model, head + Vector3(x * 0.04, -0.09, 0.19), Vector3.DOWN, 0.014, 0.06, CLAW)
		for t: float in [0.3, 0.75]:
			_cone(model, base.lerp(bend, t) + Vector3(0.0, 0.03, -0.09), Vector3(0.0, 0.4, -1.0), 0.04, 0.1, BELLY)
	_limb(model, Vector3(0.0, 0.2, -0.34), Vector3(0.14, 0.09, -0.6), 0.09, HIDE)
	_cone(model, Vector3(0.21, 0.1, -0.7), Vector3(0.5, 0.1, -0.7), 0.07, 0.26, HIDE.darkened(0.2))
	return model


static func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 5
	_add(parent, mesh, color, Transform3D(Basis.from_scale(size), at))


## A rounded bar from one point to another.
static func _limb(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = from.distance_to(to) + radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 3
	_add(parent, mesh, color, Transform3D(_pointing(to - from), (from + to) * 0.5))


## A cone centred on `at` with its tip towards `direction`.
static func _cone(parent: Node3D, at: Vector3, direction: Vector3, radius: float, length: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 8
	_add(parent, mesh, color, Transform3D(_pointing(direction), at))


## A flat feather from one point to another.
static func _blade(parent: Node3D, from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var basis := _pointing(to - from) * Basis.from_scale(Vector3(width, from.distance_to(to), 0.04))
	_add(parent, mesh, color, Transform3D(basis, (from + to) * 0.5))


## The rotation that turns +y towards `direction`.
static func _pointing(direction: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, direction.normalized()))


static func _add(parent: Node3D, mesh: PrimitiveMesh, color: Color, place: Transform3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = place
	parent.add_child(part)
