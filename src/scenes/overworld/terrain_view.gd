class_name TerrainView
extends Node3D
## The overworld ground (M16-T2): one smooth surface instead of tile blocks, with a ground colour per region, a
## worn road, rising mountains, river beds with a moving water surface and a margin past the map edge.
## Display only: walking and costs come from OverworldState's tiles. Walkable tiles are exactly flat at GROUND,
## so markers, clicks and the path line sit on the surface; only mountains rise and only water dips, both
## inside their own tiles. Colors come from the Palette: every region is dark in its own way, and the road is the
## brightest ground (M27-T9). All looks are [PLACEHOLDER].

const GROUND := 0.1 ## Height of every walkable tile.
const BED_DEPTH := 0.3 ## How far a river bed lies below GROUND at most.
const WATER_LEVEL := 0.0
const MARGIN := 10 ## Tiles drawn past the map edge, copying the edge tile.
const EDGE_FADE := 3.0 ## The outer tiles of the margin sink to meet WorldLight's land.
const EDGE_HEIGHT := -0.3
const STEPS := 3 ## Mesh quads along one side of a tile.
const CHUNK := 16 ## Tiles along one side of a mesh piece, so what is off screen is not drawn.
const ROAD_HALF_WIDTH := 0.42
const SEED := 1602
## The hill under the city (M16-T3, M22-T6): flat up to HILL_TOP from its centre, level ground again at HILL_FOOT.
const HILL_HEIGHT := 1.3
const HILL_TOP := 2.9
const HILL_FOOT := 5.4

const ROAD_SHINE := 1.0 ## How much the road shines by itself, times `shine` in ground.gdshader.

## Palette colors by region: the open ground, what grows on it, the rock of the mountains and their tops. A map without
## regions uses &"". The other grounds are mixed from these in _ground_colors(), and road and shore are the same everywhere.
const GROUNDS: Dictionary[StringName, Array] = {
	&"": [&"ground_fields", &"leaf_fields", &"stone_dark", &"stone"],
	Ids.REGION_GREEN_FIELDS: [&"ground_fields", &"leaf_fields", &"dirt", &"shore"],
	Ids.REGION_OLD_FOREST: [&"ground_forest", &"leaf_forest", &"stone_dark", &"leaf_dead"],
	Ids.REGION_RIVER_MARSH: [&"ground_marsh", &"leaf_marsh", &"bark", &"shore"],
	Ids.REGION_ASH_MOUNTAINS: [&"ground_ash", &"leaf_dead", &"stone_dark", &"stone"],
	Ids.REGION_RED_LANDS: [&"ground_red", &"leaf_red", &"stone_red", &"bark"],
}

static var _cache_key := 0
static var _cache_meshes: Array[ArrayMesh] = [] ## The last map's ground, so returning from a battle is quick.

var state: OverworldState
var _warp := FastNoiseLite.new() ## Bends the borders between grounds so they do not follow the tiles.
var _rough := FastNoiseLite.new() ## Breaks up mountain slopes and flat colour.
var _road_links: Dictionary[Vector2i, Array] = {} ## Road tile -> the far ends of the road pieces from it.
var _colors: Dictionary[StringName, Dictionary] = {} ## Region -> kind of ground -> color.
var _hills: Array[Vector2] = [] ## Where the city (red_castle) stands.


static func build(map_state: OverworldState) -> TerrainView:
	var view := TerrainView.new()
	view.name = "Terrain"
	view.state = map_state
	view._warp.seed = SEED
	view._warp.frequency = 0.9
	view._rough.seed = SEED + 1
	view._rough.frequency = 0.55
	for region in GROUNDS:
		view._colors[region] = _ground_colors(GROUNDS[region])
	view._link_road()
	for object_id: int in map_state.objects:
		if map_state.objects[object_id]["type"] == Ids.OBJECT_RED_CASTLE:
			view._hills.append(map_state.get_object_pos(object_id))
	view._add_ground()
	view._add_water()
	return view


## The terrain of a tile; tiles off the map copy the nearest edge tile.
func kind_at(tile: Vector2i) -> StringName:
	return state.terrain[_clamped(tile)]


## The region of a tile, clamped like kind_at. &"" on a map without regions.
func region_of(tile: Vector2i) -> StringName:
	return state.region_at(_clamped(tile))


## True on the castle hill, where no scenery grows.
func on_hill(point: Vector2) -> bool:
	return _hills.any(func(hill: Vector2) -> bool: return point.distance_to(hill) < HILL_FOOT - 1.0)


