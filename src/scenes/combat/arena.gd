class_name BattleArena
extends Node3D
## The place a battle is fought (M18-T2): the ground, the scenery around the grid and the obstacles on
## blocked tiles. There is one arena_*.tscn per place, which only sets the values below. Display only:
## which tiles are blocked comes from the battle. All looks are [PLACEHOLDER].
## The land is one mesh (height_at). The grid itself is flat, so units, marks and clicks need no heights; only its light and
## its worn patches make it look uneven. Around it the land rises into hills, with a stream, ponds or glowing cracks.
## The seed moves all of it, so two battles in the same place do not look alike.
## Its pictures are art/textures/ground_<ground>.png and ground_<worn_ground>.png, once per tile. All other colors are names
## in the Palette.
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
	Ids.PLACE_RED_CASTLE: "res://src/scenes/combat/arena_red_castle.tscn",
}
## Look of a dungeon, town or other place entered on foot (DungeonData.LOOKS) -> arena scene.
const PLACES_BY_LOOK: Dictionary[StringName, String] = {
	&"crypt": "res://src/scenes/combat/arena_old_crypt.tscn",
	&"tower": "res://src/scenes/combat/arena_old_crypt.tscn",
	&"mine": "res://src/scenes/combat/arena_ember_mine.tscn",
	&"cave": "res://src/scenes/combat/arena_ember_mine.tscn",
	&"town_street": "res://src/scenes/combat/arena_river_marsh.tscn",
	&"camp": "res://src/scenes/combat/arena_green_fields.tscn",
	&"ruin": "res://src/scenes/combat/arena_old_forest.tscn",
	&"burnt_town": "res://src/scenes/combat/arena_red_lands.tscn",
}
enum Liquid { NONE, STREAM, PONDS, CRACKS }

const GROUND_SHADER := preload("res://src/scenes/combat/battle_ground.gdshader")
const LIQUID_SHADER := preload("res://src/scenes/overworld/water.gdshader")
const DEFAULT_SEED := 1802
const SOUTH_HEIGHT := 0.45
const GROUND_Y := -0.01 ## Just under the grid's floor at y = 0.
const MARK_Y := 0.007 ## Under the unit plates and the highlights.
const MARK_ALPHA := 0.45 ## The dark ground of a blocked tile.
const GROUND_REACH := 90.0 ## Ground drawn past the grid on every side.
## How bright the ground around the grid is: open land, how much its patches differ, and behind walls.
const OUTSIDE_OPEN := 0.72
const OUTSIDE_PATCHES := 0.35
const OUTSIDE_WALLED := 0.45
const OUTSIDE_FADE := 3.5 ## Over this distance from the grid the ground darkens to that.
const FINE_STEP := 0.5 ## Size of the ground's faces on and near the grid,
const FINE_REACH := 9.0 ## up to this far from it,
const COARSE_STEP := 1.5 ## and further out.
const HILL_RUN := 13.0 ## The hills have their full height this far from the grid.
## Share of `hill_height` behind the grid and beside it. In front the land stays low, for the camera.
const HILL_BEHIND := 1.0
const HILL_BESIDE := 0.65
const HILL_END := 16.0 ## From here they sink again, into the fog.
const TERRACE := 1.3 ## Height of one step of a terraced hill.
const LIQUID_Y := -0.13
const LIQUID_BED := -0.45
const STREAM_AWAY := 3.6 ## The middle of a stream runs this far behind the grid.
const STREAM_WIDTH := 1.3
const PONDS_FROM := 0.16 ## Noise above this is a pond. Lower: more water.
const CRACK_WIDTH := 0.03
const UNEVEN := 0.16 ## How uneven the light makes the flat grid look.
const TRACK_WIDTH := 1.5
const RIM := 1.5 ## Things at the rim stand at most this far from where the scenery begins.
const DETAIL_HEIGHT := 0.2 ## Nothing on the grid itself is taller, or it would look like an obstacle.
const SCATTER_REACH := 22.0 ## Scenery is scattered this far from the grid.
const EDGE_GAP := 0.9 ## Clear ground between the grid and the scenery.
const BLOCK_HEIGHT := 1.4 ## The tallest obstacle.
const NATURE := "res://art/models/nature/"
## Shapes built here instead of loaded from a file.
const TUFT := "tuft"
const REED := "reed"
const FLOWER := "flower"
const PEBBLE := "pebble"

