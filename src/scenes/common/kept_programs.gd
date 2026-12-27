class_name KeptPrograms
extends RefCounted
## Keeps the programs of the graphics card that a scene used, so that opening a scene like it again does not prepare them
## anew: every visit to the map had a pause for that. The engine drops a program with the last material that uses it, and
## the materials of a scene go with the scene. So one material of every kind stays alive here; colors, numbers and pictures
## make no other kind.

static var _kept: Dictionary[Variant, Resource] = {} # kind -> a material (a copy would not hold the program), or the shader itself
static var _switches: Dictionary[StringName, Array] = {} # class -> names of the properties that make another kind


## Call it with a scene that is about to go.
static func keep(scene: Node) -> void:
	var seen: Dictionary[Material, bool] = {}
	for node: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		_see(node.material_override, seen)
		_see(node.material_overlay, seen)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
			for surface in node.get_surface_override_material_count():
				_see(node.get_surface_override_material(surface), seen)
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
		if mesh != null:
			for surface in mesh.get_surface_count():
				_see(mesh.surface_get_material(surface), seen)


static func _see(material: Material, seen: Dictionary[Material, bool]) -> void:
	if material == null or seen.has(material):
		return
	seen[material] = true
	if material is ShaderMaterial:
		if material.shader != null:
			_kept[material.shader] = material.shader
	elif material is BaseMaterial3D:
		var kind := _kind_of(material)
		if not _kept.has(kind):
			_kept[kind] = material


## The values of all switches and choices of a material.
static func _kind_of(material: BaseMaterial3D) -> Array:
	var type := StringName(material.get_class())
	if not _switches.has(type):
		_switches[type] = ClassDB.class_get_property_list(type).filter(func(property: Dictionary) -> bool:
			return property["type"] in [TYPE_BOOL, TYPE_INT] and property["usage"] & PROPERTY_USAGE_STORAGE != 0
		).map(func(property: Dictionary) -> StringName: return StringName(property["name"]))
	var kind: Array = [type]
	for switch: StringName in _switches[type]:
		kind.append(material.get(switch))
	return kind
