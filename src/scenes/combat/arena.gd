class_name BattleArena
extends Node3D
## The place a battle is fought (M18-T2): the ground, the scenery around the grid, the thin grid lines and the
## obstacles on blocked tiles. There is one arena_*.tscn per place, which only sets the values below. Display only:
## which tiles are blocked comes from the battle. All looks are [PLACEHOLDER].
## The ground is a picture, art/textures/ground_<ground>.png, once per tile. All other colors are names in the Palette.
##
## The default camera looks north from the south side, so tall scenery stands only behind the grid and beside it.
## In front of it (south) nothing is taller than SOUTH_HEIGHT, which keeps the units of the bottom row in sight.

## Place id (GameState.get_battle_place) -> arena scene.
const PLACES: Dictionary[StringName, String] = {
	Ids.REGION_GREEN_FIELDS: "res://src/scenes/combat/arena_green_fields.tscn",
	Ids.REGION_OLD_FOREST: "res://src/scenes/combat/arena_old_forest.tscn",
	Ids.REGION_RIVER_MARSH: "res://src/scenes/combat/arena_river_marsh.tscn",
	Ids.REGION_ASH_MOUNTAINS: "res://src/scenes/combat/arena_ash_mountains.tscn",
	Ids.REGION_RED_LANDS: "res://src/scenes/combat/arena_red_lands.tscn",
	&"dungeon_01": "res://src/scenes/combat/arena_old_crypt.tscn",
	&"dungeon_02": "res://src/scenes/combat/arena_ember_mine.tscn",
	&"place_big": "res://src/scenes/combat/arena_ember_mine.tscn",
	# The small places (M28-T9): under the open sky a fight looks like the region around it. The others get the crypt.
	&"bandit_camp": "res://src/scenes/combat/arena_green_fields.tscn",
	&"oakwarden_ruin": "res://src/scenes/combat/arena_old_forest.tscn",
	&"stilt_village": "res://src/scenes/combat/arena_river_marsh.tscn",
	&"miners_camp": "res://src/scenes/combat/arena_ash_mountains.tscn",
	&"red_outpost": "res://src/scenes/combat/arena_red_lands.tscn",
	&"broken_abbey": "res://src/scenes/combat/arena_red_lands.tscn",
	&"millbrook_cellar": "res://src/scenes/combat/arena_ember_mine.tscn",
	&"wolf_cave": "res://src/scenes/combat/arena_ember_mine.tscn",
	Ids.PLACE_RED_CASTLE: "res://src/scenes/combat/arena_red_castle.tscn",
}
const SEED := 1802
const SOUTH_HEIGHT := 0.45
const GROUND_Y := -0.01 ## Just under the grid's floor at y = 0.
const LINE_Y := 0.006 ## Under the unit plates and the highlights.
const LINE_WIDTH := 0.045
const LINE_ALPHA := 0.45
const GROUND_REACH := 90.0 ## Ground drawn past the grid on every side.
## How bright the ground around the grid is: open land, how much its patches differ, and behind walls.
const OUTSIDE_OPEN := 0.72
const OUTSIDE_PATCHES := 0.35
const OUTSIDE_WALLED := 0.45
const SCATTER_REACH := 18.0 ## Scenery is scattered this far from the grid.
const EDGE_GAP := 0.9 ## Clear ground between the grid and the scenery.
const BLOCK_HEIGHT := 1.4 ## The tallest obstacle.
const NATURE := "res://art/models/nature/"
## Shapes built here instead of loaded from a file.
const TUFT := "tuft"
const REED := "reed"
const FLOWER := "flower"
const PEBBLE := "pebble"
const POOL := "pool"
const EMBER := "ember"

@export_group("Ground")
@export var ground := "green_fields" ## Its picture: art/textures/ground_<this>.png.
## Darkens the grid's ground. With "Wet ink" the field is calm when its brightness without the filter is about 1/3 (85 of
## 255); much more or less falls between two of the filter's shades and becomes streaks.
@export var ground_shade := 1.0
@export var field_light := 1.0 ## A soft light over the grid, so that units stand on the brightest ground.
@export var field_light_color := &"sun"