@export_group("Ground")
@export var ground := "green_fields" ## Its picture: art/textures/ground_<this>.png.
## Darkens the grid's ground. With "Wet ink" the field is calm when its brightness without the filter is about 1/3 (85 of
## 255); much more or less falls between two of the filter's shades and becomes streaks.
@export var ground_shade := 1.0
@export var worn_ground := "camp" ## The picture of tracks and bare patches.
@export var worn_shade := 1.0
@export_range(0.0, 1.0) var worn_patches := 0.4 ## How much of the ground is bare.
@export var has_track := true ## A track through the grid from side to side.
@export var field_light := 1.0 ## A soft light over the grid, so that units stand on the brightest ground.
@export var field_light_color := &"sun"

@export_group("Land")
@export var hill_height := 0.0
@export_range(0.0, 1.0) var terraces := 0.0 ## 0: soft hills. 1: rock steps.
@export var rock_color := &"stone"
@export var liquid := Liquid.NONE
@export var liquid_glows := false ## Embers instead of water.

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
## Along the edge of the grid, on all four sides, so that it can be seen where the grid ends.
@export var rim: Dictionary = {}
## On the grid itself, never taller than DETAIL_HEIGHT.
@export var detail: Dictionary = {}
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
var _hills := FastNoiseLite.new()
var _patches := FastNoiseLite.new()
var _wet := FastNoiseLite.new()
var _track_start := 0.0 ## Where in its bends the track enters the grid.
var _bare: PackedVector2Array ## Centres of the blocked tiles: bare ground around the obstacles.
var _placed: Dictionary[String, Array] = {} ## model -> transforms.


## The arena of a place. A place without a look of its own gets the fields, or the crypt underground.
static func create(place: StringName, underground: bool) -> BattleArena:
	place = PlaceSound.REGION_OF.get(place, place)
	var path: String = PLACES.get(place, PLACES_BY_LOOK[&"crypt"] if underground else PLACES[Ids.REGION_GREEN_FIELDS])
	path = PLACES_BY_LOOK.get(DungeonData.look_of(place), path)
	var arena := (load(path) as PackedScene).instantiate() as BattleArena
	arena.name = "Arena"
	return arena


## Builds everything around a grid that covers `size` world units, with hexes `tile` wide. `blocked` are the tiles nothing
## can stand on. The same `seed_value` gives the same land again.
func build(size: Vector2, tile: float, blocked: Array[Vector2i], seed_value := DEFAULT_SEED) -> void:
	area = Rect2(Vector2.ZERO, size)
	_rng.set_seed(seed_value)
	_track_start = _rng.range_float(0.0, TAU)
	_set_noise(_hills, seed_value, 0.09)
	_set_noise(_patches, seed_value + 1, 0.11)
	_set_noise(_wet, seed_value + 2, 0.07)
	_placed.clear()
	_bare.clear()
	for cell in blocked:
		_bare.append(Hex.center(cell) * tile)
	_add_ground(tile)
	if liquid != Liquid.NONE:
		_add_liquid()
	_add_obstacles(tile, blocked)
	if wall_model != "":
		_add_walls()
	for model: String in tall:
		_scatter(model, tall[model], false)
	for model: String in low:
		_scatter(model, low[model], true)
	for model: String in rim:
		_scatter_rim(model, rim[model])
	for model: String in detail:
		_scatter_detail(model, detail[model], tile)
	_add_batches()
	_add_field_light()


