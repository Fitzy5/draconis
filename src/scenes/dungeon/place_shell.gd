class_name PlaceShell
extends RefCounted
## The walls around the player in the places entered in first person (M28-T7, M32-T4): hewn stone, a timbered mine, cave
## rock, house fronts, a palisade, broken walls and burnt houses. DungeonLook's theme names the style. Display only, and it never
## changes where the player can go: every wall cell keeps its unseen box, and every wall here is closed up to MIN_HEIGHT,
## well above the eyes, so nobody looks through what they cannot walk through.
## Everything is picked from the cell numbers, so a place looks the same on every visit.

const HEWN := &"hewn"
const MINE := &"mine"
const ROCK := &"rock"
const HOUSES := &"houses"
const PALISADE := &"palisade"
const RUIN := &"ruin"
const BURNT := &"burnt"

const MIN_HEIGHT := 2.2
const ROCK_STEPS := 6 ## Pieces along a cell's edge.
const ROCK_ROUGHNESS := 0.42 ## How far the rock stands in or out, in metres.
const HOUSE_WALLS: Array[StringName] = [&"cloth_pale", &"straw", &"stone_pale", &"brick"]
const HOUSE_ROOFS: Array[StringName] = [&"stone_red", &"steel_dark", &"brick", &"stone_red"]


## The walls of `layout` in the style of `look`, a theme of DungeonLook.
static func build(layout: DungeonData, look: Dictionary) -> Node3D:
	var mesh := PlaceMesh.new()
	var style: StringName = look["shell"]
	var skip_pillars: bool = look["pillar"] != ""
	if style == ROCK or style == MINE:
		_add_rock(mesh, layout, look["wall"], style == ROCK)
		if style == MINE:
			_add_mine_posts(mesh, layout)
		return mesh.instance("Shell")
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell):
				if style == HOUSES and _touches_floor(layout, cell):
					_add_roof(mesh, layout, cell)
				continue
			if look["ribs"]:
				_add_ribs(mesh, layout, cell, look["trim"])
			for side in DungeonLook.SIDES:
				if not layout.is_wall(cell + side) or (layout.is_exit(cell) and DungeonLook.door_side(layout, cell) == side):
					continue
				if skip_pillars and DungeonLook.is_pillar(layout, cell + side):
					continue
				var where := face(layout, cell, side)
				# Nothing sticks out where a lever hangs.
				var plain := layout.has_switch_on(cell, side)
				var pick := _roll(cell * 2 + side, 0)
				match style:
					HEWN:
						_add_hewn_wall(mesh, layout, where, look, pick, plain)
					HOUSES:
						_add_house(mesh, layout, where, cell + side, pick, plain)
					PALISADE:
						add_palisade(mesh, where, layout.cell_size, layout.wall_height, pick)
					RUIN:
						_add_broken_wall(mesh, layout, where, pick, plain)
					BURNT:
						_add_burnt_house(mesh, layout, where, cell + side, pick, plain)
	return mesh.instance("Shell")


## The gate in the wall of an exit cell, for the outdoor styles.
static func gate(layout: DungeonData, cell: Vector2i) -> Node3D:
	var node := make_gate(layout.cell_size, layout.wall_height)
	node.transform = face(layout, cell, DungeonLook.door_side(layout, cell))
	return node


## A closed gate facing +z (two posts, a beam and two wings), its foot in the middle.
static func make_gate(width: float, height: float) -> MeshInstance3D:
	var mesh := PlaceMesh.new()
	var here := Transform3D.IDENTITY
	for x: float in [-1.0, 1.0]:
		mesh.box(here, Vector3(x * (width / 2.0 - 0.2), height * 0.55, -0.15), Vector3(0.4, height * 1.1, 0.5), &"bark")
		mesh.box(here, Vector3(x * width * 0.21, height * 0.43, -0.2), Vector3(width * 0.4, height * 0.86, 0.12), &"wood")
		mesh.box(here, Vector3(x * width * 0.21, height * 0.43, -0.12), Vector3(width * 0.46, 0.16, 0.08), &"steel_dark", "",
			Vector3(0.0, 0.0, x * 0.9))
	for y: float in [0.25, height * 0.8]:
		mesh.box(here, Vector3(0.0, y, -0.12), Vector3(width * 0.84, 0.18, 0.1), &"steel_dark")
	mesh.box(here, Vector3(0.0, height * 0.95, -0.12), Vector3(width, 0.35, 0.6), &"bark")
	return mesh.instance("Door")