## Height of the ground surface at a point (world units).
func height_at(point: Vector2) -> float:
	var tile := Vector2i(floori(point.x), floori(point.y))
	var kind := kind_at(tile)
	var height := GROUND
	if kind == Ids.TERRAIN_MOUNTAIN:
		var inside := _depth_into(point, tile, kind, 2)
		var rise := minf(inside * 1.3, 0.65) + maxf(inside - 0.5, 0.0) * 0.5
		rise += _rough.get_noise_2d(point.x * 1.4, point.y * 1.4) * 0.6 * minf(inside * 1.5, 1.0)
		height += clampf(rise, 0.0, 1.9)
	elif kind == Ids.TERRAIN_WATER:
		var inside := _shore_distance(point, tile)
		var ripple := _rough.get_noise_2d(point.x * 2.5, point.y * 2.5) * 0.3 * minf(inside * 4.0, 1.0)
		height -= clampf(inside * 0.6 + ripple, 0.0, BED_DEPTH)
	for hill in _hills:
		if point.distance_to(hill) >= HILL_FOOT:
			continue # or it would fill every river bed on the map
		# The higher of the two, so a mountain beside the castle does not stack on the hill.
		height = maxf(height, GROUND + HILL_HEIGHT * smoothstep(HILL_FOOT, HILL_TOP, point.distance_to(hill)))
	var outside := maxf(maxf(-point.x, point.x - state.grid.width), maxf(-point.y, point.y - state.grid.height))
	var fade := clampf((outside - (MARGIN - EDGE_FADE)) / EDGE_FADE, 0.0, 1.0)
	return lerpf(height, EDGE_HEIGHT, fade)


## Where a ray first meets the ground, as a ground point; `missed` when it does not.
func raycast(origin: Vector3, direction: Vector3, missed: Vector2) -> Vector2:
	if direction.y >= -0.0001:
		return missed
	# Start where the ray comes down to the highest the ground can be, then step until it is under the surface.
	var near := maxf((GROUND + 2.0 - origin.y) / direction.y, 0.0)
	var far := (EDGE_HEIGHT - origin.y) / direction.y
	var step := 0.15
	var at := near
	while at <= far:
		if _below(origin + direction * at):
			var low := maxf(at - step, near)
			var high := at
			for i in 12:
				var mid := (low + high) * 0.5
				if _below(origin + direction * mid):
					high = mid
				else:
					low = mid
			var hit := origin + direction * high
			return Vector2(hit.x, hit.z)
		at += step
	return missed


func _below(position_3d: Vector3) -> bool:
	return position_3d.y <= height_at(Vector2(position_3d.x, position_3d.z))


func _clamped(tile: Vector2i) -> Vector2i:
	return Vector2i(clampi(tile.x, 0, state.grid.width - 1), clampi(tile.y, 0, state.grid.height - 1))


## Distance from a point to the nearest tile of another terrain, up to `reach` tiles away.
func _depth_into(point: Vector2, tile: Vector2i, kind: StringName, reach: int) -> float:
	var nearest := float(reach)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var other := tile + Vector2i(dx, dy)
			if kind_at(other) != kind:
				var closest := point.clamp(Vector2(other), Vector2(other) + Vector2.ONE)
				nearest = minf(nearest, point.distance_to(closest))
	return nearest


## Distance from a point in a water tile to the shore, with the lake's outer corners rounded off.
func _shore_distance(point: Vector2, tile: Vector2i) -> float:
	var nearest := _depth_into(point, tile, Ids.TERRAIN_WATER, 1)
	var local := point - Vector2(tile)
	for side_x: int in [-1, 1]:
		for side_y: int in [-1, 1]:
			if kind_at(tile + Vector2i(side_x, 0)) == Ids.TERRAIN_WATER \
					or kind_at(tile + Vector2i(0, side_y)) == Ids.TERRAIN_WATER:
				continue
			var from_side := Vector2(local.x if side_x < 0 else 1.0 - local.x,
				local.y if side_y < 0 else 1.0 - local.y)
			var past := Vector2(maxf(0.6 - from_side.x, 0.0), maxf(0.6 - from_side.y, 0.0))
			nearest = minf(nearest, maxf(0.6 - past.length(), 0.0))
	return nearest


func _is_road(tile: Vector2i) -> bool:
	return state.terrain.get(tile, &"") == Ids.TERRAIN_ROAD