static func _set_noise(noise: FastNoiseLite, seed_value: int, frequency: float) -> void:
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 3


## Height of the land over the grid's floor (world x and z). 0 on the grid and just around it.
func height_at(point: Vector2) -> float:
	var level := area.grow(EDGE_GAP)
	var out := point - point.clamp(level.position, level.end)
	var away := out.length()
	if away == 0.0:
		return 0.0
	var height := 0.0
	if hill_height > 0.0:
		var share := (HILL_BEHIND * maxf(-out.y, 0.0) + HILL_BESIDE * absf(out.x)) / (absf(out.x) + absf(out.y))
		height = hill_height * share * smoothstep(0.0, HILL_RUN, away) * (0.75 + _hills.get_noise_2dv(point) * 1.1)
		height *= 1.0 - smoothstep(HILL_END, SCATTER_REACH, away)
		var steps := height / TERRACE
		height = lerpf(height, (floorf(steps) + smoothstep(0.7, 1.0, steps - floorf(steps))) * TERRACE, terraces)
	return lerpf(height, LIQUID_BED, _wetness(point, away))


## 0 on dry land, 1 in the middle of the water (or embers).
func _wetness(point: Vector2, away: float) -> float:
	var wet := 0.0
	match liquid:
		Liquid.STREAM:
			var middle := area.position.y - STREAM_AWAY + _wet.get_noise_1d(point.x) * 3.0
			wet = 1.0 - smoothstep(STREAM_WIDTH * 0.5, STREAM_WIDTH * 1.4, absf(point.y - middle))
		Liquid.PONDS:
			wet = smoothstep(PONDS_FROM - 0.08, PONDS_FROM + 0.08, _wet.get_noise_2dv(point))
		Liquid.CRACKS:
			wet = 1.0 - smoothstep(CRACK_WIDTH * 0.5, CRACK_WIDTH * 1.6, absf(_wet.get_noise_2dv(point)))
	return wet * smoothstep(0.0, 1.2, away)


## How bare the ground is, 0 to 1: the track, patches and around obstacles.
func _worn_at(point: Vector2) -> float:
	var bare_from := lerpf(0.6, -0.2, worn_patches) # the noise is mostly within -0.5 to 0.5
	var worn := smoothstep(bare_from - 0.12, bare_from + 0.12, _patches.get_noise_2dv(point * 1.3))
	if has_track:
		var bends := sin(point.x * 0.21 + _track_start) + 0.4 * sin(point.x * 0.47 + _track_start * 2.0)
		var middle := area.get_center().y + bends * area.size.y * 0.16
		worn = maxf(worn, 1.0 - smoothstep(TRACK_WIDTH * 0.3, TRACK_WIDTH, absf(point.y - middle)))
	for centre in _bare:
		worn = maxf(worn, 1.0 - smoothstep(0.7, 1.7, point.distance_to(centre)))
	return worn


func _shade_at(point: Vector2) -> float:
	var away := point.distance_to(point.clamp(area.position, area.end))
	if away == 0.0:
		return ground_shade # the field itself stays calm
	var outside := OUTSIDE_WALLED if wall_model != "" \
		else OUTSIDE_OPEN + _hills.get_noise_2dv(point * 1.4) * OUTSIDE_PATCHES
	return ground_shade * lerpf(1.0, outside, smoothstep(0.0, OUTSIDE_FADE, away))