## The frame of a wall face: its foot in the middle, +z into the room, +x along the wall.
static func face(layout: DungeonData, cell: Vector2i, side: Vector2i) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, DungeonLook.yaw_from_wall(side)),
		layout.cell_to_world(cell) + Vector3(side.x, 0.0, side.y) * layout.cell_size * 0.5)


## A steady number for a cell and a purpose.
static func _roll(cell: Vector2i, salt: int) -> int:
	return absi(hash(Vector3i(cell.x, cell.y, salt)))


static func _touches_floor(layout: DungeonData, cell: Vector2i) -> bool:
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if not layout.is_wall(cell + Vector2i(dx, dy)):
				return true
	return false


# --- Hewn stone: crypt and tower ----------------------------------------------------------------------------------------

## Cut stone on a broad foot between half pillars. Some have a niche beside the middle, which is left free for a torch.
static func _add_hewn_wall(mesh: PlaceMesh, layout: DungeonData, where: Transform3D, look: Dictionary, pick: int, plain: bool) -> void:
	const NICHE := Vector3(0.62, 1.15, 0.4)
	const NICHE_FOOT := 0.95
	const DEEP := 0.5
	var wall: StringName = look["wall"]
	var trim: StringName = look["trim"]
	var picture: String = look["wall_picture"]
	var width := layout.cell_size
	var high := layout.wall_height
	if plain or pick % 3 != 0:
		mesh.box(where, Vector3(0.0, high / 2.0, -DEEP / 2.0), Vector3(width, high, DEEP), wall, picture)
	else:
		var x := width * 0.25 * (1.0 if pick / 3 % 2 == 0 else -1.0)
		var left := x - NICHE.x / 2.0 + width / 2.0
		var right := width - left - NICHE.x
		var top := NICHE_FOOT + NICHE.y
		mesh.box(where, Vector3((left - width) / 2.0, high / 2.0, -DEEP / 2.0), Vector3(left, high, DEEP), wall, picture)
		mesh.box(where, Vector3((width - right) / 2.0, high / 2.0, -DEEP / 2.0), Vector3(right, high, DEEP), wall, picture)
		mesh.box(where, Vector3(x, NICHE_FOOT / 2.0, -DEEP / 2.0), Vector3(NICHE.x, NICHE_FOOT, DEEP), wall, picture)
		mesh.box(where, Vector3(x, (top + high) / 2.0, -DEEP / 2.0), Vector3(NICHE.x, high - top, DEEP), wall, picture)
		mesh.box(where, Vector3(x, NICHE_FOOT + NICHE.y / 2.0, -DEEP), Vector3(NICHE.x, NICHE.y, 0.1), trim, picture)
		mesh.box(where, Vector3(x, NICHE_FOOT - 0.04, -0.1), Vector3(NICHE.x + 0.2, 0.1, 0.34), trim, picture)
		_fill_niche(mesh, where * Transform3D(Basis(), Vector3(x, NICHE_FOOT, -0.2)), look["niche"], pick / 6)
	mesh.box(where, Vector3(0.0, 0.19, 0.0), Vector3(width, 0.38, 0.16), trim, picture)
	mesh.box(where, Vector3(0.0, high - 0.12, 0.0), Vector3(width, 0.24, 0.2), trim, picture)
	for side: float in [-1.0, 1.0]:
		mesh.box(where, Vector3(side * (width / 2.0 - 0.13), high / 2.0, 0.0), Vector3(0.26, high, 0.28), trim, picture)
		mesh.box(where, Vector3(side * (width / 2.0 - 0.17), high - 0.42, 0.0), Vector3(0.34, 0.16, 0.38), trim, picture)
		mesh.box(where, Vector3(side * (width / 2.0 - 0.17), 0.24, 0.0), Vector3(0.34, 0.48, 0.38), trim, picture)


