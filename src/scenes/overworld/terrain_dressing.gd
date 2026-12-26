class_name TerrainDressing
extends RefCounted
## Scenery on the overworld ground (M13-T3, M16-T2): trees, rocks, reeds, tufts and flowers, different in each
## region. Display only. Placement comes from a fixed seed, so a map always looks the same. Each kind of model is
## drawn through one MultiMesh per mesh, region and piece of the map. All looks are [PLACEHOLDER].

const SEED := 1303
const BROADLEAF: Array[String] = ["tree_default", "tree_oak"]
const PINES: Array[String] = ["tree_pineRoundA", "tree_pineTallA"]
const ROCKS: Array[String] = ["stone_tallA", "stone_tallC", "stone_largeA"]
const TREE_SPOTS: Array[Vector2] = [Vector2(-0.27, -0.25), Vector2(0.27, 0.24)] ## From the tile centre.
const CLEAR_RADIUS := 0.85 ## No scenery this close to a map object, so it stays visible.
const CHUNK := 20.0 ## World units along one side of a batch.
const TUFT := "tuft"
const REED := "reed"
const FLOWER := "flower"
const PEBBLE := "pebble"

## By region (&"" for a map without regions): tree species, palette colors, and the chance per open tile of each extra.
const LOOKS: Dictionary[StringName, Dictionary] = {
	&"": {"trees": ["tree_default", "tree_oak", "tree_pineRoundA"], "leaves": &"leaf_fields", "bark": &"bark",
		"stone": &"stone", "tuft": &"grass_tuft", "flower": &"flower", "chances": {TUFT: 0.2}},
	Ids.REGION_GREEN_FIELDS: {"trees": BROADLEAF, "leaves": &"leaf_fields", "bark": &"bark", "stone": &"stone",
		"tuft": &"grass_tuft", "flower": &"flower", "chances": {TUFT: 0.22, FLOWER: 0.1, "tree": 0.015}},
	Ids.REGION_OLD_FOREST: {"trees": PINES, "leaves": &"leaf_forest", "bark": &"bark", "stone": &"stone_dark",
		"tuft": &"leaf_forest", "flower": &"magic_frost", "chances": {TUFT: 0.3, FLOWER: 0.02, "tree": 0.16}},
	Ids.REGION_RIVER_MARSH: {"trees": ["tree_default"], "leaves": &"leaf_marsh", "bark": &"bark", "stone": &"shore",
		"tuft": &"leaf_marsh", "flower": &"flower", "chances": {TUFT: 0.18, REED: 0.14, FLOWER: 0.03, "tree": 0.02}},
	Ids.REGION_ASH_MOUNTAINS: {"trees": ["tree_pineTallA"], "leaves": &"leaf_dead", "bark": &"bark",
		"stone": &"stone_dark", "tuft": &"leaf_dead", "flower": &"ember",
		"chances": {PEBBLE: 0.22, TUFT: 0.04, "tree": 0.025}},
	Ids.REGION_RED_LANDS: {"trees": ["tree_pineTallA", "tree_pineRoundA"], "leaves": &"leaf_red", "bark": &"bark",
		"stone": &"stone_red", "tuft": &"leaf_red", "flower": &"ember",
		"chances": {PEBBLE: 0.18, TUFT: 0.07, FLOWER: 0.015, "tree": 0.035}},
}


## Builds the "Trees", "Rocks" and "Plants" nodes under `parent`. `keep_clear` are object positions.
static func build(parent: Node3D, ground: TerrainView, keep_clear: Array[Vector2]) -> void:
	var rng := Rng.new()
	rng.set_seed(SEED)
	# Each is keyed by [model, region].
	var trees: Dictionary[Array, Array] = {}
	var rocks: Dictionary[Array, Array] = {}
	var plants: Dictionary[Array, Array] = {}
	var grid := ground.state.grid
	var margin := TerrainView.MARGIN
	for y in range(-margin, grid.height + margin):
		for x in range(-margin, grid.width + margin):
			var tile := Vector2i(x, y)
			var centre := OverworldState.tile_centre(tile)
			if ground.on_hill(centre):
				continue
			var region := ground.region_of(tile)
			var look := LOOKS[region]
			var chances: Dictionary = look["chances"]
			var species: Array = look["trees"]
			match ground.kind_at(tile):
				Ids.TERRAIN_FOREST:
					for spot in TREE_SPOTS:
						var point := centre + spot + _jitter(rng, 0.12)
						var model: String = species[rng.roll(0, species.size() - 1)]
						var placed := _place(ground, point, rng.range_float(0.5, 0.75), rng)
						if not _near(point, keep_clear):
							_collect(trees, [model, region], placed)
				Ids.TERRAIN_MOUNTAIN:
					var point := centre + _jitter(rng, 0.3)
					var chance := rng.range_float(0.0, 1.0)
					var size := rng.range_float(0.5, 1.15)
					if chance < 0.3:
						var model := ROCKS[rng.roll(0, ROCKS.size() - 1)]
						var placed := _place(ground, point, size, rng)
						placed.origin.y -= 0.15 # sunk into the slope
						_collect(rocks, [model, region], placed)
					elif chance < 0.55:
						var model: String = species[rng.roll(0, species.size() - 1)]
						_collect(trees, [model, region], _place(ground, point, size * 0.6, rng))
				Ids.TERRAIN_GRASS, Ids.TERRAIN_SWAMP:
					var swamp := ground.kind_at(tile) == Ids.TERRAIN_SWAMP
					for extra: String in [TUFT, REED, FLOWER, PEBBLE, "tree"]:
						var chance: float = chances.get(extra, 0.0)
						if swamp and extra == REED:
							chance = 0.55
						if rng.range_float(0.0, 1.0) >= chance:
							continue
						var point := centre + _jitter(rng, 0.38)
						var placed := _place(ground, point, rng.range_float(0.7, 1.2), rng)
						if _near(point, keep_clear):
							continue
						if extra == "tree":
							placed.basis = placed.basis.scaled(Vector3.ONE * 0.45)
							_collect(trees, [species[rng.roll(0, species.size() - 1)], region], placed)
						else:
							_collect(plants, [extra, region], placed)
	_add_models(parent, "Trees", trees)
	_add_models(parent, "Rocks", rocks)
	_add_plants(parent, plants)