@export_group("Scenery")
@export var leaf_color := &"leaf_fields"
@export var bark_color := &"bark"
@export var stone_color := &"stone_pale"
@export var tuft_color := &"grass_tuft"
@export var flower_color := &"flower"
@export var dungeon_sheet := "mine" ## Colors of the "dungeon/" pieces: art/textures/dungeon_<this>.png.
@export var building_tint := &"stone" ## Darkens the "buildings/" pieces.
## Scattered behind and beside the grid: model name -> [how many, smallest height, largest height] (world units).
@export var tall: Dictionary = {}
## Scattered on all four sides, never taller than SOUTH_HEIGHT in front.
@export var low: Dictionary = {}
## Models that stand on blocked tiles, picked by tile.
@export var obstacles: Array[String] = ["stone_largeA"]

@export_group("Walls")
@export var wall_model := "" ## A wall behind and beside the grid. Empty: open land.
@export var wall_broken_model := "" ## Every fourth piece, when set.
@export var wall_height := 2.4
## For a wall of houses: half their depth. They stand this much further back; posts, banners and torches go in front.
@export var wall_depth := 0.0
## Along the back wall, evenly spaced: pillars, towers or banners.
@export var post_model := ""
@export var post_height := 2.8
@export var banner_model := "" ## Hung on the back wall between the posts.
@export var torch_model := "" ## On the back and side walls, each with its own light.
@export var torch_color := &"torch_light"

var area := Rect2() ## The grid on the ground (world units, x and z).

var _rng := Rng.new()
var _placed: Dictionary[String, Array] = {} ## model -> transforms.


## The arena of a place. A place without a look of its own gets the fields, or the crypt underground.
static func create(place: StringName, underground: bool) -> BattleArena:
	var path: String = PLACES.get(place, PLACES[&"dungeon_01" if underground else Ids.REGION_GREEN_FIELDS])
	var arena := (load(path) as PackedScene).instantiate() as BattleArena
	arena.name = "Arena"
	return arena


## Builds everything around a grid of this size. `blocked` are the tiles nothing can stand on.
func build(columns: int, rows: int, tile: float, blocked: Array[Vector2i]) -> void:
	area = Rect2(0.0, 0.0, columns * tile, rows * tile)
	_rng.set_seed(SEED)
	_placed.clear()
	_add_ground(tile)
	_add_lines(columns, rows, tile)
	_add_obstacles(tile, blocked)
	if wall_model != "":
		_add_walls()
	for model: String in tall:
		_scatter(model, tall[model], false)
	for model: String in low:
		_scatter(model, low[model], true)
	_add_batches()
	_add_field_light()


func _add_ground(tile: float) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.13
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var near := area.grow(SCATTER_REACH)
	var far := area.grow(GROUND_REACH)
	var xs := _cuts(far.position.x, near.position.x, near.end.x, far.end.x, tile)
	var zs := _cuts(far.position.y, near.position.y, near.end.y, far.end.y, tile)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var quad: Array[Vector2] = [Vector2(xs[i], zs[j]), Vector2(xs[i + 1], zs[j]),
				Vector2(xs[i + 1], zs[j + 1]), Vector2(xs[i], zs[j + 1])]
			var outside := not area.has_point((quad[0] + quad[2]) * 0.5)
			for corner: int in [0, 1, 2, 0, 2, 3]:
				var at := quad[corner]
				var shade := ground_shade # the field itself stays calm: only its picture
				if outside:
					shade *= OUTSIDE_WALLED if wall_model != "" else OUTSIDE_OPEN + noise.get_noise_2d(at.x, at.y) * OUTSIDE_PATCHES
				tool.set_color(Color(shade, shade, shade))
				tool.set_uv(at / tile)
				tool.add_vertex(Vector3(at.x, GROUND_Y, at.y))
	_add_mesh("Ground", tool.commit(), PlaceMaterials.ground(ground))