## Bones and burnt-down candles, or books.
static func _fill_niche(mesh: PlaceMesh, shelf: Transform3D, filling: StringName, pick: int) -> void:
	if filling == &"books":
		for row in 2:
			mesh.box(shelf, Vector3(0.0, 0.54 * row, 0.0), Vector3(0.62, 0.05, 0.3), &"wood")
			var x := -0.27
			for i in 7:
				var roll := _roll(Vector2i(pick % 9973, i), 60 + row)
				var tall := 0.28 + 0.03 * (roll % 5)
				var thick := 0.05 + 0.012 * (roll / 5 % 3)
				mesh.box(shelf, Vector3(x + thick / 2.0, 0.54 * row + 0.02 + tall / 2.0, 0.0), Vector3(thick, tall, 0.2),
					[&"leaf_red", &"leather", &"leaf_forest", &"cloth_dark", &"water_deep"][roll / 15 % 5])
				x += thick + 0.008
		return
	for i in 2 + pick % 2:
		var tall := 0.1 + 0.08 * (_roll(Vector2i(pick % 9973, i), 62) % 3)
		var foot := Vector3(-0.2 + 0.13 * i, 0.0, 0.02 * (i % 2))
		mesh.pole(shelf, foot, 0.035, 0.032, tall, &"bone")
		mesh.pole(shelf, foot + Vector3.UP * (tall + 0.01), 0.014, 0.0, 0.06, &"fire_core", PlaceMesh.GLOWS, 5)
	for turn: float in [0.5, -0.4]:
		mesh.box(shelf, Vector3(0.17, 0.03, turn * 0.1), Vector3(0.24, 0.035, 0.035), &"bone", "", Vector3(0.0, turn, 0.0))
	mesh.pole(shelf, Vector3(0.17, 0.05, 0.0), 0.075, 0.09, 0.1, &"bone")
	mesh.pole(shelf, Vector3(0.17, 0.15, 0.0), 0.09, 0.05, 0.05, &"bone")


## Stone ribs under the ceiling along the edges of a cell. Each is built once, by the cell right of it or below it.
static func _add_ribs(mesh: PlaceMesh, layout: DungeonData, cell: Vector2i, color: StringName) -> void:
	var where := Transform3D(Basis(), layout.cell_to_world(cell) + Vector3.UP * (layout.wall_height - 0.11))
	var size := layout.cell_size
	if not layout.is_wall(cell + Vector2i.LEFT):
		mesh.box(where, Vector3(-size / 2.0, 0.0, 0.0), Vector3(0.34, 0.24, size), color)
	if not layout.is_wall(cell + Vector2i.UP):
		mesh.box(where, Vector3(0.0, 0.0, -size / 2.0), Vector3(size, 0.22, 0.34), color)


# --- Mine ---------------------------------------------------------------------------------------------------------------

## Posts against the rock, under the ends of the beams of DungeonLook.
static func _add_mine_posts(mesh: PlaceMesh, layout: DungeonData) -> void:
	for y in range(0, layout.height, 2):
		for x in layout.width:
			var cell := Vector2i(x, y)
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
				if layout.is_wall(cell) or not layout.is_wall(cell + side) or layout.is_exit(cell) or layout.has_switch_on(cell, side):
					continue
				var where := face(layout, cell, side)
				mesh.box(where, Vector3(0.0, layout.wall_height / 2.0, 0.12), Vector3(0.28, layout.wall_height, 0.26), &"wood")
				mesh.box(where, Vector3(0.0, layout.wall_height - 0.55, 0.42), Vector3(0.16, 0.16, 0.95), &"wood", "", Vector3(-0.8, 0.0, 0.0))
				mesh.box(where, Vector3(0.0, 0.1, 0.14), Vector3(0.42, 0.2, 0.36), &"bark")


# --- Town street ------------------------------------------------------------------------------------------------------

static func _house_height(layout: DungeonData, house: Vector2i) -> float:
	return layout.wall_height + [0.1, 0.6, 1.2][_roll(house, 1) % 3]