## Joins road tiles side by side, and corner to corner where no side-by-side way round exists, then pulls each
## joint towards its neighbours so a stair-step of tiles reads as a winding road.
func _link_road() -> void:
	var links: Dictionary[Vector2i, Array] = {}
	for tile: Vector2i in state.terrain:
		if _is_road(tile):
			links[tile] = []
	for tile: Vector2i in links:
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
			if not _is_road(tile + offset):
				continue
			if offset.x != 0 and offset.y != 0 \
					and (_is_road(tile + Vector2i(offset.x, 0)) or _is_road(tile + Vector2i(0, offset.y))):
				continue
			links[tile].append(tile + offset)
			links[tile + offset].append(tile)
	var joints: Dictionary[Vector2i, Vector2] = {}
	for tile: Vector2i in links:
		joints[tile] = Vector2(tile) + Vector2(0.5, 0.5)
	for _pass in 3:
		var moved := joints.duplicate()
		for tile: Vector2i in links:
			if links[tile].size() == 2:
				moved[tile] = joints[tile] * 0.5 + (joints[links[tile][0]] + joints[links[tile][1]]) * 0.25
		joints = moved
	for tile: Vector2i in links:
		var ends: Array[Vector2] = [joints[tile]]
		for other: Vector2i in links[tile]:
			ends.append(joints[other])
		_road_links[tile] = ends


func _road_distance(point: Vector2) -> float:
	var tile := Vector2i(floori(point.x), floori(point.y))
	var nearest := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var ends: Array = _road_links.get(_clamped(tile + Vector2i(dx, dy)), [])
			for end: Vector2 in ends:
				var closest := Geometry2D.get_closest_point_to_segment(point, ends[0], end)
				nearest = minf(nearest, point.distance_to(closest))
	return nearest


static func _ground_colors(names: Array) -> Dictionary:
	var ground := Palette.color(names[0])
	var leaf := Palette.color(names[1])
	var rock := Palette.color(names[2])
	return {
		"grass": ground,
		"forest": ground.lerp(leaf, 0.6).darkened(0.35),
		"swamp": ground.lerp(Palette.shared().water_deep, 0.25),
		"slope": ground.lerp(rock, 0.55).darkened(0.15),
		"rock": rock.lerp(ground, 0.4),
		"peak": Palette.color(names[3]),
		"road": Palette.shared().road,
		"shore": Palette.shared().shore,
	}


## `shift` moves where the region is read, so the border between two regions is ragged.
func _tile_color(tile: Vector2i, shift: Vector2i) -> Color:
	var palette := _colors[region_of(tile + shift)]
	match kind_at(tile):
		Ids.TERRAIN_FOREST:
			return palette["forest"]
		Ids.TERRAIN_SWAMP:
			return palette["swamp"]
		Ids.TERRAIN_MOUNTAIN:
			return palette["rock"]
		Ids.TERRAIN_WATER:
			return palette["shore"]
	return palette["grass"]


func _color_at(point: Vector2, height: float) -> Color:
	var bent := point + Vector2(_warp.get_noise_2d(point.x, point.y), _warp.get_noise_2d(point.y + 57.0, point.x)) * 0.45
	# Blend the four tile centres around the bent point.
	var base := (bent - Vector2(0.5, 0.5)).floor()
	var part := bent - Vector2(0.5, 0.5) - base
	var tile := Vector2i(base)
	var shift := Vector2i(roundi(_rough.get_noise_2d(point.x * 0.6, point.y * 0.6 + 91.0) * 5.0), 0)
	var color := _tile_color(tile, shift).lerp(_tile_color(tile + Vector2i(1, 0), shift), smoothstep(0.2, 0.8, part.x)) \
		.lerp(_tile_color(tile + Vector2i(0, 1), shift).lerp(_tile_color(tile + Vector2i(1, 1), shift),
			smoothstep(0.2, 0.8, part.x)), smoothstep(0.2, 0.8, part.y))
	var here := Vector2i(floori(point.x), floori(point.y))
	var palette := _colors[region_of(here + shift)]
	if kind_at(here) == Ids.TERRAIN_MOUNTAIN:
		# Green (or bare) foothills that turn to rock as they climb.
		color = color.lerp(palette["slope"], 1.0 - smoothstep(0.4, 1.0, height))
	if height > 0.75:
		color = color.lerp(palette["peak"], smoothstep(0.95, 1.7, height))
	if height < GROUND - 0.02:
		color = color.darkened(clampf((GROUND - height) * 1.6, 0.0, 0.45))
	var road := 1.0 - smoothstep(ROAD_HALF_WIDTH - 0.08, ROAD_HALF_WIDTH + 0.08,
		_road_distance(point.lerp(bent, 0.3)))
	color = color.lerp(palette["road"], road)
	color *= 1.0 + _rough.get_noise_2d(point.x * 3.0 + 31.0, point.y * 3.0) * 0.16
	color.a = road * ROAD_SHINE # not a see-through ground: see ground.gdshader
	return color