func _add_ground(tile: float) -> void:
	var xs := _cuts(area.position.x, area.end.x)
	var zs := _cuts(area.position.y, area.end.y)
	var columns := xs.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var worn := PackedVector2Array()
	var lumps := PackedFloat32Array() # the heights the light sees
	for z in zs:
		for x in xs:
			var point := Vector2(x, z)
			var height := height_at(point)
			var shade := _shade_at(point)
			vertices.append(Vector3(x, height + GROUND_Y, z))
			colors.append(Color(shade, shade, shade))
			uvs.append(point / tile)
			worn.append(Vector2(_worn_at(point), 0.0))
			lumps.append(height + _hills.get_noise_2dv(point * 2.5) * UNEVEN * (0.0 if wall_model != "" else 1.0))
	var indices := PackedInt32Array()
	for j in zs.size():
		for i in columns:
			var west := maxi(i - 1, 0)
			var east := mini(i + 1, columns - 1)
			var north := maxi(j - 1, 0)
			var south := mini(j + 1, zs.size() - 1)
			normals.append(Vector3((lumps[j * columns + west] - lumps[j * columns + east]) / (xs[east] - xs[west]), 1.0,
				(lumps[north * columns + i] - lumps[south * columns + i]) / (zs[south] - zs[north])).normalized())
			if i < columns - 1 and j < zs.size() - 1:
				var at := j * columns + i
				indices.append_array([at, at + 1, at + columns + 1, at, at + columns + 1, at + columns])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = worn
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter(&"land", load(PlaceMaterials.PATH % ("ground_" + ground)))
	material.set_shader_parameter(&"worn", load(PlaceMaterials.PATH % ("ground_" + worn_ground)))
	material.set_shader_parameter(&"rock", load(PlaceMaterials.PATH % PlaceMaterials.ROCK))
	material.set_shader_parameter(&"rock_color", Palette.color(rock_color))
	material.set_shader_parameter(&"worn_shade", worn_shade)
	_add_mesh("Ground", mesh, material)


## One flat sheet under the land; it shows where the land is dug out.
func _add_liquid() -> void:
	var colors := Palette.shared()
	var sheet := PlaneMesh.new()
	sheet.size = area.size + Vector2.ONE * SCATTER_REACH * 2.0
	sheet.subdivide_width = 40
	sheet.subdivide_depth = 40
	var material := ShaderMaterial.new()
	material.shader = LIQUID_SHADER
	material.set_shader_parameter(&"deep", colors.ember.darkened(0.45) if liquid_glows else colors.water_deep)
	material.set_shader_parameter(&"shallow", colors.ember if liquid_glows else colors.water)
	material.set_shader_parameter(&"glint", colors.fire if liquid_glows else colors.water.lerp(colors.water_glint, 0.35))
	material.set_shader_parameter(&"shine", 0.9 if liquid_glows else 0.0)
	var centre := area.get_center()
	_add_mesh("Liquid", sheet, material).position = Vector3(centre.x, LIQUID_Y, centre.y)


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


## Cuts along one axis: small steps on and near the grid, longer ones around it, one for the far ground.
func _cuts(start: float, end: float) -> PackedFloat32Array:
	var cuts := PackedFloat32Array([start - GROUND_REACH])
	var at := start - SCATTER_REACH
	while at < end + SCATTER_REACH:
		cuts.append(at)
		at += FINE_STEP if at >= start - FINE_REACH and at < end + FINE_REACH else COARSE_STEP
	cuts.append(end + SCATTER_REACH)
	cuts.append(end + GROUND_REACH)
	return cuts