## A round pool of light over the middle of the grid. It only touches what is near, so the edges stay dark.
func _add_field_light() -> void:
	var light := OmniLight3D.new()
	light.name = "FieldLight"
	light.light_color = Palette.color(field_light_color)
	light.light_energy = field_light
	light.light_specular = 0.0
	light.omni_range = area.size.length() * 0.75
	light.omni_attenuation = 0.6
	light.position = Vector3(area.get_center().x, area.size.length() * 0.3, area.get_center().y)
	add_child(light)


## Cuts along one axis: tile by tile near the grid, one step for the far ground.
func _cuts(far_start: float, start: float, end: float, far_end: float, tile: float) -> Array[float]:
	var cuts: Array[float] = [far_start]
	var at := start
	while at < end:
		cuts.append(at)
		at += tile
	cuts.append(end)
	cuts.append(far_end)
	return cuts


func _add_lines(columns: int, rows: int, tile: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var half := LINE_WIDTH * 0.5
	for x in columns + 1:
		_add_quad(tool, Rect2(x * tile - half, 0.0, LINE_WIDTH, rows * tile), LINE_Y)
	for y in rows + 1:
		_add_quad(tool, Rect2(0.0, y * tile - half, columns * tile, LINE_WIDTH), LINE_Y)
	_add_mesh("Lines", tool.commit(), _flat(Color(Palette.shared().blocked, LINE_ALPHA)))


func _add_obstacles(tile: float, blocked: Array[Vector2i]) -> void:
	if blocked.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for cell in blocked:
		var corner := Vector2(cell) * tile
		_add_quad(tool, Rect2(corner, Vector2.ONE * tile).grow(-0.05), LINE_Y + 0.001)
		var model := obstacles[(cell.x * 3 + cell.y) % obstacles.size()]
		var bounds := _bounds(model)
		# As wide as most of the tile, but never taller than BLOCK_HEIGHT.
		var size := minf(tile * 0.95 / maxf(maxf(bounds.size.x, bounds.size.z), 0.01),
			BLOCK_HEIGHT / maxf(bounds.size.y, 0.01))
		var centre := corner + Vector2.ONE * tile * 0.5
		_put(model, centre, size, _rng.range_float(-0.4, 0.4))
	_add_mesh("Blocked", tool.commit(), _flat(Color(Palette.shared().blocked, LINE_ALPHA)))


## Walls behind the grid and along its two sides; the front stays open for the camera.
func _add_walls() -> void:
	var box := area.grow(EDGE_GAP + 0.6 + wall_depth)
	var face := area.grow(EDGE_GAP + 0.6)
	var width := _bounds(wall_model).size.x * wall_height / _bounds(wall_model).size.y
	var front := area.end.y
	_wall_run(Vector2(box.position.x, box.position.y), Vector2(box.end.x, box.position.y), width, 0.0)
	_wall_run(Vector2(box.position.x, box.position.y), Vector2(box.position.x, front), width, PI * 0.5)
	_wall_run(Vector2(box.end.x, box.position.y), Vector2(box.end.x, front), width, -PI * 0.5)
	var posts := 4
	for i in posts + 1:
		var x := lerpf(face.position.x, face.end.x, float(i) / posts)
		if post_model != "":
			var size := post_height / _bounds(post_model).size.y
			_put(post_model, Vector2(x, face.position.y + 0.2), size, 0.0)
		if i == posts:
			break
		var between := lerpf(face.position.x, face.end.x, (i + 0.5) / posts)
		if banner_model != "":
			var size := wall_height * 0.7 / _bounds(banner_model).size.y
			_put(banner_model, Vector2(between, face.position.y + 0.45), size, 0.0)
	if torch_model == "":
		return
	for i in [1, 3]:
		_add_torch(Vector2(lerpf(face.position.x, face.end.x, i / 4.0), face.position.y + 0.5), 0.0)
	_add_torch(Vector2(face.position.x + 0.5, area.get_center().y), PI * 0.5)
	_add_torch(Vector2(face.end.x - 0.5, area.get_center().y), -PI * 0.5)


func _wall_run(from: Vector2, to: Vector2, width: float, turn: float) -> void:
	var count := maxi(ceili(from.distance_to(to) / width), 1)
	var bounds := _bounds(wall_model)
	var size := wall_height / bounds.size.y
	for i in count:
		var model := wall_broken_model if wall_broken_model != "" and i % 4 == 2 else wall_model
		_put(model, from.lerp(to, (i + 0.5) / count), size, turn)


func _add_torch(point: Vector2, turn: float) -> void:
	var size := 1.1 / _bounds(torch_model).size.y
	var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	_collect(torch_model, Transform3D(basis, Vector3(point.x, wall_height * 0.55, point.y)))
	var flame := PlaceMaterials.flame(Palette.color(torch_color))
	flame.position = Vector3(point.x, wall_height * 0.55 + 0.85, point.y) + Basis(Vector3.UP, turn) * Vector3(0.0, 0.0, 0.4)
	add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Palette.color(torch_color)
	light.light_energy = 7.0
	light.omni_range = 12.0
	light.position = Vector3(point.x, wall_height * 0.85, point.y)
	add_child(light)


## Drops `spec[0]` copies of a model around the grid. Low things may stand in front of it, kept small there.
func _scatter(model: String, spec: Array, all_sides: bool) -> void:
	var keep := area.grow(EDGE_GAP + (1.4 + wall_depth * 2.0 if wall_model != "" and not all_sides else 0.0))
	var reach := area.grow(SCATTER_REACH)
	var count: int = spec[0]
	var placed := 0
	for attempt in count * 30:
		if placed == count:
			return
		var point := Vector2(_rng.range_float(reach.position.x, reach.end.x),
			_rng.range_float(reach.position.y, reach.end.y))
		var height := _rng.range_float(spec[1], spec[2])
		var turn := _rng.range_float(0.0, TAU)
		var bounds := _bounds(model)
		var size := height / maxf(bounds.size.y, 0.01)
		var radius := maxf(bounds.size.x, bounds.size.z) * size * 0.5
		if keep.grow(radius).has_point(point):
			continue
		var in_front := point.y + radius > area.end.y and point.x + radius > area.position.x - 2.0 \
			and point.x - radius < area.end.x + 2.0
		if in_front:
			if not all_sides:
				continue
			size = minf(size, SOUTH_HEIGHT / maxf(bounds.size.y, 0.01))
		_put(model, point, size, turn)
		placed += 1


## Places a model with its lowest point on the ground and its middle over `point`.
func _put(model: String, point: Vector2, size: float, turn: float) -> void:
	var bounds := _bounds(model)
	var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	var centre := bounds.get_center()
	var offset := basis * Vector3(centre.x, bounds.position.y, centre.z)
	_collect(model, Transform3D(basis, Vector3(point.x, 0.0, point.y) - offset))


func _collect(model: String, placed: Transform3D) -> void:
	if not _placed.has(model):
		_placed[model] = []
	_placed[model].append(placed)


var _parts_cache: Dictionary[String, Array] = {} ## Model -> [mesh, transform inside the model].


func _parts(model: String) -> Array:
	if _parts_cache.has(model):
		return _parts_cache[model]
	var parts: Array = []
	if model.begins_with("res://"):
		var source := (load(model) as PackedScene).instantiate() as Node3D
		for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			var local := Transform3D.IDENTITY
			var node: Node3D = part
			while node != source:
				local = node.transform * local
				node = node.get_parent()
			parts.append([part.mesh, local])
		source.free()
	else:
		parts.append([_shape(model), Transform3D.IDENTITY])
	_parts_cache[model] = parts
	return parts


func _bounds(model: String) -> AABB:
	var bounds := AABB()
	var first := true
	for part: Array in _parts(_path(model)):
		var box: AABB = (part[1] as Transform3D) * (part[0] as Mesh).get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


## A short name is a Nature Kit model, or a shape; anything with a slash is a path under art/models/.
func _path(model: String) -> String:
	if model in [TUFT, REED, FLOWER, PEBBLE, POOL, EMBER]:
		return model
	if model.contains("/"):
		return "res://art/models/" + model
	return NATURE + model + ".glb"


func _shape(shape: String) -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 0
	var color := Palette.color(tuft_color)
	match shape:
		TUFT:
			mesh.top_radius = 0.0
			mesh.bottom_radius = 0.09
			mesh.height = 0.18
		REED:
			mesh.top_radius = 0.015
			mesh.bottom_radius = 0.06
			mesh.height = 0.45
			color = color.darkened(0.25)
		FLOWER:
			mesh.top_radius = 0.06
			mesh.bottom_radius = 0.02
			mesh.height = 0.08
			color = Palette.color(flower_color)
		PEBBLE:
			mesh.top_radius = 0.05
			mesh.bottom_radius = 0.11
			mesh.height = 0.09
			color = Palette.color(stone_color)
		POOL, EMBER:
			mesh.radial_segments = 11
			mesh.top_radius = 0.5
			mesh.bottom_radius = 0.5
			mesh.height = 0.02
			color = Palette.shared().water if shape == POOL else Palette.shared().ember
	var material := PrimitiveModels.glowing(color) if shape == EMBER else PrimitiveModels.matte(color)
	if shape == POOL:
		material.roughness = 0.2
	mesh.material = material
	return mesh


## One MultiMesh per mesh, so hundreds of tufts and trees stay cheap to draw.
func _add_batches() -> void:
	for model: String in _placed:
		var transforms: Array = _placed[model]
		for part: Array in _parts(_path(model)):
			var mesh := _recoloured(part[0], model)
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = transforms.size()
			for i in transforms.size():
				multi.set_instance_transform(i, (transforms[i] as Transform3D) * (part[1] as Transform3D))
			var holder := MultiMeshInstance3D.new()
			holder.name = model.get_file().get_basename()
			holder.multimesh = multi
			add_child(holder, true)


## A copy of the mesh in this place's colors: Nature Kit materials are told apart by name, KayKit pieces by folder.
func _recoloured(source: Mesh, model: String) -> Mesh:
	if source is PrimitiveMesh:
		return source
	var mesh := source.duplicate() as Mesh
	for surface in mesh.get_surface_count():
		if model.begins_with("dungeon/"):
			var walled := model in [wall_model, wall_broken_model, post_model]
			mesh.surface_set_material(surface, PlaceMaterials.dungeon_piece(dungeon_sheet, PlaceMaterials.BLOCKS if walled else ""))
			continue
		var material := mesh.surface_get_material(surface).duplicate() as BaseMaterial3D
		var part_name := material.resource_name.to_lower()
		if model.begins_with("buildings/"):
			material.albedo_color *= Palette.color(building_tint)
		elif part_name.contains("leaf"):
			material.albedo_color = Palette.color(leaf_color)
		elif part_name.contains("bark") or part_name.contains("wood"):
			material.albedo_color = Palette.color(bark_color)
		elif part_name.contains("stone") or part_name.contains("rock"):
			material.albedo_color = Palette.color(stone_color)
			PlaceMaterials.add_rough(material, PlaceMaterials.ROCK)
		mesh.surface_set_material(surface, material)
	return mesh


static func _add_quad(tool: SurfaceTool, rect: Rect2, height: float) -> void:
	var corners: Array[Vector3] = [Vector3(rect.position.x, height, rect.position.y),
		Vector3(rect.end.x, height, rect.position.y), Vector3(rect.end.x, height, rect.end.y),
		Vector3(rect.position.x, height, rect.end.y)]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		tool.add_vertex(corners[corner])


func _add_mesh(node_name: String, mesh: Mesh, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