## One house per wall cell, so that all its sides have the same color and height.
static func _add_house(mesh: PlaceMesh, layout: DungeonData, where: Transform3D, house: Vector2i, pick: int, plain: bool) -> void:
	var width := layout.cell_size
	var height := _house_height(layout, house)
	mesh.box(where, Vector3(0.0, height / 2.0, -0.2), Vector3(width, height, 0.4), HOUSE_WALLS[_roll(house, 2) % HOUSE_WALLS.size()], PlaceMesh.PLASTER)
	mesh.box(where, Vector3(0.0, 0.25, 0.02), Vector3(width, 0.5, 0.1), &"stone", PlaceMesh.BLOCKS)
	for x: float in [-1.0, 1.0]:
		mesh.box(where, Vector3(x * (width / 2.0 - 0.1), height / 2.0, 0.03), Vector3(0.2, height, 0.1), &"bark")
	for y: float in [layout.wall_height * 0.82, height - 0.1]:
		mesh.box(where, Vector3(0.0, y, 0.03), Vector3(width, 0.2, 0.1), &"bark")
	if plain:
		return
	var aside := width * 0.24 * (1.0 if pick % 2 == 0 else -1.0) # the middle is left free for a torch
	match pick / 2 % 4:
		0:
			add_house_door(mesh, where, aside)
			add_window(mesh, where, Vector3(-aside, 1.45, 0.0), &"torch_light")
		1:
			add_window(mesh, where, Vector3(aside, 1.45, 0.0), &"torch_light")
			add_window(mesh, where, Vector3(-aside, 1.45, 0.0), &"water_deep")
		2:
			for x: float in [-1.0, 1.0]:
				mesh.box(where, Vector3(x * width * 0.24, 1.45, 0.02), Vector3(0.16, 2.2, 0.08), &"bark", "", Vector3(0.0, 0.0, x * 0.55))
		3:
			add_house_door(mesh, where, aside)


static func add_house_door(mesh: PlaceMesh, where: Transform3D, x: float) -> void:
	mesh.box(where, Vector3(x, 1.05, 0.03), Vector3(1.15, 2.1, 0.1), &"bark")
	mesh.box(where, Vector3(x, 1.0, 0.06), Vector3(0.9, 1.95, 0.1), &"wood")
	mesh.box(where, Vector3(x + 0.3, 1.0, 0.13), Vector3(0.1, 0.1, 0.08), &"gold")
	mesh.box(where, Vector3(x, 0.08, 0.25), Vector3(1.2, 0.16, 0.4), &"stone_pale")


static func add_window(mesh: PlaceMesh, where: Transform3D, at: Vector3, glass: StringName) -> void:
	mesh.box(where, at + Vector3(0.0, 0.0, 0.02), Vector3(0.8, 0.9, 0.1), &"bark")
	mesh.box(where, at + Vector3(0.0, 0.0, 0.05), Vector3(0.6, 0.7, 0.08), glass, PlaceMesh.GLOWS)
	mesh.box(where, at + Vector3(0.0, 0.0, 0.07), Vector3(0.08, 0.7, 0.08), &"bark")
	for side: float in [-1.0, 1.0]:
		mesh.box(where, at + Vector3(side * 0.5, 0.0, 0.05), Vector3(0.24, 0.9, 0.08), &"leaf_forest")


static func _add_roof(mesh: PlaceMesh, layout: DungeonData, house: Vector2i) -> void:
	var turned := _roll(house, 3) % 2 == 0
	var where := Transform3D(Basis(Vector3.UP, PI / 2.0 if turned else 0.0), layout.cell_to_world(house))
	var width := layout.cell_size
	mesh.roof(where, Vector3(0.0, _house_height(layout, house), 0.0), Vector3(width + 0.1, 1.7, width + 0.7),
		HOUSE_ROOFS[_roll(house, 4) % HOUSE_ROOFS.size()], HOUSE_WALLS[_roll(house, 2) % HOUSE_WALLS.size()], PlaceMesh.SHINGLES)


# --- Camp -------------------------------------------------------------------------------------------------------------

## Sharpened logs side by side, held by two beams.
static func add_palisade(mesh: PlaceMesh, where: Transform3D, width: float, wall_height: float, pick: int) -> void:
	const LOGS := 7
	var step := width / LOGS
	for i in LOGS:
		var foot := Vector3(-width / 2.0 + (i + 0.5) * step, 0.0, -0.2)
		var height := wall_height * (0.84 + 0.05 * (_roll(Vector2i(pick % 9973, i), 5) % 4))
		var color := &"wood" if _roll(Vector2i(pick % 9973, i), 6) % 3 > 0 else &"bark"
		mesh.pole(where, foot, step * 0.56, step * 0.52, height, color)
		mesh.pole(where, foot + Vector3.UP * height, step * 0.52, 0.0, 0.45, &"straw")
	mesh.box(where, Vector3(0.0, MIN_HEIGHT / 2.0, -0.3), Vector3(width, MIN_HEIGHT, 0.1), &"bark") # no gaps to look through
	for y: float in [0.6, 2.0]:
		mesh.box(where, Vector3(0.0, y, 0.03), Vector3(width, 0.16, 0.12), &"straw")


# --- Ruin -------------------------------------------------------------------------------------------------------------