static func _jitter(rng: Rng, reach: float) -> Vector2:
	return Vector2(rng.range_float(-reach, reach), rng.range_float(-reach, reach))


static func _place(ground: TerrainView, point: Vector2, size: float, rng: Rng) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3.ONE * size)
	return Transform3D(basis, Vector3(point.x, ground.height_at(point), point.y))


static func _near(point: Vector2, others: Array[Vector2]) -> bool:
	for other in others:
		if point.distance_to(other) < CLEAR_RADIUS:
			return true
	return false


static func _collect(into: Dictionary[Array, Array], key: Array, placed: Transform3D) -> void:
	if not into.has(key):
		into[key] = []
	into[key].append(placed)


static func _add_group(parent: Node3D, group_name: String) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	parent.add_child(group)
	return group


## One batch per CHUNK of the map, so what is off screen is not drawn.
static func _add_batches(group: Node3D, mesh: Mesh, transforms: Array, local: Transform3D,
		shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> void:
	var chunks: Dictionary[Vector2i, Array] = {}
	for placed: Transform3D in transforms:
		chunks.get_or_add(Vector2i((Vector2(placed.origin.x, placed.origin.z) / CHUNK).floor()), []).append(placed)
	for chunk in chunks:
		_add_batch(group, mesh, chunks[chunk], local).cast_shadow = shadows


static func _add_batch(group: Node3D, mesh: Mesh, transforms: Array, local: Transform3D) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i] * local)
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = multi
	group.add_child(holder)
	return holder


## Nature Kit models, recoloured for the region by the names of their materials.
static func _add_models(parent: Node3D, group_name: String, placed: Dictionary[Array, Array]) -> void:
	var group := _add_group(parent, group_name)
	for key: Array in placed:
		var look := LOOKS[key[1] as StringName]
		var path: String = PrimitiveModels.NATURE + key[0] + ".glb"
		var source := (load(path) as PackedScene).instantiate() as Node3D
		for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			var local := Transform3D.IDENTITY
			var node: Node3D = part
			while node != source:
				local = node.transform * local
				node = node.get_parent()
			var mesh := part.mesh.duplicate() as Mesh
			for surface in mesh.get_surface_count():
				var material := mesh.surface_get_material(surface).duplicate() as StandardMaterial3D
				var part_name := material.resource_name.to_lower()
				if part_name.contains("leaf"):
					material.albedo_color = Palette.color(look["leaves"])
				elif part_name.contains("bark") or part_name.contains("wood"):
					material.albedo_color = Palette.color(look["bark"])
				elif part_name.contains("stone"):
					material.albedo_color = Palette.color(look["stone"])
				mesh.surface_set_material(surface, material)
			_add_batches(group, mesh, placed[key], local)
		source.free()


## Small things made from simple shapes. They cast no shadow.
static func _add_plants(parent: Node3D, placed: Dictionary[Array, Array]) -> void:
	var group := _add_group(parent, "Plants")
	for key: Array in placed:
		var look := LOOKS[key[1] as StringName]
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 5
		mesh.rings = 0
		var color: Color = Palette.color(look["tuft"])
		var lift := 0.0
		match key[0]:
			TUFT:
				mesh.top_radius = 0.0
				mesh.bottom_radius = 0.09
				mesh.height = 0.18
				lift = 0.09
			REED:
				mesh.top_radius = 0.015
				mesh.bottom_radius = 0.06
				mesh.height = 0.42
				color = color.darkened(0.2)
				lift = 0.21
			FLOWER:
				mesh.top_radius = 0.06
				mesh.bottom_radius = 0.02
				mesh.height = 0.08
				color = Palette.color(look["flower"])
				lift = 0.1
			PEBBLE:
				mesh.top_radius = 0.05
				mesh.bottom_radius = 0.11
				mesh.height = 0.09
				color = Palette.color(look["stone"])
				lift = 0.04
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 1.0
		mesh.material = material
		_add_batches(group, mesh, placed[key], Transform3D(Basis.IDENTITY, Vector3(0.0, lift, 0.0)),
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