func _add_ground() -> void:
	var key := hash([state.grid.width, state.grid.height, state.terrain, state.regions, _hills])
	if key != _cache_key:
		_cache_key = key
		_cache_meshes = _make_meshes()
	var material := ShaderMaterial.new()
	material.shader = load("res://src/scenes/overworld/ground.gdshader")
	for i in _cache_meshes.size():
		var piece := MeshInstance3D.new()
		piece.name = "Ground%d" % i
		piece.mesh = _cache_meshes[i]
		piece.material_override = material
		add_child(piece)


## The surface as one grid of points over the map and its margin, cut into pieces of CHUNK tiles.
func _make_meshes() -> Array[ArrayMesh]:
	var columns := (state.grid.width + MARGIN * 2) * STEPS + 1
	var rows := (state.grid.height + MARGIN * 2) * STEPS + 1
	var spacing := 1.0 / STEPS
	var origin := Vector2(-MARGIN, -MARGIN)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	points.resize(columns * rows)
	colors.resize(columns * rows)
	for row in rows:
		for column in columns:
			var point := origin + Vector2(column, row) * spacing
			var height := height_at(point)
			points[row * columns + column] = Vector3(point.x, height, point.y)
			colors[row * columns + column] = _color_at(point, height)
	var normals := PackedVector3Array()
	normals.resize(columns * rows)
	for row in rows:
		for column in columns:
			var west := points[row * columns + maxi(column - 1, 0)]
			var east := points[row * columns + mini(column + 1, columns - 1)]
			var north := points[maxi(row - 1, 0) * columns + column]
			var south := points[mini(row + 1, rows - 1) * columns + column]
			normals[row * columns + column] = Vector3((west.y - east.y) / (east.x - west.x), 1.0,
				(north.y - south.y) / (south.z - north.z)).normalized()
	var meshes: Array[ArrayMesh] = []
	var size := CHUNK * STEPS
	for top in range(0, rows - 1, size):
		for left in range(0, columns - 1, size):
			var width := mini(size, columns - 1 - left) + 1
			var depth := mini(size, rows - 1 - top) + 1
			var vertices := PackedVector3Array()
			var vertex_normals := PackedVector3Array()
			var vertex_colors := PackedColorArray()
			var indices := PackedInt32Array()
			for row in depth:
				var start := (top + row) * columns + left
				vertices.append_array(points.slice(start, start + width))
				vertex_normals.append_array(normals.slice(start, start + width))
				vertex_colors.append_array(colors.slice(start, start + width))
			for row in depth - 1:
				for column in width - 1:
					var a := row * width + column
					indices.append_array(PackedInt32Array([a, a + 1, a + width, a + 1, a + width + 1, a + width]))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = vertex_normals
			arrays[Mesh.ARRAY_COLOR] = vertex_colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			meshes.append(mesh)
	return meshes


## One moving water square per water tile, margin included, drawn in one batch.
func _add_water() -> void:
	var placed: Array[Vector2i] = []
	for y in range(-MARGIN, state.grid.height + MARGIN):
		for x in range(-MARGIN, state.grid.width + MARGIN):
			if kind_at(Vector2i(x, y)) == Ids.TERRAIN_WATER:
				placed.append(Vector2i(x, y))
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	var material := ShaderMaterial.new()
	material.shader = load("res://src/scenes/overworld/water.gdshader")
	material.set_shader_parameter(&"deep", Palette.shared().water_deep)
	material.set_shader_parameter(&"shallow", Palette.shared().water)
	material.set_shader_parameter(&"glint", Palette.shared().water_glint)
	plane.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = plane
	multi.instance_count = placed.size()
	for i in placed.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY,
			Vector3(placed[i].x + 0.5, WATER_LEVEL, placed[i].y + 0.5)))
	var holder := MultiMeshInstance3D.new()
	holder.name = "Water"
	holder.multimesh = multi
	add_child(holder)
