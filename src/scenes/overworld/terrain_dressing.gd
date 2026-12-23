class_name TerrainDressing
extends RefCounted
## Scenery on the overworld terrain (M13-T3): trees on forest, rocks on mountains and a water surface.
## Display only. Placement comes from a fixed seed, so a map always looks the same. Each model is drawn
## through MultiMeshes, one per mesh. All looks are [PLACEHOLDER].

const SEED := 1303
const TREES: Array[String] = ["tree_default", "tree_oak", "tree_pineRoundA", "tree_pineTallA"]
const ROCKS: Array[String] = ["stone_tallA", "stone_tallC", "stone_largeA"]
const TREE_SPOTS: Array[Vector2] = [Vector2(-0.27, -0.25), Vector2(0.27, 0.24)] ## From the tile centre.
const CLEAR_RADIUS := 0.85 ## No tree this close to a map object, so it stays visible.
const WATER_LIFT := 0.04 ## The surface lies this far above the water block.


## Builds the "Trees", "Rocks" and "Water" nodes under `parent`. `keep_clear` are object positions.
static func build(parent: Node3D, state: OverworldState, forest_height: float, mountain_height: float,
		water_height: float, keep_clear: Array[Vector2]) -> void:
	var rng := Rng.new()
	rng.set_seed(SEED)
	var trees: Dictionary[String, Array] = {}
	var rocks: Dictionary[String, Array] = {}
	var water: Array[Transform3D] = []
	for tile: Vector2i in state.terrain:
		var centre := Vector2(tile) + Vector2(0.5, 0.5)
		match state.terrain[tile]:
			Ids.TERRAIN_FOREST:
				for spot in TREE_SPOTS:
					var point := centre + spot \
						+ Vector2(rng.range_float(-0.1, 0.1), rng.range_float(-0.1, 0.1))
					var model := TREES[rng.roll(0, TREES.size() - 1)]
					var placed := _place(point, forest_height, rng.range_float(0.5, 0.7), rng)
					if not _near(point, keep_clear):
						_collect(trees, model, placed)
			Ids.TERRAIN_MOUNTAIN:
				var model := ROCKS[rng.roll(0, ROCKS.size() - 1)]
				_collect(rocks, model, _place(centre, mountain_height, rng.range_float(0.75, 1.0), rng))
			Ids.TERRAIN_WATER:
				water.append(Transform3D(Basis.IDENTITY,
					Vector3(centre.x, water_height + WATER_LIFT, centre.y)))
	_add_models(parent, "Trees", trees)
	_add_models(parent, "Rocks", rocks)
	_add_water(parent, water)


static func _place(point: Vector2, height: float, size: float, rng: Rng) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3.ONE * size)
	return Transform3D(basis, Vector3(point.x, height, point.y))


static func _near(point: Vector2, others: Array[Vector2]) -> bool:
	for other in others:
		if point.distance_to(other) < CLEAR_RADIUS:
			return true
	return false


static func _collect(into: Dictionary[String, Array], model: String, placed: Transform3D) -> void:
	if not into.has(model):
		into[model] = []
	into[model].append(placed)


static func _add_models(parent: Node3D, group_name: String, placed: Dictionary[String, Array]) -> void:
	var group := Node3D.new()
	group.name = group_name
	parent.add_child(group)
	for model: String in placed:
		var source := (load(PrimitiveModels.NATURE + model + ".glb") as PackedScene).instantiate() as Node3D
		for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			var local := Transform3D.IDENTITY
			var node: Node3D = part
			while node != source:
				local = node.transform * local
				node = node.get_parent()
			var transforms: Array = placed[model]
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = part.mesh
			multi.instance_count = transforms.size()
			for i in transforms.size():
				multi.set_instance_transform(i, transforms[i] * local)
			var holder := MultiMeshInstance3D.new()
			holder.multimesh = multi
			group.add_child(holder)
		source.free()


static func _add_water(parent: Node3D, placed: Array[Transform3D]) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	var material := ShaderMaterial.new()
	material.shader = load("res://src/scenes/overworld/water.gdshader")
	plane.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = plane
	multi.instance_count = placed.size()
	for i in placed.size():
		multi.set_instance_transform(i, placed[i])
	var holder := MultiMeshInstance3D.new()
	holder.name = "Water"
	holder.multimesh = multi
	parent.add_child(holder)