## Old stone broken off at different heights, with moss and ivy.
static func _add_broken_wall(mesh: PlaceMesh, layout: DungeonData, where: Transform3D, pick: int, plain: bool) -> void:
	const COLUMNS := 4
	var step := layout.cell_size / COLUMNS
	for i in COLUMNS:
		var roll := _roll(Vector2i(pick % 9973, i), 7)
		var height := MIN_HEIGHT + 0.35 * (roll % 5)
		var x := -layout.cell_size / 2.0 + (i + 0.5) * step
		mesh.box(where, Vector3(x, height / 2.0, -0.35), Vector3(step, height, 0.7),
			&"stone_pale" if roll / 5 % 3 > 0 else &"stone", PlaceMesh.BLOCKS)
		if roll / 15 % 2 == 0:
			mesh.box(where, Vector3(x, height + 0.04, -0.33), Vector3(step, 0.12, 0.76), &"grass_tuft")
		if not plain and roll / 30 % 3 == 0:
			var length := 0.8 + 0.4 * (roll / 90 % 4)
			for strand: float in [-0.2, 0.05, 0.26]:
				var hangs := length * (1.0 - absf(strand) * 1.6)
				mesh.box(where, Vector3(x + strand, height - hangs / 2.0, 0.03), Vector3(0.24, hangs, 0.12), &"leaf_fields")
	mesh.box(where, Vector3(0.0, 0.2, 0.02), Vector3(layout.cell_size, 0.4, 0.14), &"stone", PlaceMesh.BLOCKS)


# --- Burnt town -------------------------------------------------------------------------------------------------------

## A house front after the fire: broken plaster, black timber that still stands, and embers in the windows.
static func _add_burnt_house(mesh: PlaceMesh, layout: DungeonData, where: Transform3D, house: Vector2i, pick: int, plain: bool) -> void:
	const COLUMNS := 4
	var width := layout.cell_size
	var step := width / COLUMNS
	var wall: StringName = [&"stone", &"brick", &"stone_dark"][_roll(house, 2) % 3]
	for i in COLUMNS:
		var height := MIN_HEIGHT + 0.4 * (_roll(Vector2i(pick % 9973, i), 8) % 4)
		mesh.box(where, Vector3(-width / 2.0 + (i + 0.5) * step, height / 2.0, -0.25), Vector3(step, height, 0.5), wall, PlaceMesh.PLASTER)
	for x: float in [-1.0, 1.0]:
		var height := layout.wall_height + 0.5 * (_roll(house, 9 + int(x)) % 4)
		mesh.box(where, Vector3(x * (width / 2.0 - 0.12), height / 2.0, 0.02), Vector3(0.24, height, 0.24), &"bark")
	mesh.box(where, Vector3(0.0, 2.35, 0.04), Vector3(width, 0.2, 0.14), &"bark")
	if plain:
		return
	var aside := width * 0.24 * (1.0 if pick % 2 == 0 else -1.0)
	mesh.box(where, Vector3(aside * 1.2, layout.wall_height + 0.3, -0.5), Vector3(0.18, 3.0, 0.18), &"bark", "", Vector3(0.5, 0.0, 0.6))
	if pick / 2 % 3 > 0:
		mesh.box(where, Vector3(aside, 1.4, 0.0), Vector3(0.95, 1.05, 0.1), &"bark")
		mesh.box(where, Vector3(aside, 1.4, 0.03), Vector3(0.7, 0.8, 0.08), &"ember" if pick / 6 % 2 == 0 else &"cloth_dark", PlaceMesh.GLOWS)
		mesh.box(where, Vector3(aside, 1.45, 0.07), Vector3(1.1, 0.12, 0.1), &"bark", "", Vector3(0.0, 0.0, 0.5))
	if pick / 12 % 3 == 0: # beams that came down
		mesh.box(where, Vector3(-aside, 0.1, 0.35), Vector3(1.3, 0.2, 0.2), &"bark", "", Vector3(0.0, 0.5, 0.05))
		mesh.box(where, Vector3(-aside, 0.05, 0.3), Vector3(0.9, 0.06, 0.5), &"ember", PlaceMesh.GLOWS)


# --- Cave -------------------------------------------------------------------------------------------------------------