func _add_obstacles(tile: float, blocked: Array[Vector2i]) -> void:
	if blocked.is_empty():
		return
	var centres := PackedVector2Array()
	for cell in blocked:
		var centre := Hex.center(cell) * tile
		centres.append(centre)
		var model := obstacles[(cell.x * 3 + cell.y) % obstacles.size()]
		var bounds := _bounds(model)
		# As wide as most of the tile, but never taller than BLOCK_HEIGHT.
		var size := minf(tile * 0.95 / maxf(maxf(bounds.size.x, bounds.size.z), 0.01),
			BLOCK_HEIGHT / maxf(bounds.size.y, 0.01))
		_put(model, centre, size, _rng.range_float(-0.4, 0.4))
		for i in 4: # rubble at its foot, so that it does not stand there like a game piece
			var aside := Vector2.from_angle(TAU * i / 4.0 + _rng.range_float(-0.5, 0.5)) * tile * _rng.range_float(0.34, 0.46)
			_put(PEBBLE, centre + aside, _rng.range_float(1.0, 2.6), _rng.range_float(0.0, TAU))
	_add_mesh("Blocked", HexMesh.tiles(centres, tile), _flat(Color(Palette.shared().blocked, MARK_ALPHA))).position.y = MARK_Y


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
		if keep.grow(radius).has_point(point) or not _suits(model, point):
			continue
		var in_front := point.y + radius > area.end.y and point.x + radius > area.position.x - 2.0 \
			and point.x - radius < area.end.x + 2.0
		if in_front:
			if not all_sides:
				continue
			size = minf(size, SOUTH_HEIGHT / maxf(bounds.size.y, 0.01))
		_put(model, point, size, turn)
		placed += 1


## Things grow in groups with clearings between them, and only reeds stand in water.
func _suits(model: String, point: Vector2) -> bool:
	var height := height_at(point)
	if model == REED:
		return liquid == Liquid.NONE or (height < 0.0 and height > LIQUID_BED * 0.8)
	return height > LIQUID_Y * 0.3 and _patches.get_noise_2dv(point * 1.3 + Vector2(300.0, 0.0)) > _rng.range_float(-0.35, 0.15)


## Puts `spec[0]` copies in a narrow band around the grid.
func _scatter_rim(model: String, spec: Array) -> void:
	var bounds := _bounds(model)
	for i in int(spec[0]):
		var height := _rng.range_float(spec[1], spec[2])
		var size := height / maxf(bounds.size.y, 0.01)
		var radius := maxf(bounds.size.x, bounds.size.z) * size * 0.5
		var band := area.grow(0.25 + radius + _rng.range_float(0.0, 1.0) * _rng.range_float(0.0, RIM))
		var along := _rng.range_float(0.0, band.size.x + band.size.y)
		var far_side := _rng.chance(0.5)
		var point := Vector2(along, band.size.y if far_side else 0.0) if along < band.size.x \
			else Vector2(band.size.x if far_side else 0.0, along - band.size.x)
		point += band.position
		if height_at(point) < LIQUID_Y * 0.3:
			continue
		if point.y > area.end.y:
			size = minf(size, SOUTH_HEIGHT / maxf(bounds.size.y, 0.01))
		_put(model, point, size, _rng.range_float(0.0, TAU))


## Puts `spec[0]` low copies in groups on the grid itself, off the track and the blocked tiles.
func _scatter_detail(model: String, spec: Array, tile: float) -> void:
	var bounds := _bounds(model)
	var placed := 0
	for attempt in int(spec[0]) * 10:
		if placed == int(spec[0]):
			return
		var point := Vector2(_rng.range_float(0.0, area.size.x), _rng.range_float(0.0, area.size.y))
		if _worn_at(point) > 0.4 or _patches.get_noise_2dv(point * 3.0) < 0.02:
			continue
		if _bare.has(Hex.center(Hex.tile_at(point / tile)) * tile):
			continue
		var height := minf(_rng.range_float(spec[1], spec[2]), DETAIL_HEIGHT)
		_put(model, point, height / maxf(bounds.size.y, 0.01), _rng.range_float(0.0, TAU))
		placed += 1


## Places a model with its lowest point on the ground and its middle over `point`.
func _put(model: String, point: Vector2, size: float, turn: float) -> void:
	var bounds := _bounds(model)
	var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	var centre := bounds.get_center()
	var offset := basis * Vector3(centre.x, bounds.position.y, centre.z)
	_collect(model, Transform3D(basis, Vector3(point.x, height_at(point), point.y) - offset))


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
	if model in [TUFT, REED, FLOWER, PEBBLE]:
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
	mesh.material = PrimitiveModels.matte(color)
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


func _add_mesh(node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
