class_name BuiltBeasts
extends RefCounted
## The bear, griffin and hydra, which have no CC0 model (4c.3): built from rounded parts in flat palette colors, with
## glowing eyes, to sit next to the low-poly packs. Each stands on y = 0, faces +z and fits about a 1x1 tile. [PLACEHOLDER looks]



static func bear() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.42, -0.08), Vector3(0.56, 0.48, 0.7), Palette.shared().fur)
	_ball(model, Vector3(0.0, 0.53, 0.16), Vector3(0.52, 0.48, 0.42), Palette.shared().fur.lightened(0.05)) # shoulders
	for x: float in [-0.19, 0.19]:
		for z: float in [-0.3, 0.22]:
			_limb(model, Vector3(x, 0.3, z), Vector3(x * 1.1, 0.04, z + 0.02), 0.1, Palette.shared().fur.darkened(0.2))
			for toe: float in [-0.045, 0.0, 0.045]:
				_cone(model, Vector3(x * 1.1 + toe, 0.03, z + 0.1), Vector3(0.0, 0.0, 1.0), 0.018, 0.07, Palette.shared().bone)
	_ball(model, Vector3(0.0, 0.66, 0.42), Vector3(0.36, 0.32, 0.3), Palette.shared().fur.lightened(0.1))
	_ball(model, Vector3(0.0, 0.61, 0.57), Vector3(0.17, 0.14, 0.16), Palette.shared().fur.lightened(0.35))
	_ball(model, Vector3(0.0, 0.65, 0.65), Vector3(0.07, 0.05, 0.05), Palette.shared().cloth_dark)
	for x: float in [-1.0, 1.0]:
		_ball(model, Vector3(x * 0.14, 0.83, 0.38), Vector3(0.12, 0.12, 0.07), Palette.shared().fur)
		_eye(model, Vector3(x * 0.085, 0.73, 0.545), 0.05)
	_ball(model, Vector3(0.0, 0.5, -0.43), Vector3.ONE * 0.13, Palette.shared().fur)
	return model


static func griffin() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.46, -0.08), Vector3(0.34, 0.32, 0.6), Palette.shared().straw)
	_ball(model, Vector3(0.0, 0.55, 0.18), Vector3(0.36, 0.4, 0.34), Palette.shared().bone) # chest
	for x: float in [-0.13, 0.13]:
		_limb(model, Vector3(x, 0.42, -0.26), Vector3(x * 1.2, 0.04, -0.28), 0.065, Palette.shared().straw.darkened(0.15))
		_limb(model, Vector3(x, 0.45, 0.22), Vector3(x * 1.2, 0.05, 0.27), 0.05, Palette.shared().gold)
		for toe: float in [-0.04, 0.0, 0.04]:
			_cone(model, Vector3(x * 1.2 + toe, 0.025, 0.34), Vector3(0.0, 0.0, 1.0), 0.016, 0.1, Palette.shared().cloth_dark)
	_limb(model, Vector3(0.0, 0.62, 0.24), Vector3(0.0, 0.8, 0.34), 0.09, Palette.shared().bone) # neck
	_ball(model, Vector3(0.0, 0.86, 0.38), Vector3(0.25, 0.24, 0.26), Palette.shared().bone)
	_cone(model, Vector3(0.0, 0.83, 0.55), Vector3(0.0, -0.25, 1.0), 0.07, 0.18, Palette.shared().gold)
	for x: float in [-1.0, 1.0]:
		_eye(model, Vector3(x * 0.095, 0.91, 0.47), 0.045)
		_cone(model, Vector3(x * 0.09, 1.0, 0.31), Vector3(x * 0.3, 1.0, -0.5), 0.035, 0.14, Palette.shared().bone.darkened(0.2))
		for i in 4: # layered flight feathers, longest at the front
			var length := 0.62 - i * 0.1
			var from := Vector3(x * 0.13, 0.64, 0.08 - i * 0.09)
			var tip := from + Vector3(x * length * 0.75, length * 0.55 - i * 0.04, -0.12 - i * 0.05)
			_blade(model, from, tip, 0.13, Palette.shared().straw.lightened(0.15) if i % 2 == 0 else Palette.shared().bone)
	_limb(model, Vector3(0.0, 0.48, -0.34), Vector3(0.0, 0.66, -0.58), 0.035, Palette.shared().straw)
	_ball(model, Vector3(0.0, 0.7, -0.62), Vector3(0.12, 0.14, 0.12), Palette.shared().straw.darkened(0.35))
	return model


static func hydra() -> Node3D:
	var model := Node3D.new()
	_ball(model, Vector3(0.0, 0.27, -0.1), Vector3(0.66, 0.46, 0.6), Palette.shared().hide)
	_ball(model, Vector3(0.0, 0.22, 0.04), Vector3(0.5, 0.36, 0.44), Palette.shared().leaf_marsh)
	for x: float in [-0.27, 0.27]:
		for z: float in [-0.28, 0.1]:
			_limb(model, Vector3(x, 0.22, z), Vector3(x * 1.2, 0.04, z + 0.05), 0.085, Palette.shared().hide.darkened(0.2))
	for i: int in [-1, 0, 1]:
		var base := Vector3(i * 0.14, 0.38, 0.06)
		var bend := Vector3(i * 0.33, 0.66 + (0.1 if i == 0 else 0.0), 0.04)
		var head := Vector3(i * 0.36, 0.88 + (0.18 if i == 0 else 0.0), 0.24)
		_limb(model, base, bend, 0.085, Palette.shared().hide)
		_limb(model, bend, head, 0.07, Palette.shared().hide)
		_ball(model, head, Vector3(0.21, 0.17, 0.25), Palette.shared().hide.lightened(0.12))
		_ball(model, head + Vector3(0.0, -0.035, 0.14), Vector3(0.14, 0.09, 0.17), Palette.shared().hide.lightened(0.2))
		for x: float in [-1.0, 1.0]:
			_eye(model, head + Vector3(x * 0.075, 0.055, 0.105), 0.045)
			_cone(model, head + Vector3(x * 0.07, 0.11, -0.05), Vector3(x * 0.4, 1.0, -0.6), 0.03, 0.13, Palette.shared().bone)
			_cone(model, head + Vector3(x * 0.04, -0.09, 0.19), Vector3.DOWN, 0.014, 0.06, Palette.shared().bone)
		for t: float in [0.3, 0.75]:
			_cone(model, base.lerp(bend, t) + Vector3(0.0, 0.03, -0.09), Vector3(0.0, 0.4, -1.0), 0.04, 0.1, Palette.shared().leaf_marsh)
	_limb(model, Vector3(0.0, 0.2, -0.34), Vector3(0.14, 0.09, -0.6), 0.09, Palette.shared().hide)
	_cone(model, Vector3(0.21, 0.1, -0.7), Vector3(0.5, 0.1, -0.7), 0.07, 0.26, Palette.shared().hide.darkened(0.2))
	return model


static func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 5
	_add(parent, mesh, color, Transform3D(Basis.from_scale(size), at))


static func _eye(parent: Node3D, at: Vector3, size: float) -> void:
	_ball(parent, at, Vector3.ONE * size, Palette.shared().glow_eyes)
	var eye := parent.get_child(-1) as MeshInstance3D
	(eye.mesh as PrimitiveMesh).material = PrimitiveModels.glowing(Palette.shared().glow_eyes)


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
	mesh.material = PrimitiveModels.matte(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = place
	parent.add_child(part)