## Walls and roof of one uneven skin: every point is moved by where it is, so neighbours always meet.
static func _add_rock(mesh: PlaceMesh, layout: DungeonData, color: StringName, is_cave: bool) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 2807
	noise.frequency = 0.45
	var smooth: Array[Vector3] = [] # rock is flat around levers, doors and exits
	for entry in layout.switches:
		smooth.append(face(layout, entry["cell"], entry["side"]).origin)
	for entry in layout.doors:
		smooth.append(layout.cell_to_world(entry["cell"]))
	if not layout.shortcut.is_empty():
		smooth.append(layout.cell_to_world(layout.shortcut["cell"]))
	for exit in layout.exits:
		smooth.append(layout.cell_to_world(exit))
	var bend := func(point: Vector3) -> Vector3:
		var amount := ROCK_ROUGHNESS * 2.0 # the noise rarely passes one half
		for spot in smooth:
			amount *= smoothstep(0.7, layout.cell_size, Vector2(point.x - spot.x, point.z - spot.z).length())
		return point + amount * Vector3(noise.get_noise_3dv(point), noise.get_noise_3dv(point + Vector3(50, 0, 0)) * 0.7,
			noise.get_noise_3dv(point + Vector3(0, 0, 50)))
	var size := layout.cell_size
	var high := layout.wall_height
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell):
				continue
			var middle := layout.cell_to_world(cell)
			_add_rock_sheet(mesh, bend, middle + Vector3(-size / 2.0, high, -size / 2.0), Vector3(size, 0, 0), Vector3(0, 0, size),
				Vector3.DOWN, color)
			for side in DungeonLook.SIDES:
				if not layout.is_wall(cell + side) or (layout.is_exit(cell) and DungeonLook.door_side(layout, cell) == side):
					continue
				var where := face(layout, cell, side)
				_add_rock_sheet(mesh, bend, where * Vector3(-size / 2.0, 0.0, 0.0), where.basis.x * size, Vector3.UP * high,
					where.basis.z, color)
			if is_cave and not layout.is_exit(cell) and not layout.is_filled(cell):
				_add_cave_details(mesh, layout, cell)


static func _add_rock_sheet(mesh: PlaceMesh, bend: Callable, corner: Vector3, u: Vector3, v: Vector3, out: Vector3, color: StringName) -> void:
	var points: Array[Vector3] = []
	var row := ROCK_STEPS + 1
	for i in row:
		for j in row:
			points.append(bend.call(corner + u * i / ROCK_STEPS + v * j / ROCK_STEPS))
	for i in ROCK_STEPS:
		for j in ROCK_STEPS:
			var at := i * row + j
			mesh.quad(points[at], points[at + row], points[at + row + 1], points[at + 1], out, color, PlaceMesh.CAVE)


## Stone teeth under the roof, puddles, and pale glowing mushrooms at the foot of the walls.
static func _add_cave_details(mesh: PlaceMesh, layout: DungeonData, cell: Vector2i) -> void:
	var middle := Transform3D(Basis(), layout.cell_to_world(cell))
	var roll := _roll(cell, 10)
	for i in roll % 3:
		var spot := Vector3((_roll(cell, 20 + i) % 100 - 50) / 45.0, layout.wall_height + 0.2, (_roll(cell, 30 + i) % 100 - 50) / 45.0)
		var hanging := Transform3D(Basis(Vector3.RIGHT, PI), middle * spot)
		mesh.pole(hanging, Vector3.ZERO, 0.22, 0.0, 0.7 + 0.15 * (_roll(cell, 40 + i) % 4), &"stone", PlaceMesh.CAVE, 6)
	if roll / 3 % 6 == 0:
		mesh.pole(middle, Vector3(0.0, 0.0, 0.0), 1.0, 0.9, 0.1, &"water", "", 9)
	for side in DungeonLook.SIDES:
		if not layout.is_wall(cell + side) or layout.has_switch_on(cell, side) or _roll(cell * 2 + side, 11) % 3 != 0:
			continue
		var where := face(layout, cell, side)
		for i in 3:
			var foot := Vector3(-0.9 + 0.32 * i, 0.0, 0.45 + 0.12 * (i % 2))
			var height := 0.12 + 0.09 * (_roll(cell, 50 + i) % 3)
			mesh.pole(where, foot, 0.03, 0.022, height, &"bone")
			mesh.pole(where, foot + Vector3.UP * height, 0.12, 0.09, 0.04, &"water_glint", PlaceMesh.GLOWS, 10)
			mesh.pole(where, foot + Vector3.UP * (height + 0.04), 0.09, 0.0, 0.04, &"water_glint", PlaceMesh.GLOWS, 10)
